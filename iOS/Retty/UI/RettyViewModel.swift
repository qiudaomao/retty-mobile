import Combine
import Foundation
import SwiftUI
import UIKit

enum AppIconOption: String, CaseIterable, Identifiable {
    case classic = "classic"
    case triceratopsDark = "triceratops-dark"
    case triceratopsLight = "triceratops-light"

    var id: String { rawValue }

    /// Alternate icon name passed to `UIApplication.shared.setAlternateIconName(_:)`.
    /// `nil` restores the primary `AppIcon`.
    var alternateIconName: String? {
        switch self {
        case .classic: return nil
        case .triceratopsDark: return "AppIconDinoDark"
        case .triceratopsLight: return "AppIconDinoLight"
        }
    }

    var previewAssetName: String {
        switch self {
        case .classic: return "AppIconPreviewClassic"
        case .triceratopsDark: return "AppIconPreviewDinoDark"
        case .triceratopsLight: return "AppIconPreviewDinoLight"
        }
    }

    func label(lang: AppLanguage) -> String {
        switch self {
        case .classic: return L10n.tr("settings.app_icon_classic", lang: lang)
        case .triceratopsDark: return L10n.tr("settings.app_icon_dino_dark", lang: lang)
        case .triceratopsLight: return L10n.tr("settings.app_icon_dino_light", lang: lang)
        }
    }

    static func fromAlternateIconName(_ name: String?) -> AppIconOption {
        switch name {
        case "AppIconDinoDark": return .triceratopsDark
        case "AppIconDinoLight": return .triceratopsLight
        default: return .classic
        }
    }
}

struct SavedSelectionState: Codable, Equatable {
    let hostId: String
    let hostUrl: String
    let sessionId: String
    let windowId: String?
    let blockId: String?
    let inCompactPane: Bool
}

struct SessionNavTarget: Hashable {
    let hostId: String
    let sessionId: String
}

enum ImagePreviewSource: Equatable {
    case remoteFile(hostId: String, blockId: String, rawPath: String)
    case remoteUrl(urlString: String)
    case inlineKitty(title: String)
}

struct ImagePreviewState: Identifiable {
    let id = UUID()
    let source: ImagePreviewSource
    var title: String
    var subtitle: String
    var isLoading: Bool
    var image: UIImage?
    var rawData: Data?
    var errorMessage: String?

    var copyableTarget: String? {
        switch source {
        case .remoteFile(_, _, let raw):
            return subtitle.isEmpty ? raw : subtitle
        case .remoteUrl(let url):
            return url
        case .inlineKitty:
            return nil
        }
    }

    var externalUrl: URL? {
        if case .remoteUrl(let str) = source {
            return URL(string: str)
        }
        return nil
    }
}

enum RenameTarget: Identifiable {
    case session(hostId: String, sessionId: String, current: String)
    case window(hostId: String, sessionId: String, windowId: String, current: String)
    case block(hostId: String, sessionId: String, blockId: String, current: String)

    var id: String {
        switch self {
        case .session(let h, let s, _): return "s:\(h):\(s)"
        case .window(let h, let s, let w, _): return "w:\(h):\(s):\(w)"
        case .block(let h, let s, let b, _): return "b:\(h):\(s):\(b)"
        }
    }
}

@MainActor
final class RettyViewModel: ObservableObject {
    @Published var workspace: MobileWorkspace = .empty
    @Published var systemDark: Bool = true
    @Published var selectedHostId: String?
    @Published var selectedSessionId: String?
    @Published var selectedWindowId: String?
    @Published var focusedBlockId: String?
    @Published var lastFocusedBlockByWindow: [String: String] = {
        (UserDefaults.standard.dictionary(forKey: "retty.lastFocusedByWindow") as? [String: String]) ?? [:]
    }() {
        didSet {
            UserDefaults.standard.set(lastFocusedBlockByWindow, forKey: "retty.lastFocusedByWindow")
        }
    }
    @Published var compactNavPath: [SessionNavTarget] = [] {
        didSet {
            if !isRestoringSelection && oldValue != compactNavPath {
                if compactNavPath.isEmpty {
                    pendingRestore = nil
                }
                persistCurrentSelection()
            }
        }
    }
    @Published var sidebarVisibleOnTablet: Bool = true {
        didSet {
            if sidebarVisibleOnTablet && sessionSwitcherOpen {
                sessionSwitcherOpen = false
            }
        }
    }
    @Published var isWideScreen: Bool = false
    @Published var tabletPhoneMode: Bool = {
        UserDefaults.standard.bool(forKey: "retty.tabletPhoneMode")
    }() {
        didSet {
            UserDefaults.standard.set(tabletPhoneMode, forKey: "retty.tabletPhoneMode")
        }
    }
    var isEffectiveCompact: Bool {
        isCompactFormFactor || tabletPhoneMode
    }
    @Published var sessionSwitcherOpen: Bool = false
    @Published var sidebarFilter: String = ""
    @Published var collapsedHosts: Set<String> = []
    @Published var fitWidthOnPhone: Bool = {
        if UserDefaults.standard.object(forKey: "retty.fitWidthOnPhone") == nil { return true }
        return UserDefaults.standard.bool(forKey: "retty.fitWidthOnPhone")
    }() {
        didSet {
            UserDefaults.standard.set(fitWidthOnPhone, forKey: "retty.fitWidthOnPhone")
            pushPreferencesToICloudIfNeeded()
        }
    }
    @Published var smoothScrolling: Bool = {
        if UserDefaults.standard.object(forKey: "retty.smoothScrolling") == nil { return true }
        return UserDefaults.standard.bool(forKey: "retty.smoothScrolling")
    }() {
        didSet {
            UserDefaults.standard.set(smoothScrolling, forKey: "retty.smoothScrolling")
            pushPreferencesToICloudIfNeeded()
        }
    }
    @Published var copyOnSelect: Bool = {
        if UserDefaults.standard.object(forKey: "retty.copyOnSelect") == nil { return true }
        return UserDefaults.standard.bool(forKey: "retty.copyOnSelect")
    }() {
        didSet {
            UserDefaults.standard.set(copyOnSelect, forKey: "retty.copyOnSelect")
            pushPreferencesToICloudIfNeeded()
        }
    }
    @Published var autoSwitchAgentChat: Bool = {
        UserDefaults.standard.bool(forKey: "retty.autoSwitchAgentChat")
    }() {
        didSet {
            UserDefaults.standard.set(autoSwitchAgentChat, forKey: "retty.autoSwitchAgentChat")
        }
    }
    @Published var chatFollowLatest: Bool = {
        if UserDefaults.standard.object(forKey: "retty.chatFollowLatest") == nil { return true }
        return UserDefaults.standard.bool(forKey: "retty.chatFollowLatest")
    }() {
        didSet {
            UserDefaults.standard.set(chatFollowLatest, forKey: "retty.chatFollowLatest")
        }
    }
    /// Sidebar host CPU/MEM meter style: `"bars"` (default), `"ring"`, or `"off"`.
    @Published var hostMetricsStyle: String = {
        let raw = UserDefaults.standard.string(forKey: "retty.hostMetricsStyle") ?? "bars"
        switch raw {
        case "off", "ring", "bars": return raw
        default: return "bars"
        }
    }() {
        didSet {
            UserDefaults.standard.set(hostMetricsStyle, forKey: "retty.hostMetricsStyle")
            if hostMetricsStyle == "off" {
                cachedHostMetrics.removeAll()
            }
            RettyBridge.shared.setHostMetricsEnabled(hostMetricsStyle != "off")
        }
    }
    /// In-memory cache of last-known host CPU/MEM load so brief mobile reconnects never hide bars.
    @Published var cachedHostMetrics: [String: HostMetricsState] = [:]

    func effectiveHostMetrics(for host: HostState) -> HostMetricsState? {
        guard hostMetricsStyle != "off" else { return nil }
        return host.metrics ?? cachedHostMetrics[host.id]
    }
    @Published var terminalInputField: Bool = {
        UserDefaults.standard.bool(forKey: "retty.terminalInputField")
    }() {
        didSet {
            UserDefaults.standard.set(terminalInputField, forKey: "retty.terminalInputField")
            pushPreferencesToICloudIfNeeded()
        }
    }
    @Published var agentNotifications: Bool = {
        if UserDefaults.standard.object(forKey: "retty.agentNotifications") == nil { return true }
        return UserDefaults.standard.bool(forKey: "retty.agentNotifications")
    }() {
        didSet {
            UserDefaults.standard.set(agentNotifications, forKey: "retty.agentNotifications")
            if agentNotifications {
                AgentNotificationManager.shared.requestAuthorizationIfNeeded(forcePrompt: true)
            }
            pushPreferencesToICloudIfNeeded()
        }
    }
    @Published var liveActivitiesEnabled: Bool = {
        if UserDefaults.standard.object(forKey: "retty.liveActivitiesEnabled") == nil { return true }
        return UserDefaults.standard.bool(forKey: "retty.liveActivitiesEnabled")
    }() {
        didSet {
            UserDefaults.standard.set(liveActivitiesEnabled, forKey: "retty.liveActivitiesEnabled")
            if !liveActivitiesEnabled {
                AgentLiveActivityManager.shared.endAll(immediate: true, clearDoneHistory: true)
            } else {
                AgentLiveActivityManager.shared.sync(
                    hosts: workspace.hosts,
                    enabled: true,
                    allowedStates: liveActivityStates,
                    isForeground: !isInBackground
                )
            }
            pushPreferencesToICloudIfNeeded()
        }
    }
    @Published var liveActivityStates: Set<LiveActivityStatus> = {
        guard let raw = UserDefaults.standard.stringArray(forKey: "retty.liveActivityStates") else {
            return LiveActivityStatus.defaultSelection
        }
        return Set(raw.compactMap(LiveActivityStatus.init(rawValue:)))
    }() {
        didSet {
            UserDefaults.standard.set(liveActivityStates.map(\.rawValue).sorted(), forKey: "retty.liveActivityStates")
            if !oldValue.contains(.done) && liveActivityStates.contains(.done) {
                AgentLiveActivityManager.shared.resetDoneTracking()
            }
            AgentLiveActivityManager.shared.sync(
                hosts: workspace.hosts,
                enabled: liveActivitiesEnabled,
                allowedStates: liveActivityStates,
                isForeground: !isInBackground
            )
            pushPreferencesToICloudIfNeeded()
        }
    }

    func toggleLiveActivityStatus(_ status: LiveActivityStatus) {
        if liveActivityStates.contains(status) {
            liveActivityStates.remove(status)
        } else {
            liveActivityStates.insert(status)
        }
    }
    private var seededAgentHosts: Set<String> = []
    private var knownPaneAgents: [String: String] = [:]
    private var knownPaneStates: [String: String] = [:]
    private var networkMonitor: NetworkMonitor?
    private var isInBackground: Bool = false
    private var pendingNetworkReconnect: Bool = false
    private var lastNetworkToastAt: Date? = nil
    @Published var appLanguage: AppLanguage = L10n.currentLanguage {
        didSet {
            L10n.currentLanguage = appLanguage
            pushPreferencesToICloudIfNeeded()
        }
    }
    @Published var paneIconCutout: Bool = {
        if UserDefaults.standard.object(forKey: "retty.paneIconCutout") == nil { return true }
        return UserDefaults.standard.bool(forKey: "retty.paneIconCutout")
    }() {
        didSet {
            UserDefaults.standard.set(paneIconCutout, forKey: "retty.paneIconCutout")
            pushPreferencesToICloudIfNeeded()
        }
    }
    private var isCompactFormFactor: Bool = {
        let s = UIScreen.main.bounds.size
        return s.width < 600 || s.height < 550
    }()

    private var formFactorPrefix: String {
        isCompactFormFactor ? "phone" : "tablet"
    }

    private var verticalTabsKey: String {
        "retty.\(formFactorPrefix).verticalTabs"
    }

    private var fontSizeKey: String {
        "retty.\(formFactorPrefix).fontSize"
    }

    private var suppressFormFactorPersist = false

    func setFormFactorCompact(_ compact: Bool) {
        guard isCompactFormFactor != compact else { return }
        isCompactFormFactor = compact

        // Reload per-form-factor verticalTabs & fontSize when folding/unfolding (e.g. iPhone Duo)
        suppressFormFactorPersist = true
        let vtKey = verticalTabsKey
        if UserDefaults.standard.object(forKey: vtKey) != nil {
            verticalTabs = UserDefaults.standard.bool(forKey: vtKey)
        } else {
            verticalTabs = UserDefaults.standard.bool(forKey: "retty.verticalTabs")
        }
        suppressFormFactorPersist = false

        let fsKey = fontSizeKey
        if UserDefaults.standard.object(forKey: fsKey) != nil {
            let savedFont = UserDefaults.standard.float(forKey: fsKey)
            if savedFont >= 9 && savedFont <= 28, abs(workspace.fontSize - savedFont) > 0.25 {
                _ = RettyBridge.shared.dispatch(["type": "set_font_size", "font_size": savedFont])
                refreshWorkspace()
            }
        }
    }

