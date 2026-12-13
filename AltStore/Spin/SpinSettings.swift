import UIKit
import UniformTypeIdentifiers
import AltStoreCore
import BackgroundTasks
import LocalAuthentication
import AltSign
import UserNotifications
import CryptoKit

enum SpinUpdates {
    static let releases = URL(string: "https://github.com/TheSuper123/SpinStore/releases")!
    private struct Release: Decodable {
        let tag_name: String
        let draft: Bool
        let body: String?
        let prerelease: Bool
        let assets: [Asset]
        struct Asset: Decodable {
            let name: String
            let digest: String?
            let browser_download_url: String
        }
        var artifact: Asset? {
            assets.first { $0.name == "SpinStore.ipa" && $0.browser_download_url == SpinUpdates.releases.absoluteString + "/download/" + tag_name + "/SpinStore.ipa" }
        }
    }

    static func checkIfDue() {
        let defaults = UserDefaults.standard
        guard defaults.bool(forKey: "spin.checkUpdates"),
              (defaults.object(forKey: "spin.lastCheck") as? Date ?? .distantPast).timeIntervalSinceNow < -86400 else { return }
        let url = URL(string: "https://api.github.com/repos/TheSuper123/SpinStore/releases?per_page=30")!
        let configuration = URLSessionConfiguration.ephemeral
        configuration.allowsCellularAccess = SpinPreferences.current.cellularDownloads
        let session = URLSession(configuration: configuration)
        session.dataTask(with: url) { data, response, _ in
            defer { session.finishTasksAndInvalidate() }
            guard let http = response as? HTTPURLResponse, http.url == url else { return }
            if http.statusCode == 404 {
                defaults.removeObject(forKey: "spin.latest")
                defaults.removeObject(forKey: "spin.notes")
                defaults.set(Date(), forKey: "spin.lastCheck")
                return
            }
            guard http.statusCode == 200, let data,
                  let list = try? Foundation.JSONDecoder().decode([Release].self, from: data) else { return }
            let valid = list.compactMap { release -> (SpinReleaseVersion, Release)? in
                guard !release.draft, let number = SpinReleaseVersion(release.tag_name),
                      release.prerelease == release.tag_name.contains("-beta."), release.artifact != nil else { return nil }
                return (number, release)
            }
            guard let (number, release) = valid.max(by: { $0.0 < $1.0 }) else { return }
            let version = release.tag_name
            if number > .current, defaults.string(forKey: "spin.notified") != version {
                let content = UNMutableNotificationContent()
                content.title = "SpinStore " + version
                content.body = spinText("A new build is available. See Settings for release notes.", "Nowa wersja jest dostępna. Zobacz zmiany w ustawieniach.")
                let request = UNNotificationRequest(identifier: "spin.release", content: content, trigger: nil)
                UNUserNotificationCenter.current().add(request) { error in
                    if error == nil { defaults.set(version, forKey: "spin.notified") }
                }
            }
            defaults.set(release.artifact?.digest, forKey: "spin.digest")
            defaults.set(version, forKey: "spin.latest")
            defaults.set(release.body.map { String($0.prefix(4000)) }, forKey: "spin.notes")
            defaults.set(Date(), forKey: "spin.lastCheck")
            DispatchQueue.main.async { NotificationCenter.default.post(name: .spinVersion, object: nil) }
        }.resume()
    }
}

private extension Notification.Name {
    static let spinVersion = Notification.Name("spin.version")
}

final class SpinSettings: UITableViewController, UIDocumentPickerDelegate {
    private enum Row: Int, CaseIterable {
        case days, history, tunnel, anisette, pairing, forget, cellular, automatic, releases, exportSettings, importSettings, certificates, liveContainer, diagnostics, news, about
    }
    private let defaults = UserDefaults.standard
    private var exportFolder: URL?
    private weak var certificatePicker: UIDocumentPickerViewController?
    private weak var pairingPicker: UIDocumentPickerViewController?

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "SpinStore"
        NotificationCenter.default.addObserver(self, selector: #selector(reload), name: .spinVersion, object: nil)
    }

