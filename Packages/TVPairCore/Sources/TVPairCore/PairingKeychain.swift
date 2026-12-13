import Foundation
import Security

public protocol CredentialStorage: Sendable {
    func load() throws -> Data?
    func save(_ data: Data) throws
    func delete() throws
}

public struct KeychainStorage: CredentialStorage {
    // No custom access group or bundle-ID assumptions; guest access still depends on the host.
    private let service = "com.marcel.spinstore.pairing.v1"
    private let account = "credential-vault"
    public init() {}
    private var query: [String: Any] { [kSecClass as String: kSecClassGenericPassword, kSecAttrService as String: service, kSecAttrAccount as String: account] }
    public static func check(_ status: OSStatus, allowMissing: Bool = false) throws {
        guard status == errSecSuccess || (allowMissing && status == errSecItemNotFound) else { throw TVPairError.keychain(status) }
    }
    public func load() throws -> Data? {
        var request = query; request[kSecReturnData as String] = true; request[kSecMatchLimit as String] = kSecMatchLimitOne
        var output: CFTypeRef?
        let status = SecItemCopyMatching(request as CFDictionary, &output)
        try Self.check(status, allowMissing: true)
        if status == errSecItemNotFound { return nil }
        guard let data = output as? Data else { throw TVPairError.storage }; return data
    }
    public func save(_ data: Data) throws {
        let changes: [String: Any] = [kSecValueData as String: data, kSecAttrAccessible as String: kSecAttrAccessibleWhenUnlockedThisDeviceOnly]
        let status = SecItemUpdate(query as CFDictionary, changes as CFDictionary)
        if status == errSecItemNotFound {
            var item = query; changes.forEach { item[$0.key] = $0.value }
            try Self.check(SecItemAdd(item as CFDictionary, nil))
        } else { try Self.check(status) }
    }
    public func delete() throws { try Self.check(SecItemDelete(query as CFDictionary), allowMissing: true) }
}

public actor CredentialVault {
    private let storage: any CredentialStorage
    private var records: [PairingRecord] = []
    private var loaded = false
    public init(storage: any CredentialStorage = KeychainStorage()) { self.storage = storage }
    public func load() throws -> [SavedDevice] {
        do {
            if let data = try storage.load() {
                let decoded = try JSONDecoder().decode([PairingRecord].self, from: data)
                guard decoded.count <= 100 else { throw TVPairError.storage }
                try decoded.forEach { try $0.validate() }; records = decoded
            } else { records = [] }
            loaded = true; return records.map(\.summary)
        } catch let error as TVPairError { throw error }
        catch { throw TVPairError.storage }
    }
    public func save(_ record: PairingRecord) throws -> [SavedDevice] {
        if !loaded { _ = try load() }
        try record.validate()
        var updated = records; updated.removeAll { $0.id == record.id }
        guard updated.count < 100 else { throw TVPairError.storage }
        updated.append(record)
        try storage.save(JSONEncoder().encode(updated)); records = updated
        return records.map(\.summary)
    }
    public func record(id: UUID) throws -> PairingRecord {
        if !loaded { _ = try load() }
        guard let value = records.first(where: { $0.id == id }) else { throw TVPairError.invalidRecord("record not found") }; return value
    }
    public func delete(id: UUID) throws -> [SavedDevice] {
        if !loaded { _ = try load() }
        let updated = records.filter { $0.id != id }
        if updated.isEmpty { try storage.delete() } else { try storage.save(JSONEncoder().encode(updated)) }
        records = updated; return records.map(\.summary)
    }
}
