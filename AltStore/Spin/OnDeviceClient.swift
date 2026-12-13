//
//  OnDeviceClient.swift
//  AltStore
//
//  Created by Caroline Moore on 8/12/26.
//  Copyright © 2026 Riley Testut. All rights reserved.
//

import Foundation
import Network
import IDevice
import TVPairCore
import AltStoreCore
import AltSign

/// Installs apps and manages provisioning profiles on this device itself, over the loopback VPN. Each operation opens and closes its own tunnel.
final class OnDeviceClient: Sendable
{
    private static let tunnelHost = "10.7.0.1" // Must match the provider’s single host route.
    private static let tunnelPort: UInt16 = 49152 // The fixed port iOS's pairing service listens on.

    private static let tunnelAddress: sockaddr_in = {
        var address = sockaddr_in()
        address.sin_family = sa_family_t(AF_INET)
        address.sin_port = tunnelPort.bigEndian
        inet_pton(AF_INET, tunnelHost, &address.sin_addr)
        return address
    }()

    private let pairingFileData: Data

    // idevice calls block their thread, so they all run on this shared background queue one at a time.
    private static let queue = DispatchQueue(label: "com.marcel.spinstore.on-device-client", qos: .userInitiated)

    private let television: (host: String, port: UInt16)?

    init(pairingFile: Data, television: (host: String, port: UInt16)? = nil) throws
    {
        let record: [String: Any]?
        do
        {
            record = try PropertyListSerialization.propertyList(from: pairingFile, options: [], format: nil) as? [String: Any]
        }
        catch
        {
            throw OnDeviceError.invalidPairingFile()
        }

        // RP-pairing records (iOS 17+) contain `private_key` (and older lockdown records aren't supported yet).
        guard let record, !record.isEmpty, SpinPairing.valid(pairingFile) else { throw OnDeviceError.invalidPairingFile() }

        if let tv = television {
            guard SpinPolicy.privateIPv4(tv.host), tv.port != 0 else { throw SpinDeviceFailure.service }
        }
        // Validate that the imported Ed25519 public key belongs to the secret key.
        _ = try PairingRecord.importPlist(pairingFile)
        self.television = television
        self.pairingFileData = pairingFile
    }

    func installApp(ipaURL: URL, bundleIdentifier: String, progress: Progress) async throws
    {
        try await withTransport(cancelled: { progress.isCancelled }) {
            try await self.transfer(ipaURL: ipaURL, progress: progress)
        }
    }

    private func transfer(ipaURL: URL, progress: Progress) async throws {
        progress.totalUnitCount = 100

        let stagingPath = "/PublicStaging/\(UUID().uuidString).ipa"


        // First, copy the .ipa into the device's staging folder.
        try await self.perform(withService: .afc) { afc in
            let ipaData = try Data(contentsOf: ipaURL, options: .mappedIfSafe)

            var file: OpaquePointer?
            if let openError = afc_file_open(afc, stagingPath, AfcWrOnly, &file)
            {
                throw OnDeviceError.serviceFailed(ffiError: openError)
            }
            let writeError = ipaData.withUnsafeBytes { (buffer: UnsafeRawBufferPointer) in
                let bytes = buffer.bindMemory(to: UInt8.self)
                return afc_file_write(file, bytes.baseAddress, bytes.count)
            }
            let closeError = afc_file_close(file)
            if writeError != nil || closeError != nil {
                if let writeError { idevice_error_free(writeError) }
                if let closeError { idevice_error_free(closeError) }
                if let error = afc_remove_path(afc, stagingPath) { idevice_error_free(error) }
                throw SpinDeviceFailure.service
            }
        }

        do {
            guard !progress.isCancelled else { throw CancellationError() }
            progress.completedUnitCount += 50
            try await self.perform(withService: .installationProxy) { proxy in
                guard !progress.isCancelled else { throw CancellationError() }
                if let installError = installation_proxy_install(proxy, stagingPath, nil) {
                    throw OnDeviceError.serviceFailed(ffiError: installError)
                }
            }
        } catch {
            // Cancellation must not prevent best-effort deletion of our own staging file.
            await Task.detached {
                try? await self.perform(withService: .afc) { afc in
                    if let error = afc_remove_path(afc, stagingPath) { idevice_error_free(error) }
                }
            }.value
            throw error
        }
        progress.completedUnitCount += 50
    }

