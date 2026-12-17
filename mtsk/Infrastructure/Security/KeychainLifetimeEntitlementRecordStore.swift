import Foundation

struct KeychainLifetimeEntitlementRecordStore: LifetimeEntitlementRecordStore {
    private let keychain: KeychainCredentialStore
    private let account = "pro-lifetime.v1"

    init(service: String = "com.mtsk.purchases.production") {
        keychain = KeychainCredentialStore(service: service)
    }

    func load() throws -> Data? {
        try keychain.readData(for: account)
    }

    func save(_ data: Data) throws {
        guard keychain.save(data, for: account, accessibility: .afterFirstUnlockThisDeviceOnly) else {
            throw WriteError()
        }
    }

    private struct WriteError: Error {}
}
