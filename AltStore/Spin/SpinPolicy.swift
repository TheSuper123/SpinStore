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