    func installProvisioningProfile(_ profile: ALTProvisioningProfile) async throws
    {
        try await self.perform(withService: .misagent) { misagent in
            try profile.data.withUnsafeBytes { (buffer: UnsafeRawBufferPointer) in
                let bytes = buffer.bindMemory(to: UInt8.self)
                if let installError = misagent_install(misagent, bytes.baseAddress, bytes.count)
                {
                    throw OnDeviceError.serviceFailed(ffiError: installError)
                }
            }
        }
    }

    func installedProvisioningProfiles() async throws -> [ALTProvisioningProfile]
    {
        try await self.perform(withService: .misagent) { misagent in
            // misagent hands back two arrays: the raw bytes of each installed profile, and the length of each one.
            var rawProfiles: UnsafeMutablePointer<UnsafeMutablePointer<UInt8>?>?
            var lengths: UnsafeMutablePointer<Int>?
            var count = 0

            if let copyError = misagent_copy_all(misagent, &rawProfiles, &lengths, &count)
            {
                throw OnDeviceError.serviceFailed(ffiError: copyError)
            }
            defer { misagent_free_profiles(rawProfiles, lengths, count) }

            var profiles: [ALTProvisioningProfile] = []

            for i in 0 ..< count
            {
                guard let bytes = rawProfiles?[i], let length = lengths?[i] else { continue }

                // Copy profiles into Data so the bytes stay valid after they're freed in the defer above.
                let data = Data(bytes: bytes, count: length)
                if let profile = ALTProvisioningProfile(data: data)
                {
                    profiles.append(profile)
                }
            }

            return profiles
        }
    }

    func confirmProfiles(_ expected: [ALTProvisioningProfile]) async throws {
        let installed = try await installedProvisioningProfiles()
        guard !expected.isEmpty, expected.allSatisfy({ candidate in
            candidate.expirationDate > Date() && installed.contains { $0.data == candidate.data }
        }) else { throw SpinDeviceFailure.service }
    }

    static func waitForTunnel() async throws {
        for attempt in 0..<6 {
            try Task.checkCancellation()
            if await isReachable() { return }
            if attempt < 5 { try await Task.sleep(nanoseconds: 500_000_000) }
        }
        throw SpinDeviceFailure.tunnel
    }

    static func isReachable() async -> Bool
    {
        guard hasLocalAddress() else { return false }
        // Give up if the device hasn't responded in a second. Normally connects in a few ms.
        let tcpOptions = NWProtocolTCP.Options()
        tcpOptions.connectionTimeout = 1

        let isReachable = await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            let connection = NWConnection(host: NWEndpoint.Host(tunnelHost), port: NWEndpoint.Port(integerLiteral: tunnelPort), using: NWParameters(tls: nil, tcp: tcpOptions))
            let queue = DispatchQueue(label: "com.marcel.spinstore.reachability-probe")

            // We can only resume the continuation once, so stop listening for state changes before we do.
            @Sendable func finish(_ result: Bool)
            {
                connection.stateUpdateHandler = nil
                connection.cancel()
                continuation.resume(returning: result)
            }

            connection.stateUpdateHandler = { (state) in
                switch state
                {
                case .ready: finish(true)
                case .waiting:
                    // https://developer.apple.com/documentation/network/nwconnection/state-swift.enum/waiting(_:)
                    // Waiting means "no route to the device right now." Signals VPN is off.
                    finish(false)

                case .failed:
                    finish(false)

                default: break // Still connecting (.setup/.preparing), or the .cancelled we trigger in finish().
                }
            }

            connection.start(queue: queue)
        }

        guard isReachable else
        {
            return false
        }
        return true
    }
}

private extension OnDeviceClient
{
    enum Service
    {
        case afc                // moves files
        case installationProxy  // installs/removes apps
        case misagent           // manages provisioning profiles
    }

