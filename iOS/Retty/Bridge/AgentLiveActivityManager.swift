import Foundation
import UIKit
#if canImport(ActivityKit)
import ActivityKit
#endif

enum LiveActivityStatus: String, CaseIterable, Identifiable, Codable, Hashable {
    case working
    case blocked
    case error
    case done

    var id: String { rawValue }

    static let defaultSelection: Set<LiveActivityStatus> = [.working, .blocked, .error, .done]

    var icon: String {
        switch self {
        case .working: return "sparkles"
        case .blocked: return "exclamationmark.triangle.fill"
        case .error: return "xmark.octagon.fill"
        case .done: return "checkmark.circle.fill"
        }
    }

    func label(lang: AppLanguage) -> String {
        switch self {
        case .working: return L10n.tr("settings.live_activities_state_working", lang: lang)
        case .blocked: return L10n.tr("settings.live_activities_state_blocked", lang: lang)
        case .error: return L10n.tr("settings.live_activities_state_error", lang: lang)
        case .done: return L10n.tr("settings.live_activities_state_done", lang: lang)
        }
    }
}

/// Synchronizes Retty's active/blocked/finished AI agents to an iOS Live Activity
/// (Dynamic Island & Lock Screen banner) on iOS 16.2+.
@MainActor
final class AgentLiveActivityManager {
    static let shared = AgentLiveActivityManager()

    #if canImport(ActivityKit)
    private var lastStateHash: Int?
    private var shownDoneBlockIds: Set<String> = []
    private var doneAutoEndTask: Task<Void, Never>?
    #endif

    private init() {}

    func resetDoneTracking() {
        #if canImport(ActivityKit)
        shownDoneBlockIds.removeAll()
        #endif
    }