    @objc private func reload() { tableView.reloadData() }

    override func numberOfSections(in tableView: UITableView) -> Int { Row.allCases.count }
    override func tableView(_ tableView: UITableView, numberOfRowsInSection section: Int) -> Int { 1 }

    override func tableView(_ tableView: UITableView, titleForHeaderInSection section: Int) -> String? {
        switch Row.allCases[section] {
        case .tunnel: return "SpinTunnel · iOS 17+"
        case .days: return "SpinRefresh"
        case .cellular: return spinText("Cellular Data", "Dane komórkowe")
        case .automatic: return spinText("Updates", "Aktualizacje")
        case .exportSettings: return spinText("Preferences", "Preferencje")
        case .certificates: return spinText("Certificates", "Certyfikaty")
        case .diagnostics: return spinText("Diagnostics", "Diagnostyka")
        case .about: return spinText("About SpinStore", "O SpinStore")
        default: return nil
        }
    }

    override func tableView(_ tableView: UITableView, titleForFooterInSection section: Int) -> String? {
        switch Row.allCases[section] {
        case .tunnel: return spinText("Experimental. Import your RP file. SpinTunnel requires Apple-authorized Network Extension profiles. Anisette requires AltServer or a trusted v3 server. Turn off to restore Classic transport.",
            "Eksperymentalne. Zaimportuj własny plik RP. SpinTunnel wymaga profili z uprawnieniami Network Extension od Apple. Anisette wymaga AltServera lub zaufanego serwera v3. Wyłącz opcję, aby wrócić do transportu Classic.")
        case .days: return spinText("iOS decides when background tasks run. Keep your chosen transport available.",
                                     "iOS wybiera moment wykonania zadania. Zapewnij dostęp do wybranego połączenia.")
        case .cellular: return spinText("Applies to IPA downloads, sources, dependencies and release checks. Also controls Anisette v3.",
                                         "Dotyczy pobierania IPA, źródeł, zależności i sprawdzania wydań. Obejmuje też Anisette v3.")
        case .automatic: return spinText("Checks GitHub on launch, at most once per day after a successful check.",
                                          "Przy uruchomieniu sprawdza GitHub. Po udanym sprawdzeniu czeka dobę.")
        case .importSettings: return spinText("Only the refresh interval and cellular download preference are transferred.",
                                              "Przenoszony jest tylko interwał odnowień i zgoda na pobieranie przez sieć komórkową.")
        case .about: return "Install once. Stay signed.\nFree. Open source. Powered by AltStore.\nAGPL-3.0 · Riley Testut & contributors · TVPair (MIT)"
        default: return nil
        }
    }

