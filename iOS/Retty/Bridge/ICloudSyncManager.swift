import Foundation

struct SyncedHostRecord: Codable, Equatable {
    let key: String
    let label: String
    let url: String
    let backend: String
    let jumpHost: String?
    let jumpHops: [String]?
    let updatedAt: TimeInterval
    let deleted: Bool

    static func makeKey(url: String, backend: String) -> String {
        "\(backend.lowercased())|\(KeychainStore.normalizedUrlKey(url))"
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
        map[key] = ts
        saveLocalHostTimestamps(map)
    }

    func localHostTimestamp(for key: String) -> TimeInterval {
        loadLocalHostTimestamps()[key] ?? 0
    }

    // MARK: - Cloud Hosts Read / Write
    func loadCloudHosts() -> [String: SyncedHostRecord] {
        guard let data = store.data(forKey: hostsKey),
              let records = try? decoder.decode([SyncedHostRecord].self, from: data)
        else { return [:] }
        var dict: [String: SyncedHostRecord] = [:]
        for r in records { dict[r.key] = r }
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
        backend: String,
        jumpHost: String?,
        jumpHops: [String]? = nil,
        deleted: Bool = false
    ) {
        let key = SyncedHostRecord.makeKey(url: url, backend: backend)
        let now = Date().timeIntervalSince1970
        recordLocalHostChange(key: key, at: now)
        var cloud = loadCloudHosts()
        let cleanHops = jumpHops?.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        cloud[key] = SyncedHostRecord(
            key: key,
            label: label,
            url: url,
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
