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
    let scratch = fm.temporaryDirectory.resolvingSymlinksInPath().appendingPathComponent(UUID().uuidString)
    defer { try? fm.removeItem(at: scratch) }
    let app = scratch.appendingPathComponent("Demo.app")
    for item in ["", "PlugIns/Keep.appex", "PlugIns/Remove.appex"] {
        let dir = app.appendingPathComponent(item)
        try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        let id = item.isEmpty ? "org.example" : "org.example.widget"
        let data = try PropertyListSerialization.data(fromPropertyList: ["CFBundleIdentifier": id], format: .xml, options: 0)
        try data.write(to: dir.appendingPathComponent("Info.plist"))
    }
    let metadata = app.appendingPathComponent("SC_Info")
    try fm.createDirectory(at: metadata, withIntermediateDirectories: true)
    let manifest = metadata.appendingPathComponent("Manifest.plist")
    let paths = ["PlugIns/Remove.appex/a", "PlugIns/Keep.appex/b"]
    try PropertyListEncoder().encode(["SinfReplicationPaths": paths]).write(to: manifest)
    try SpinImport.edit(bundle: app, name: "Sample", identifier: "org.renamed", removing: ["Remove.appex"])
    let output = try PropertyListDecoder().decode([String: [String]].self, from: Data(contentsOf: manifest))
    precondition(output["SinfReplicationPaths"] == [paths[1]])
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
        } catch is SpinImport.ImportError {}
    }
}
do { try testEditing() }
catch { fatalError("SpinImport test error: \(error)") }
print("SpinImport tests passed")

func testTVModels() throws {
    precondition(ServiceKind(bonjourType: "_remotepairing-manual-pairing._tcp") == .manualPairing)
    precondition(!ServiceKind.airPlay.supportsPairing)
    let device = AppleTVDevice(id: "simulated", name: "Lab", service: .manualPairing,
                               hostname: "lab.local", port: 1234, advertisedModel: "AppleTV14,1")
    precondition(device.deviceFamily == .appleTV && device.endpoint != nil)
    var state = DiscoveryState()
    state.update(device)
    state.update(device)
    precondition(state.devices.count == 1)
    state.remove(id: device.id)
    precondition(state.devices.isEmpty)
    for host in ["", "not a host", "user@example.org", "fe80::1"] {
        do {
            _ = try ConnectionEndpoint(host: host, port: "1234")
            fatalError("Bad endpoint accepted")
        } catch TVPairError.invalidEndpoint {}
    }
    let metadata = OPACKValue.dictionary(["name": .string("Lab"), "model": .string("AppleTV")])
    let decoded = try OPACK.decode(OPACK.encode(metadata))
    precondition(metadata == decoded)
    precondition(!LogSanitizer.sanitize("pin=123456").contains("123456"))
}
do { try testTVModels() }
catch { fatalError("SpinConnect test error: \(error)") }
print("SpinConnect model and codec tests passed")

let syntheticKey = Data(repeating: 1, count: 32)
for length in [0,31,32,33] {
    let record: [String: Any] = ["identifier":"test", "public_key": syntheticKey, "private_key": Data(count: length)]
    let bytes = try PropertyListSerialization.data(fromPropertyList: record, format: .binary, options: 0)
    precondition(SpinPairing.valid(bytes) == (length == 32))
}
precondition(!SpinPairing.valid(Data(count: 65537)))
precondition(!SpinPairing.valid(Data("invalid".utf8)))
for input in ["http://a.example", "https://a.example/path", "https://a.example#secret", "https://a.example?token=a", "https://u:p@a.example", "file:///test"] {
    precondition(SpinEndpoint.trustedOrigin(input) == nil)
}
precondition(SpinEndpoint.trustedOrigin("https://a.example:8080/") != nil)
for code in [403,503] {
    precondition(SpinServiceError.http(code).localizedDescription.contains(String(code)))
}
print("SpinPairing and Anisette endpoint checks passed")

