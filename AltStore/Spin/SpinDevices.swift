import UIKit
import Combine
import TVPairCore
import AltSign
import AltStoreCore
import UniformTypeIdentifiers

final class SpinDevices: UITableViewController {
    private let discovery = BonjourDiscovery()
    private let vault = CredentialVault()
    private var subscription: AnyCancellable?
    private var services: [AppleTVDevice] = []
    private var tvTarget: SavedDevice?
    private var nearby: [AppleTVDevice] = []
    private var saved: [SavedDevice] = []
    private var renewing = false
    private var pairing: Task<Void, Never>?
    private var transport: TCPTransport?
    private var prompt: CheckedContinuation<String, Error>?
    private weak var pinAlert: UIAlertController?

    override func viewDidLoad() {
        super.viewDidLoad()
        title = spinText("My Devices", "Moje urządzenia")
    }

    private var visible = false
    private var scanning = false

    func enableForegroundRenewals() {
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(startDiscovery), name: UIApplication.didBecomeActiveNotification, object: nil)
        center.addObserver(self, selector: #selector(stopDiscovery), name: UIApplication.didEnterBackgroundNotification, object: nil)
        subscription = discovery.$devices.sink { [weak self] devices in
            self?.services = devices.filter { $0.service == .remotePairing }
            self?.nearby = devices.filter { $0.service == .manualPairing || $0.deviceFamily == .appleTV }
            if self?.isViewLoaded == true { self?.tableView.reloadData() }
            self?.refreshNearbyTV()
        }
        startDiscovery()
    }

    private var hasRenewals: Bool {
        UserDefaults.standard.isBackgroundRefreshEnabled && saved.contains { !tvEntries($0.id).isEmpty }
    }

    @objc private func startDiscovery() {
        Task {
            do {
                saved = try await vault.load()
                guard UIApplication.shared.applicationState != .background, visible || hasRenewals else { return }
                if !scanning {
                    scanning = true
                    discovery.start()
                }
                refreshNearbyTV()
                if isViewLoaded { tableView.reloadData() }
            } catch { if visible { failure() } }
        }
    }

    @objc private func stopDiscovery() {
        discovery.stop()
        scanning = false
        services = []
        if renewing { cancelPairing() }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        visible = true
        startDiscovery()
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        visible = false
        if !hasRenewals { stopDiscovery() }
        if prompt != nil { cancelPairing() }
    }

