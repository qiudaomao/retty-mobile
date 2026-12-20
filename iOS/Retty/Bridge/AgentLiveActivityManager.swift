import Foundation
import UIKit
#if canImport(ActivityKit)
import ActivityKit
#endif

/// Synchronizes Retty's active/blocked/finished AI agents to an iOS Live Activity
/// (Dynamic Island & Lock Screen banner) on iOS 16.2+.
@MainActor
final class AgentLiveActivityManager {
    static let shared = AgentLiveActivityManager()

    #if canImport(ActivityKit)
    private var lastStateHash: Int?
    #endif

    private init() {}

    func sync(hosts: [HostState], enabled: Bool, isForeground: Bool) {
        #if canImport(ActivityKit)
        guard #available(iOS 16.2, *) else { return }

        if !enabled {
            endAll(immediate: true)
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
        var best: Candidate?

        for host in hosts where host.status == "online" {
            for (bid, meta) in host.blocks {
                guard let st = meta.statusState else { continue }
                let prio: Int
                switch st {
                case "blocked":
                    blockedCount += 1
                    prio = 4
                case "error":
                    blockedCount += 1
                    prio = 3
                case "working":
                    workingCount += 1
                    prio = 2
                case "done" where meta.unseen:
                    doneCount += 1
                    prio = 1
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

        let existing = Activity<RettyAgentActivityAttributes>.activities

        guard let headline = best else {
            if !existing.isEmpty {
                endAll(immediate: true)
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
        if let active = existing.first {
            // Keep only the newest single activity if any stale ones lingered
            for extra in existing.dropFirst() {
                Task { await extra.end(nil, dismissalPolicy: .immediate) }
            }
            guard lastStateHash != hash else { return }
            lastStateHash = hash

            let isAllFinished = workingCount == 0 && blockedCount == 0
            Task {
                let content = ActivityContent(state: contentState, staleDate: nil)
                if isAllFinished {
                    await active.end(content, dismissalPolicy: .after(.now + 90))
                } else {
                    await active.update(content)
                }
            }
        } else if workingCount > 0 || blockedCount > 0 {
            // iOS only allows starting a new Live Activity while in foreground
            guard isForeground, ActivityAuthorizationInfo().areActivitiesEnabled else { return }
            lastStateHash = hash
            let attrs = RettyAgentActivityAttributes(startedAt: Date())
            let content = ActivityContent(state: contentState, staleDate: nil)
            _ = try? Activity<RettyAgentActivityAttributes>.request(
                attributes: attrs,
                content: content,
                pushType: nil
            )
        }
        #endif
    }

    func endAll(immediate: Bool = true) {
        #if canImport(ActivityKit)
        guard #available(iOS 16.2, *) else { return }
        lastStateHash = nil
        let acts = Activity<RettyAgentActivityAttributes>.activities
        for act in acts {
            Task {
                await act.end(nil, dismissalPolicy: immediate ? .immediate : .default)
            }
        }
        #endif
    }
}