    // Runs a device session on the shared background queue, suspending until it finishes. Sessions always run to completion.
    func perform<T>(withService service: Service, _ body: @escaping (OpaquePointer) throws -> T) async throws -> T
    {
        // Make sure the device is reachable (Wi-Fi + VPN on) before we touch the tunnel. (This also means a socket error later can't be blamed on the VPN.)
        try Task.checkCancellation()
        if television == nil {
            try await Self.waitForTunnel()
        }

        try Task.checkCancellation()
        return try await withCheckedThrowingContinuation { continuation in
            Self.queue.async {
                let result = Result { try self._perform(withService: service, body) }
                continuation.resume(with: result)
            }
        }
    }

    // One complete conversation with the device: opens a new tunnel, connects the requested service, runs the work, and closes everything before returning.
    func _perform<T>(withService service: Service, _ body: (OpaquePointer) throws -> T) throws -> T
    {
        // 1. Convert our pairing file data to the form idevice needs.
        var pairingFile: OpaquePointer?

        let parseError = self.pairingFileData.withUnsafeBytes { (buffer: UnsafeRawBufferPointer) in
            let bytes = buffer.bindMemory(to: UInt8.self)
            return rp_pairing_file_from_bytes(bytes.baseAddress, UInt(bytes.count), &pairingFile)
        }
        if let parseError
        {
            throw OnDeviceError.invalidPairingFile(ffiError: parseError)
        }
        defer { rp_pairing_file_free(pairingFile) } // tunnel_create_rppairing only borrows the file, so we have to free it ourselves.

        // 2. Open the encrypted tunnel to the device through the VPN and perform the RSD handshake.
        var address = Self.tunnelAddress
        if let tv = television {
            address.sin_port = tv.port.bigEndian
            guard inet_pton(AF_INET, tv.host, &address.sin_addr) == 1 else { throw SpinDeviceFailure.service }
        }
        let addressSize = idevice_socklen_t(MemoryLayout<sockaddr_in>.size)

        var adapter: OpaquePointer?
        var handshake: OpaquePointer?

        let connectError = withUnsafePointer(to: &address) { pointer in
            pointer.withMemoryRebound(to: idevice_sockaddr.self, capacity: 1) { address in
                tunnel_create_rppairing(address, addressSize, television?.host ?? Self.tunnelHost, pairingFile, nil, nil, &adapter, &handshake) // The two nils signal idevice to use its default PIN (000000).
            }
        }
        if let connectError
        {
            // The device dropping our connection like this means it revoked its pairing trust (confirmed on device).
            let socketErrorCode: Int32 = 1
            let connectionResetSubCode: Int32 = 54
            if connectError.pointee.code == socketErrorCode, connectError.pointee.sub_code == connectionResetSubCode
            {
                throw OnDeviceError.pairingNotTrusted(ffiError: connectError)
            }
            throw OnDeviceError.connectionFailed(ffiError: connectError)
        }
        defer
        {
            rsd_handshake_free(handshake)
            adapter_free(adapter)
        }

        // 3. Connect the requested service, run the work, then free everything.
        var client: OpaquePointer?

        let serviceError: UnsafeMutablePointer<IdeviceFfiError>?
        switch service
        {
        case .afc: serviceError = afc_client_connect_rsd(adapter, handshake, &client)
        case .installationProxy: serviceError = installation_proxy_connect_rsd(adapter, handshake, &client)
        case .misagent: serviceError = misagent_connect_rsd(adapter, handshake, &client)
        }
        if let serviceError
        {
            throw OnDeviceError.serviceFailed(ffiError: serviceError)
        }

        guard let client else { throw SpinDeviceFailure.service }

        defer
        {
            switch service
            {
            case .afc: afc_client_free(client)
            case .installationProxy: installation_proxy_client_free(client)
            case .misagent: misagent_client_free(client)
            }
        }

        return try body(client)
    }
}

extension OnDeviceClient {
    static func selected() throws -> OnDeviceClient? {
        guard UserDefaults.standard.bool(forKey: "spin.local") else { return nil }
        guard let data = Keychain.shared.spinPairing else { throw SpinDeviceFailure.record }
        return try OnDeviceClient(pairingFile: data)
    }

