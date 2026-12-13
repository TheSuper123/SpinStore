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
        let root = directory.standardizedFileURL
        let target = url.standardizedFileURL
        guard target.path.hasPrefix(root.path + "/") else { throw CocoaError(.fileWriteNoPermission) }
        // Resolving a non-existent leaf can leave a symbolic parent unresolved.
        var current = root
        for component in target.pathComponents.dropFirst(root.pathComponents.count) {
            current.appendPathComponent(component)
            if (try? FileManager.default.destinationOfSymbolicLink(atPath: current.path)) != nil {
                throw CocoaError(.fileWriteNoPermission)
            }
        }
        return target
    }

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
            for plugin in try fm.contentsOfDirectory(at: plugins, includingPropertiesForKeys: nil) where plugin.pathExtension == "appex" {
                let folder = try checked(plugin, inside: plugins)
                guard folder.path == plugin.path else { throw CocoaError(.fileWriteNoPermission) }
                if removing.contains(plugin.lastPathComponent) {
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