    override func numberOfSections(in tableView: UITableView) -> Int { 3 }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int {
        [1, saved.count, nearby.count][section]
    }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        ["SpinConnect", spinText("Paired", "Sparowane"), spinText("Nearby", "W pobliżu")][section]
    }

    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        guard section == 2 else { return nil }
        return spinText("Open Remote App and Devices on Apple TV. Pairing is experimental. Choose a paired TV and IPA. Renewal can run on any tab while SpinStore is active.",
                        "Na Apple TV otwórz ustawienia aplikacji pilota i urządzeń. Parowanie jest eksperymentalne. Wybierz sparowany TV i IPA. Odnowienie działa na każdej karcie aktywnej aplikacji.")
    }

    override func tableView(_ tableView: UITableView, cellForRowAt path: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
        cell.selectionStyle = .none
        cell.imageView?.image = UIImage(systemName: "appletv")
        switch path.section {
        case 0:
            cell.imageView?.image = UIImage(systemName: UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone")
            cell.textLabel?.text = UIDevice.current.model
            cell.detailTextLabel?.text = UIDevice.current.systemVersion
        case 1:
            let device = saved[path.row]
            cell.textLabel?.text = device.name
            cell.detailTextLabel?.numberOfLines = 0
            let dates = tvEntries(device.id).map { item in
                item.identifier + " · " + DateFormatter.localizedString(from: item.expires, dateStyle: .medium, timeStyle: .short)
                    + (item.retry == nil ? "" : spinText(" · retry pending", " · ponowienie"))
            }
            cell.detailTextLabel?.text = ([device.productType ?? "tvOS"] + dates).joined(separator: "\n")
            cell.accessoryType = .disclosureIndicator
            cell.selectionStyle = .default
        default:
            let device = nearby[path.row]
            cell.textLabel?.text = device.name
            if device.service == .manualPairing && device.endpoint != nil {
                cell.detailTextLabel?.text = spinText("Pair with code", "Sparuj kodem")
                cell.accessoryType = .disclosureIndicator
                cell.selectionStyle = .default
            } else {
                cell.detailTextLabel?.text = spinText("Discovered", "Wykryto")
            }
        }
        return cell
    }

    override func tableView(_ tableView: UITableView, canEditRowAt path: IndexPath) -> Bool {
        path.section == 1 && pairing == nil && !renewing
    }

    override func tableView(_ tableView: UITableView, commit style: UITableViewCell.EditingStyle, forRowAt path: IndexPath) {
        guard style == .delete, path.section == 1 else { return }
        let id = saved[path.row].id
        Task {
            do {
                saved = try await vault.delete(id: id)
                UserDefaults.standard.removeObject(forKey: tvKey(id))
                tableView.reloadData()
            } catch { failure() }
        }
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt path: IndexPath) {
        tableView.deselectRow(at: path, animated: true)
        guard !renewing else { return }
        if path.section == 1, pairing == nil {
            tvTarget = saved[path.row]
            let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.data], asCopy: true)
            picker.delegate = self
            present(picker, animated: true)
            return
        }
        guard path.section == 2, pairing == nil else { return }
        let device = nearby[path.row]
        guard device.service == .manualPairing, let endpoint = device.endpoint else { return }
        let connection = TCPTransport(endpoint: endpoint)
        transport = connection
        navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .cancel, target: self, action: #selector(cancelPairing))
        pairing = Task {
            defer {
                connection.cancel()
                transport = nil
                pairing = nil
                navigationItem.rightBarButtonItem = nil
            }
            do {
                let client = RemotePairingClient(transport: connection)
                let record = try await client.authenticate(endpoint: endpoint, requestPIN: {
                    try await self.requestPIN()
                }, report: { _, _, _, _ in })
                try Task.checkCancellation()
                saved = try await vault.save(record)
                tableView.reloadData()
            } catch {
                if !Task.isCancelled { failure() }
            }
        }
    }

    @objc private func cancelPairing() {
        pairing?.cancel()
        transport?.cancel()
        pinAlert?.dismiss(animated: true)
        prompt?.resume(throwing: TVPairError.cancelled)
        prompt = nil
    }

    private func requestPIN() async throws -> String {
        guard pairing?.isCancelled == false, view.window != nil else { throw TVPairError.cancelled }
        return try await withCheckedThrowingContinuation { continuation in
            prompt = continuation
            let alert = UIAlertController(title: "Apple TV", message: spinText("Enter the six-digit code on your TV.", "Wpisz sześć cyfr z ekranu telewizora."), preferredStyle: .alert)
            alert.addTextField { field in
                field.keyboardType = .numberPad
                field.isSecureTextEntry = true
            }
            alert.addAction(UIAlertAction(title: spinText("Cancel", "Anuluj"), style: .cancel) { _ in self.cancelPairing() })
            alert.addAction(UIAlertAction(title: spinText("Pair", "Sparuj"), style: .default) { [weak alert] _ in
                let pin = alert?.textFields?.first?.text ?? ""
                self.prompt?.resume(returning: pin)
                self.prompt = nil
            })
            pinAlert = alert
            present(alert, animated: true)
            DispatchQueue.main.asyncAfter(deadline: .now() + 90) { [weak self, weak alert] in
                guard let alert = alert, self?.pinAlert === alert, self?.prompt != nil else { return }
                self?.cancelPairing()
            }
        }
    }

    private func failure() {
        let alert = UIAlertController(title: "SpinConnect", message: spinText("Could not complete the device operation. Check pairing mode, local network access and Keychain.", "Nie udało się zakończyć operacji. Sprawdź tryb parowania, dostęp do sieci lokalnej i pęku kluczy."), preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }
}