    // Never probe the same private address on an unrelated LAN.
    static func hasLocalAddress() -> Bool {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0 else { return false }
        defer { freeifaddrs(list) }
        var entry = list
        while let current = entry {
            entry = current.pointee.ifa_next
            guard let address = current.pointee.ifa_addr, address.pointee.sa_family == AF_INET,
                  String(cString: current.pointee.ifa_name).hasPrefix("utun") else { continue }
            let ip = address.withMemoryRebound(to: sockaddr_in.self, capacity: 1) { $0.pointee.sin_addr.s_addr }
            if ip == inet_addr("10.7.0.0") || ip == tunnelAddress.sin_addr.s_addr { return true }
        }
        return false
    }
}

enum SpinDeviceFailure: LocalizedError {
    case record, tunnel, service
    var errorDescription: String? {
        switch self {
        case .record: return spinText("Import a trusted RP pairing file for this device.", "Zaimportuj zaufany plik parowania RP dla tego urządzenia.")
        case .tunnel: return spinText("Check SpinTunnel permissions and other active VPNs.", "Sprawdź uprawnienia SpinTunnel i inne aktywne VPN.")
        case .service: return spinText("Device service failed. Check pairing and active app limits.", "Błąd usługi urządzenia. Sprawdź parowanie i limit aktywnych aplikacji.")
        }
    }
}

private enum OnDeviceError {
    private static func consume(_ pointer: UnsafeMutablePointer<IdeviceFfiError>?, _ failure: SpinDeviceFailure) -> SpinDeviceFailure {
        if let pointer { idevice_error_free(pointer) }
        return failure
    }
    static func invalidPairingFile(ffiError: UnsafeMutablePointer<IdeviceFfiError>? = nil) -> SpinDeviceFailure { consume(ffiError, .record) }
    static func pairingNotTrusted(ffiError: UnsafeMutablePointer<IdeviceFfiError>) -> SpinDeviceFailure { consume(ffiError, .record) }
    static func connectionFailed(ffiError: UnsafeMutablePointer<IdeviceFfiError>) -> SpinDeviceFailure { consume(ffiError, .tunnel) }
    static func serviceFailed(ffiError: UnsafeMutablePointer<IdeviceFfiError>) -> SpinDeviceFailure { consume(ffiError, .service) }
}

import NetworkExtension

extension OnDeviceClient {
    func withTransport<T>(cancelled: @escaping () -> Bool = { false }, _ work: @escaping () async throws -> T) async throws -> T {
        if television != nil { return try await work() }
        guard #available(iOS 17, *) else { throw SpinDeviceFailure.tunnel }
        return try await SpinNativeTunnel.shared.run(cancelled: cancelled, work)
    }
}