    func sync(
        hosts: [HostState],
        enabled: Bool,
        allowedStates: Set<LiveActivityStatus> = LiveActivityStatus.defaultSelection,
        isForeground: Bool
    ) {
        #if canImport(ActivityKit)
        guard #available(iOS 16.2, *) else { return }

        if !enabled || allowedStates.isEmpty {
            endAll(immediate: true, clearDoneHistory: true)
            return
        }

        struct Candidate {
            let priority: Int // higher = more urgent
            let agentName: String
            let state: String
            let title: String
            let subtitle: String
            let deepLink: String
        }

        var workingCount = 0
        var blockedCount = 0
        var doneCount = 0
        var currentUnseenDoneKeys: Set<String> = []
        var best: Candidate?

        for host in hosts where host.status == "online" {
            for (bid, meta) in host.blocks {
                guard let st = meta.statusState else { continue }
                let prio: Int
                switch st {
                case "blocked":
                    guard allowedStates.contains(.blocked) else { continue }
                    blockedCount += 1
                    prio = 4
                case "error":
                    guard allowedStates.contains(.error) else { continue }
                    blockedCount += 1
                    prio = 3
                case "working":
                    guard allowedStates.contains(.working) else { continue }
                    workingCount += 1
                    prio = 2
                case "done" where meta.unseen:
                    guard allowedStates.contains(.done) else { continue }
                    doneCount += 1
                    prio = 1
                    currentUnseenDoneKeys.insert("\(host.id)::\(bid)")
                default:
                    continue
                }

                var sessionId = ""
                var sessionLabel = ""
                var windowId = ""
                var paneTitle = meta.title
                for sess in host.sessions {
                    if let p = sess.orderedPanes.first(where: { $0.blockId == bid }) {
                        sessionId = sess.sessionId
                        sessionLabel = sess.label
                        windowId = p.windowId
                        if !p.paneTitle.isEmpty { paneTitle = p.paneTitle }
                        break
                    }
                }

                let agentName: String
                switch meta.agentChatKind {
                case "claude": agentName = "Claude Code"
                case "codex": agentName = "Codex"
                case "agy": agentName = "Antigravity"
                case "opencode": agentName = "OpenCode"
                case "hermes": agentName = "Hermes"
                case "omp": agentName = "Oh My Pi"
                case "pi": agentName = "Pi"
                default: agentName = meta.program.isEmpty ? "Agent" : meta.program
                }

                let headlineTitle: String
                let statusTitle = (meta.statusTitle?.isEmpty == false) ? meta.statusTitle! : paneTitle
                headlineTitle = sessionLabel.isEmpty ? statusTitle : "\(sessionLabel) · \(statusTitle)"
                let subtitle = meta.statusMsg ?? ""

                var comps = URLComponents()
                comps.scheme = "retty"
                comps.host = "pane"
                comps.queryItems = [
                    URLQueryItem(name: "host", value: host.id),
                    URLQueryItem(name: "session", value: sessionId),
                    URLQueryItem(name: "window", value: windowId),
                    URLQueryItem(name: "block", value: bid),
                ]
                let deepLink = comps.url?.absoluteString ?? "retty://pane"

                let cand = Candidate(
                    priority: prio,
                    agentName: agentName,
                    state: st,
                    title: headlineTitle,
                    subtitle: subtitle,
                    deepLink: deepLink
                )
                if best == nil || cand.priority > best!.priority {
                    best = cand
                }
            }
        }

        shownDoneBlockIds.formIntersection(currentUnseenDoneKeys)

        let existing = Activity<RettyAgentActivityAttributes>.activities
        let activeActivities = existing.filter {
            $0.activityState == .active || $0.activityState == .stale
        }

        guard let headline = best else {
            if !existing.isEmpty {
                endAll(immediate: true, clearDoneHistory: false)
            }
            return
        }

        let contentState = RettyAgentActivityAttributes.ContentState(
            workingCount: workingCount,
            blockedCount: blockedCount,
            doneCount: doneCount,
            headlineAgent: headline.agentName,
            headlineState: headline.state,
            headlineTitle: headline.title,
            headlineSubtitle: headline.subtitle,
            deepLinkURL: headline.deepLink
        )

        let hash = contentState.hashValue
        if let active = activeActivities.first {
            // Keep only the newest single activity if any stale ones lingered
            for extra in existing where extra.id != active.id {
                Task { await extra.end(nil, dismissalPolicy: .immediate) }
            }
            guard lastStateHash != hash else { return }
            lastStateHash = hash

            let isAllFinished = workingCount == 0 && blockedCount == 0
            doneAutoEndTask?.cancel()
            doneAutoEndTask = nil

            let content = ActivityContent(state: contentState, staleDate: nil)
            if isAllFinished {
                shownDoneBlockIds.formUnion(currentUnseenDoneKeys)
                Task {
                    await active.end(content, dismissalPolicy: .after(.now + 90))
                }
            } else {
                Task {
                    await active.update(content)
                }
            }
        } else {
            let hasActiveWork = workingCount > 0 || blockedCount > 0
            let hasFreshDone = doneCount > 0 && !currentUnseenDoneKeys.isSubset(of: shownDoneBlockIds)
            if hasActiveWork || hasFreshDone {
                // iOS only allows starting a new Live Activity while in foreground
                guard isForeground, ActivityAuthorizationInfo().areActivitiesEnabled else { return }
                for old in existing {
                    Task { await old.end(nil, dismissalPolicy: .immediate) }
                }
                doneAutoEndTask?.cancel()
                doneAutoEndTask = nil

                lastStateHash = hash
                let attrs = RettyAgentActivityAttributes(startedAt: Date())
                let content = ActivityContent(state: contentState, staleDate: nil)
                let created = try? Activity<RettyAgentActivityAttributes>.request(
                    attributes: attrs,
                    content: content,
                    pushType: nil
                )
                if !hasActiveWork {
                    shownDoneBlockIds.formUnion(currentUnseenDoneKeys)
                    if let created {
                        doneAutoEndTask = Task { [weak self] in
                            try? await Task.sleep(nanoseconds: 90_000_000_000)
                            guard !Task.isCancelled else { return }
                            await created.end(nil, dismissalPolicy: .immediate)
                            await MainActor.run {
                                self?.lastStateHash = nil
                            }
                        }
                    }
                }
            }
        }
        #endif
    }

    func endAll(immediate: Bool = true, clearDoneHistory: Bool = false) {
        #if canImport(ActivityKit)
        guard #available(iOS 16.2, *) else { return }
        doneAutoEndTask?.cancel()
        doneAutoEndTask = nil
        lastStateHash = nil
        if clearDoneHistory {
            shownDoneBlockIds.removeAll()
        }
        let acts = Activity<RettyAgentActivityAttributes>.activities
        for act in acts {
            Task {
                await act.end(nil, dismissalPolicy: immediate ? .immediate : .default)
            }
        }
        #endif
    }
}
