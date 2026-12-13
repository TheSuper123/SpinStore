import Foundation

let now = Date(timeIntervalSince1970: 1_800_000_000)
let day = SpinPolicy.day
let policy = SpinPolicy(days: 0)
precondition(policy.days == 5 && SpinPolicy(days: 7).days == 5)
for days in 1...6 {
    let custom = SpinPolicy(days: days)
    let date = now.addingTimeInterval(-Double(days) * day)
    let expiry = now.addingTimeInterval(2 * day)
    precondition(!custom.due(refreshed: date.addingTimeInterval(1), expires: expiry, now: now))
    precondition(custom.due(refreshed: date, expires: expiry, now: now))
}
precondition(policy.due(refreshed: now, expires: now.addingTimeInterval(day), now: now))
precondition(policy.due(refreshed: now, expires: now.addingTimeInterval(-1), now: now))
precondition((1...5).map { SpinPolicy.retryDelay(failures: $0) } == [3600,7200,14400,21600,21600])
for url in ["http://example.org", "https://user@example.org", "file:///tmp/test", "relative"] {
    precondition(!SpinPolicy.downloadAllowed(URL(string: url)!))
}
precondition(SpinPolicy.downloadAllowed(URL(string: "https://example.org/app.ipa")!))
let data = try JSONEncoder().encode(SpinPreferences(days: 3, cellularDownloads: true))
let object = try JSONSerialization.jsonObject(with: data) as! [String: Any]
precondition(Set(object.keys) == ["days", "cellularDownloads"])
do {
    try SpinPreferences(days: 99, cellularDownloads: true).save()
    fatalError("Invalid preferences accepted")
} catch is CocoaError {}
print("SpinPolicy tests passed")

func testEditing() throws {
    let fm = FileManager.default
    let scratch = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? fm.removeItem(at: scratch) }
    let app = scratch.appendingPathComponent("Demo.app")
    for item in ["", "PlugIns/Keep.appex", "PlugIns/Remove.appex"] {
        let dir = app.appendingPathComponent(item)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let id = item.isEmpty ? "org.example" : "org.example.widget"
        let data = try PropertyListSerialization.data(fromPropertyList: ["CFBundleIdentifier": id], format: .xml, options: 0)
        try data.write(to: dir.appendingPathComponent("Info.plist"))
    }
    try SpinImport.edit(bundle: app, name: "Sample", identifier: "org.renamed", removing: ["Remove.appex"])
    precondition(!fm.fileExists(atPath: app.appendingPathComponent("PlugIns/Remove.appex").path))
    for (file, id) in [("Info.plist", "org.renamed"), ("PlugIns/Keep.appex/Info.plist", "org.renamed.widget")] {
        let data = try Data(contentsOf: app.appendingPathComponent(file))
        let dict = try PropertyListDecoder().decode([String: String].self, from: data)
        precondition(dict["CFBundleIdentifier"] == id)
        if file == "Info.plist" { precondition(dict["CFBundleDisplayName"] == "Sample") }
    }
    let link = app.appendingPathComponent("Link")
    try fm.createSymbolicLink(at: link, withDestinationURL: scratch)
    for path in ["../other", "Link", "Link/sample"] {
        do {
            _ = try SpinImport.checked(app.appendingPathComponent(path), inside: app)
            fatalError("Escaped app directory")
        } catch is CocoaError {}
    }
}
try testEditing()
print("SpinImport tests passed")
