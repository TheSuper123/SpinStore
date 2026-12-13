import UIKit
import Combine
import TVPairCore

final class SpinDevices: UITableViewController {
    private let discovery = BonjourDiscovery()
    private let vault = CredentialVault()
    private var subscription: AnyCancellable?
    private var nearby: [AppleTVDevice] = []
    private var saved: [SavedDevice] = []
    private var pairing: Task<Void, Never>?
    private var transport: TCPTransport?
    private var prompt: CheckedContinuation<String, Error>?
    private weak var pinAlert: UIAlertController?

    override func viewDidLoad() {
        super.viewDidLoad()
        title = spinText("My Devices", "Moje urządzenia")
        subscription = discovery.$devices.sink { [weak self] devices in
            self?.nearby = devices.filter { $0.service == .manualPairing || $0.deviceFamily == .appleTV }
            self?.tableView.reloadData()
        }
    }

    override func viewWillAppear(_ animated: Bool) {
        super.viewWillAppear(animated)
        discovery.start()
        Task {
            do {
                saved = try await vault.load()
                tableView.reloadData()
            } catch { failure() }
        }
    }

    override func viewDidDisappear(_ animated: Bool) {
        super.viewDidDisappear(animated)
        discovery.stop()
        cancelPairing()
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
        return spinText("Open Remote App and Devices on Apple TV. Pairing is experimental. tvOS installation is unavailable.",
                        "Na Apple TV otwórz ustawienia aplikacji pilota i urządzeń. Parowanie jest eksperymentalne. Instalacja na tvOS jest niedostępna.")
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
            cell.detailTextLabel?.text = device.productType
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
        path.section == 1 && pairing == nil
    }

    override func tableView(_ tableView: UITableView, commit style: UITableViewCell.EditingStyle, forRowAt path: IndexPath) {
        guard style == .delete, path.section == 1 else { return }
        let id = saved[path.row].id
        Task {
            do {
                saved = try await vault.delete(id: id)
                tableView.reloadData()
            } catch { failure() }
        }
    }

    override func tableView(_ tableView: UITableView, didSelectRowAt path: IndexPath) {
        tableView.deselectRow(at: path, animated: true)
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
