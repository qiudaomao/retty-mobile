import Foundation
import Security

/// iOS Keychain storage for SSH private keys, passphrases, and passwords.
/// Supports iCloud Keychain synchronization (`kSecAttrSynchronizable`) keyed by normalized
/// host URL so credentials sync securely across iPhone & iPad, while preserving backward
/// compatibility with legacy local `hostId`-keyed items.
final class KeychainStore {
    static let shared = KeychainStore()
    private let service = "com.retty.mobile.sshkeys"

    private init() {}

    static func normalizedUrlKey(_ url: String) -> String {
        url.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    // MARK: - Private Key & Passphrase
    func saveKey(hostId: String, url: String? = nil, pem: String, passphrase: String, syncToICloud: Bool = true) {
        setValue(pem, account: "pem:\(hostId)", sync: false)
        if passphrase.isEmpty {
            deleteValue(account: "pass:\(hostId)")
        } else {
            setValue(passphrase, account: "pass:\(hostId)", sync: false)
        }

        if let url, !url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let uk = Self.normalizedUrlKey(url)
            setValue(pem, account: "url_pem:\(uk)", sync: syncToICloud)
            if passphrase.isEmpty {
                deleteValue(account: "url_pass:\(uk)")
            } else {
                setValue(passphrase, account: "url_pass:\(uk)", sync: syncToICloud)
            }
        }
    }

    func getKeyPem(hostId: String, url: String? = nil) -> String? {
        if let local = getValue(account: "pem:\(hostId)"), !local.isEmpty {
            return local
        }
        if let url, !url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let uk = Self.normalizedUrlKey(url)
            if let synced = getValue(account: "url_pem:\(uk)"), !synced.isEmpty {
                return synced
            }
        }
        return nil
    }

    func getPassphrase(hostId: String, url: String? = nil) -> String? {
        if let local = getValue(account: "pass:\(hostId)"), !local.isEmpty {
            return local
        }
        if let url, !url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let uk = Self.normalizedUrlKey(url)
            if let synced = getValue(account: "url_pass:\(uk)"), !synced.isEmpty {
                return synced
            }
        }
        return nil
    }

    // MARK: - Synced SSH Password (by normalized URL for iCloud Keychain)
    func savePassword(url: String, password: String, syncToICloud: Bool = true) {
        let uk = Self.normalizedUrlKey(url)
        guard !uk.isEmpty else { return }
        if password.isEmpty {
            deleteValue(account: "url_pw:\(uk)")
        } else {
            setValue(password, account: "url_pw:\(uk)", sync: syncToICloud)
        }
    }

    func getPassword(url: String) -> String? {
        let uk = Self.normalizedUrlKey(url)
        guard !uk.isEmpty else { return nil }
        return getValue(account: "url_pw:\(uk)")
    }

    // MARK: - Synced Per-Hop Jump Passwords (by normalized URL + hop host)
    func saveJumpPassword(url: String, hopHost: String, password: String, syncToICloud: Bool = true) {
        let uk = Self.normalizedUrlKey(url)
        let hk = Self.normalizedUrlKey(hopHost)
        guard !uk.isEmpty, !hk.isEmpty else { return }
        let acct = "url_jumppw:\(uk)|\(hk)"
        if password.isEmpty {
            deleteValue(account: acct)
        } else {
            setValue(password, account: acct, sync: syncToICloud)
        }
    }

    func getJumpPassword(url: String, hopHost: String) -> String? {
        let uk = Self.normalizedUrlKey(url)
        let hk = Self.normalizedUrlKey(hopHost)
        guard !uk.isEmpty, !hk.isEmpty else { return nil }
        return getValue(account: "url_jumppw:\(uk)|\(hk)")
    }

    func deleteKey(hostId: String, url: String? = nil) {
        deleteValue(account: "pem:\(hostId)")
        deleteValue(account: "pass:\(hostId)")
        if let url, !url.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            let uk = Self.normalizedUrlKey(url)
            deleteValue(account: "url_pem:\(uk)")
            deleteValue(account: "url_pass:\(uk)")
            deleteValue(account: "url_pw:\(uk)")
        }
    }

    // MARK: - Low-level Keychain helpers
    private func setValue(_ value: String, account: String, sync: Bool) {
        guard let data = value.data(using: .utf8) else { return }
        deleteValue(account: account)
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: data,
            kSecAttrAccessible as String: sync
                ? kSecAttrAccessibleAfterFirstUnlock
                : kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        if sync {
            query[kSecAttrSynchronizable as String] = kCFBooleanTrue!
        }
        let status = SecItemAdd(query as CFDictionary, nil)
        // Fallback to local-only if iCloud Keychain isn't active on the device
        if status != errSecSuccess && sync {
            query.removeValue(forKey: kSecAttrSynchronizable as String)
            query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            SecItemAdd(query as CFDictionary, nil)
        }
    }

    private func getValue(account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrSynchronizable as String: kSecAttrSynchronizableAny,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private func deleteValue(account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrSynchronizable as String: kSecAttrSynchronizableAny,
        ]
        SecItemDelete(query as CFDictionary)
    }
}
