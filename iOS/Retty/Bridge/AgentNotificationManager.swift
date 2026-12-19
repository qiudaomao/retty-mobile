import Foundation
import UserNotifications

/// Local notification manager for AI Agent `blocked` / `done` / `error` transitions on iOS.
/// Handles foreground banner presentation for non-focused panes and tap-to-jump deep linking.
final class AgentNotificationManager: NSObject, UNUserNotificationCenterDelegate {
    static let shared = AgentNotificationManager()

    var onJumpToPane: ((_ hostId: String, _ sessionId: String, _ windowId: String, _ blockId: String) -> Void)?

    private var didInstallDelegate = false
    private var didRequestOnce = false

    private override init() {
        super.init()
    }

    func installDelegate() {
        guard !didInstallDelegate else { return }
        didInstallDelegate = true
        UNUserNotificationCenter.current().delegate = self
    }

    func requestAuthorizationIfNeeded(forcePrompt: Bool = false) {
        installDelegate()
        if !forcePrompt && didRequestOnce { return }
        didRequestOnce = true
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { settings in
            guard settings.authorizationStatus == .notDetermined else { return }
            center.requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
        }
    }

    func postAgentNotification(
        hostId: String,
        sessionId: String,
        windowId: String,
        blockId: String,
        agentName: String,
        state: String,
        sessionLabel: String,
        paneTitle: String,
        statusTitle: String?,
        statusMsg: String?,
        lang: AppLanguage
    ) {
        installDelegate()
        let center = UNUserNotificationCenter.current()
        center.getNotificationSettings { settings in
            let allowed = settings.authorizationStatus == .authorized
                || settings.authorizationStatus == .provisional
                || settings.authorizationStatus == .ephemeral
            guard allowed else { return }

            let titleKey: String
            switch state {
            case "blocked": titleKey = "notify.agent_blocked_title"
            case "error": titleKey = "notify.agent_error_title"
            default: titleKey = "notify.agent_done_title"
            }

            let content = UNMutableNotificationContent()
            content.title = L10n.fmt(titleKey, lang: lang, agentName)
            let subtitlePart = (statusTitle?.isEmpty == false) ? statusTitle! : paneTitle
            if !sessionLabel.isEmpty {
                content.subtitle = "\(sessionLabel) · \(subtitlePart)"
            } else {
                content.subtitle = subtitlePart
            }
            if let msg = statusMsg, !msg.isEmpty {
                content.body = msg
            } else {
                content.body = content.subtitle
                content.subtitle = ""
            }
            content.sound = .default
            content.threadIdentifier = "retty-agent-\(hostId)-\(sessionId)"
            content.userInfo = [
                "host_id": hostId,
                "session_id": sessionId,
                "window_id": windowId,
                "block_id": blockId,
            ]
            if #available(iOS 15.0, *) {
                content.interruptionLevel = (state == "blocked") ? .timeSensitive : .active
            }

            let id = Self.identifier(hostId: hostId, blockId: blockId)
            let req = UNNotificationRequest(identifier: id, content: content, trigger: nil)
            center.add(req, withCompletionHandler: nil)
        }
    }

    func clearForPane(hostId: String, blockId: String) {
        let id = Self.identifier(hostId: hostId, blockId: blockId)
        let center = UNUserNotificationCenter.current()
        center.removeDeliveredNotifications(withIdentifiers: [id])
        center.removePendingNotificationRequests(withIdentifiers: [id])
    }

    private static func identifier(hostId: String, blockId: String) -> String {
        "retty-agent-\(hostId)-\(blockId)"
    }

    // MARK: - UNUserNotificationCenterDelegate

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound, .list])
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let info = response.notification.request.content.userInfo
        if let hostId = info["host_id"] as? String,
           let sessionId = info["session_id"] as? String,
           let windowId = info["window_id"] as? String,
           let blockId = info["block_id"] as? String {
            DispatchQueue.main.async { [weak self] in
                self?.onJumpToPane?(hostId, sessionId, windowId, blockId)
            }
        }
        completionHandler()
    }
}
