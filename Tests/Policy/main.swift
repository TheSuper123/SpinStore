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