    @Published var verticalTabs: Bool = {
        let s = UIScreen.main.bounds.size
        let prefix = (s.width < 600 || s.height < 550) ? "phone" : "tablet"
        let key = "retty.\(prefix).verticalTabs"
        if UserDefaults.standard.object(forKey: key) != nil {
            return UserDefaults.standard.bool(forKey: key)
        }
        return UserDefaults.standard.bool(forKey: "retty.verticalTabs")
    }() {
        didSet {
            guard !suppressFormFactorPersist else { return }
            UserDefaults.standard.set(verticalTabs, forKey: verticalTabsKey)
            pushPreferencesToICloudIfNeeded()
        }
    }
    @Published var workingIconEffect: WorkingIconEffect = {
        if let raw = UserDefaults.standard.string(forKey: "retty.workingIconEffect"),
           let eff = WorkingIconEffect(rawValue: raw) {
            return eff
        }
        return .comet
    }() {
        didSet {
            UserDefaults.standard.set(workingIconEffect.rawValue, forKey: "retty.workingIconEffect")
            pushPreferencesToICloudIfNeeded()
        }
    }
    @Published var appIcon: AppIconOption = {
        if UIApplication.shared.supportsAlternateIcons {
            return AppIconOption.fromAlternateIconName(UIApplication.shared.alternateIconName)
        }
        if let raw = UserDefaults.standard.string(forKey: "retty.appIcon"),
           let opt = AppIconOption(rawValue: raw) {
            return opt
        }
        return .classic
    }()