extension SpinDevices: UIDocumentPickerDelegate {
    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard let target = tvTarget, let url = urls.first else { return }
        tvTarget = nil
        guard url.pathExtension.lowercased() == "ipa" else {
            try? FileManager.default.removeItem(at: url)
            return failure()
        }
        Task {
            do {
                let info = try await Task.detached(priority: .userInitiated) { () throws -> (String, Date?) in
                    let fm = FileManager.default
                    let temp = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
                    try fm.createDirectory(at: temp, withIntermediateDirectories: false)
                    defer { try? fm.removeItem(at: temp) }
                    let bundle = try fm.unzipAppBundle(at: url, toDirectory: temp)
                    _ = try SpinImport.checked(bundle, inside: temp)
                    let id = try TVOSExecutable.inspect(bundle: bundle)
                    let file = try SpinImport.checked(bundle.appendingPathComponent("embedded.mobileprovision"), inside: bundle)
                    guard fm.fileExists(atPath: file.path) else { return (id, nil) }
                    guard let profile = ALTProvisioningProfile(data: try Data(contentsOf: file)),
                          profile.bundleIdentifier == id else { throw SpinDeviceFailure.service }
                    return (id, profile.expirationDate)
                }.value
                let expires = info.1.map { DateFormatter.localizedString(from: $0, dateStyle: .medium, timeStyle: .short) } ?? "—"
                let alert = UIAlertController(title: target.name, message: "\(info.0)\n\(expires)\n" + spinText(
                    "Experimental. Signing requires an existing App ID and registered TV. Installation may replace the existing app.",
                    "Eksperymentalne. Podpisanie wymaga istniejącego App ID i zarejestrowanego TV. Instalacja może zastąpić istniejącą aplikację."), preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: spinText("Cancel", "Anuluj"), style: .cancel) { _ in
                    try? FileManager.default.removeItem(at: url)
                })
                if let expiry = info.1, expiry > Date() {
                    alert.addAction(UIAlertAction(title: spinText("Install as signed", "Zainstaluj z obecnym podpisem"), style: .default) { _ in
                        self.installTV(target, url: url, identifier: info.0, sign: false)
                    })
                }
                alert.addAction(UIAlertAction(title: spinText("Sign, install and auto-refresh", "Podpisz, zainstaluj i odnawiaj"), style: .default) { _ in
                    self.installTV(target, url: url, identifier: info.0, sign: true)
                })
                alert.addAction(UIAlertAction(title: spinText("Register TV and App ID if needed, sign and renew (uses Apple quotas)", "W razie potrzeby zarejestruj TV i App ID, podpisz i odnawiaj (zużywa limity Apple)"), style: .destructive) { _ in
                    self.installTV(target, url: url, identifier: info.0, sign: true, register: true)
                })
                present(alert, animated: true)
            } catch {
                try? FileManager.default.removeItem(at: url)
                failure()
            }
        }
    }

    private func installTV(_ target: SavedDevice, url: URL, identifier: String, sign: Bool, register: Bool = false) {
        navigationItem.rightBarButtonItem = UIBarButtonItem(barButtonSystemItem: .cancel, target: self, action: #selector(cancelPairing))
        pairing = Task {
            defer {
                try? FileManager.default.removeItem(at: url)
                transport?.cancel()
                transport = nil
                pairing = nil
                navigationItem.rightBarButtonItem = nil
            }
            do {
                let (record, client) = try await self.connectTV(target.id)
                let temp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
                defer { try? FileManager.default.removeItem(at: temp) }
                var renewal: TVRenewal?
                let package: URL
                if sign {
                    let result = try await self.signTV(url, identifier: identifier, device: record.deviceIdentifier, directory: temp, register: register)
                    package = result.0
                    renewal = result.1
                } else {
                    package = url
                }
                try Task.checkCancellation()
                try await client.installApp(ipaURL: package, bundleIdentifier: identifier, progress: Progress(totalUnitCount: 100))
                try Task.checkCancellation()
                var entries = tvEntries(target.id).filter { $0.identifier != identifier }
                if let renewal { entries.append(renewal) }
                try saveTV(entries, id: target.id)
                let alert = UIAlertController(title: target.name, message: spinText("Installation service reported success. Verify on TV.", "Usługa zgłosiła sukces. Sprawdź aplikację na TV."), preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: "OK", style: .default))
                present(alert, animated: true)
            } catch { if !Task.isCancelled { failure() } }
        }
    }
}

