import Foundation

struct SyncedHostRecord: Codable, Equatable {
    let key: String
    let label: String
    let url: String
    var backupUrl: String? = nil
    let backend: String
    let jumpHost: String?
    let jumpHops: [String]?
    let updatedAt: TimeInterval
    let deleted: Bool

    /// Normalize host URLs identically to Rust's `normalize_host_url_for_backend`
    /// so iCloud keys match whether the user typed `host.ts.net`, `https://host.ts.net/`,
    /// or `wss://host.ts.net`.
    static func canonicalUrl(_ rawUrl: String, backend: String) -> String {
        let trimmed = rawUrl.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        let low = trimmed.lowercased()
        let isHerdr = backend.lowercased() == "herdr-core" || backend.lowercased() == "herdr"

        if low.hasPrefix("ssh://") {
            var rest = String(trimmed.dropFirst(6))
            while rest.hasSuffix("/") { rest.removeLast() }
            return "ssh://\(rest.lowercased())"
        }
        if low.hasPrefix("local://") || low == "local" {
            return "local://"
        }
        if low.hasPrefix("unix://") {
            return trimmed
        }

        let withScheme: String
        if low.contains("://") {
            if low.hasPrefix("wss://") {
                withScheme = "https://" + trimmed.dropFirst(6)
            } else if low.hasPrefix("ws://") {
                withScheme = "http://" + trimmed.dropFirst(5)
            } else {
                withScheme = trimmed
            }
        } else {
            withScheme = (isHerdr ? "ssh://" : "https://") + trimmed
        }

        if let comps = URLComponents(string: withScheme),
           let scheme = comps.scheme?.lowercased(),
           (scheme == "https" || scheme == "http"),
           let host = comps.host?.lowercased(), !host.isEmpty {
            let portPart = comps.port.map { ":\($0)" } ?? ""
            return "\(scheme)://\(host)\(portPart)"
        }

        var fallback = withScheme.lowercased()
        while fallback.hasSuffix("/") { fallback.removeLast() }
        return fallback
    }

    static func makeKey(url: String, backend: String, jumpHost: String? = nil) -> String {
        let b = backend.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let canonBackend = (b == "herdr" || b == "herdr-core") ? "herdr-core" : "rex"
        let canonUrl = canonicalUrl(url, backend: canonBackend)
        let base = "\(canonBackend)|\(KeychainStore.normalizedUrlKey(canonUrl))"
        let cleanJump = (jumpHost ?? "")
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() }
            .filter { !$0.isEmpty }
            .joined(separator: ",")
        return cleanJump.isEmpty ? base : "\(base)|jump:\(cleanJump)"
    }
}

struct SyncedPreferences: Codable, Equatable {
    let appearance: String
    let lightTheme: String
    let darkTheme: String
    let fontSize: Float
    let phoneFontSize: Float?
    let tabletFontSize: Float?
    let smoothScrolling: Bool
    let copyOnSelect: Bool?
    let terminalInputField: Bool?
    let agentNotifications: Bool?
    let liveActivitiesEnabled: Bool?
    let liveActivityStates: [String]?
    let fitWidthOnPhone: Bool
    let paneIconCutout: Bool
    let verticalTabs: Bool?
    let phoneVerticalTabs: Bool?
    let tabletVerticalTabs: Bool?
    let workingIconEffect: String
    let appLanguage: String
    let customShortcuts: [String: String]
    let updatedAt: TimeInterval
}

/// Syncs hosts (plus iCloud Keychain SSH credentials) and user preferences across iPhone & iPad
/// via `NSUbiquitousKeyValueStore` (iCloud Key-Value Storage).
final class ICloudSyncManager {
    static let shared = ICloudSyncManager()

    private let store = NSUbiquitousKeyValueStore.default
    private let hostsKey = "retty.icloud.hosts.v1"
    private let prefsKey = "retty.icloud.prefs.v1"
    private let localPrefsTsKey = "retty.icloud.localPrefsTs"
    private let localHostTsKey = "retty.icloud.localHostTs"
    private let localHostDeletedTsKey = "retty.icloud.localHostDeletedTs"

    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()

    var onExternalChange: (() -> Void)?