    override func tableView(_ tableView: UITableView, cellForRowAt path: IndexPath) -> UITableViewCell {
        let cell = UITableViewCell(style: .subtitle, reuseIdentifier: nil)
        cell.textLabel?.numberOfLines = 0
        cell.detailTextLabel?.numberOfLines = 0
        cell.accessoryType = .disclosureIndicator
        let settings = SpinPreferences.current
        let row = Row.allCases[path.section]
        switch row {
        case .tunnel:
            cell.textLabel?.text = spinText("Local installation and refresh", "Lokalna instalacja i odnowienie")
            cell.detailTextLabel?.text = OnDeviceClient.hasLocalAddress() ? spinText("Tunnel interface found", "Wykryto interfejs tunelu") : spinText("No tunnel interface", "Brak interfejsu tunelu")
            let control = UISwitch()
            control.isOn = defaults.bool(forKey: "spin.local")
            if #available(iOS 17, *) { control.isEnabled = control.isOn || Keychain.shared.spinPairing != nil }
            else { control.isEnabled = false }
            control.addTarget(self, action: #selector(localChanged), for: .valueChanged)
            cell.accessoryView = control
            cell.selectionStyle = .none
        case .anisette:
            cell.textLabel?.text = "Anisette v3"
            cell.detailTextLabel?.text = defaults.string(forKey: "spin.v3") ?? "AltServer"
        case .pairing: cell.textLabel?.text = spinText("Import RP pairing file", "Importuj plik parowania RP")
        case .forget: cell.textLabel?.text = spinText("Forget local pairing", "Usuń lokalne parowanie")
        case .days:
            cell.textLabel?.text = spinText("Interval (days)", "Interwał (dni)") + " · \(settings.days)"
            let control = UIStepper()
            control.minimumValue = 1
            control.maximumValue = 6
            control.value = Double(settings.days)
            control.addTarget(self, action: #selector(interval(_:)), for: .valueChanged)
            cell.accessoryView = control
            cell.selectionStyle = .none
        case .history: cell.textLabel?.text = spinText("Refresh history", "Historia odnowień")
        case .cellular, .automatic:
            let control = UISwitch()
            control.tag = path.section
            control.isOn = row == .cellular ? settings.cellularDownloads : defaults.bool(forKey: "spin.checkUpdates")
            control.addTarget(self, action: #selector(toggle(_:)), for: .valueChanged)
            cell.accessoryView = control
            cell.selectionStyle = .none
            cell.textLabel?.text = row == .cellular ? spinText("Allow downloads", "Zezwól na pobieranie") : spinText("Check GitHub", "Sprawdzaj GitHub")
        case .releases:
            cell.textLabel?.text = "GitHub Releases"
            if let latest = defaults.string(forKey: "spin.latest"),
               let version = SpinReleaseVersion(latest) {
                cell.detailTextLabel?.text = version > .current
                    ? spinText("Available", "Dostępna wersja") + " " + latest : spinText("Up to date", "Wersja aktualna")
            }
        case .exportSettings: cell.textLabel?.text = spinText("Export JSON", "Eksportuj JSON")
        case .importSettings: cell.textLabel?.text = spinText("Import JSON", "Importuj JSON")
        case .certificates:
            cell.textLabel?.text = Keychain.shared.signingCertificate == nil ? spinText("No local certificate", "Brak lokalnego certyfikatu") : spinText("Stored in Keychain", "Zapisany w pęku kluczy")
            cell.selectionStyle = .none
            cell.accessoryType = .none
        case .liveContainer:
            cell.textLabel?.text = spinText("Export encrypted P12 for LiveContainer", "Eksportuj zaszyfrowany P12 dla LiveContainer")
        case .diagnostics:
            cell.textLabel?.text = "AltServer · \(ServerManager.shared.discoveredServers.count)"
            cell.detailTextLabel?.text = "Anisette · " + (SpinEndpoint.selected?.host ?? "AltServer") + "\n" + spinText("Background access", "Dostęp w tle") + (UIApplication.shared.backgroundRefreshStatus == .available ? " ✓" : " –")
            cell.accessoryType = .disclosureIndicator
            let formatter = DateFormatter()
            formatter.dateStyle = .medium
            formatter.timeStyle = .long
            var details = cell.detailTextLabel?.text ?? ""
            if let file = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
               let bytes = try? Data(contentsOf: file), let profile = ALTProvisioningProfile(data: bytes) {
                details += "\n" + spinText("Embedded profile expires ", "Profil w pakiecie wygasa ") + formatter.string(from: profile.expirationDate)
            }
            if DatabaseManager.shared.isStarted, let store = InstalledApp.fetchAltStore(in: DatabaseManager.shared.viewContext) {
                details += "\nSpinRefresh · " + formatter.string(from: store.expirationDate)
            }
            if let retry = defaults.object(forKey: "spin.retry") as? Date {
                details += "\n" + spinText("Next attempt after ", "Ponowienie po ") + formatter.string(from: retry)
            }
            cell.detailTextLabel?.text = details
        case .news: cell.textLabel?.text = spinText("News", "Wiadomości")
        case .about: cell.textLabel?.text = spinText("Source code and licenses", "Kod źródłowy i licencje")
        }
        return cell
    }

    @objc private func localChanged(_ sender: UISwitch) {
        defaults.set(sender.isOn, forKey: "spin.local")
        reload()
    }

    @objc private func interval(_ sender: UIStepper) {
        defaults.set(Int(sender.value), forKey: "spin.days")
        SpinRefresh.shared.schedule()
        reload()
    }

    @objc private func toggle(_ sender: UISwitch) {
        if sender.tag == Row.cellular.rawValue {
            defaults.set(sender.isOn, forKey: "spin.cellularDownloads")
        } else {
            defaults.set(sender.isOn, forKey: "spin.checkUpdates")
            SpinUpdates.checkIfDue()
        }
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt path: IndexPath) {
        tableView.deselectRow(at: path, animated: true)
        switch Row.allCases[path.section] {
        case .diagnostics:
            Task {
                do {
                    guard let client = try OnDeviceClient.selected(), let identifier = Bundle.main.bundleIdentifier,
                          let file = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
                          let embedded = ALTProvisioningProfile(data: try Data(contentsOf: file)) else { throw SpinDeviceFailure.record }
                    let profiles = try await client.withTransport { try await client.installedProvisioningProfiles() }
                    let dates = profiles.filter { $0.bundleIdentifier == identifier && $0.teamIdentifier == embedded.teamIdentifier }
                        .map { $0.expirationDate }.sorted(by: >)
                    guard !dates.isEmpty else { throw SpinDeviceFailure.service }
                    let message = dates.map { DateFormatter.localizedString(from: $0, dateStyle: .long, timeStyle: .long) }.joined(separator: "\n")
                    let alert = UIAlertController(title: spinText("Installed SpinStore profiles", "Zainstalowane profile SpinStore"), message: message, preferredStyle: .alert)
                    alert.addAction(UIAlertAction(title: "OK", style: .default))
                    present(alert, animated: true)
                } catch {
                    let alert = UIAlertController(title: "SpinTunnel", message: spinText("Cannot read profiles. Check local mode, pairing and VPN.", "Nie można odczytać profili. Sprawdź tryb lokalny, parowanie i VPN."), preferredStyle: .alert)
                    alert.addAction(UIAlertAction(title: "OK", style: .default))
                    present(alert, animated: true)
                }
            }
        case .liveContainer: exportCertificate()
        case .anisette:
            let alert = UIAlertController(title: "Anisette v3", message: spinText(
                "Local mode only. Enter a trusted HTTPS origin. It receives provisioning data and a random identifier. Saving resets this identity.",
                "Tylko w trybie lokalnym. Podaj zaufany adres HTTPS. Serwer otrzyma dane aktywacji i losowy identyfikator. Zapis wyzeruje tę tożsamość."), preferredStyle: .alert)
            alert.addTextField {
                $0.keyboardType = .URL
                $0.autocapitalizationType = .none
                $0.text = self.defaults.string(forKey: "spin.v3")
                $0.placeholder = "https://anisette.example.org"
            }
            alert.addAction(UIAlertAction(title: spinText("Cancel", "Anuluj"), style: .cancel))
            alert.addAction(UIAlertAction(title: "AltServer", style: .default) { _ in
                self.defaults.removeObject(forKey: "spin.v3")
                Keychain.shared.spinADI = nil
                self.reload()
            })
            alert.addAction(UIAlertAction(title: spinText("Trust and save", "Zaufaj i zapisz"), style: .default) { _ in
                guard let text = alert.textFields?.first?.text, let origin = SpinEndpoint.trustedOrigin(text) else { return self.failure() }
                Keychain.shared.spinADI = nil
                self.defaults.set(origin.absoluteString, forKey: "spin.v3")
                self.reload()
            })
            present(alert, animated: true)
        case .pairing:
            let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.data], asCopy: false)
            pairingPicker = picker
            picker.delegate = self
            present(picker, animated: true)
        case .forget:
            let alert = UIAlertController(title: spinText("Forget pairing?", "Usunąć parowanie?"), message: nil, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: spinText("Cancel", "Anuluj"), style: .cancel))
            alert.addAction(UIAlertAction(title: spinText("Forget", "Usuń"), style: .destructive) { _ in
                self.defaults.set(false, forKey: "spin.local")
                Keychain.shared.spinPairing = nil
                self.reload()
            })
            present(alert, animated: true)
        case .history:
            let history = UIStoryboard(name: "Settings", bundle: nil).instantiateViewController(withIdentifier: "spinHistory")
            navigationController?.pushViewController(history, animated: true)
        case .news:
            if let news = (tabBarController as? TabBarController)?.newsController { present(news, animated: true) }
        case .about: UIApplication.shared.open(URL(string: "https://github.com/TheSuper123/SpinStore")!)
        case .releases:
            guard let notes = defaults.string(forKey: "spin.notes"), !notes.isEmpty else {
                UIApplication.shared.open(SpinUpdates.releases)
                return
            }
            let alert = UIAlertController(title: "SpinStore " + (defaults.string(forKey: "spin.latest") ?? ""), message: notes, preferredStyle: .alert)
            if let tag = defaults.string(forKey: "spin.latest"), SpinReleaseVersion(tag) != nil,
               let digest = defaults.string(forKey: "spin.digest"), digest.hasPrefix("sha256:"), digest.count == 71 {
                alert.addAction(UIAlertAction(title: spinText("Download and check SHA-256", "Pobierz i sprawdź SHA-256"), style: .default) { _ in
                    self.verifyArtifact(tag: tag, digest: digest)
                })
            }
            alert.addAction(UIAlertAction(title: "GitHub Releases", style: .default) { _ in UIApplication.shared.open(SpinUpdates.releases) })
            alert.addAction(UIAlertAction(title: spinText("Close", "Zamknij"), style: .cancel))
            present(alert, animated: true)
        case .exportSettings:
            do {
                let url = FileManager.default.temporaryDirectory.appendingPathComponent("SpinStore.json")
                try JSONEncoder().encode(SpinPreferences.current).write(to: url, options: .atomic)
                present(UIDocumentPickerViewController(forExporting: [url], asCopy: true), animated: true)
            } catch { failure() }
        case .importSettings:
            let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.json], asCopy: true)
            picker.delegate = self
            present(picker, animated: true)
        default: break
        }
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        if controller === certificatePicker { clearExport(); return }
        do {
            if controller === pairingPicker, let url = urls.first {
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                let handle = try FileHandle(forReadingFrom: url)
                defer { try? handle.close() }
                guard let data = try handle.read(upToCount: 65537), SpinPairing.valid(data) else { throw SpinDeviceFailure.record }
                _ = try OnDeviceClient(pairingFile: data)
                Keychain.shared.spinPairing = data
                guard Keychain.shared.spinPairing == data else { throw SpinDeviceFailure.record }
                reload()
                return
            }
            guard let url = urls.first, let size = try url.resourceValues(forKeys: [.fileSizeKey]).fileSize,
                  size <= 4096 else { throw CocoaError(.fileReadCorruptFile) }
            let prefs = try Foundation.JSONDecoder().decode(SpinPreferences.self, from: Data(contentsOf: url))
            guard (1...6).contains(prefs.days) else { throw CocoaError(.fileReadCorruptFile) }
            let message = "\(prefs.days) " + spinText("days", "dni") + " · LTE/5G " + (prefs.cellularDownloads ? "✓" : "–")
            let alert = UIAlertController(title: spinText("Import settings?", "Zaimportować ustawienia?"), message: message, preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: spinText("Cancel", "Anuluj"), style: .cancel))
            alert.addAction(UIAlertAction(title: "OK", style: .default) { _ in
                do {
                    try prefs.save()
                    SpinRefresh.shared.schedule()
                    self.reload()
                } catch { self.failure() }
            })
            present(alert, animated: true)
        } catch { failure() }
    }

    private func failure() {
        let alert = UIAlertController(title: "SpinStore", message: spinText("Cannot read or write settings.", "Błąd odczytu lub zapisu ustawień."), preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "OK", style: .default))
        present(alert, animated: true)
    }
}