    func selectAppIcon(_ option: AppIconOption) {
        guard UIApplication.shared.supportsAlternateIcons else { return }
        let targetName = option.alternateIconName
        if UIApplication.shared.alternateIconName == targetName {
            appIcon = option
            UserDefaults.standard.set(option.rawValue, forKey: "retty.appIcon")
            return
        }
        UIApplication.shared.setAlternateIconName(targetName) { [weak self] error in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if let error {
                    self.toastMessage = error.localizedDescription
                } else {
                    self.appIcon = option
                    UserDefaults.standard.set(option.rawValue, forKey: "retty.appIcon")
                }
            }
        }
    }
    @Published var customShortcuts: [String: String] = {
        (UserDefaults.standard.dictionary(forKey: "retty.customShortcuts") as? [String: String]) ?? [:]
    }() {
        didSet {
            UserDefaults.standard.set(customShortcuts, forKey: "retty.customShortcuts")
            refreshActiveShortcutRegistry()
            pushPreferencesToICloudIfNeeded()
        }
    }
    @Published var iCloudSyncEnabled: Bool = {
        if UserDefaults.standard.object(forKey: "retty.iCloudSyncEnabled") == nil { return true }
        return UserDefaults.standard.bool(forKey: "retty.iCloudSyncEnabled")
    }() {
        didSet {
            UserDefaults.standard.set(iCloudSyncEnabled, forKey: "retty.iCloudSyncEnabled")
            if iCloudSyncEnabled {
                syncWithICloud()
            }
        }
    }
    @Published var lastICloudSync: Date? = nil
    /// Host IDs whose disconnect/reconnect grace window has timed out and should now display error text.
    @Published var hostErrorTimedOut: Set<String> = []
    @Published var ctrlArmed: Bool = false
    @Published var altArmed: Bool = false
    @Published var selectionActive: Bool = false
    @Published var searchOpen: Bool = false
    @Published var searchQuery: String = ""

    // Modals & sheets
    @Published var hostDialogOpen: Bool = false
    @Published var installGuideHost: HostState? = nil
    private var pendingInstallGuideHostIds: Set<String> = []
    @Published var editingHost: HostState? = nil
    @Published var waitingSheetOpen: Bool = false
    @Published var settingsSheetOpen: Bool = false
    @Published var sessionPanesSheetOpen: Bool = false
    @Published var actionMenuOpen: Bool = false
    @Published var renameTarget: RenameTarget? = nil
    @Published var imagePreview: ImagePreviewState? = nil
    @Published var toastMessage: String? = nil
    @Published var agentChatPaneKeys: Set<String> = {
        Set(UserDefaults.standard.stringArray(forKey: "retty.agentChatPaneKeys.v1") ?? [])
    }() {
        didSet {
            UserDefaults.standard.set(Array(agentChatPaneKeys), forKey: "retty.agentChatPaneKeys.v1")
        }
    }

    @Published var chatQueues: [String: [QueuedUserMessage]] = [:]
    @Published var chatQueueSending: Set<String> = []
    @Published var chatQueueUploadStatus: [String: String] = [:]
    @Published var chatQueueDispatchTick: [String: Int] = [:]
    private var chatQueueTargets: [String: (hostId: String, sessionId: String, blockId: String)] = [:]
    private var chatQueueFlushTasks: [String: Task<Void, Never>] = [:]
    private var chatQueueFallbackTasks: [String: Task<Void, Never>] = [:]
    private var chatQueueDispatchState: [String: (dispatchedAt: Date, sawBusy: Bool)] = [:]

    func agentChatKey(hostId: String, blockId: String) -> String {
        "\(hostId):\(blockId)"
    }

    func queuedChatMessages(hostId: String, blockId: String) -> [QueuedUserMessage] {
        chatQueues[agentChatKey(hostId: hostId, blockId: blockId)] ?? []
    }

    func isChatQueueSending(hostId: String, blockId: String) -> Bool {
        chatQueueSending.contains(agentChatKey(hostId: hostId, blockId: blockId))
    }

    func enqueueChatMessage(
        hostId: String,
        sessionId: String,
        blockId: String,
        text: String,
        attachments: [PendingChatAttachment]
    ) {
        let key = agentChatKey(hostId: hostId, blockId: blockId)
        chatQueueTargets[key] = (hostId: hostId, sessionId: sessionId, blockId: blockId)
        var list = chatQueues[key] ?? []
        list.append(QueuedUserMessage(id: UUID(), text: text, attachments: attachments))
        chatQueues[key] = list
        reconcileChatQueueForPane(key: key, ws: workspace)
    }

    @discardableResult
    func removeQueuedChatMessage(hostId: String, blockId: String, id: UUID) -> QueuedUserMessage? {
        let key = agentChatKey(hostId: hostId, blockId: blockId)
        guard var list = chatQueues[key],
              let idx = list.firstIndex(where: { $0.id == id })
        else { return nil }
        let removed = list.remove(at: idx)
        if list.isEmpty {
            chatQueues.removeValue(forKey: key)
            chatQueueFlushTasks[key]?.cancel()
            chatQueueFlushTasks.removeValue(forKey: key)
            if chatQueueDispatchState[key] == nil {
                chatQueueTargets.removeValue(forKey: key)
            }
        } else {
            chatQueues[key] = list
        }
        return removed
    }

    func clearChatQueue(hostId: String, blockId: String) {
        clearChatQueue(key: agentChatKey(hostId: hostId, blockId: blockId))
    }

    private func clearChatQueue(key: String) {
        chatQueues.removeValue(forKey: key)
        chatQueueFlushTasks[key]?.cancel()
        chatQueueFlushTasks.removeValue(forKey: key)
        chatQueueFallbackTasks[key]?.cancel()
        chatQueueFallbackTasks.removeValue(forKey: key)
        chatQueueDispatchState.removeValue(forKey: key)
        chatQueueTargets.removeValue(forKey: key)
        chatQueueUploadStatus.removeValue(forKey: key)
    }

    func markChatPromptDispatched(hostId: String, sessionId: String, blockId: String) {
        let key = agentChatKey(hostId: hostId, blockId: blockId)
        chatQueueTargets[key] = (hostId: hostId, sessionId: sessionId, blockId: blockId)
        let now = Date()
        chatQueueDispatchState[key] = (dispatchedAt: now, sawBusy: false)
        chatQueueFlushTasks[key]?.cancel()
        chatQueueFlushTasks.removeValue(forKey: key)
        armChatQueueFallback(key: key, dispatchedAt: now)
    }

    func sendQueuedChatMessageNow(
        hostId: String,
        sessionId: String,
        blockId: String,
        id: UUID,
        agentKey: String,
        isBusy: Bool
    ) {
        let key = agentChatKey(hostId: hostId, blockId: blockId)
        guard !chatQueueSending.contains(key),
              let item = removeQueuedChatMessage(hostId: hostId, blockId: blockId, id: id)
        else { return }
        chatQueueTargets[key] = (hostId: hostId, sessionId: sessionId, blockId: blockId)
        dispatchQueuedChatItem(
            key: key,
            hostId: hostId,
            sessionId: sessionId,
            blockId: blockId,
            item: item,
            sendImmediately: true,
            agentKey: agentKey,
            wasBusy: isBusy
        )
    }

    private func armChatQueueFallback(key: String, dispatchedAt: Date) {
        chatQueueFallbackTasks[key]?.cancel()
        chatQueueFallbackTasks[key] = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 6_500_000_000)
            guard let self, !Task.isCancelled else { return }
            self.chatQueueFallbackTasks.removeValue(forKey: key)
            if let st = self.chatQueueDispatchState[key], st.dispatchedAt == dispatchedAt {
                self.reconcileChatQueueForPane(key: key, ws: self.workspace)
            }
        }
    }

    private func dispatchQueuedChatItem(
        key: String,
        hostId: String,
        sessionId: String,
        blockId: String,
        item: QueuedUserMessage,
        sendImmediately: Bool,
        agentKey: String,
        wasBusy: Bool
    ) {
        chatQueueSending.insert(key)
        chatQueueFlushTasks[key]?.cancel()
        chatQueueFlushTasks.removeValue(forKey: key)
        let useAltM = sendImmediately && agentKey == "agy" && wasBusy
        let isZh = appLanguage.resolvedCode == "zh-Hans"

        Task { [weak self] in
            guard let self else { return }
            do {
                if !item.attachments.isEmpty {
                    let total = item.attachments.count
                    for (idx, att) in item.attachments.enumerated() {
                        self.chatQueueUploadStatus[key] = isZh
                            ? "正在上传附件 \(idx + 1)/\(total): \(att.name)…"
                            : "Uploading \(idx + 1)/\(total): \(att.name)…"
                        try await RettyBridge.shared.attachFileAndWait(
                            hostId: hostId,
                            sessionId: sessionId,
                            blockId: blockId,
                            name: att.name,
                            data: att.data
                        )
                    }
                    try? await Task.sleep(nanoseconds: 450_000_000)
                    self.chatQueueUploadStatus.removeValue(forKey: key)
                }

                if !item.text.isEmpty {
                    let payload = item.attachments.isEmpty ? item.text : " \(item.text)"
                    try await RettyBridge.shared.sendAgentChatPrompt(
                        hostId: hostId,
                        sessionId: sessionId,
                        blockId: blockId,
                        text: payload,
                        submitKey: useAltM ? "alt_m" : nil
                    )
                } else if !item.attachments.isEmpty {
                    try await RettyBridge.shared.sendAgentQuickInput(
                        hostId: hostId,
                        sessionId: sessionId,
                        blockId: blockId,
                        sequence: useAltM ? "alt_m" : "enter"
                    )
                }

                let now = Date()
                self.chatQueueDispatchState[key] = (dispatchedAt: now, sawBusy: false)
                self.chatQueueDispatchTick[key] = (self.chatQueueDispatchTick[key] ?? 0) + 1
                self.armChatQueueFallback(key: key, dispatchedAt: now)
            } catch {
                self.showToast(error.localizedDescription)
            }
            self.chatQueueUploadStatus.removeValue(forKey: key)
            self.chatQueueSending.remove(key)
        }
    }

    private func reconcileChatQueues(with ws: MobileWorkspace) {
        let keys = Set(chatQueues.keys).union(chatQueueDispatchState.keys)
        guard !keys.isEmpty else { return }
        for key in keys {
            reconcileChatQueueForPane(key: key, ws: ws)
        }
    }

    private func reconcileChatQueueForPane(key: String, ws: MobileWorkspace) {
        guard let target = chatQueueTargets[key] else {
            clearChatQueue(key: key)
            return
        }
        guard let host = ws.hosts.first(where: { $0.id == target.hostId }) else {
            clearChatQueue(key: key)
            return
        }
        guard host.status == "online" else {
            chatQueueFlushTasks[key]?.cancel()
            chatQueueFlushTasks.removeValue(forKey: key)
            return
        }
        guard let meta = host.blocks[target.blockId], meta.agentChatKind != nil else {
            // Agent exited back to shell or pane was closed — drop queued AI prompts safely.
            clearChatQueue(key: key)
            return
        }
        let located = locatePane(in: host, blockId: target.blockId)
        let resolvedSessionId = located?.session.sessionId ?? target.sessionId
        chatQueueTargets[key] = (hostId: target.hostId, sessionId: resolvedSessionId, blockId: target.blockId)

        let isBusy = meta.statusState == "working" || meta.statusState == "blocked"
        if isBusy {
            chatQueueFlushTasks[key]?.cancel()
            chatQueueFlushTasks.removeValue(forKey: key)
            if var st = chatQueueDispatchState[key], !st.sawBusy {
                st.sawBusy = true
                chatQueueDispatchState[key] = st
            }
            return
        }

        if let st = chatQueueDispatchState[key] {
            if st.sawBusy || Date().timeIntervalSince(st.dispatchedAt) >= 6.0 {
                chatQueueDispatchState.removeValue(forKey: key)
                chatQueueFallbackTasks[key]?.cancel()
                chatQueueFallbackTasks.removeValue(forKey: key)
            } else {
                return
            }
        }

        guard let list = chatQueues[key], !list.isEmpty else {
            if chatQueueDispatchState[key] == nil {
                chatQueueTargets.removeValue(forKey: key)
            }
            return
        }
        guard !chatQueueSending.contains(key), chatQueueFlushTasks[key] == nil else {
            return
        }

        let hid = target.hostId
        let bid = target.blockId
        chatQueueFlushTasks[key] = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 650_000_000)
            guard let self, !Task.isCancelled else { return }
            self.chatQueueFlushTasks.removeValue(forKey: key)

            guard let h = self.workspace.hosts.first(where: { $0.id == hid }),
                  h.status == "online",
                  let m = h.blocks[bid],
                  let kind = m.agentChatKind,
                  m.statusState != "working",
                  m.statusState != "blocked",
                  !self.chatQueueSending.contains(key),
                  self.chatQueueDispatchState[key] == nil,
                  var cur = self.chatQueues[key],
                  !cur.isEmpty
            else { return }

            let next = cur.removeFirst()
            if cur.isEmpty {
                self.chatQueues.removeValue(forKey: key)
            } else {
                self.chatQueues[key] = cur
            }
            let sid = self.locatePane(in: h, blockId: bid)?.session.sessionId ?? resolvedSessionId
            self.dispatchQueuedChatItem(
                key: key,
                hostId: hid,
                sessionId: sid,
                blockId: bid,
                item: next,
                sendImmediately: false,
                agentKey: kind,
                wasBusy: false
            )
        }
    }

    func isAgentChatActive(hostId: String, blockId: String) -> Bool {
        agentChatPaneKeys.contains(agentChatKey(hostId: hostId, blockId: blockId))
    }

    func setAgentChatActive(_ active: Bool, hostId: String, blockId: String) {
        let key = agentChatKey(hostId: hostId, blockId: blockId)
        if active {
            agentChatPaneKeys.insert(key)
        } else {
            agentChatPaneKeys.remove(key)
        }
    }

    func toggleAgentChat(hostId: String, blockId: String) {
        let key = agentChatKey(hostId: hostId, blockId: blockId)
        if agentChatPaneKeys.contains(key) {
            agentChatPaneKeys.remove(key)
        } else {
            agentChatPaneKeys.insert(key)
        }
    }

    private var toastDismissWorkItem: DispatchWorkItem? = nil

    func showToast(_ message: String) {
        toastDismissWorkItem?.cancel()
        withAnimation(.easeInOut(duration: 0.2)) {
            toastMessage = message
        }
        let item = DispatchWorkItem { [weak self] in
            withAnimation(.easeInOut(duration: 0.25)) {
                self?.toastMessage = nil
            }
        }
        toastDismissWorkItem = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.5, execute: item)
    }

    private var cancellables = Set<AnyCancellable>()
    private var hydratedHosts: Set<String> = []
    private var isApplyingCloudSync: Bool = false
    private var isRestoringSelection: Bool = false
    private var pendingRestore: SavedSelectionState? = nil
    private var backgroundTaskId: UIBackgroundTaskIdentifier = .invalid
    private var backgroundEnteredAt: Date? = nil
    private var backgroundTaskExpired: Bool = false
    private var hostDisconnectedSince: [String: Date] = [:]
    private var hostTimeoutWorkItems: [String: DispatchWorkItem] = [:]
    private let disconnectGraceSeconds: TimeInterval = 8.0
    private let savedSelectionKey = "retty.savedSelection.v1"
    private let decoder = JSONDecoder()
    private let encoder = JSONEncoder()

    var theme: ThemePalette {
        let dark = workspace.appearance == "dark" || (workspace.appearance == "auto" && systemDark)
        let targetId = dark ? workspace.darkTheme : workspace.lightTheme
        return workspace.themes.first { $0.id == targetId }
            ?? workspace.themes.first { $0.dark == dark }
            ?? workspace.themes.first
            ?? .defaultDark
    }

    var activeHost: HostState? {
        workspace.hosts.first { $0.id == selectedHostId } ?? workspace.hosts.first
    }

    var activeSession: SessionState? {
        guard let host = activeHost else { return nil }
        return host.sessions.first { $0.sessionId == selectedSessionId } ?? host.sessions.first
    }

    var activeWindow: WindowViewState? {
        guard let sess = activeSession else { return nil }
        return sess.windows.first { $0.windowId == selectedWindowId }
            ?? sess.windows.first { $0.windowId == sess.activeWindowId }
            ?? sess.windows.first
    }

    var activeOrderedPanes: [OrderedPaneRef] {
        activeSession?.orderedPanes ?? []
    }

    static func localDeviceLabel() -> String {
        let rawName = UIDevice.current.name.trimmingCharacters(in: .whitespacesAndNewlines)
        // iOS 16+ returns generic "iPhone" / "iPad" unless user-assigned device name entitlement is present.
        if !rawName.isEmpty && rawName != "iPhone" && rawName != "iPad" {
            return rawName
        }
        var sys = utsname()
        uname(&sys)
        let modelId = withUnsafePointer(to: &sys.machine) {
            $0.withMemoryRebound(to: CChar.self, capacity: 1) { String(cString: $0) }
        }
        if !modelId.isEmpty && modelId != "arm64" && modelId != "x86_64" {
            return modelId
        }
        return UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone"
    }

    func start(systemDark: Bool) {
        self.systemDark = systemDark
        refreshActiveShortcutRegistry()
        loadPendingRestore()
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dataDir = appSupport.appendingPathComponent("Retty", isDirectory: true)
        try? FileManager.default.createDirectory(at: dataDir, withIntermediateDirectories: true)

        RettyBridge.shared.setDeviceLabel(Self.localDeviceLabel())
        RettyBridge.shared.initialize(dataDir: dataDir.path, systemDark: systemDark)
        RettyBridge.shared.setHostMetricsEnabled(hostMetricsStyle != "off")

        // Restore this device form-factor's saved font size (`retty.phone.fontSize` / `retty.tablet.fontSize`)
        if UserDefaults.standard.object(forKey: fontSizeKey) != nil {
            let savedFont = UserDefaults.standard.float(forKey: fontSizeKey)
            if savedFont >= 9 && savedFont <= 28 {
                _ = RettyBridge.shared.dispatch(["type": "set_font_size", "font_size": savedFont])
            }
        }

        RettyBridge.shared.workspaceChanged
            .debounce(for: .milliseconds(30), scheduler: DispatchQueue.main)
            .sink { [weak self] in
                self?.refreshWorkspace()
            }
            .store(in: &cancellables)

        refreshWorkspace()

        ICloudSyncManager.shared.onExternalChange = { [weak self] in
            Task { @MainActor in
                self?.syncWithICloud()
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
            self?.syncWithICloud()
        }

        AgentNotificationManager.shared.installDelegate()
        AgentNotificationManager.shared.onJumpToPane = { [weak self] hId, sId, wId, bId in
            self?.jumpToPaneFromNotification(hostId: hId, sessionId: sId, windowId: wId, blockId: bId)
        }
        if agentNotifications {
            AgentNotificationManager.shared.requestAuthorizationIfNeeded()
        }

        if networkMonitor == nil {
            let mon = NetworkMonitor { [weak self] in
                Task { @MainActor in
                    self?.onNetworkPathChanged()
                }
            }
            mon.start()
            networkMonitor = mon
        }
    }

    func updateSystemDark(_ dark: Bool) {
        guard systemDark != dark else { return }
        systemDark = dark
        _ = RettyBridge.shared.dispatch([
            "type": "set_appearance",
            "appearance": workspace.appearance,
            "light_theme": workspace.lightTheme,
            "dark_theme": workspace.darkTheme,
            "system_dark": dark,
        ])
    }

    func refreshWorkspace() {
        let raw = RettyBridge.shared.getWorkspaceJson()
        guard let data = raw.data(using: .utf8),
              let ws = try? decoder.decode(MobileWorkspace.self, from: data)
        else { return }

        // Hydrate Keychain SSH private keys into Rust core once per host
        for h in ws.hosts where !hydratedHosts.contains(h.id) {
            hydratedHosts.insert(h.id)
            if let pem = KeychainStore.shared.getKeyPem(hostId: h.id, url: h.url), !pem.isEmpty {
                let pass = KeychainStore.shared.getPassphrase(hostId: h.id, url: h.url)
                RettyBridge.shared.setHostPrivateKey(hostId: h.id, pem: pem, passphrase: pass)
            }
        }

        workspace = ws
        if hostMetricsStyle != "off" {
            let liveIds = Set(ws.hosts.map(\.id))
            cachedHostMetrics = cachedHostMetrics.filter { liveIds.contains($0.key) }
            for h in ws.hosts {
                if let m = h.metrics {
                    cachedHostMetrics[h.id] = m
                }
            }
        }
        updateHostDisconnectTimers(hosts: ws.hosts)

        // Auto-switch newly started agent panes into Chat mode when enabled (non-fighting:
        // only triggers on transition nil -> agent or newly created agent pane after initial host seed).
        for h in ws.hosts where h.status == "online" {
            let isFirstLoad = !seededAgentHosts.contains(h.id)
            var currentKeys = Set<String>()
            for (bid, meta) in h.blocks {
                let k = self.agentChatKey(hostId: h.id, blockId: bid)
                currentKeys.insert(k)
                let curKind = meta.agentChatKind
                let prevKind = knownPaneAgents[k]
                if !isFirstLoad && autoSwitchAgentChat && curKind != nil && prevKind == nil {
                    setAgentChatActive(true, hostId: h.id, blockId: bid)
                }
                if curKind == nil && (isFirstLoad || prevKind != nil) {
                    if isAgentChatActive(hostId: h.id, blockId: bid) {
                        setAgentChatActive(false, hostId: h.id, blockId: bid)
                    }
                    TerminalAgentUsageCache.shared.clear(hostId: h.id, blockId: bid)
                }
                if let curKind {
                    knownPaneAgents[k] = curKind
                } else {
                    knownPaneAgents.removeValue(forKey: k)
                }

                // Local notifications on blocked / done / error state transitions
                let curState = meta.statusState
                let prevState = knownPaneStates[k]
                if !isFirstLoad && agentNotifications && curState != prevState {
                    let isBlockedTransition = curState == "blocked"
                    let isDoneOrErrorTransition = prevState == "working" && (curState == "done" || curState == "error")
                    if isBlockedTransition || isDoneOrErrorTransition {
                        let isFocusedVisible = !isInBackground
                            && focusedBlockId == bid
                            && (!isEffectiveCompact || !compactNavPath.isEmpty)
                        if !isFocusedVisible, let located = locatePane(in: h, blockId: bid) {
                            let agentName: String = {
                                switch curKind {
                                case "claude": return "Claude Code"
                                case "codex": return "Codex"
                                case "agy": return "Antigravity"
                                case "opencode": return "OpenCode"
                                case "hermes": return "Hermes"
                                case "omp": return "Oh My Pi"
                                case "pi": return "Pi"
                                default: return meta.program.isEmpty ? "Agent" : meta.program
                                }
                            }()
                            AgentNotificationManager.shared.postAgentNotification(
                                hostId: h.id,
                                sessionId: located.session.sessionId,
                                windowId: located.pane.windowId,
                                blockId: bid,
                                agentName: agentName,
                                state: curState ?? "done",
                                sessionLabel: located.session.label,
                                paneTitle: located.pane.paneTitle,
                                statusTitle: meta.statusTitle,
                                statusMsg: meta.statusMsg,
                                lang: appLanguage
                            )
                        }
                    }
                }
                if let curState {
                    knownPaneStates[k] = curState
                } else {
                    knownPaneStates.removeValue(forKey: k)
                }
            }
            let prefix = "\(h.id)::"
            knownPaneAgents = knownPaneAgents.filter { !$0.key.hasPrefix(prefix) || currentKeys.contains($0.key) }
            knownPaneStates = knownPaneStates.filter { !$0.key.hasPrefix(prefix) || currentKeys.contains($0.key) }
            seededAgentHosts.insert(h.id)
        }

        AgentLiveActivityManager.shared.sync(
            hosts: ws.hosts,
            enabled: liveActivitiesEnabled,
            allowedStates: liveActivityStates,
            isForeground: !isInBackground
        )
        reconcileChatQueues(with: ws)

        // Attempt to resume the exact host / session / tab / pane from before app close
        if let target = pendingRestore {
            let matchedHost = ws.hosts.first { $0.id == target.hostId }
                ?? ws.hosts.first { KeychainStore.normalizedUrlKey($0.url) == KeychainStore.normalizedUrlKey(target.hostUrl) }
            if let host = matchedHost {
                if let sess = host.sessions.first(where: { $0.sessionId == target.sessionId }) {
                    let win = sess.windows.first { $0.windowId == target.windowId }
                        ?? sess.windows.first { $0.windowId == sess.activeWindowId }
                        ?? sess.windows.first
                    let pane = sess.orderedPanes.first { $0.blockId == target.blockId }
                        ?? sess.orderedPanes.first { $0.windowId == win?.windowId && $0.blockId == lastFocusedBlockByWindow[win?.windowId ?? ""] }
                        ?? sess.orderedPanes.first { $0.windowId == win?.windowId }
                        ?? sess.orderedPanes.first

                    isRestoringSelection = true
                    selectedHostId = host.id
                    selectedSessionId = sess.sessionId
                    selectedWindowId = win?.windowId
                    focusedBlockId = pane?.blockId
                    if let wid = win?.windowId, let bid = pane?.blockId {
                        lastFocusedBlockByWindow[wid] = bid
                    }
                    if target.inCompactPane {
                        let navTarget = SessionNavTarget(hostId: host.id, sessionId: sess.sessionId)
                        if compactNavPath.last != navTarget {
                            compactNavPath = [navTarget]
                        }
                    }
                    isRestoringSelection = false
                    pendingRestore = nil

                    if let p = pane {
                        RettyBridge.shared.ensureTerminal(hostId: p.hostId, sessionId: p.sessionId, blockId: p.blockId)
                    }
                    persistCurrentSelection()
                    return
                } else if host.status == "online" && !host.sessions.isEmpty {
                    // Saved session no longer exists on the online host; fall through to default selection
                    pendingRestore = nil
                } else {
                    // Host is still connecting / loading sessions — keep waiting for saved session
                    selectedHostId = host.id
                    return
                }
            } else if !ws.hosts.isEmpty {
                // Saved host no longer exists in local config
                pendingRestore = nil
            }
        }

        // Auto-select first available host/session/window/pane when none selected
        let host = ws.hosts.first { $0.id == selectedHostId } ?? ws.hosts.first
        let sess = host?.sessions.first { $0.sessionId == selectedSessionId } ?? host?.sessions.first
        let win = sess?.windows.first { $0.windowId == selectedWindowId }
            ?? sess?.windows.first { $0.windowId == sess?.activeWindowId }
            ?? sess?.windows.first
        let pane = sess?.orderedPanes.first { $0.blockId == focusedBlockId }
            ?? sess?.orderedPanes.first { $0.windowId == win?.windowId && $0.blockId == lastFocusedBlockByWindow[win?.windowId ?? ""] }
            ?? sess?.orderedPanes.first { $0.windowId == win?.windowId }
            ?? sess?.orderedPanes.first

        selectedHostId = host?.id
        selectedSessionId = sess?.sessionId
        selectedWindowId = win?.windowId
        focusedBlockId = pane?.blockId
        if let wid = win?.windowId, let bid = pane?.blockId {
            lastFocusedBlockByWindow[wid] = bid
        }
    }

    private func loadPendingRestore() {
        guard let data = UserDefaults.standard.data(forKey: savedSelectionKey),
              let saved = try? decoder.decode(SavedSelectionState.self, from: data)
        else { return }
        pendingRestore = saved
        selectedHostId = saved.hostId
        selectedSessionId = saved.sessionId
        selectedWindowId = saved.windowId
        focusedBlockId = saved.blockId
    }

    private func persistCurrentSelection() {
        guard pendingRestore == nil,
              let hId = selectedHostId,
              let sId = selectedSessionId
        else { return }
        let hUrl = workspace.hosts.first { $0.id == hId }?.url ?? ""
        let state = SavedSelectionState(
            hostId: hId,
            hostUrl: hUrl,
            sessionId: sId,
            windowId: selectedWindowId,
            blockId: focusedBlockId,
            inCompactPane: !compactNavPath.isEmpty
        )
        if let data = try? encoder.encode(state) {
            UserDefaults.standard.set(data, forKey: savedSelectionKey)
        }
    }

    // MARK: - Navigation & Focus
    func setTabletPhoneMode(_ enabled: Bool) {
        guard tabletPhoneMode != enabled else { return }
        searchOpen = false
        selectionActive = false
        sessionSwitcherOpen = false
        if enabled {
            if let hId = selectedHostId ?? activeHost?.id,
               let sId = selectedSessionId ?? activeSession?.sessionId {
                selectedHostId = hId
                selectedSessionId = sId
                compactNavPath = [SessionNavTarget(hostId: hId, sessionId: sId)]
            } else {
                compactNavPath = []
            }
        }
        tabletPhoneMode = enabled
        persistCurrentSelection()
    }

    func toggleTabletPhoneMode() {
        setTabletPhoneMode(!tabletPhoneMode)
    }

    func openSession(hostId: String, sessionId: String, enterCompactPane: Bool) {
        pendingRestore = nil
        let host = workspace.hosts.first { $0.id == hostId }
        let sess = host?.sessions.first { $0.sessionId == sessionId }
        let winId = sess?.activeWindowId ?? sess?.windows.first?.windowId
        let remembered = winId.flatMap { lastFocusedBlockByWindow[$0] }
        let pane = sess?.orderedPanes.first { $0.windowId == winId && $0.blockId == remembered }
            ?? sess?.orderedPanes.first { $0.windowId == winId }
            ?? sess?.orderedPanes.first

        selectedHostId = hostId
        selectedSessionId = sessionId
        selectedWindowId = winId
        focusedBlockId = pane?.blockId
        if let winId, let bid = pane?.blockId {
            lastFocusedBlockByWindow[winId] = bid
        }
        if enterCompactPane {
            let target = SessionNavTarget(hostId: hostId, sessionId: sessionId)
            if compactNavPath.last != target {
                compactNavPath = [target]
            }
        }
        persistCurrentSelection()

        if let p = pane {
            RettyBridge.shared.ensureTerminal(hostId: p.hostId, sessionId: p.sessionId, blockId: p.blockId)
        }
    }

    func backToSidebar() {
        pendingRestore = nil
        compactNavPath.removeAll()
        searchOpen = false
        persistCurrentSelection()
    }

    func selectWindow(hostId: String, sessionId: String, windowId: String, enterCompactPane: Bool = false) {
        pendingRestore = nil
        let sess = workspace.hosts.first { $0.id == hostId }?.sessions.first { $0.sessionId == sessionId }
        let rememberedId = lastFocusedBlockByWindow[windowId]
        let targetPane = sess?.orderedPanes.first { $0.windowId == windowId && $0.blockId == rememberedId }
            ?? sess?.orderedPanes.first { $0.windowId == windowId }
        selectedHostId = hostId
        selectedSessionId = sessionId
        selectedWindowId = windowId
        if let targetPane {
            focusedBlockId = targetPane.blockId
            lastFocusedBlockByWindow[windowId] = targetPane.blockId
            RettyBridge.shared.ensureTerminal(hostId: hostId, sessionId: sessionId, blockId: targetPane.blockId)
        }
        if enterCompactPane {
            let target = SessionNavTarget(hostId: hostId, sessionId: sessionId)
            if compactNavPath.last != target {
                compactNavPath = [target]
            }
        }
        persistCurrentSelection()
        _ = RettyBridge.shared.dispatch([
            "type": "focus_window",
            "host_id": hostId,
            "session_id": sessionId,
            "window_id": windowId,
        ])
    }

    func focusPane(hostId: String, sessionId: String, windowId: String, blockId: String, enterCompactPane: Bool = false) {
        pendingRestore = nil
        let windowChanged = selectedWindowId != windowId
        selectedHostId = hostId
        selectedSessionId = sessionId
        selectedWindowId = windowId
        focusedBlockId = blockId
        lastFocusedBlockByWindow[windowId] = blockId
        if enterCompactPane {
            let target = SessionNavTarget(hostId: hostId, sessionId: sessionId)
            if compactNavPath.last != target {
                compactNavPath = [target]
            }
        }
        persistCurrentSelection()
        AgentNotificationManager.shared.clearForPane(hostId: hostId, blockId: blockId)
        RettyBridge.shared.ensureTerminal(hostId: hostId, sessionId: sessionId, blockId: blockId)
        if windowChanged {
            _ = RettyBridge.shared.dispatch([
                "type": "focus_window",
                "host_id": hostId,
                "session_id": sessionId,
                "window_id": windowId,
            ])
        }
        _ = RettyBridge.shared.dispatch([
            "type": "focus_block",
            "host_id": hostId,
            "session_id": sessionId,
            "block_id": blockId,
        ])
        _ = RettyBridge.shared.dispatch([
            "type": "mark_seen",
            "host_id": hostId,
            "block_id": blockId,
        ])
    }

    func jumpToWaitingItem(_ item: WaitingItem, isCompact: Bool) {
        waitingSheetOpen = false
        focusPane(
            hostId: item.hostId,
            sessionId: item.sessionId,
            windowId: item.windowId,
            blockId: item.blockId,
            enterCompactPane: isCompact
        )
    }

    func jumpToPaneFromNotification(hostId: String, sessionId: String, windowId: String, blockId: String) {
        waitingSheetOpen = false
        settingsSheetOpen = false
        sessionPanesSheetOpen = false
        actionMenuOpen = false
        focusPane(
            hostId: hostId,
            sessionId: sessionId,
            windowId: windowId,
            blockId: blockId,
            enterCompactPane: true
        )
    }

    func handleDeepLinkURL(_ url: URL) {
        guard url.scheme?.lowercased() == "retty",
              url.host?.lowercased() == "pane",
              let comps = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let items = comps.queryItems
        else { return }
        let dict = Dictionary(uniqueKeysWithValues: items.compactMap { item in
            item.value.map { (item.name, $0) }
        })
        guard let hostId = dict["host"], !hostId.isEmpty,
              let blockId = dict["block"], !blockId.isEmpty
        else { return }
        var sessionId = dict["session"] ?? ""
        var windowId = dict["window"] ?? ""
        if (sessionId.isEmpty || windowId.isEmpty),
           let h = workspace.hosts.first(where: { $0.id == hostId }),
           let loc = locatePane(in: h, blockId: blockId) {
            if sessionId.isEmpty { sessionId = loc.session.sessionId }
            if windowId.isEmpty { windowId = loc.pane.windowId }
        }
        guard !sessionId.isEmpty, !windowId.isEmpty else { return }
        jumpToPaneFromNotification(hostId: hostId, sessionId: sessionId, windowId: windowId, blockId: blockId)
    }

    private func locatePane(in host: HostState, blockId: String) -> (session: SessionState, pane: OrderedPaneRef)? {
        for sess in host.sessions {
            if let pane = sess.orderedPanes.first(where: { $0.blockId == blockId }) {
                return (sess, pane)
            }
        }
        return nil
    }

    // MARK: - Host & Session Commands
    func openAddHostDialog() {
        editingHost = nil
        hostDialogOpen = true
    }

    func openEditHostDialog(_ host: HostState) {
        editingHost = host
        hostDialogOpen = true
    }

    func generateSshKey(passphrase: String? = nil) -> (privateKeyPem: String, publicKey: String, fingerprint: String)? {
        var payload: [String: Any] = [
            "type": "generate_ssh_key",
            "comment": "retty-ios",
        ]
        if let passphrase, !passphrase.isEmpty {
            payload["passphrase"] = passphrase
        }
        let respStr = RettyBridge.shared.dispatch(payload)
        guard let data = respStr.data(using: .utf8),
              let outer = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              outer["ok"] as? Bool == true,
              let valStr = outer["value"] as? String,
              let valData = valStr.data(using: .utf8),
              let inner = try? JSONSerialization.jsonObject(with: valData) as? [String: Any],
              let pem = inner["private_key_pem"] as? String,
              let pub = inner["public_key"] as? String,
              let fp = inner["fingerprint"] as? String
        else { return nil }
        return (pem, pub, fp)
    }

    func deriveSshPublicKey(privateKeyPem: String, passphrase: String? = nil) -> (publicKey: String, fingerprint: String)? {
        let clean = privateKeyPem.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return nil }
        var payload: [String: Any] = [
            "type": "derive_ssh_public_key",
            "private_key_pem": clean,
        ]
        if let passphrase, !passphrase.isEmpty {
            payload["passphrase"] = passphrase
        }
        let respStr = RettyBridge.shared.dispatch(payload)
        guard let data = respStr.data(using: .utf8),
              let outer = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              outer["ok"] as? Bool == true,
              let valStr = outer["value"] as? String,
              let valData = valStr.data(using: .utf8),
              let inner = try? JSONSerialization.jsonObject(with: valData) as? [String: Any],
              let pub = inner["public_key"] as? String,
              let fp = inner["fingerprint"] as? String
        else { return nil }
        return (pub, fp)
    }

    func copyKeyToHostAndTrust(
        hostId: String?,
        url: String,
        jumpHops: [(host: String, password: String)],
        sshPassword: String?,
        sshPrivateKeyPem: String,
        sshKeyPassphrase: String,
        completion: @escaping (Result<Int, Error>) -> Void
    ) {
        let cleanPem = sshPrivateKeyPem.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanUrl = url.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanHops: [[String: Any]] = jumpHops.compactMap { hop in
            let h = hop.host.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !h.isEmpty else { return nil }
            var dict: [String: Any] = ["host": h]
            if !hop.password.isEmpty { dict["password"] = hop.password }
            return dict
        }
        var payload: [String: Any] = [
            "type": "copy_key_to_host",
            "url": cleanUrl,
            "jump_hops": cleanHops,
            "ssh_private_key": cleanPem,
        ]
        if let hostId { payload["host_id"] = hostId }
        if let pw = sshPassword, !pw.isEmpty { payload["ssh_password"] = pw }
        if !sshKeyPassphrase.isEmpty { payload["ssh_key_passphrase"] = sshKeyPassphrase }

        DispatchQueue.global(qos: .userInitiated).async {
            let respStr = RettyBridge.shared.dispatch(payload)
            let result: Result<Int, Error> = {
                guard let data = respStr.data(using: .utf8),
                      let outer = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
                else {
                    return .failure(NSError(domain: "Retty", code: -1, userInfo: [NSLocalizedDescriptionKey: "Invalid FFI response"]))
                }
                if outer["ok"] as? Bool == true,
                   let valStr = outer["value"] as? String,
                   let valData = valStr.data(using: .utf8),
                   let inner = try? JSONSerialization.jsonObject(with: valData) as? [String: Any],
                   let count = inner["trusted_count"] as? Int {
                    return .success(count)
                }
                let errMsg = (outer["error"] as? String) ?? "Failed to copy key to host"
                return .failure(NSError(domain: "Retty", code: -2, userInfo: [NSLocalizedDescriptionKey: errMsg]))
            }()
            DispatchQueue.main.async {
                completion(result)
            }
        }
    }

    func findDuplicateHost(
        editingId: String?,
        url: String,
        backend: String,
        jumpHops: [String]
    ) -> HostState? {
        let joinedJump = jumpHops
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .joined(separator: ",")
        let targetKey = SyncedHostRecord.makeKey(
            url: url,
            backend: backend,
            jumpHost: joinedJump.isEmpty ? nil : joinedJump
        )
        return workspace.hosts.first { host in
            guard host.id != editingId else { return false }
            let hostJump = host.jumpHops.isEmpty
                ? host.jumpHost
                : host.jumpHops.map(\.host).joined(separator: ",")
            return SyncedHostRecord.makeKey(url: host.url, backend: host.backend, jumpHost: hostJump) == targetKey
        }
    }

    func saveHost(
        editingId: String?,
        label: String,
        url: String,
        backupUrl: String? = nil,
        backend: String,
        jumpHops: [(host: String, password: String)],
        sshPassword: String?,
        sshPrivateKeyPem: String,
        sshKeyPassphrase: String,
        copyKeyToHostAndTrustOnSave: Bool = false,
        allowDuplicate: Bool = false
    ) {
        let cleanPem = sshPrivateKeyPem.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanUrl = url.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanBackupUrl = (backupUrl ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanLabel = label.trimmingCharacters(in: .whitespacesAndNewlines)
        let canonUrl = SyncedHostRecord.canonicalUrl(cleanUrl, backend: backend)
        let effectiveSyncUrl = canonUrl.isEmpty ? cleanUrl : canonUrl

        let cleanHops: [[String: Any]] = jumpHops.compactMap { hop in
            let h = hop.host.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !h.isEmpty else { return nil }
            var dict: [String: Any] = ["host": h]
            if !hop.password.isEmpty {
                dict["password"] = hop.password
            }
            return dict
        }
        let hopHostList = jumpHops
            .map { $0.host.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let joinedJump = hopHostList.joined(separator: ",")

        var payload: [String: Any] = [
            "type": editingId == nil ? "add_host" : "update_host",
            "label": cleanLabel,
            "url": cleanUrl,
            "backend": backend,
            "jump_hops": cleanHops,
            "allow_duplicate": allowDuplicate,
        ]
        if !cleanBackupUrl.isEmpty { payload["backup_url"] = cleanBackupUrl }
        if let editingId { payload["host_id"] = editingId }
        if !joinedJump.isEmpty { payload["jump_host"] = joinedJump }
        if let pw = sshPassword, !pw.isEmpty { payload["ssh_password"] = pw }
        if !cleanPem.isEmpty {
            payload["ssh_private_key"] = cleanPem
            if !sshKeyPassphrase.isEmpty {
                payload["ssh_key_passphrase"] = sshKeyPassphrase
            }
        }

        let respStr = RettyBridge.shared.dispatch(payload)
        var resolvedId = editingId
        if resolvedId == nil,
           let data = respStr.data(using: .utf8),
           let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let newId = obj["value"] as? String, !newId.isEmpty {
            resolvedId = newId
        }

        let prevHost = editingId.flatMap { id in workspace.hosts.first { $0.id == id } }

        if let hid = resolvedId {
            hydratedHosts.insert(hid)
            pendingInstallGuideHostIds.insert(hid)
            if !cleanPem.isEmpty {
                KeychainStore.shared.saveKey(
                    hostId: hid,
                    url: effectiveSyncUrl,
                    pem: cleanPem,
                    passphrase: sshKeyPassphrase,
                    syncToICloud: iCloudSyncEnabled
                )
            } else {
                KeychainStore.shared.deleteKey(hostId: hid, url: nil)
                RettyBridge.shared.setHostPrivateKey(hostId: hid, pem: nil, passphrase: nil)
            }
        }
        if let pw = sshPassword, !pw.isEmpty {
            KeychainStore.shared.savePassword(url: effectiveSyncUrl, password: pw, syncToICloud: iCloudSyncEnabled)
        }
        for hop in jumpHops {
            let h = hop.host.trimmingCharacters(in: .whitespacesAndNewlines)
            if !h.isEmpty, !hop.password.isEmpty {
                KeychainStore.shared.saveJumpPassword(url: effectiveSyncUrl, hopHost: h, password: hop.password, syncToICloud: iCloudSyncEnabled)
            }
        }

        let newHostKey = SyncedHostRecord.makeKey(
            url: effectiveSyncUrl,
            backend: backend,
            jumpHost: joinedJump.isEmpty ? nil : joinedJump
        )
        ICloudSyncManager.shared.clearLocalHostDeletion(key: newHostKey)
        if iCloudSyncEnabled && !isApplyingCloudSync {
            if let prevHost {
                let prevJump = prevHost.jumpHops.isEmpty ? prevHost.jumpHost : prevHost.jumpHops.map(\.host).joined(separator: ",")
                if SyncedHostRecord.makeKey(url: prevHost.url, backend: prevHost.backend, jumpHost: prevJump) != newHostKey {
                    ICloudSyncManager.shared.upsertCloudHost(
                        label: prevHost.label,
                        url: prevHost.url,
                        backend: prevHost.backend,
                        jumpHost: prevHost.jumpHost,
                        jumpHops: prevHost.jumpHops.map(\.host),
                        deleted: true
                    )
                }
            }
            ICloudSyncManager.shared.upsertCloudHost(
                label: cleanLabel.isEmpty ? effectiveSyncUrl : cleanLabel,
                url: effectiveSyncUrl,
                backupUrl: cleanBackupUrl.isEmpty ? nil : cleanBackupUrl,
                backend: backend,
                jumpHost: joinedJump.isEmpty ? nil : joinedJump,
                jumpHops: hopHostList,
                deleted: false
            )
            lastICloudSync = Date()
        }

        hostDialogOpen = false
        editingHost = nil
        refreshWorkspace()

        if copyKeyToHostAndTrustOnSave && !cleanPem.isEmpty {
            let lang = appLanguage
            copyKeyToHostAndTrust(
                hostId: resolvedId,
                url: cleanUrl,
                jumpHops: jumpHops,
                sshPassword: sshPassword,
                sshPrivateKeyPem: cleanPem,
                sshKeyPassphrase: sshKeyPassphrase
            ) { [weak self] res in
                guard let self else { return }
                switch res {
                case .success(let count):
                    self.showToast(L10n.fmt("host_form.key_trusted", lang: lang, count))
                    if let hid = resolvedId {
                        self.reconnectHost(hid)
                    }
                case .failure(let err):
                    self.showToast(err.localizedDescription)
                }
            }
        }
    }

    func removeHost(_ hostId: String) {
        let removedHost = workspace.hosts.first { $0.id == hostId }
        let removedJump = removedHost.flatMap { $0.jumpHops.isEmpty ? $0.jumpHost : $0.jumpHops.map(\.host).joined(separator: ",") }
        let removedKey = removedHost.map { SyncedHostRecord.makeKey(url: $0.url, backend: $0.backend, jumpHost: removedJump) }
        let hasOtherCopyWithSameKey = removedKey.map { rk in
            workspace.hosts.contains { h in
                guard h.id != hostId else { return false }
                let hj = h.jumpHops.isEmpty ? h.jumpHost : h.jumpHops.map(\.host).joined(separator: ",")
                return SyncedHostRecord.makeKey(url: h.url, backend: h.backend, jumpHost: hj) == rk
            }
        } ?? false

        KeychainStore.shared.deleteKey(hostId: hostId, url: hasOtherCopyWithSameKey ? nil : removedHost?.url)
        hydratedHosts.remove(hostId)
        if editingHost?.id == hostId {
            editingHost = nil
            hostDialogOpen = false
        }
        if selectedHostId == hostId {
            selectedHostId = nil
            selectedSessionId = nil
            selectedWindowId = nil
            focusedBlockId = nil
        }
        compactNavPath.removeAll { $0.hostId == hostId }
        _ = RettyBridge.shared.dispatch(["type": "remove_host", "host_id": hostId])

        if let removedHost, let removedKey, !hasOtherCopyWithSameKey {
            ICloudSyncManager.shared.recordLocalHostDeletion(key: removedKey)
            if iCloudSyncEnabled && !isApplyingCloudSync {
                ICloudSyncManager.shared.upsertCloudHost(
                    label: removedHost.label,
                    url: removedHost.url,
                    backend: removedHost.backend,
                    jumpHost: removedHost.jumpHost,
                    jumpHops: removedHost.jumpHops.map(\.host),
                    deleted: true
                )
                lastICloudSync = Date()
            }
        }
        refreshWorkspace()
    }

    func reconnectHost(_ hostId: String) {
        resetHostDisconnectGrace(hostId: hostId)
        _ = RettyBridge.shared.dispatch(["type": "reconnect", "host_id": hostId])
    }

    private func updateHostDisconnectTimers(hosts: [HostState]) {
        let currentIds = Set(hosts.map(\.id))
        for staleId in hostTimeoutWorkItems.keys where !currentIds.contains(staleId) {
            hostTimeoutWorkItems[staleId]?.cancel()
            hostTimeoutWorkItems.removeValue(forKey: staleId)
            hostDisconnectedSince.removeValue(forKey: staleId)
            hostErrorTimedOut.remove(staleId)
            pendingInstallGuideHostIds.remove(staleId)
        }

        let now = Date()
        for host in hosts {
            if host.status == "online" {
                hostTimeoutWorkItems[host.id]?.cancel()
                hostTimeoutWorkItems.removeValue(forKey: host.id)
                hostDisconnectedSince.removeValue(forKey: host.id)
                pendingInstallGuideHostIds.remove(host.id)
                if installGuideHost?.id == host.id {
                    installGuideHost = nil
                }
                if hostErrorTimedOut.contains(host.id) {
                    hostErrorTimedOut.remove(host.id)
                }
            } else {
                if host.missingServer {
                    hostTimeoutWorkItems[host.id]?.cancel()
                    hostTimeoutWorkItems.removeValue(forKey: host.id)
                    if !hostErrorTimedOut.contains(host.id) {
                        hostErrorTimedOut.insert(host.id)
                    }
                    if pendingInstallGuideHostIds.remove(host.id) != nil {
                        installGuideHost = host
                    }
                } else if hostDisconnectedSince[host.id] == nil {
                    hostDisconnectedSince[host.id] = now
                    scheduleHostErrorTimeout(hostId: host.id)
                }
            }
        }
    }

    private func resetHostDisconnectGrace(hostId: String) {
        hostTimeoutWorkItems[hostId]?.cancel()
        hostTimeoutWorkItems.removeValue(forKey: hostId)
        hostDisconnectedSince[hostId] = Date()
        hostErrorTimedOut.remove(hostId)
        scheduleHostErrorTimeout(hostId: hostId)
    }

    private func scheduleHostErrorTimeout(hostId: String) {
        hostTimeoutWorkItems[hostId]?.cancel()
        let item = DispatchWorkItem { [weak self] in
            guard let self else { return }
            if let host = self.workspace.hosts.first(where: { $0.id == hostId }), host.status != "online" {
                withAnimation(.easeInOut(duration: 0.25)) {
                    _ = self.hostErrorTimedOut.insert(hostId)
                }
            }
        }
        hostTimeoutWorkItems[hostId] = item
        DispatchQueue.main.asyncAfter(deadline: .now() + disconnectGraceSeconds, execute: item)
    }

    func newSession(hostId: String) {
        _ = RettyBridge.shared.dispatch(["type": "new_session", "host_id": hostId])
    }

    func closeSession(hostId: String, sessionId: String) {
        _ = RettyBridge.shared.dispatch(["type": "close_session", "host_id": hostId, "session_id": sessionId])
    }

    func newTab(hostId: String, sessionId: String, anchorBlockId: String?) {
        var payload: [String: Any] = ["type": "new_window", "host_id": hostId, "session_id": sessionId]
        if let anchorBlockId { payload["anchor_block_id"] = anchorBlockId }
        _ = RettyBridge.shared.dispatch(payload)
    }

    func newFloatingPane(hostId: String, sessionId: String, windowId: String?, anchorBlockId: String?) {
        var payload: [String: Any] = ["type": "new_floating_pane", "host_id": hostId, "session_id": sessionId]
        if let windowId { payload["window_id"] = windowId }
        if let anchorBlockId { payload["anchor_block_id"] = anchorBlockId }
        _ = RettyBridge.shared.dispatch(payload)
    }

    func floatPane(hostId: String, sessionId: String, windowId: String, blockId: String) {
        _ = RettyBridge.shared.dispatch([
            "type": "float_block",
            "host_id": hostId,
            "session_id": sessionId,
            "window_id": windowId,
            "block_id": blockId,
        ])
    }

    func moveWindow(hostId: String, sessionId: String, windowId: String, beforeWindowId: String?) {
        var payload: [String: Any] = [
            "type": "move_window",
            "host_id": hostId,
            "session_id": sessionId,
            "window_id": windowId,
        ]
        if let beforeWindowId {
            payload["before_window_id"] = beforeWindowId
        }
        _ = RettyBridge.shared.dispatch(payload)
    }

    func moveBlock(
        hostId: String,
        sessionId: String,
        blockId: String,
        anchorBlockId: String,
        direction: String,
        side: String
    ) {
        _ = RettyBridge.shared.dispatch([
            "type": "move_block",
            "host_id": hostId,
            "session_id": sessionId,
            "block_id": blockId,
            "anchor_block_id": anchorBlockId,
            "direction": direction,
            "side": side,
        ])
    }

    func swapBlocks(hostId: String, sessionId: String, blockId: String, otherBlockId: String) {
        _ = RettyBridge.shared.dispatch([
            "type": "swap_blocks",
            "host_id": hostId,
            "session_id": sessionId,
            "block_id": blockId,
            "other_block_id": otherBlockId,
        ])
    }

    func unfloatPane(hostId: String, sessionId: String, blockId: String, targetBlockId: String?) {
        var payload: [String: Any] = [
            "type": "unfloat_block",
            "host_id": hostId,
            "session_id": sessionId,
            "block_id": blockId,
        ]
        if let targetBlockId { payload["anchor_tiled_block_id"] = targetBlockId }
        _ = RettyBridge.shared.dispatch(payload)
    }

    func closeWindow(hostId: String, sessionId: String, windowId: String) {
        _ = RettyBridge.shared.dispatch([
            "type": "close_window",
            "host_id": hostId,
            "session_id": sessionId,
            "window_id": windowId,
        ])
    }

    func splitPane(hostId: String, sessionId: String, blockId: String, direction: String) {
        _ = RettyBridge.shared.dispatch([
            "type": "split_block",
            "host_id": hostId,
            "session_id": sessionId,
            "anchor_block_id": blockId,
            "direction": direction,
        ])
    }

    func closePane(hostId: String, sessionId: String, blockId: String) {
        _ = RettyBridge.shared.dispatch([
            "type": "close_block",
            "host_id": hostId,
            "session_id": sessionId,
            "block_id": blockId,
        ])
    }

    func zoomPane(hostId: String, sessionId: String, blockId: String) {
        _ = RettyBridge.shared.dispatch([
            "type": "zoom_block",
            "host_id": hostId,
            "session_id": sessionId,
            "block_id": blockId,
        ])
    }

    func clearPane(hostId: String, sessionId: String, blockId: String) {
        _ = RettyBridge.shared.dispatch([
            "type": "clear_block",
            "host_id": hostId,
            "session_id": sessionId,
            "block_id": blockId,
        ])
    }

    func resizeSplitRatio(
        hostId: String,
        sessionId: String,
        direction: String,
        beforeBlockId: String,
        afterBlockId: String,
        ratio: Double
    ) {
        _ = RettyBridge.shared.dispatch([
            "type": "resize_pane",
            "host_id": hostId,
            "session_id": sessionId,
            "direction": direction,
            "before_block_id": beforeBlockId,
            "after_block_id": afterBlockId,
            "ratio": ratio,
        ])
    }

    func submitRename(_ target: RenameTarget, newLabel: String) {
        let trimmed = newLabel.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        switch target {
        case .session(let h, let s, _):
            _ = RettyBridge.shared.dispatch(["type": "rename_session", "host_id": h, "session_id": s, "label": trimmed])
        case .window(let h, let s, let w, _):
            _ = RettyBridge.shared.dispatch(["type": "rename_window", "host_id": h, "session_id": s, "window_id": w, "label": trimmed])
        case .block(let h, let s, let b, _):
            _ = RettyBridge.shared.dispatch(["type": "rename_block", "host_id": h, "session_id": s, "block_id": b, "label": trimmed])
        }
        renameTarget = nil
    }

    // MARK: - Appearance, Search, Lifecycle
    static func currentSystemDark() -> Bool {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        if let active = scenes.first(where: { $0.activationState == .foregroundActive }) ?? scenes.first {
            let style = active.windows.first(where: { $0.isKeyWindow })?.traitCollection.userInterfaceStyle
                ?? active.traitCollection.userInterfaceStyle
            if style != .unspecified {
                return style == .dark
            }
        }
        return UIScreen.main.traitCollection.userInterfaceStyle == .dark
    }

    func setAppearance(_ mode: String, lightTheme: String, darkTheme: String) {
        if mode == "auto" {
            systemDark = Self.currentSystemDark()
        }
        _ = RettyBridge.shared.dispatch([
            "type": "set_appearance",
            "appearance": mode,
            "light_theme": lightTheme,
            "dark_theme": darkTheme,
            "system_dark": systemDark,
        ])
        refreshWorkspace()
        pushPreferencesToICloudIfNeeded()
    }

    func setFontSize(_ size: Float) {
        UserDefaults.standard.set(size, forKey: fontSizeKey)
        _ = RettyBridge.shared.dispatch(["type": "set_font_size", "font_size": size])
        refreshWorkspace()
        pushPreferencesToICloudIfNeeded()
    }

    func updateSearchQuery(_ q: String) {
        searchQuery = q
        if let h = selectedHostId, let b = focusedBlockId {
            RettyBridge.shared.searchSet(hostId: h, blockId: b, query: q)
        }
    }

    func stepSearch(next: Bool) {
        if let h = selectedHostId, let b = focusedBlockId {
            RettyBridge.shared.searchStep(hostId: h, blockId: b, next: next)
        }
    }

    func toggleHostCollapsed(_ hostId: String) {
        if collapsedHosts.contains(hostId) {
            collapsedHosts.remove(hostId)
        } else {
            collapsedHosts.insert(hostId)
        }
    }

    func reconnectAllOnForeground() {
        for host in workspace.hosts {
            resetHostDisconnectGrace(hostId: host.id)
        }
        _ = RettyBridge.shared.dispatch(["type": "reconnect_all"])
        syncWithICloud()
    }

    func onNetworkPathChanged() {
        guard !workspace.hosts.isEmpty else { return }
        if isInBackground && backgroundTaskExpired {
            pendingNetworkReconnect = true
            return
        }
        for host in workspace.hosts {
            resetHostDisconnectGrace(hostId: host.id)
        }
        _ = RettyBridge.shared.dispatch(["type": "reconnect_all"])
        if !isInBackground {
            let now = Date()
            if lastNetworkToastAt == nil || now.timeIntervalSince(lastNetworkToastAt!) >= 15.0 {
                lastNetworkToastAt = now
                showToast(L10n.tr("network.reconnecting_toast", lang: appLanguage))
            }
        }
        if let h = selectedHostId, let s = selectedSessionId, let b = focusedBlockId {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.65) {
                RettyBridge.shared.ensureTerminal(hostId: h, sessionId: s, blockId: b)
            }
        }
    }

    func onForeground() {
        isInBackground = false
        endBackgroundKeepAliveTask()
        // Always re-sync system dark/light mode (including brief Control Center toggles where backgroundEnteredAt is nil).
        updateSystemDark(Self.currentSystemDark())
        AgentLiveActivityManager.shared.sync(
            hosts: workspace.hosts,
            enabled: liveActivitiesEnabled,
            allowedStates: liveActivityStates,
            isForeground: true
        )
        reconcileChatQueues(with: workspace)
        guard let entered = backgroundEnteredAt else {
            // Cold launch or brief Control Center / Face ID `.inactive -> .active` — never disrupt live sockets
            return
        }
        backgroundEnteredAt = nil
        let expired = backgroundTaskExpired
        backgroundTaskExpired = false
        let networkSwitched = pendingNetworkReconnect
        pendingNetworkReconnect = false

        syncWithICloud()

        let elapsed = Date().timeIntervalSince(entered)
        if expired || networkSwitched || elapsed >= 25 {
            // iOS suspended the process after the background grace window or route changed; cleanly rebuild sockets
            _ = RettyBridge.shared.dispatch(["type": "reconnect_all"])
        } else {
            // Returned while background keep-alive was still active: preserve healthy online connections
            // and only reconnect hosts that actually dropped.
            for host in workspace.hosts where host.status != "online" {
                reconnectHost(host.id)
            }
            if let h = selectedHostId, let s = selectedSessionId, let b = focusedBlockId {
                RettyBridge.shared.ensureTerminal(hostId: h, sessionId: s, blockId: b)
            }
        }
    }

    func onBackground() {
        isInBackground = true
        persistCurrentSelection()
        backgroundEnteredAt = Date()
        backgroundTaskExpired = false
        endBackgroundKeepAliveTask()
        backgroundTaskId = UIApplication.shared.beginBackgroundTask(withName: "RettyNetworkKeepAlive") { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                self.backgroundTaskExpired = true
                self.endBackgroundKeepAliveTask()
            }
        }
    }

    private func endBackgroundKeepAliveTask() {
        if backgroundTaskId != .invalid {
            UIApplication.shared.endBackgroundTask(backgroundTaskId)
            backgroundTaskId = .invalid
        }
    }

    // MARK: - Action Menu & iPad Keyboard Shortcuts (macOS Retty parity)
    func toggleActionMenu() {
        withAnimation(.easeOut(duration: 0.16)) {
            actionMenuOpen.toggle()
        }
    }

    func runAction(_ action: RettyAction) {
        let host = activeHost
        let sess = activeSession
        let win = activeWindow
        let fid = focusedBlockId

        switch action {
        case .openActionMenu:
            toggleActionMenu()
        case .newTab:
            if let h = host, let s = sess {
                newTab(hostId: h.id, sessionId: s.sessionId, anchorBlockId: fid)
            }
        case .newFloatingPane:
            if let h = host, let s = sess {
                newFloatingPane(hostId: h.id, sessionId: s.sessionId, windowId: win?.windowId, anchorBlockId: fid)
            }
        case .toggleFloatPane:
            toggleFloatFocusedPane()
        case .splitRight:
            if let h = host, let s = sess, let b = fid {
                splitPane(hostId: h.id, sessionId: s.sessionId, blockId: b, direction: "horizontal")
            }
        case .splitDown:
            if let h = host, let s = sess, let b = fid {
                splitPane(hostId: h.id, sessionId: s.sessionId, blockId: b, direction: "vertical")
            }
        case .zoomPane:
            if let h = host, let s = sess, let b = fid {
                zoomPane(hostId: h.id, sessionId: s.sessionId, blockId: b)
            }
        case .findInTerminal:
            searchOpen.toggle()
            if !searchOpen { updateSearchQuery("") }
        case .copyCurrentPath:
            copyCurrentPath()
        case .clearTerminal:
            if let h = host, let s = sess, let b = fid {
                clearPane(hostId: h.id, sessionId: s.sessionId, blockId: b)
            }
        case .closePane:
            if let h = host, let s = sess, let b = fid {
                closePane(hostId: h.id, sessionId: s.sessionId, blockId: b)
            }
        case .closeTab:
            if let h = host, let s = sess, let w = win {
                closeWindow(hostId: h.id, sessionId: s.sessionId, windowId: w.windowId)
            }
        case .nextPane:
            cyclePane(next: true)
        case .prevPane:
            cyclePane(next: false)
        case .nextTab:
            cycleTab(next: true)
        case .prevTab:
            cycleTab(next: false)
        case .newSession:
            if let h = host {
                newSession(hostId: h.id)
            }
        case .renameSession:
            if let h = host, let s = sess {
                renameTarget = .session(hostId: h.id, sessionId: s.sessionId, current: s.label)
            }
        case .renameTab:
            if let h = host, let s = sess, let w = win {
                renameTarget = .window(hostId: h.id, sessionId: s.sessionId, windowId: w.windowId, current: w.label ?? "")
            }
        case .renamePane:
            if let h = host, let s = sess, let b = fid {
                let current = h.blocks[b]?.title ?? ""
                renameTarget = .block(hostId: h.id, sessionId: s.sessionId, blockId: b, current: current)
            }
        case .addHost:
            openAddHostDialog()
        case .reconnectAll:
            reconnectAllOnForeground()
        case .showWaiting:
            waitingSheetOpen.toggle()
        case .toggleSidebar:
            withAnimation(.easeOut(duration: 0.18)) {
                sidebarVisibleOnTablet.toggle()
            }
        case .fontIncrease:
            stepFontSize(1)
        case .fontDecrease:
            stepFontSize(-1)
        case .fontReset:
            setFontSize(13)
        case .openSettings:
            settingsSheetOpen = true
        }
    }

    func toggleFloatFocusedPane() {
        guard let h = activeHost, let s = activeSession, let w = activeWindow, let b = focusedBlockId else { return }
        let isFloating = w.layers.contains { $0.kind == "floating" && $0.blocks.contains { $0.blockId == b } }
        let anchorTiled = w.layers.first { $0.kind != "floating" }?.blocks.first?.blockId
        if isFloating {
            unfloatPane(hostId: h.id, sessionId: s.sessionId, blockId: b, targetBlockId: anchorTiled)
        } else {
            floatPane(hostId: h.id, sessionId: s.sessionId, windowId: w.windowId, blockId: b)
        }
    }

    func copyCurrentPath() {
        guard let h = activeHost, let b = focusedBlockId, let meta = h.blocks[b] else { return }
        if let raw = meta.rawPwd, !raw.isEmpty {
            UIPasteboard.general.string = raw
        } else if let pwd = meta.pwd, !pwd.isEmpty {
            UIPasteboard.general.string = pwd
        }
    }

    func cyclePane(next: Bool) {
        guard let s = activeSession else { return }
        let panes = s.orderedPanes
        guard panes.count > 1 else { return }
        let idx = panes.firstIndex { $0.blockId == focusedBlockId } ?? 0
        let targetIdx = next ? (idx + 1) % panes.count : (idx - 1 + panes.count) % panes.count
        let target = panes[targetIdx]
        focusPane(hostId: target.hostId, sessionId: target.sessionId, windowId: target.windowId, blockId: target.blockId)
    }

    func cycleTab(next: Bool) {
        guard let h = activeHost, let s = activeSession, s.windows.count > 1 else { return }
        let idx = s.windows.firstIndex { $0.windowId == activeWindow?.windowId } ?? 0
        let targetIdx = next ? (idx + 1) % s.windows.count : (idx - 1 + s.windows.count) % s.windows.count
        selectWindow(hostId: h.id, sessionId: s.sessionId, windowId: s.windows[targetIdx].windowId)
    }

    func selectTabNumber(_ oneBasedIndex: Int) {
        guard let h = activeHost, let s = activeSession, !s.windows.isEmpty else { return }
        let idx = oneBasedIndex == 9 ? (s.windows.count - 1) : (oneBasedIndex - 1)
        guard s.windows.indices.contains(idx) else { return }
        selectWindow(hostId: h.id, sessionId: s.sessionId, windowId: s.windows[idx].windowId)
    }

    func stepFontSize(_ delta: Float) {
        let next = min(max(workspace.fontSize + delta, 9), 24)
        setFontSize(next)
    }

    // MARK: - Customizable Multi-Shortcuts (macOS Retty parity)
    func shortcuts(for action: RettyAction) -> [ShortcutBinding] {
        if let raw = customShortcuts[action.rawValue] {
            return ShortcutBinding.parseList(raw)
        }
        return action.defaultShortcuts
    }

    func shortcut(for action: RettyAction) -> ShortcutBinding? {
        shortcuts(for: action).first
    }

    func setShortcut(_ binding: ShortcutBinding, for action: RettyAction, replacingIndex: Int? = nil) {
        var next = customShortcuts

        // Remove this exact binding from any other action (preserving other actions' remaining bindings)
        for other in RettyAction.allCases where other != action {
            let currentOther = shortcuts(for: other)
            if currentOther.contains(binding) {
                let filtered = currentOther.filter { $0 != binding }
                if filtered == other.defaultShortcuts {
                    next.removeValue(forKey: other.rawValue)
                } else {
                    next[other.rawValue] = ShortcutBinding.serializeList(filtered)
                }
            }
        }

        // Insert or replace within the target action
        var updated = shortcuts(for: action)
        if let idx = replacingIndex, updated.indices.contains(idx) {
            updated[idx] = binding
        } else {
            updated.append(binding)
        }
        // Deduplicate while preserving order
        var seen = Set<ShortcutBinding>()
        updated = updated.filter { seen.insert($0).inserted }

        if updated == action.defaultShortcuts {
            next.removeValue(forKey: action.rawValue)
        } else {
            next[action.rawValue] = ShortcutBinding.serializeList(updated)
        }
        customShortcuts = next
    }

    func removeShortcut(at index: Int, for action: RettyAction) {
        var updated = shortcuts(for: action)
        guard updated.indices.contains(index) else { return }
        updated.remove(at: index)
        var next = customShortcuts
        if updated == action.defaultShortcuts {
            next.removeValue(forKey: action.rawValue)
        } else {
            next[action.rawValue] = ShortcutBinding.serializeList(updated)
        }
        customShortcuts = next
    }

    func clearShortcuts(for action: RettyAction) {
        var next = customShortcuts
        if action.defaultShortcuts.isEmpty {
            next.removeValue(forKey: action.rawValue)
        } else {
            next[action.rawValue] = ""
        }
        customShortcuts = next
    }

    func resetShortcuts(for action: RettyAction) {
        var next = customShortcuts
        next.removeValue(forKey: action.rawValue)
        customShortcuts = next
    }

    func resetAllShortcuts() {
        customShortcuts = [:]
    }

    func refreshActiveShortcutRegistry() {
        var all = Set<ShortcutBinding>()
        for action in RettyAction.allCases {
            for sc in shortcuts(for: action) {
                all.insert(sc)
            }
        }
        ActiveShortcutRegistry.shared.update(all)
    }

    // MARK: - Terminal Link & Image Preview (Desktop Parity)
    nonisolated static func hasEllipsisPathSegment(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let noFrag = trimmed
            .split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false)
            .first.map(String.init) ?? trimmed
        let noQuery = noFrag
            .split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false)
            .first.map(String.init) ?? noFrag
        for seg in noQuery.split(whereSeparator: { $0 == "/" || $0 == "\\" }) {
            let decoded = (String(seg).removingPercentEncoding ?? String(seg))
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !decoded.isEmpty else { continue }
            if decoded.allSatisfy({ $0 == "…" })
                || (decoded.count >= 3 && decoded.allSatisfy({ $0 == "." || $0 == "…" }))
            {
                return true
            }
        }
        return false
    }

    nonisolated static func isValidHttpUrl(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let low = trimmed.lowercased()
        guard low.hasPrefix("https://") || low.hasPrefix("http://") else { return false }
        if hasEllipsisPathSegment(trimmed) {
            return false
        }
        guard let url = URL(string: trimmed), let host = url.host, !host.isEmpty else {
            return false
        }
        if host.hasPrefix(".") || host.hasSuffix(".") || host.contains("..") || host.contains("…") {
            return false
        }
        return host.unicodeScalars.allSatisfy { s in
            s.isASCII && (
                (s.value >= 0x30 && s.value <= 0x39) || // 0-9
                (s.value >= 0x41 && s.value <= 0x5A) || // A-Z
                (s.value >= 0x61 && s.value <= 0x7A) || // a-z
                s.value == 0x2D || // '-'
                s.value == 0x2E || // '.'
                s.value == 0x3A    // ':' (IPv6)
            )
        }
    }

    nonisolated static func extractHttpUrl(from raw: String) -> String? {
        var trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("<") && trimmed.hasSuffix(">") && trimmed.count >= 2 {
            trimmed = String(trimmed.dropFirst().dropLast()).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if isValidHttpUrl(trimmed) {
            return trimmed
        }
        let candidate: String = {
            if trimmed.lowercased().hasPrefix("file://") {
                if let url = URL(string: trimmed), url.isFileURL {
                    return url.path
                }
                var rest = String(trimmed.dropFirst("file://".count))
                if rest.lowercased().hasPrefix("localhost/") {
                    rest = String(rest.dropFirst("localhost".count))
                }
                return rest.removingPercentEncoding ?? rest
            }
            return trimmed
        }()
        let lower = candidate.lowercased()
        for needle in ["/https://", "/http://", "\\https://", "\\http://"] {
            if let range = lower.range(of: needle) {
                let start = candidate.index(after: range.lowerBound)
                let part = String(candidate[start...])
                if isValidHttpUrl(part) {
                    return part
                }
            }
        }
        return nil
    }

    func openTerminalLink(hostId: String, blockId: String, link: DetectedTerminalLink) {
        switch link.kind {
        case .url:
            let raw = link.target.trimmingCharacters(in: .whitespacesAndNewlines)
            let normalized = Self.extractHttpUrl(from: raw) ?? raw
            let low = normalized.lowercased()
            if (low.hasPrefix("http://") || low.hasPrefix("https://")) && !Self.isValidHttpUrl(normalized) {
                showToast(L10n.tr("preview.invalid_url", lang: appLanguage))
                return
            }
            let url = URL(string: normalized)
                ?? normalized.addingPercentEncoding(withAllowedCharacters: .urlFragmentAllowed).flatMap(URL.init(string:))
            guard let url else {
                showToast(L10n.tr("preview.invalid_url", lang: appLanguage))
                return
            }
            UIApplication.shared.open(url, options: [:]) { [weak self] ok in
                if !ok {
                    Task { @MainActor in
                        guard let self else { return }
                        self.showToast(L10n.tr("preview.open_failed", lang: self.appLanguage))
                    }
                }
            }

        case .imageUrl:
            let rawStr = link.target.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let urlStr = Self.extractHttpUrl(from: rawStr) else {
                showToast(L10n.tr("preview.invalid_url", lang: appLanguage))
                return
            }
            let title = Self.extractDisplayFilename(from: urlStr)
            let req = ImagePreviewState(
                source: .remoteUrl(urlString: urlStr),
                title: title,
                subtitle: urlStr,
                isLoading: true,
                image: nil,
                rawData: nil,
                errorMessage: nil
            )
            imagePreview = req
            loadRemoteUrlImage(requestId: req.id, urlString: urlStr)

        case .imagePath:
            let rawPath = link.target.trimmingCharacters(in: .whitespacesAndNewlines)
            if let unwrappedUrl = Self.extractHttpUrl(from: rawPath) {
                let title = Self.extractDisplayFilename(from: unwrappedUrl)
                let req = ImagePreviewState(
                    source: .remoteUrl(urlString: unwrappedUrl),
                    title: title,
                    subtitle: unwrappedUrl,
                    isLoading: true,
                    image: nil,
                    rawData: nil,
                    errorMessage: nil
                )
                imagePreview = req
                loadRemoteUrlImage(requestId: req.id, urlString: unwrappedUrl)
                return
            }
            let low = rawPath.lowercased()
            if low.hasPrefix("http://") || low.hasPrefix("https://") {
                showToast(L10n.tr("preview.invalid_url", lang: appLanguage))
                return
            }
            let title = Self.extractDisplayFilename(from: rawPath)
            let req = ImagePreviewState(
                source: .remoteFile(hostId: hostId, blockId: blockId, rawPath: rawPath),
                title: title,
                subtitle: rawPath,
                isLoading: true,
                image: nil,
                rawData: nil,
                errorMessage: nil
            )
            imagePreview = req
            loadRemoteFileImage(requestId: req.id, hostId: hostId, blockId: blockId, rawPath: rawPath)
        }
    }

    func openKittyImage(_ uiImage: UIImage, title: String) {
        let pngData = uiImage.pngData()
        imagePreview = ImagePreviewState(
            source: .inlineKitty(title: title),
            title: title,
            subtitle: "",
            isLoading: false,
            image: uiImage,
            rawData: pngData,
            errorMessage: nil
        )
    }

    func retryImagePreview() {
        guard var current = imagePreview else { return }
        current.isLoading = true
        current.errorMessage = nil
        current.image = nil
        imagePreview = current
        switch current.source {
        case .remoteUrl(let urlStr):
            loadRemoteUrlImage(requestId: current.id, urlString: urlStr)
        case .remoteFile(let hostId, let blockId, let rawPath):
            loadRemoteFileImage(requestId: current.id, hostId: hostId, blockId: blockId, rawPath: rawPath)
        case .inlineKitty:
            break
        }
    }

    private func loadRemoteUrlImage(requestId: UUID, urlString: String) {
        let parsedUrl = URL(string: urlString)
            ?? urlString.addingPercentEncoding(withAllowedCharacters: .urlFragmentAllowed).flatMap(URL.init(string:))
        guard let url = parsedUrl else {
            if imagePreview?.id == requestId {
                imagePreview?.isLoading = false
                imagePreview?.errorMessage = L10n.tr("preview.invalid_url", lang: appLanguage)
            }
            return
        }
        var request = URLRequest(url: url)
        request.timeoutInterval = 20
        URLSession.shared.dataTask(with: request) { [weak self] data, response, error in
            let maxBytes = 25 * 1024 * 1024
            var decoded: UIImage? = nil
            var errMsg: String? = nil
            if let error {
                if let urlErr = error as? URLError, urlErr.code == .timedOut {
                    errMsg = "Timed out while loading image"
                } else {
                    errMsg = error.localizedDescription
                }
            } else if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                errMsg = "HTTP \(http.statusCode)"
            } else if let data {
                if data.count > maxBytes {
                    errMsg = "Image exceeds 25 MB preview limit"
                } else if data.isEmpty {
                    errMsg = "Empty image response"
                } else if let img = UIImage(data: data) {
                    decoded = img
                } else {
                    errMsg = "Unsupported or corrupted image data"
                }
            } else {
                errMsg = "Empty image response"
            }
            Task { @MainActor [weak self] in
                guard let self, self.imagePreview?.id == requestId else { return }
                self.imagePreview?.isLoading = false
                self.imagePreview?.image = decoded
                self.imagePreview?.rawData = decoded != nil ? data : nil
                self.imagePreview?.errorMessage = errMsg.map { self.localizedImagePreviewError($0) }
            }
        }.resume()
    }

    private func loadRemoteFileImage(requestId: UUID, hostId: String, blockId: String, rawPath: String) {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let result = RettyBridge.shared.fetchRemoteImage(hostId: hostId, blockId: blockId, rawPath: rawPath)
            Task { @MainActor [weak self] in
                guard let self, self.imagePreview?.id == requestId else { return }
                self.imagePreview?.isLoading = false
                switch result {
                case .success(let res):
                    if res.data.isEmpty {
                        self.imagePreview?.subtitle = res.resolvedPath
                        self.imagePreview?.errorMessage = self.localizedImagePreviewError("Image file is empty")
                    } else if let img = UIImage(data: res.data) {
                        self.imagePreview?.title = res.filename.isEmpty ? Self.extractDisplayFilename(from: res.resolvedPath) : res.filename
                        self.imagePreview?.subtitle = res.resolvedPath
                        self.imagePreview?.image = img
                        self.imagePreview?.rawData = res.data
                        self.imagePreview?.errorMessage = nil
                    } else {
                        self.imagePreview?.subtitle = res.resolvedPath
                        self.imagePreview?.errorMessage = self.localizedImagePreviewError("Unsupported or corrupted image file")
                    }
                case .failure(let err):
                    self.imagePreview?.errorMessage = self.localizedImagePreviewError(err.localizedDescription)
                }
            }
        }
    }

    private func localizedImagePreviewError(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.contains("Local file not found") {
            return L10n.tr("preview.err.not_found_local", lang: appLanguage)
        }
        if trimmed.contains("Remote file not found") {
            return L10n.tr("preview.err.not_found_remote", lang: appLanguage)
        }
        if trimmed.contains("Permission denied") {
            return L10n.tr("preview.err.permission_denied", lang: appLanguage)
        }
        if trimmed.contains("Path is a directory") || trimmed.contains("not a regular file") {
            return L10n.tr("preview.err.not_regular_file", lang: appLanguage)
        }
        if trimmed.contains("exceeds 25 MB preview limit") {
            return L10n.tr("preview.err.too_large", lang: appLanguage)
        }
        if trimmed.contains("Image file is empty") || trimmed.contains("Empty image response") {
            return L10n.tr("preview.err.empty", lang: appLanguage)
        }
        if trimmed.contains("Unsupported or corrupted image") {
            return L10n.tr("preview.err.unsupported", lang: appLanguage)
        }
        if trimmed.contains("Host not found") || trimmed.contains("host is offline") {
            return L10n.tr("preview.err.host_offline", lang: appLanguage)
        }
        if trimmed.contains("Timed out") || trimmed.contains("timed out") {
            return L10n.tr("preview.err.timeout", lang: appLanguage)
        }
        if trimmed.contains("HTTP 404") {
            return L10n.tr("preview.err.http_404", lang: appLanguage)
        }
        if trimmed.contains("HTTP 403") {
            return L10n.tr("preview.err.http_403", lang: appLanguage)
        }
        if trimmed.contains("HTTP 401") {
            return L10n.tr("preview.err.http_401", lang: appLanguage)
        }
        return trimmed
    }

    private static func extractDisplayFilename(from pathOrUrl: String) -> String {
        let stripped = pathOrUrl
            .split(separator: "#", maxSplits: 1).first.map(String.init) ?? pathOrUrl
        let withoutQuery = stripped
            .split(separator: "?", maxSplits: 1).first.map(String.init) ?? stripped
        let last = withoutQuery.split(whereSeparator: { $0 == "/" || $0 == "\\" }).last.map(String.init)
        return (last?.isEmpty == false ? last! : "Image")
    }

    // MARK: - iCloud Sync (Hosts, Keychain Credentials & Preferences)
    private func buildSyncedPreferences(existingCloud: SyncedPreferences?, now: TimeInterval) -> SyncedPreferences {
        let isPad = !isCompactFormFactor
        let phoneFont = isPad ? existingCloud?.phoneFontSize : workspace.fontSize
        let tabletFont = isPad ? workspace.fontSize : existingCloud?.tabletFontSize
        let phoneVTabs = isPad ? existingCloud?.phoneVerticalTabs : verticalTabs
        let tabletVTabs = isPad ? verticalTabs : existingCloud?.tabletVerticalTabs
        return SyncedPreferences(
            appearance: workspace.appearance,
            lightTheme: workspace.lightTheme,
            darkTheme: workspace.darkTheme,
            fontSize: existingCloud?.fontSize ?? workspace.fontSize,
            phoneFontSize: phoneFont,
            tabletFontSize: tabletFont,
            smoothScrolling: smoothScrolling,
            copyOnSelect: copyOnSelect,
            terminalInputField: terminalInputField,
            agentNotifications: agentNotifications,
            liveActivitiesEnabled: liveActivitiesEnabled,
            liveActivityStates: liveActivityStates.map(\.rawValue).sorted(),
            fitWidthOnPhone: fitWidthOnPhone,
            paneIconCutout: paneIconCutout,
            verticalTabs: existingCloud?.verticalTabs ?? verticalTabs,
            phoneVerticalTabs: phoneVTabs,
            tabletVerticalTabs: tabletVTabs,
            workingIconEffect: workingIconEffect.rawValue,
            appLanguage: appLanguage.rawValue,
            customShortcuts: customShortcuts,
            updatedAt: now
        )
    }

    func pushPreferencesToICloudIfNeeded() {
        guard iCloudSyncEnabled, !isApplyingCloudSync else { return }
        let existing = ICloudSyncManager.shared.loadCloudPreferences()
        let prefs = buildSyncedPreferences(existingCloud: existing, now: Date().timeIntervalSince1970)
        ICloudSyncManager.shared.saveCloudPreferences(prefs)
        lastICloudSync = Date()
    }

    func syncWithICloud() {
        guard iCloudSyncEnabled, !isApplyingCloudSync else { return }
        isApplyingCloudSync = true
        defer { isApplyingCloudSync = false }

        // Always pull fresh workspace state first so `localByKey` never lags behind a recent
        // add_host / remove_host dispatch.
        refreshWorkspace()
        _ = ICloudSyncManager.shared.synchronize()

        // 1. Merge Hosts
        var cloudHosts = ICloudSyncManager.shared.loadCloudHosts()
        var cloudMutated = false
        var localByKey: [String: HostState] = [:]
        for h in workspace.hosts {
            let hj = h.jumpHops.isEmpty ? h.jumpHost : h.jumpHops.map(\.host).joined(separator: ",")
            let k = SyncedHostRecord.makeKey(url: h.url, backend: h.backend, jumpHost: hj)
            if localByKey[k] == nil {
                localByKey[k] = h
            }
        }

        // Push any local hosts that don't yet exist in iCloud
        let now = Date().timeIntervalSince1970
        for (k, h) in localByKey where cloudHosts[k] == nil {
            let hops = h.jumpHops.map(\.host)
            cloudHosts[k] = SyncedHostRecord(
                key: k,
                label: h.label,
                url: h.url,
                backupUrl: h.backupUrl,
                backend: h.backend,
                jumpHost: h.jumpHost,
                jumpHops: hops.isEmpty ? nil : hops,
                updatedAt: now,
                deleted: false
            )
            ICloudSyncManager.shared.recordLocalHostChange(key: k, at: now)
            // Mirror any existing local PEM key into iCloud Keychain by URL
            if let pem = KeychainStore.shared.getKeyPem(hostId: h.id, url: h.url), !pem.isEmpty {
                let pass = KeychainStore.shared.getPassphrase(hostId: h.id, url: h.url) ?? ""
                KeychainStore.shared.saveKey(hostId: h.id, url: h.url, pem: pem, passphrase: pass, syncToICloud: true)
            }
            cloudMutated = true
        }
        if cloudMutated {
            ICloudSyncManager.shared.saveCloudHosts(cloudHosts)
        }

        // Apply remote host additions / updates / removals
        var workspaceChanged = false
        for rec in cloudHosts.values {
            let localTs = ICloudSyncManager.shared.localHostTimestamp(for: rec.key)
            let localDeletedTs = ICloudSyncManager.shared.localHostDeletionTimestamp(for: rec.key)
            let existing = localByKey[rec.key]
            let recHopHosts: [String] = {
                if let h = rec.jumpHops, !h.isEmpty { return h }
                if let jh = rec.jumpHost, !jh.isEmpty {
                    return jh.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
                }
                return []
            }()
            let recJumpHopsPayload: [[String: Any]] = recHopHosts.map { hop in
                var d: [String: Any] = ["host": hop]
                if let jpw = KeychainStore.shared.getJumpPassword(url: rec.url, hopHost: hop), !jpw.isEmpty {
                    d["password"] = jpw
                }
                return d
            }

            if rec.deleted {
                if let existing, rec.updatedAt > localTs {
                    _ = RettyBridge.shared.dispatch(["type": "remove_host", "host_id": existing.id])
                    ICloudSyncManager.shared.recordLocalHostDeletion(key: rec.key, at: rec.updatedAt)
                    workspaceChanged = true
                }
            } else if let existing {
                if rec.updatedAt > localTs && (existing.label != rec.label || existing.backupUrl != rec.backupUrl || existing.jumpHost != rec.jumpHost || existing.jumpHops.map(\.host) != recHopHosts) {
                    var payload: [String: Any] = [
                        "type": "update_host",
                        "host_id": existing.id,
                        "label": rec.label,
                        "url": rec.url,
                        "backend": rec.backend,
                        "jump_hops": recJumpHopsPayload,
                    ]
                    if let bu = rec.backupUrl, !bu.isEmpty { payload["backup_url"] = bu }
                    if let jh = rec.jumpHost, !jh.isEmpty { payload["jump_host"] = jh }
                    _ = RettyBridge.shared.dispatch(payload)
                    ICloudSyncManager.shared.recordLocalHostChange(key: rec.key, at: rec.updatedAt)
                    workspaceChanged = true
                }
            } else {
                // Never resurrect a host that was deleted locally more recently than this cloud record;
                // instead re-assert our tombstone so stale cloud copies from other devices stay deleted.
                if localDeletedTs >= rec.updatedAt || localTs >= rec.updatedAt {
                    let tombstoneTs = max(now, max(localDeletedTs, localTs))
                    cloudHosts[rec.key] = SyncedHostRecord(
                        key: rec.key,
                        label: rec.label,
                        url: rec.url,
                        backend: rec.backend,
                        jumpHost: rec.jumpHost,
                        jumpHops: rec.jumpHops,
                        updatedAt: tombstoneTs,
                        deleted: true
                    )
                    ICloudSyncManager.shared.recordLocalHostDeletion(key: rec.key, at: tombstoneTs)
                    cloudMutated = true
                    continue
                }
                var payload: [String: Any] = [
                    "type": "add_host",
                    "label": rec.label,
                    "url": rec.url,
                    "backend": rec.backend,
                    "jump_hops": recJumpHopsPayload,
                ]
                if let bu = rec.backupUrl, !bu.isEmpty { payload["backup_url"] = bu }
                if let jh = rec.jumpHost, !jh.isEmpty { payload["jump_host"] = jh }
                if let pw = KeychainStore.shared.getPassword(url: rec.url), !pw.isEmpty {
                    payload["ssh_password"] = pw
                }
                if let pem = KeychainStore.shared.getKeyPem(hostId: "", url: rec.url), !pem.isEmpty {
                    payload["ssh_private_key"] = pem
                    if let pass = KeychainStore.shared.getPassphrase(hostId: "", url: rec.url), !pass.isEmpty {
                        payload["ssh_key_passphrase"] = pass
                    }
                }
                _ = RettyBridge.shared.dispatch(payload)
                ICloudSyncManager.shared.recordLocalHostChange(key: rec.key, at: rec.updatedAt)
                ICloudSyncManager.shared.clearLocalHostDeletion(key: rec.key)
                workspaceChanged = true
            }
        }
        if cloudMutated {
            ICloudSyncManager.shared.saveCloudHosts(cloudHosts)
        }

        // 2. Merge Preferences (phone_* and tablet_* fontSize & verticalTabs remain independent across iPhone & iPad)
        let isPad = !isCompactFormFactor
        if let cp = ICloudSyncManager.shared.loadCloudPreferences() {
            let cloudFormFactorVTabs = isPad ? cp.tabletVerticalTabs : cp.phoneVerticalTabs
            let cloudFormFactorFont = isPad ? cp.tabletFontSize : cp.phoneFontSize

            if cp.updatedAt > ICloudSyncManager.shared.localPrefsUpdatedAt + 0.5 {
                ICloudSyncManager.shared.localPrefsUpdatedAt = cp.updatedAt
                smoothScrolling = cp.smoothScrolling
                if let cos = cp.copyOnSelect {
                    copyOnSelect = cos
                }
                if let tif = cp.terminalInputField {
                    terminalInputField = tif
                }
                if let an = cp.agentNotifications {
                    agentNotifications = an
                }
                if let la = cp.liveActivitiesEnabled {
                    liveActivitiesEnabled = la
                }
                if let las = cp.liveActivityStates {
                    liveActivityStates = Set(las.compactMap(LiveActivityStatus.init(rawValue:)))
                }
                fitWidthOnPhone = cp.fitWidthOnPhone
                paneIconCutout = cp.paneIconCutout
                if let vt = cloudFormFactorVTabs {
                    verticalTabs = vt
                }
                if let eff = WorkingIconEffect(rawValue: cp.workingIconEffect) {
                    workingIconEffect = eff
                }
                if let lang = AppLanguage(rawValue: cp.appLanguage) {
                    appLanguage = lang
                }
                customShortcuts = cp.customShortcuts
                if workspace.appearance != cp.appearance
                    || workspace.lightTheme != cp.lightTheme
                    || workspace.darkTheme != cp.darkTheme {
                    _ = RettyBridge.shared.dispatch([
                        "type": "set_appearance",
                        "appearance": cp.appearance,
                        "light_theme": cp.lightTheme,
                        "dark_theme": cp.darkTheme,
                        "system_dark": systemDark,
                    ])
                    workspaceChanged = true
                }
                if let targetFont = cloudFormFactorFont, abs(workspace.fontSize - targetFont) > 0.25 {
                    UserDefaults.standard.set(targetFont, forKey: fontSizeKey)
                    _ = RettyBridge.shared.dispatch(["type": "set_font_size", "font_size": targetFont])
                    workspaceChanged = true
                }
            }

            // Backfill this device's prefixed fields if iCloud only has legacy/other-device values
            if cloudFormFactorVTabs == nil || cloudFormFactorFont == nil {
                let merged = buildSyncedPreferences(existingCloud: cp, now: max(now, cp.updatedAt))
                ICloudSyncManager.shared.saveCloudPreferences(merged)
            }
        } else {
            let initialPrefs = buildSyncedPreferences(existingCloud: nil, now: now)
            ICloudSyncManager.shared.saveCloudPreferences(initialPrefs)
        }

        if workspaceChanged {
            refreshWorkspace()
        }
        lastICloudSync = Date()
    }
}