@available(iOS 17, *)
private actor SpinNativeTunnel {
    static let shared = SpinNativeTunnel()
    private var busy = false

    // Serialize the entire AFC/install or profile/write/read sequence, not individual packets.
    func run<T>(cancelled: @escaping () -> Bool, _ work: @escaping () async throws -> T) async throws -> T {
        let deadline = ProcessInfo.processInfo.systemUptime + 180
        while busy {
            if cancelled() { throw CancellationError() }
            guard ProcessInfo.processInfo.systemUptime < deadline else { throw URLError(.timedOut) }
            try await Task.sleep(nanoseconds: 200_000_000)
        }
        busy = true
        defer { busy = false }
        try Task.checkCancellation()
        guard let app = Bundle.main.bundleIdentifier else { throw SpinDeviceFailure.tunnel }
        let provider = app + ".tunnel"
        let managers = try await NETunnelProviderManager.loadAllFromPreferences()
        let existing = managers.first { ($0.protocolConfiguration as? NETunnelProviderProtocol)?.providerBundleIdentifier == provider }
        let manager = existing ?? NETunnelProviderManager()
        // A previous process may have died. Let the extension's watchdog retire its session.
        if existing != nil {
            for _ in 0..<70 where manager.connection.status != .disconnected && manager.connection.status != .invalid {
                try await Task.sleep(nanoseconds: 500_000_000)
            }
        }
        guard [.disconnected, .invalid].contains(manager.connection.status), !Self.otherTunnel() else {
            throw SpinDeviceFailure.tunnel
        }
        if existing == nil || !manager.isEnabled {
            let config = NETunnelProviderProtocol()
            config.providerBundleIdentifier = provider
            config.serverAddress = "10.7.0.1"
            manager.protocolConfiguration = config
            manager.localizedDescription = "SpinTunnel"
            manager.isEnabled = true
            try await manager.saveToPreferences()
            try await manager.loadFromPreferences()
        }
        guard let session = manager.connection as? NETunnelProviderSession,
              (manager.protocolConfiguration as? NETunnelProviderProtocol)?.providerBundleIdentifier == provider,
              session.status == .disconnected, !Self.otherTunnel() else { throw SpinDeviceFailure.tunnel }
        let token = UUID().uuidString
        try Task.checkCancellation()
        guard !cancelled() else { throw CancellationError() }
        try session.startTunnel(options: ["session": token as NSString])
        let pulse = Task {
            for tick in 1...180 {
                try await Task.sleep(nanoseconds: 1_000_000_000)
                guard session.status != .disconnected && session.status != .invalid else { return }
                if cancelled() {
                    try? session.sendProviderMessage(Data(("stop:" + token).utf8), responseHandler: nil)
                    return
                }
                if tick % 10 == 0 && session.status == .connected {
                    try session.sendProviderMessage(Data(token.utf8), responseHandler: nil)
                }
            }
        }
        let outcome: Result<T, Error>
        do {
            for _ in 0..<60 where session.status != .connected {
                try await Task.sleep(nanoseconds: 250_000_000)
            }
            guard session.status == .connected else { throw SpinDeviceFailure.tunnel }
            try await OnDeviceClient.waitForTunnel()
            try Task.checkCancellation()
            guard !cancelled() else { throw CancellationError() }
            let result = try await withTaskCancellationHandler(operation: work, onCancel: {
                try? session.sendProviderMessage(Data(("stop:" + token).utf8), responseHandler: nil)
            })
            guard !cancelled() else { throw CancellationError() }
            try Task.checkCancellation()
            guard session.status == .connected else { throw SpinDeviceFailure.tunnel }
            outcome = .success(result)
        } catch { outcome = .failure(error) }
        pulse.cancel()
        // A cancelled parent cannot interrupt shutdown. Never stop an unrelated session.
        let closed = await Task.detached {
            for _ in 0..<50 {
                if session.status == .disconnected || session.status == .invalid { return true }
                if session.status == .connected {
                    try? session.sendProviderMessage(Data(("stop:" + token).utf8), responseHandler: nil)
                }
                try? await Task.sleep(nanoseconds: 100_000_000)
            }
            return false
        }.value
        if !closed, case .success = outcome { throw SpinDeviceFailure.tunnel }
        return try outcome.get()
    }

    // Conservative preflight. iOS exposes no complete inventory of another app's VPNs.
    private static func otherTunnel() -> Bool {
        var list: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&list) == 0 else { return true }
        defer { freeifaddrs(list) }
        var entry = list
        while let current = entry {
            let item = current.pointee
            entry = item.ifa_next
            guard item.ifa_flags & UInt32(IFF_UP) != 0, let address = item.ifa_addr else { continue }
            let name = String(cString: item.ifa_name)
            guard ["utun","ipsec","ppp","tun","tap"].contains(where: { name.hasPrefix($0) }) else { continue }
            if address.pointee.sa_family == AF_INET { return true }
            if address.pointee.sa_family == AF_INET6 {
                let ip = address.withMemoryRebound(to: sockaddr_in6.self, capacity: 1) { $0.pointee.sin6_addr }
                let bytes = withUnsafeBytes(of: ip) { Array($0) }
                if bytes[0] != 0xfe || bytes[1] & 0xc0 != 0x80 { return true }
            }
        }
        return false
    }
}
