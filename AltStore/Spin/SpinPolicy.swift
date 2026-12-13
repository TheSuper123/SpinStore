import Foundation

struct SpinPolicy {
    static let day: TimeInterval = 86400
    let days: Int

    init(days: Int) {
        self.days = (1...6).contains(days) ? days : 5
    }

    func due(refreshed: Date, expires: Date, now: Date) -> Bool {
        now >= min(refreshed.addingTimeInterval(Double(days) * Self.day),
                   expires.addingTimeInterval(-Self.day))
    }

    static func retryDelay(failures: Int) -> TimeInterval {
        [3600, 7200, 14400, 21600][min(max(0, failures - 1), 3)]
    }

    static func downloadAllowed(_ url: URL) -> Bool {
        url.scheme?.lowercased() == "https" && url.host?.isEmpty == false &&
            url.user == nil && url.password == nil
    }
}

// Only these public preferences can cross the device boundary.
struct SpinPreferences: Codable {
    var days: Int
    var cellularDownloads: Bool

    static var current: Self {
        let defaults = UserDefaults.standard
        return Self(days: SpinPolicy(days: defaults.integer(forKey: "spin.days")).days,
                    cellularDownloads: defaults.bool(forKey: "spin.cellularDownloads"))
    }

    func save() throws {
        guard (1...6).contains(days) else { throw CocoaError(.fileReadCorruptFile) }
        UserDefaults.standard.set(days, forKey: "spin.days")
        UserDefaults.standard.set(cellularDownloads, forKey: "spin.cellularDownloads")
    }
}

func spinText(_ english: String, _ polish: String) -> String {
    Locale.preferredLanguages.first?.hasPrefix("pl") == true ? polish : english
}

enum SpinImport {
    // All changes are confined to the unpacked scratch copy.
    static func checked(_ url: URL, inside directory: URL) throws -> URL {
        // Standardization can change /private/var aliases differently for existing and
        // missing files on Apple platforms. Walk the original components from a fixed root.
        let prefix = directory.pathComponents
        let path = url.pathComponents
        guard directory.isFileURL, url.isFileURL, path.count > prefix.count, path.starts(with: prefix)
        else { throw ImportError.outsideBundle }
        var current = directory
        for component in path.dropFirst(prefix.count) {
            guard ![".", "..", ""].contains(component), !component.contains("/"),
                  !component.utf8.contains(0) else { throw ImportError.outsideBundle }
            current.appendPathComponent(component)
            if (try? FileManager.default.destinationOfSymbolicLink(atPath: current.path)) != nil {
                throw ImportError.symbolicLink
            }
        }
        return current
    }

    enum ImportError: Error { case outsideBundle, symbolicLink }

    static func edit(bundle: URL, name: String, identifier: String, removing: Set<String>) throws {
        guard !name.isEmpty, name.count <= 80, name.rangeOfCharacter(from: .controlCharacters) == nil,
              identifier.utf8.count <= 200,
              identifier.range(of: "^[A-Za-z0-9-]+([.][A-Za-z0-9-]+)+$", options: .regularExpression) != nil,
              !identifier.lowercased().contains("com.marcel.spinstore") else { throw CocoaError(.fileWriteInvalidFileName) }

        func read(_ file: URL) throws -> [String: Any] {
            let data = try Data(contentsOf: checked(file, inside: bundle))
            guard let dict = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
            else { throw CocoaError(.fileReadCorruptFile) }
            return dict
        }
        func write(_ value: [String: Any], at file: URL) throws {
            let data = try PropertyListSerialization.data(fromPropertyList: value, format: .binary, options: 0)
            try data.write(to: checked(file, inside: bundle), options: .atomic)
        }
        let info = bundle.appendingPathComponent("Info.plist")
        var main = try read(info)
        guard let old = main["CFBundleIdentifier"] as? String else { throw CocoaError(.fileReadCorruptFile) }
        let plugins = try checked(bundle.appendingPathComponent("PlugIns"), inside: bundle)
        let fm = FileManager.default
        if fm.fileExists(atPath: plugins.path) {
            for entry in try fm.contentsOfDirectory(atPath: plugins.path) where entry.hasSuffix(".appex") {
                let folder = try checked(plugins.appendingPathComponent(entry), inside: plugins)
                if removing.contains(entry) {
                    try fm.removeItem(at: folder)
                } else if identifier != old {
                    let file = folder.appendingPathComponent("Info.plist")
                    var child = try read(file)
                    guard let id = child["CFBundleIdentifier"] as? String, id.hasPrefix(old + ".")
                    else { throw CocoaError(.fileReadCorruptFile) }
                    child["CFBundleIdentifier"] = identifier + String(id.dropFirst(old.count))
                    try write(child, at: file)
                }
            }
        }
        let manifest = bundle.appendingPathComponent("SC_Info/Manifest.plist")
        if !removing.isEmpty, fm.fileExists(atPath: manifest.path) {
            var dict = try read(manifest)
            if let paths = dict["SinfReplicationPaths"] as? [String] {
                dict["SinfReplicationPaths"] = paths.filter { path in
                    !removing.contains { path.hasPrefix("PlugIns/" + $0 + "/") }
                }
                try write(dict, at: manifest)
            }
        }
        main["CFBundleDisplayName"] = name
        main["CFBundleIdentifier"] = identifier
        try write(main, at: info)
    }
}