    private init() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleExternalChange(_:)),
            name: NSUbiquitousKeyValueStore.didChangeExternallyNotification,
            object: store
        )
    }

    var isAccountAvailable: Bool {
        FileManager.default.ubiquityIdentityToken != nil
    }

    @objc private func handleExternalChange(_ note: Notification) {
        DispatchQueue.main.async { [weak self] in
            self?.onExternalChange?()
        }
    }

    @discardableResult
    func synchronize() -> Bool {
        store.synchronize()
    }

    // MARK: - Local Timestamp Bookkeeping
    var localPrefsUpdatedAt: TimeInterval {
        get { UserDefaults.standard.double(forKey: localPrefsTsKey) }
        set { UserDefaults.standard.set(newValue, forKey: localPrefsTsKey) }
    }

    private func loadLocalHostTimestamps() -> [String: TimeInterval] {
        (UserDefaults.standard.dictionary(forKey: localHostTsKey) as? [String: TimeInterval]) ?? [:]
    }

    private func saveLocalHostTimestamps(_ map: [String: TimeInterval]) {
        UserDefaults.standard.set(map, forKey: localHostTsKey)
    }

    func recordLocalHostChange(key: String, at ts: TimeInterval = Date().timeIntervalSince1970) {
        var map = loadLocalHostTimestamps()
        map[key] = max(map[key] ?? 0, ts)
        saveLocalHostTimestamps(map)
    }

    func localHostTimestamp(for key: String) -> TimeInterval {
        loadLocalHostTimestamps()[key] ?? 0
    }

    private func loadLocalHostDeletionTimestamps() -> [String: TimeInterval] {
        (UserDefaults.standard.dictionary(forKey: localHostDeletedTsKey) as? [String: TimeInterval]) ?? [:]
    }

    private func saveLocalHostDeletionTimestamps(_ map: [String: TimeInterval]) {
        UserDefaults.standard.set(map, forKey: localHostDeletedTsKey)
    }

    func recordLocalHostDeletion(key: String, at ts: TimeInterval = Date().timeIntervalSince1970) {
        recordLocalHostChange(key: key, at: ts)
        var map = loadLocalHostDeletionTimestamps()
        map[key] = max(map[key] ?? 0, ts)
        saveLocalHostDeletionTimestamps(map)
    }

    func clearLocalHostDeletion(key: String) {
        var map = loadLocalHostDeletionTimestamps()
        if map.removeValue(forKey: key) != nil {
            saveLocalHostDeletionTimestamps(map)
        }
    }

    func localHostDeletionTimestamp(for key: String) -> TimeInterval {
        loadLocalHostDeletionTimestamps()[key] ?? 0
    }

    // MARK: - Cloud Hosts Read / Write
    func loadCloudHosts() -> [String: SyncedHostRecord] {
        guard let data = store.data(forKey: hostsKey),
              let records = try? decoder.decode([SyncedHostRecord].self, from: data)
        else { return [:] }
        var dict: [String: SyncedHostRecord] = [:]
        for r in records {
            let effectiveJump: String? = {
                if let hops = r.jumpHops, !hops.isEmpty { return hops.joined(separator: ",") }
                return r.jumpHost
            }()
            let canonKey = SyncedHostRecord.makeKey(url: r.url, backend: r.backend, jumpHost: effectiveJump)
            let canonUrl = SyncedHostRecord.canonicalUrl(r.url, backend: r.backend)
            let normalized = SyncedHostRecord(
                key: canonKey,
                label: r.label,
                url: canonUrl.isEmpty ? r.url : canonUrl,
                backupUrl: r.backupUrl,
                backend: r.backend,
                jumpHost: r.jumpHost,
                jumpHops: r.jumpHops,
                updatedAt: r.updatedAt,
                deleted: r.deleted
            )
            if let existing = dict[canonKey] {
                // Keep the newer record; on equal timestamp, let deletion win so removed
                // legacy/unnormalized entries stay deleted.
                if normalized.updatedAt > existing.updatedAt
                    || (normalized.updatedAt == existing.updatedAt && normalized.deleted && !existing.deleted) {
                    dict[canonKey] = normalized
                }
            } else {
                dict[canonKey] = normalized
            }
        }
        return dict
    }

    func saveCloudHosts(_ dict: [String: SyncedHostRecord]) {
        // Prune tombstones older than 30 days to keep KV store tiny
        let cutoff = Date().timeIntervalSince1970 - 30 * 86_400
        let list = dict.values.filter { !$0.deleted || $0.updatedAt > cutoff }
        if let data = try? encoder.encode(list) {
            store.set(data, forKey: hostsKey)
            store.synchronize()
        }
    }

    func upsertCloudHost(
        label: String,
        url: String,
        backupUrl: String? = nil,
        backend: String,
        jumpHost: String?,
        jumpHops: [String]? = nil,
        deleted: Bool = false
    ) {
        let canonUrl = SyncedHostRecord.canonicalUrl(url, backend: backend)
        let effectiveUrl = canonUrl.isEmpty ? url : canonUrl
        let cleanBackup = backupUrl?.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveBackup: String? = (cleanBackup?.isEmpty == false) ? cleanBackup : nil
        let cleanHops = jumpHops?.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        let effectiveJump = (cleanHops?.isEmpty == false) ? cleanHops!.joined(separator: ",") : jumpHost
        let key = SyncedHostRecord.makeKey(url: effectiveUrl, backend: backend, jumpHost: effectiveJump)
        let now = Date().timeIntervalSince1970
        if deleted {
            recordLocalHostDeletion(key: key, at: now)
        } else {
            recordLocalHostChange(key: key, at: now)
            clearLocalHostDeletion(key: key)
        }
        var cloud = loadCloudHosts()
        cloud[key] = SyncedHostRecord(
            key: key,
            label: label,
            url: effectiveUrl,
            backupUrl: effectiveBackup,
            backend: backend,
            jumpHost: jumpHost?.isEmpty == true ? nil : jumpHost,
            jumpHops: cleanHops?.isEmpty == true ? nil : cleanHops,
            updatedAt: now,
            deleted: deleted
        )
        saveCloudHosts(cloud)
    }

    // MARK: - Cloud Preferences Read / Write
    func loadCloudPreferences() -> SyncedPreferences? {
        guard let data = store.data(forKey: prefsKey) else { return nil }
        return try? decoder.decode(SyncedPreferences.self, from: data)
    }

    func saveCloudPreferences(_ prefs: SyncedPreferences) {
        localPrefsUpdatedAt = prefs.updatedAt
        if let data = try? encoder.encode(prefs) {
            store.set(data, forKey: prefsKey)
            store.synchronize()
        }
    }
}