private extension SpinDevices {
    // Keep TV profiles separate from the phone's InstalledApp and IPA cache.
    func signTV(_ url: URL, identifier: String, device: String, directory: URL, register: Bool) async throws -> (URL, TVRenewal) {
        guard device != "Unavailable", !device.isEmpty else { throw SpinDeviceFailure.record }
        let bundle = try await Task.detached(priority: .userInitiated) { () throws -> URL in
            let fm = FileManager.default
            try fm.createDirectory(at: directory, withIntermediateDirectories: false)
            let bundle = try fm.unzipAppBundle(at: url, toDirectory: directory)
            _ = try SpinImport.checked(bundle, inside: directory)
            guard try TVOSExecutable.inspect(bundle: bundle) == identifier,
                  let app = ALTApplication(fileURL: bundle), app.appExtensions.isEmpty else { throw SpinDeviceFailure.service }
            return bundle
        }.value
        try Task.checkCancellation()
        let oldFile = try SpinImport.checked(bundle.appendingPathComponent("embedded.mobileprovision"), inside: bundle)
        let oldTeam: String?
        if FileManager.default.fileExists(atPath: oldFile.path) {
            guard let old = ALTProvisioningProfile(data: try Data(contentsOf: oldFile)) else { throw SpinDeviceFailure.service }
            oldTeam = old.teamIdentifier
        } else { oldTeam = nil }
        let (team, certificate, profile) = try await self.tvProfile(identifier, device: device, previousTeam: oldTeam, interactive: true, register: register)
        return try await withCheckedThrowingContinuation { continuation in
            let signer = ALTSigner(team: team, certificate: certificate)
            _ = signer.signApp(at: bundle, provisioningProfiles: [profile]) { success, error in
                do {
                    if let error { throw error }
                    guard success else { throw SpinDeviceFailure.service }
                    let file = try FileManager.default.zipAppBundle(at: bundle)
                    let renewal = TVRenewal(identifier: identifier, team: team.identifier, serial: certificate.serialNumber,
                                            refreshed: profile.creationDate, expires: profile.expirationDate, retry: nil)
                    continuation.resume(returning: (file, renewal))
                } catch { continuation.resume(throwing: error) }
            }
        }
    }
}

private extension SpinDevices {
    struct TVRenewal: Codable {
        let identifier: String
        let team: String
        let serial: String
        let refreshed: Date
        let expires: Date
        var retry: Date?
    }

    func tvKey(_ id: UUID) -> String { "spin.tv.profiles." + id.uuidString }

    func tvEntries(_ id: UUID) -> [TVRenewal] {
        guard let data = UserDefaults.standard.data(forKey: tvKey(id)) else { return [] }
        return (try? PropertyListDecoder().decode([TVRenewal].self, from: data)) ?? []
    }

    func saveTV(_ items: [TVRenewal], id: UUID) throws {
        UserDefaults.standard.set(try PropertyListEncoder().encode(items), forKey: tvKey(id))
        if isViewLoaded { tableView.reloadData() }
    }

    func connectTV(_ id: UUID) async throws -> (PairingRecord, OnDeviceClient) {
        let record = try await vault.record(id: id)
        guard let service = services.first(where: {
            AdvertisementIdentity.matches(record: record, identifier: $0.advertisedIdentifier, authTag: $0.authenticationTag)
        }), let host = service.addresses.first(where: SpinPolicy.privateIPv4) else { throw TVPairError.authentication }
        let endpoint = try ConnectionEndpoint(host: host, port: String(service.port))
        let connection = TCPTransport(endpoint: endpoint)
        transport = connection
        let verifier = RemotePairingClient(transport: connection)
        _ = try await verifier.authenticate(endpoint: endpoint, service: .remotePairing, existingRecord: record,
            requestPIN: { throw TVPairError.authentication }, report: { _,_,_,_ in })
        connection.cancel()
        try Task.checkCancellation()
        let client = try OnDeviceClient(pairingFile: record.exportPlist(), television: (host, endpoint.port))
        return (record, client)
    }