private extension SpinSettings {
    func clearExport() {
        if let folder = exportFolder { try? FileManager.default.removeItem(at: folder) }
        exportFolder = nil
    }

    func exportCertificate() {
        let prompt = UIAlertController(title: "LiveContainer · PKCS#12", message: spinText(
            "This file contains your private signing key. Keep it on your device. Enter a unique password of at least 16 characters, never your Apple password.",
            "Plik zawiera prywatny klucz podpisywania. Zachowaj go na urządzeniu. Wpisz unikalne hasło o długości co najmniej 16 znaków. Nie używaj hasła Apple."), preferredStyle: .alert)
        for _ in 0..<2 {
            prompt.addTextField {
                $0.isSecureTextEntry = true
                $0.placeholder = spinText("Export password", "Hasło eksportu")
            }
        }
        prompt.addAction(UIAlertAction(title: spinText("Cancel", "Anuluj"), style: .cancel))
        prompt.addAction(UIAlertAction(title: spinText("Export private key", "Eksportuj klucz prywatny"), style: .destructive) { [weak prompt] _ in
            guard let password = prompt?.textFields?.first?.text, password.count >= 16,
                  password.utf8.count <= 128, !password.utf8.contains(0),
                  password == prompt?.textFields?.last?.text else { return self.failure() }
            let reason = spinText("Export the signing key", "Eksport klucza podpisywania")
            LAContext().evaluatePolicy(.deviceOwnerAuthentication, localizedReason: reason) { success, _ in
                DispatchQueue.main.async {
                    guard success, self.view.window != nil else { return }
                    self.writeCertificate(password: password)
                }
            }
        })
        present(prompt, animated: true)
    }