enum SpinPairing {
    static func valid(_ data: Data) -> Bool {
        guard data.count <= 65536,
              let record = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any],
              let identifier = record["identifier"] as? String, !identifier.isEmpty,
              (record["private_key"] as? Data)?.count == 32,
              (record["public_key"] as? Data)?.count == 32 else { return false }
        return true
    }
}

enum SpinEndpoint {
    static func trustedOrigin(_ input: String) -> URL? {
        guard let url = URL(string: input), SpinPolicy.downloadAllowed(url),
              url.query == nil, url.fragment == nil, ["", "/"].contains(url.path),
              !input.contains("\\"), !input.contains("%"), !input.contains("@"),
              let host = url.host, host.contains("."), !host.hasSuffix(".") else { return nil }
        return url
    }

    static var selected: URL? {
        guard UserDefaults.standard.bool(forKey: "spin.local"),
              let value = UserDefaults.standard.string(forKey: "spin.v3") else { return nil }
        return trustedOrigin(value)
    }
}

enum SpinServiceError: LocalizedError {
    case http(Int), anisette, adi
    var errorDescription: String? {
        switch self {
        case .http(403): return spinText("HTTP 403. Access denied. Check authorization.", "HTTP 403. Brak dostępu. Sprawdź uprawnienia.")
        case .http(503): return spinText("HTTP 503. Service unavailable. Retry later.", "HTTP 503. Usługa niedostępna. Spróbuj później.")
        case .http(let code): return "HTTP \(code)"
        case .adi: return spinText("ADI -45063. Check the trusted Anisette server and reset its provisioning in Settings.", "ADI -45063. Sprawdź zaufany serwer Anisette i wyzeruj jego dane w ustawieniach.")
        case .anisette: return spinText("Invalid Anisette v3 response. Check the server.", "Nieprawidłowa odpowiedź Anisette v3. Sprawdź serwer.")
        }
    }
}

extension SpinPolicy {
    static func privateIPv4(_ host: String) -> Bool {
        let parts = host.split(separator: ".", omittingEmptySubsequences: false)
        let bytes = parts.compactMap { UInt8($0) }
        guard bytes.count == 4, bytes.map({ String($0) }).joined(separator: ".") == host else { return false }
        return bytes[0] == 10 || (bytes[0] == 172 && (16...31).contains(bytes[1])) ||
            (bytes[0] == 192 && bytes[1] == 168)
    }
}

enum SpinTVPolicy {
    static func canRenew(serial: String, previousSerial: String, expiration: Date, previousExpiration: Date, now: Date) -> Bool {
        !serial.isEmpty && serial == previousSerial && expiration > max(previousExpiration, now)
    }

    static func matchesProfile(bundle: String, team: String, device: String, serial: String,
                               profileBundle: String, profileTeam: String, devices: [String], certificates: [String]) -> Bool {
        !device.isEmpty && device != "Unavailable" && !serial.isEmpty && !team.isEmpty &&
            bundle == profileBundle && team == profileTeam && devices.contains(device) && certificates.contains(serial)
    }
}

struct SpinReleaseVersion: Comparable {
    static let current = SpinReleaseVersion("1.0.0-beta.2")!
    private let parts: [Int]
    init?(_ tag: String) {
        guard tag.range(of: #"^v?[0-9]{1,6}\.[0-9]{1,6}\.[0-9]{1,6}(-beta\.[1-9][0-9]{0,5})?$"#, options: .regularExpression) != nil,
              tag.last?.isNumber == true else { return nil }
        let components = tag.trimmingCharacters(in: CharacterSet(charactersIn: "v")).components(separatedBy: "-beta.")
        parts = components[0].split(separator: ".").compactMap { Int($0) } + [components.count == 2 ? Int(components[1])! : Int.max]
    }
    static func < (lhs: Self, rhs: Self) -> Bool { lhs.parts.lexicographicallyPrecedes(rhs.parts) }
}