do {
    let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: false)
    defer { try? FileManager.default.removeItem(at: dir) }
    let plist: [String: Any] = ["CFBundleIdentifier":"com.marcel.mutube", "CFBundleExecutable":"MuTube", "CFBundleSupportedPlatforms":["AppleTVOS"]]
    try PropertyListSerialization.data(fromPropertyList: plist, format: .binary, options: 0).write(to: dir.appendingPathComponent("Info.plist"))
    for platform: UInt32 in [2,3,8] {
        let words: [UInt32] = [0xfeedfacf,0x0100000c,0,2,1,24,0,0,0x32,24,platform,0,0,0]
        let bytes = words.withUnsafeBytes { Data($0) }
        try bytes.write(to: dir.appendingPathComponent("MuTube"))
        let id = try? TVOSExecutable.inspect(bundle: dir)
        precondition(id == (platform == 3 ? "com.marcel.mutube" : nil))
        for size in 0..<bytes.count {
            precondition((try? TVOSExecutable.validate(Data(bytes.prefix(size)))) == nil)
        }
    }
}
print("Synthetic MuTube tvOS Mach-O checks passed")
for host in ["10.0.0.1", "172.16.0.2", "192.168.0.1"] { precondition(SpinPolicy.privateIPv4(host)) }
for host in ["172.32.0.1", "127.0.0.1", "10.1", "10.1.1.01", "8.8.8.8", "192.168.0.1.example"] {
    precondition(!SpinPolicy.privateIPv4(host))
}

do {
    let later = now.addingTimeInterval(day)
    precondition(SpinTVPolicy.canRenew(serial: "A", previousSerial: "A", expiration: later, previousExpiration: now, now: now))
    precondition(!SpinTVPolicy.canRenew(serial: "B", previousSerial: "A", expiration: later, previousExpiration: now, now: now))
    precondition(!SpinTVPolicy.canRenew(serial: "A", previousSerial: "A", expiration: later, previousExpiration: later, now: now))
    let bundle = "com.marcel.mutube"
    for mismatch in 0...4 {
        let matches = SpinTVPolicy.matchesProfile(bundle: bundle, team: "T", device: "TV1", serial: "A",
            profileBundle: mismatch == 1 ? "com.example.other" : bundle, profileTeam: mismatch == 2 ? "U" : "T",
            devices: mismatch == 3 ? ["TV2"] : ["TV1","TV2"], certificates: mismatch == 4 ? ["B"] : ["A"])
        precondition(matches == (mismatch == 0))
    }
}
print("SpinConnect profile policy checks passed")

for enabled in [false,true] {
    for local in [false,true] {
        for connected in [false,true] {
            let action = SpinAutomation.shortcut(enabled: enabled, local: local, connected: connected)
            precondition((action != nil) == (enabled && local && !connected))
            if let action { precondition(action.scheme == "shortcuts" && action.host == "run-shortcut") }
        }
    }
}
print("SpinTunnel shortcut routing passed")

var tcp = Data(count: 40)
tcp[0] = 0x45
tcp[3] = 40
tcp[9] = 6
tcp[32] = 0x50
tcp.replaceSubrange(12..<20, with: [10,7,0,0,10,7,0,1])
let reflected = SpinLoopback.reflect(tcp)!
precondition(reflected[15] == 1 && reflected[19] == 0 && SpinLoopback.reflect(reflected) == nil)
for index in [0,3,6,9,12,16,19,32] {
    var bad = tcp
    bad[index] = 255
    precondition(SpinLoopback.reflect(bad) == nil)
}
for n in 0..<40 { precondition(SpinLoopback.reflect(tcp.prefix(n)) == nil) }
var lifetime = SpinLifetime(start: 0, heartbeat: 0)
precondition(!lifetime.expired(at: 29) && lifetime.expired(at: 30))
lifetime.heartbeat = 175
precondition(lifetime.expired(at: 180))
print("SpinTunnel local packets and watchdog policy passed")