    func writeCertificate(password: String) {
        do {
            guard let raw = Keychain.shared.signingCertificate,
                  let certificate = ALTCertificate(p12Data: raw, password: nil),
                  certificate.privateKey != nil, certificate.data != nil,
                  let encrypted = certificate.encryptedP12Data(withPassword: password),
                  let verified = ALTCertificate(p12Data: encrypted, password: password),
                  verified.serialNumber == certificate.serialNumber, verified.privateKey != nil else { return failure() }
            clearExport()
            let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: false)
            exportFolder = folder
            let file = folder.appendingPathComponent("SpinStore.p12")
            try encrypted.write(to: file, options: [.atomic, .completeFileProtection])
            let picker = UIDocumentPickerViewController(forExporting: [file], asCopy: true)
            certificatePicker = picker
            picker.delegate = self
            present(picker, animated: true)
        } catch { clearExport(); failure() }
    }
}

extension SpinSettings {
    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        if controller === certificatePicker { clearExport() }
    }
}

private extension SpinSettings {
    func verifyArtifact(tag: String, digest: String) {
        let url = SpinUpdates.releases.appendingPathComponent("download").appendingPathComponent(tag).appendingPathComponent("SpinStore.ipa")
        SpinDownloads.session.downloadTask(with: url) { file, response, error in
            var verified = false
            if error == nil, let file, let http = response as? HTTPURLResponse, http.statusCode == 200,
               let host = http.url?.host, ["github.com", "release-assets.githubusercontent.com", "objects.githubusercontent.com"].contains(host),
               let bytes = try? Data(contentsOf: file, options: .mappedIfSafe) {
                let actual = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
                verified = digest == "sha256:" + actual
            }
            let message = verified
                ? spinText("SHA-256 matches GitHub. Verify provenance separately before signing. No installation was attempted.", "SHA-256 zgadza się z GitHubem. Przed podpisaniem zweryfikuj osobno pochodzenie. Nie rozpoczęto instalacji.")
                : spinText("Download or SHA-256 verification failed.", "Pobieranie lub weryfikacja SHA-256 nie powiodły się.")
            DispatchQueue.main.async {
                let alert = UIAlertController(title: tag, message: message, preferredStyle: .alert)
                alert.addAction(UIAlertAction(title: "OK", style: .default))
                self.present(alert, animated: true)
            }
        }.resume()
    }
}