    func tvProfile(_ identifier: String, device: String, previousTeam: String?, interactive: Bool, register: Bool = false) async throws -> (ALTTeam, ALTCertificate, ALTProvisioningProfile) {
        let credentials: (ALTTeam, ALTCertificate, ALTAppleAPISession) = try await withCheckedThrowingContinuation { continuation in
            AppManager.shared.authenticate(presentingViewController: interactive ? self : nil) { result in continuation.resume(with: result) }
        }
        let (team, certificate, session) = credentials
        guard previousTeam == nil || previousTeam == team.identifier else { throw SpinDeviceFailure.service }
        try Task.checkCancellation()
        if interactive && register {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                ALTAppleAPI.shared.fetchDevices(for: team, types: [.appletv], session: session) { devices, error in
                    if let error { return continuation.resume(throwing: error) }
                    guard let devices else { return continuation.resume(throwing: SpinDeviceFailure.service) }
                    if devices.contains(where: { $0.identifier == device }) { return continuation.resume() }
                    ALTAppleAPI.shared.registerDevice(name: "Apple TV", identifier: device, type: .appletv, team: team, session: session) { registered, error in
                        if let error { return continuation.resume(throwing: error) }
                        guard registered?.identifier == device else { return continuation.resume(throwing: SpinDeviceFailure.service) }
                        continuation.resume()
                    }
                }
            }
        }
        try Task.checkCancellation()
        let appID: ALTAppID = try await withCheckedThrowingContinuation { continuation in
            ALTAppleAPI.shared.fetchAppIDs(for: team, session: session) { apps, error in
                if let error { return continuation.resume(throwing: error) }
                guard let apps else { return continuation.resume(throwing: SpinDeviceFailure.service) }
                if let match = apps.first(where: { $0.bundleIdentifier == identifier }) {
                    return continuation.resume(returning: match)
                }
                guard interactive && register else { return continuation.resume(throwing: SpinDeviceFailure.service) }
                ALTAppleAPI.shared.addAppID(withName: identifier.replacingOccurrences(of: ".", with: " "), bundleIdentifier: identifier, team: team, session: session) { created, error in
                    if let error { return continuation.resume(throwing: error) }
                    guard let created, created.bundleIdentifier == identifier else { return continuation.resume(throwing: SpinDeviceFailure.service) }
                    continuation.resume(returning: created)
                }
            }
        }
        let profile: ALTProvisioningProfile = try await withCheckedThrowingContinuation { continuation in
            ALTAppleAPI.shared.fetchProvisioningProfile(for: appID, deviceType: .appletv, team: team, session: session) { profile, error in
                if let error { return continuation.resume(throwing: error) }
                guard let profile else { return continuation.resume(throwing: SpinDeviceFailure.service) }
                continuation.resume(returning: profile)
            }
        }
        guard profile.expirationDate > Date(),
              SpinTVPolicy.matchesProfile(bundle: identifier, team: team.identifier, device: device, serial: certificate.serialNumber,
                  profileBundle: profile.bundleIdentifier, profileTeam: profile.teamIdentifier,
                  devices: profile.deviceIDs, certificates: profile.certificates.map { $0.serialNumber }) else {
            throw SpinDeviceFailure.service
        }
        try Task.checkCancellation()
        return (team, certificate, profile)
    }

    // The tab controller retains this coordinator across foreground tab changes.
    func refreshNearbyTV() {
        guard scanning, UIApplication.shared.applicationState == .active, presentedViewController == nil, !services.isEmpty,
              !renewing, pairing == nil, UserDefaults.standard.isBackgroundRefreshEnabled else { return }
        renewing = true
        pairing = Task {
            defer {
                transport?.cancel()
                transport = nil
                pairing = nil
                renewing = false
            }
            let policy = SpinPolicy(days: SpinPreferences.current.days)
            for target in saved {
                var entries = tvEntries(target.id)
                for index in entries.indices {
                    let item = entries[index]
                    guard !Task.isCancelled, (item.retry ?? .distantPast) <= Date(),
                          policy.due(refreshed: item.refreshed, expires: item.expires, now: Date()) else { continue }
                    guard let record = try? await vault.record(id: target.id), services.contains(where: {
                        AdvertisementIdentity.matches(record: record, identifier: $0.advertisedIdentifier, authTag: $0.authenticationTag)
                    }) else { continue }
                    do {
                        let (_, client) = try await connectTV(target.id)
                        let (_, certificate, profile) = try await tvProfile(item.identifier, device: record.deviceIdentifier,
                                                                          previousTeam: item.team, interactive: false)
                        guard SpinTVPolicy.canRenew(serial: certificate.serialNumber, previousSerial: item.serial,
                                                   expiration: profile.expirationDate, previousExpiration: item.expires, now: Date()) else {
                            throw SpinDeviceFailure.service
                        }
                        try Task.checkCancellation()
                        try await client.installProvisioningProfile(profile)
                        try await client.confirmProfiles([profile])
                        entries[index] = TVRenewal(identifier: item.identifier, team: item.team, serial: item.serial,
                                                   refreshed: profile.creationDate, expires: profile.expirationDate, retry: nil)
                    } catch {
                        guard !Task.isCancelled else { return }
                        entries[index].retry = Date().addingTimeInterval(3600)
                    }
                    do { try saveTV(entries, id: target.id) }
                    catch { failure(); return }
                }
            }
        }
    }
}
