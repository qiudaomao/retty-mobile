import Foundation
import UIKit

// MARK: - Normalized Agent Chat Models (mirrors `retty-core::agent_chat::model`)

struct AgentSessionCandidate: Codable, Identifiable, Equatable {
    let id: String
    let agent: String
    let path: String
    let title: String
    let cwd: String?
    let modifiedMs: UInt64
    let fileBytes: UInt64
    let cwdMatch: Bool

    enum CodingKeys: String, CodingKey {
        case id, agent, path, title, cwd
        case modifiedMs = "modified_ms"
        case fileBytes = "file_bytes"
        case cwdMatch = "cwd_match"
    }

    var agentDisplayName: String {
        switch agent {
        case "claude": return "Claude Code"
        case "codex": return "Codex"
        case "agy": return "Antigravity"
        case "opencode": return "OpenCode"
        case "hermes": return "Hermes"
        case "omp": return "Oh My Pi"
        case "pi": return "Pi"
        default: return "Agent"
        }
    }

    var agentGlyph: String {
        switch agent {
        case "claude": return "claude"
        case "codex": return "codex"
        case "agy": return "antigravity"
        case "opencode": return "opencode"
        case "hermes": return "hermes"
        case "omp", "pi": return "pi"
        default: return "terminal"
        }
    }
}

struct AgentImageRef: Codable, Identifiable, Equatable {
    let path: String
    let filename: String
    let mimeType: String?

    var id: String { path }

    enum CodingKeys: String, CodingKey {
        case path, filename
        case mimeType = "mime_type"
    }
}

struct AgentToolCall: Codable, Identifiable, Equatable {
    let id: String
    let name: String
    let category: String
    let title: String
    let inputPreview: String
    let diffPreview: String?
    let outputPreview: String?
    let isError: Bool
    let durationSecs: UInt64?
    let timestampMs: UInt64?

    enum CodingKeys: String, CodingKey {
        case id, name, category, title
        case inputPreview = "input_preview"
        case diffPreview = "diff_preview"
        case outputPreview = "output_preview"
        case isError = "is_error"
        case durationSecs = "duration_secs"
        case timestampMs = "timestamp_ms"
    }
}

struct AgentStepGroupData: Equatable, Identifiable {
    let id: String
    let summary: String
    let iconKind: String
    let durationSecs: UInt64?
    let toolCalls: [AgentToolCall]
    let images: [AgentImageRef]
}

enum TimelineBlock: Codable, Identifiable, Equatable {
    case stepGroup(AgentStepGroupData)
    case agentNote(id: String, text: String, isThinking: Bool)

    var id: String {
        switch self {
        case .stepGroup(let g): return g.id
        case .agentNote(let id, _, _): return id
        }
    }

    private enum CodingKeys: String, CodingKey {
        case kind, id, summary, text, images
        case iconKind = "icon_kind"
        case durationSecs = "duration_secs"
        case toolCalls = "tool_calls"
        case isThinking = "is_thinking"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let kind = try c.decode(String.self, forKey: .kind)
        let id = try c.decode(String.self, forKey: .id)
        if kind == "step_group" {
            let summary = try c.decode(String.self, forKey: .summary)
            let iconKind = (try? c.decode(String.self, forKey: .iconKind)) ?? "tool"
            let durationSecs = try? c.decodeIfPresent(UInt64.self, forKey: .durationSecs)
            let toolCalls = (try? c.decode([AgentToolCall].self, forKey: .toolCalls)) ?? []
            let images = (try? c.decode([AgentImageRef].self, forKey: .images)) ?? []
            self = .stepGroup(
                AgentStepGroupData(
                    id: id,
                    summary: summary,
                    iconKind: iconKind,
                    durationSecs: durationSecs,
                    toolCalls: toolCalls,
                    images: images
                )
            )
        } else {
            let text = (try? c.decode(String.self, forKey: .text)) ?? ""
            let isThinking = (try? c.decode(Bool.self, forKey: .isThinking)) ?? false
            self = .agentNote(id: id, text: text, isThinking: isThinking)
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .stepGroup(let g):
            try c.encode("step_group", forKey: .kind)
            try c.encode(g.id, forKey: .id)
            try c.encode(g.summary, forKey: .summary)
            try c.encode(g.iconKind, forKey: .iconKind)
            try c.encodeIfPresent(g.durationSecs, forKey: .durationSecs)
            try c.encode(g.toolCalls, forKey: .toolCalls)
            try c.encode(g.images, forKey: .images)
        case .agentNote(let id, let text, let isThinking):
            try c.encode("agent_note", forKey: .kind)
            try c.encode(id, forKey: .id)
            try c.encode(text, forKey: .text)
            try c.encode(isThinking, forKey: .isThinking)
        }
    }
}

struct TurnWorkSummary: Codable, Equatable {
    let durationSecs: UInt64
    let stepCount: Int
    let filesTouched: Int
    let imagesCount: Int
    let commandsCount: Int
    let headline: String

    enum CodingKeys: String, CodingKey {
        case headline
        case durationSecs = "duration_secs"
        case stepCount = "step_count"
        case filesTouched = "files_touched"
        case imagesCount = "images_count"
        case commandsCount = "commands_count"
    }
}

struct AgentTurn: Codable, Identifiable, Equatable {
    let id: String
    let userText: String
    let userImages: [AgentImageRef]
    let startedAtMs: UInt64?
    let finishedAtMs: UInt64?
    let durationSecs: UInt64?
    let workSummary: TurnWorkSummary?
    let timeline: [TimelineBlock]
    let finalResponse: String?
    let inProgress: Bool

    enum CodingKeys: String, CodingKey {
        case id, timeline
        case userText = "user_text"
        case userImages = "user_images"
        case startedAtMs = "started_at_ms"
        case finishedAtMs = "finished_at_ms"
        case durationSecs = "duration_secs"
        case workSummary = "work_summary"
        case finalResponse = "final_response"
        case inProgress = "in_progress"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        userText = (try? c.decode(String.self, forKey: .userText)) ?? ""
        userImages = (try? c.decode([AgentImageRef].self, forKey: .userImages)) ?? []
        startedAtMs = try? c.decodeIfPresent(UInt64.self, forKey: .startedAtMs)
        finishedAtMs = try? c.decodeIfPresent(UInt64.self, forKey: .finishedAtMs)
        durationSecs = try? c.decodeIfPresent(UInt64.self, forKey: .durationSecs)
        workSummary = try? c.decodeIfPresent(TurnWorkSummary.self, forKey: .workSummary)
        timeline = (try? c.decode([TimelineBlock].self, forKey: .timeline)) ?? []
        finalResponse = try? c.decodeIfPresent(String.self, forKey: .finalResponse)
        inProgress = (try? c.decode(Bool.self, forKey: .inProgress)) ?? false
    }
}

struct AgentTaskItem: Codable, Identifiable, Equatable {
    let id: String
    let title: String
    let activeForm: String?
    let status: String // "pending" | "in_progress" | "done" | "skipped" | "failed"

    enum CodingKeys: String, CodingKey {
        case id, title, status
        case activeForm = "active_form"
    }
}

struct AgentQuotaWindow: Codable, Equatable, Identifiable {
    let label: String
    let usedPercent: Int
    let resetHint: String?

    var id: String { label }

    enum CodingKeys: String, CodingKey {
        case label
        case usedPercent = "used_percent"
        case resetHint = "reset_hint"
    }
}

struct AgentUsageSummary: Codable, Equatable {
    let model: String?
    let thinkingLevel: String?
    let modeLabel: String?
    let planLabel: String?
    let contextTokens: UInt64
    let contextWindow: UInt64?
    let contextPercent: Int?
    let totalInputTokens: UInt64
    let totalOutputTokens: UInt64
    let costLabel: String?
    let quotaWindows: [AgentQuotaWindow]

    enum CodingKeys: String, CodingKey {
        case model
        case thinkingLevel = "thinking_level"
        case modeLabel = "mode_label"
        case planLabel = "plan_label"
        case contextTokens = "context_tokens"
        case contextWindow = "context_window"
        case contextPercent = "context_percent"
        case totalInputTokens = "total_input_tokens"
        case totalOutputTokens = "total_output_tokens"
        case costLabel = "cost_label"
        case quotaWindows = "quota_windows"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        model = try? c.decodeIfPresent(String.self, forKey: .model)
        thinkingLevel = try? c.decodeIfPresent(String.self, forKey: .thinkingLevel)
        modeLabel = try? c.decodeIfPresent(String.self, forKey: .modeLabel)
        planLabel = try? c.decodeIfPresent(String.self, forKey: .planLabel)
        contextTokens = (try? c.decode(UInt64.self, forKey: .contextTokens)) ?? 0
        contextWindow = try? c.decodeIfPresent(UInt64.self, forKey: .contextWindow)
        contextPercent = try? c.decodeIfPresent(Int.self, forKey: .contextPercent)
        totalInputTokens = (try? c.decode(UInt64.self, forKey: .totalInputTokens)) ?? 0
        totalOutputTokens = (try? c.decode(UInt64.self, forKey: .totalOutputTokens)) ?? 0
        costLabel = try? c.decodeIfPresent(String.self, forKey: .costLabel)
        quotaWindows = (try? c.decode([AgentQuotaWindow].self, forKey: .quotaWindows)) ?? []
    }

    init(
        model: String?,
        thinkingLevel: String?,
        modeLabel: String?,
        planLabel: String?,
        contextTokens: UInt64,
        contextWindow: UInt64?,
        contextPercent: Int?,
        totalInputTokens: UInt64,
        totalOutputTokens: UInt64,
        costLabel: String?,
        quotaWindows: [AgentQuotaWindow]
    ) {
        self.model = model
        self.thinkingLevel = thinkingLevel
        self.modeLabel = modeLabel
        self.planLabel = planLabel
        self.contextTokens = contextTokens
        self.contextWindow = contextWindow
        self.contextPercent = contextPercent
        self.totalInputTokens = totalInputTokens
        self.totalOutputTokens = totalOutputTokens
        self.costLabel = costLabel
        self.quotaWindows = quotaWindows
    }

    func mergingQuota(from fresh: AgentUsageSummary) -> AgentUsageSummary {
        AgentUsageSummary(
            model: model ?? fresh.model,
            thinkingLevel: thinkingLevel ?? fresh.thinkingLevel,
            modeLabel: modeLabel ?? fresh.modeLabel,
            planLabel: fresh.planLabel ?? planLabel,
            contextTokens: contextTokens,
            contextWindow: contextWindow ?? fresh.contextWindow,
            contextPercent: contextPercent ?? fresh.contextPercent,
            totalInputTokens: totalInputTokens,
            totalOutputTokens: totalOutputTokens,
            costLabel: fresh.costLabel ?? costLabel,
            quotaWindows: fresh.quotaWindows.isEmpty ? quotaWindows : fresh.quotaWindows
        )
    }

    var isEmpty: Bool {
        model == nil && thinkingLevel == nil && modeLabel == nil && planLabel == nil
            && contextTokens == 0 && contextPercent == nil
            && totalInputTokens == 0 && totalOutputTokens == 0 && costLabel == nil && quotaWindows.isEmpty
    }
}

struct AgentSlashCommand: Identifiable, Equatable {
    let command: String
    let description: String
    let isInteractive: Bool
    let isSessionReset: Bool
    let takesArgs: Bool

    var id: String { command }

    static func builtIn(for agent: String) -> [AgentSlashCommand] {
        switch agent {
        case "codex":
            return [
                .init(command: "/model", description: "Model & effort", isInteractive: true, isSessionReset: false, takesArgs: false),
                .init(command: "/status", description: "Status & limits", isInteractive: true, isSessionReset: false, takesArgs: false),
                .init(command: "/compact", description: "Compact context", isInteractive: true, isSessionReset: false, takesArgs: false),
                .init(command: "/new", description: "New session", isInteractive: false, isSessionReset: true, takesArgs: false),
                .init(command: "/resume", description: "Resume session", isInteractive: true, isSessionReset: false, takesArgs: false),
                .init(command: "/plan", description: "Plan task", isInteractive: false, isSessionReset: false, takesArgs: true),
                .init(command: "/review", description: "Code review", isInteractive: false, isSessionReset: false, takesArgs: false),
                .init(command: "/approvals", description: "Approval policy", isInteractive: true, isSessionReset: false, takesArgs: false),
                .init(command: "/diff", description: "Show git diff", isInteractive: true, isSessionReset: false, takesArgs: false),
                .init(command: "/mcp", description: "MCP tools", isInteractive: true, isSessionReset: false, takesArgs: false),
                .init(command: "/help", description: "Help", isInteractive: true, isSessionReset: false, takesArgs: false),
                .init(command: "/exit", description: "Exit to terminal", isInteractive: false, isSessionReset: false, takesArgs: false),
            ]
        case "agy":
            return [
                .init(command: "/compact", description: "Compact context", isInteractive: true, isSessionReset: false, takesArgs: false),
                .init(command: "/model", description: "Switch model", isInteractive: true, isSessionReset: false, takesArgs: false),
                .init(command: "/plan", description: "Step-by-step plan", isInteractive: false, isSessionReset: false, takesArgs: true),
                .init(command: "/grill-me", description: "Design interview", isInteractive: false, isSessionReset: false, takesArgs: false),
                .init(command: "/goal", description: "Long-running goal", isInteractive: false, isSessionReset: false, takesArgs: true),
                .init(command: "/boost", description: "Deep work mode", isInteractive: false, isSessionReset: false, takesArgs: true),
                .init(command: "/clear", description: "Clear session", isInteractive: false, isSessionReset: true, takesArgs: false),
                .init(command: "/usage", description: "Account quota (5h / 7d)", isInteractive: true, isSessionReset: false, takesArgs: false),
                .init(command: "/credits", description: "AI credits balance", isInteractive: true, isSessionReset: false, takesArgs: false),
                .init(command: "/help", description: "Help", isInteractive: true, isSessionReset: false, takesArgs: false),
                .init(command: "/exit", description: "Exit to terminal", isInteractive: false, isSessionReset: false, takesArgs: false),
            ]
        case "opencode":
            return [
                .init(command: "/models", description: "Switch model & variant", isInteractive: true, isSessionReset: false, takesArgs: false),
                .init(command: "/sessions", description: "Browse sessions", isInteractive: true, isSessionReset: false, takesArgs: false),
                .init(command: "/new", description: "New session", isInteractive: false, isSessionReset: true, takesArgs: false),
                .init(command: "/compact", description: "Compact context", isInteractive: true, isSessionReset: false, takesArgs: false),
                .init(command: "/undo", description: "Undo last turn", isInteractive: true, isSessionReset: false, takesArgs: false),
                .init(command: "/redo", description: "Redo last turn", isInteractive: true, isSessionReset: false, takesArgs: false),
                .init(command: "/thinking", description: "Toggle reasoning", isInteractive: true, isSessionReset: false, takesArgs: false),
                .init(command: "/share", description: "Share session", isInteractive: true, isSessionReset: false, takesArgs: false),
                .init(command: "/help", description: "Help", isInteractive: true, isSessionReset: false, takesArgs: false),
                .init(command: "/exit", description: "Exit to terminal", isInteractive: false, isSessionReset: false, takesArgs: false),
            ]
        case "hermes":
            return [
                .init(command: "/model", description: "Switch model", isInteractive: true, isSessionReset: false, takesArgs: true),
                .init(command: "/reasoning", description: "Reasoning effort", isInteractive: true, isSessionReset: false, takesArgs: true),
                .init(command: "/sessions", description: "Browse sessions", isInteractive: true, isSessionReset: false, takesArgs: false),
                .init(command: "/resume", description: "Resume session", isInteractive: true, isSessionReset: false, takesArgs: true),
                .init(command: "/new", description: "New session", isInteractive: false, isSessionReset: true, takesArgs: false),
                .init(command: "/compress", description: "Compress context", isInteractive: true, isSessionReset: false, takesArgs: false),
                .init(command: "/undo", description: "Undo last turn", isInteractive: true, isSessionReset: false, takesArgs: false),
                .init(command: "/status", description: "Session & token status", isInteractive: true, isSessionReset: false, takesArgs: false),
                .init(command: "/usage", description: "Usage & limits", isInteractive: true, isSessionReset: false, takesArgs: false),
                .init(command: "/approvals", description: "Approval mode", isInteractive: true, isSessionReset: false, takesArgs: true),
                .init(command: "/yolo", description: "Toggle YOLO mode", isInteractive: true, isSessionReset: false, takesArgs: false),
                .init(command: "/skills", description: "Manage skills", isInteractive: true, isSessionReset: false, takesArgs: true),
                .init(command: "/quit", description: "Exit to terminal", isInteractive: false, isSessionReset: false, takesArgs: false),
            ]
        case "omp":
            return [
                .init(command: "/model", description: "Switch model", isInteractive: true, isSessionReset: false, takesArgs: false),
                .init(command: "/compact", description: "Compact context", isInteractive: true, isSessionReset: false, takesArgs: false),
                .init(command: "/tree", description: "Session branch tree", isInteractive: true, isSessionReset: false, takesArgs: false),
                .init(command: "/fork", description: "Fork session", isInteractive: true, isSessionReset: false, takesArgs: false),
                .init(command: "/new", description: "New session", isInteractive: false, isSessionReset: true, takesArgs: false),
                .init(command: "/resume", description: "Resume session", isInteractive: true, isSessionReset: false, takesArgs: false),
                .init(command: "/plan", description: "Plan mode", isInteractive: false, isSessionReset: false, takesArgs: true),
                .init(command: "/thinking", description: "Thinking level", isInteractive: true, isSessionReset: false, takesArgs: false),
                .init(command: "/session", description: "Session info", isInteractive: true, isSessionReset: false, takesArgs: false),
                .init(command: "/settings", description: "OMP settings", isInteractive: true, isSessionReset: false, takesArgs: false),
                .init(command: "/mcp", description: "MCP servers", isInteractive: true, isSessionReset: false, takesArgs: false),
                .init(command: "/quit", description: "Exit to terminal", isInteractive: false, isSessionReset: false, takesArgs: false),
            ]
        case "pi":
            return [
                .init(command: "/model", description: "Switch model", isInteractive: true, isSessionReset: false, takesArgs: false),
                .init(command: "/compact", description: "Compact context", isInteractive: true, isSessionReset: false, takesArgs: false),
                .init(command: "/tree", description: "Session tree", isInteractive: true, isSessionReset: false, takesArgs: false),
                .init(command: "/fork", description: "Fork session", isInteractive: true, isSessionReset: false, takesArgs: false),
                .init(command: "/new", description: "New session", isInteractive: false, isSessionReset: true, takesArgs: false),
                .init(command: "/resume", description: "Resume session", isInteractive: true, isSessionReset: false, takesArgs: false),
                .init(command: "/session", description: "Session stats", isInteractive: true, isSessionReset: false, takesArgs: false),
                .init(command: "/settings", description: "Pi settings", isInteractive: true, isSessionReset: false, takesArgs: false),
                .init(command: "/name", description: "Rename session", isInteractive: true, isSessionReset: false, takesArgs: true),
                .init(command: "/reload", description: "Reload extensions", isInteractive: true, isSessionReset: false, takesArgs: false),
                .init(command: "/quit", description: "Exit to terminal", isInteractive: false, isSessionReset: false, takesArgs: false),
            ]
        default:
            return [
                .init(command: "/compact", description: "Compact context", isInteractive: true, isSessionReset: false, takesArgs: false),
                .init(command: "/model", description: "Switch model", isInteractive: true, isSessionReset: false, takesArgs: false),
                .init(command: "/clear", description: "Clear session", isInteractive: false, isSessionReset: true, takesArgs: false),
                .init(command: "/resume", description: "Resume session", isInteractive: true, isSessionReset: false, takesArgs: false),
                .init(command: "/usage", description: "Account quota", isInteractive: true, isSessionReset: false, takesArgs: false),
                .init(command: "/context", description: "Context usage", isInteractive: true, isSessionReset: false, takesArgs: false),
                .init(command: "/cost", description: "Token cost", isInteractive: true, isSessionReset: false, takesArgs: false),
                .init(command: "/status", description: "Session status", isInteractive: true, isSessionReset: false, takesArgs: false),
                .init(command: "/plan", description: "Plan mode", isInteractive: false, isSessionReset: false, takesArgs: true),
                .init(command: "/review", description: "Code review", isInteractive: false, isSessionReset: false, takesArgs: false),
                .init(command: "/permissions", description: "Permissions", isInteractive: true, isSessionReset: false, takesArgs: false),
                .init(command: "/mcp", description: "MCP servers", isInteractive: true, isSessionReset: false, takesArgs: false),
                .init(command: "/help", description: "Help", isInteractive: true, isSessionReset: false, takesArgs: false),
                .init(command: "/exit", description: "Exit to terminal", isInteractive: false, isSessionReset: false, takesArgs: false),
            ]
        }
    }

    static func classify(_ text: String) -> (isInteractive: Bool, isSessionReset: Bool, isExit: Bool)? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix("/"), trimmed.count >= 2 else { return nil }
        let tok = trimmed.split(whereSeparator: { $0.isWhitespace }).first.map { String($0).lowercased() } ?? ""
        switch tok {
        case "/exit", "/quit":
            return (false, false, true)
        case "/clear", "/new", "/reset":
            return (false, true, false)
        case "/model", "/models", "/resume", "/permissions", "/approvals", "/mcp", "/config",
             "/settings", "/theme", "/status", "/cost", "/context", "/usage", "/credits", "/diff",
             "/compact", "/help", "/memory", "/agents", "/hooks", "/fast", "/effort",
             "/login", "/logout", "/doctor", "/stats", "/tree", "/fork", "/session",
             "/thinking", "/reload", "/hotkeys", "/name", "/export", "/copy", "/share",
             "/sessions", "/undo", "/redo", "/summarize":
            return (true, false, false)
        default:
            return (false, false, false)
        }
    }
}

struct AgentApprovalOption: Codable, Equatable, Identifiable {
    let label: String
    let inputSeq: String
    let style: String

    var id: String { "\(inputSeq):\(label)" }

    enum CodingKeys: String, CodingKey {
        case label, style
        case inputSeq = "input_seq"
    }
}

struct AgentPendingApproval: Codable, Equatable {
    let toolName: String
    let summary: String
    let commandPreview: String?
    let filePath: String?
    let diffPreview: String?
    let options: [AgentApprovalOption]

    enum CodingKeys: String, CodingKey {
        case summary, options
        case toolName = "tool_name"
        case commandPreview = "command_preview"
        case filePath = "file_path"
        case diffPreview = "diff_preview"
    }
}

struct AgentConversationSnapshot: Codable, Equatable {
    let sessionId: String
    let sessionPath: String
    let agent: String
    let driver: String
    let title: String
    let model: String?
    let cwd: String?
    let fileBytes: UInt64
    let totalSteps: Int
    let turns: [AgentTurn]
    let availableSessions: [AgentSessionCandidate]
    let liveTailLines: [String]
    let tasks: [AgentTaskItem]
    var usage: AgentUsageSummary?
    let vtScreenLines: [String]
    let pendingApproval: AgentPendingApproval?
    let hasEarlierHistory: Bool
    let earlierBytes: UInt64
    let snapshotRev: UInt64?

    enum CodingKeys: String, CodingKey {
        case agent, driver, title, model, cwd, turns, tasks, usage
        case sessionId = "session_id"
        case sessionPath = "session_path"
        case fileBytes = "file_bytes"
        case totalSteps = "total_steps"
        case availableSessions = "available_sessions"
        case liveTailLines = "live_tail_lines"
        case vtScreenLines = "vt_screen_lines"
        case pendingApproval = "pending_approval"
        case hasEarlierHistory = "has_earlier_history"
        case earlierBytes = "earlier_bytes"
        case snapshotRev = "snapshot_rev"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        sessionId = try c.decode(String.self, forKey: .sessionId)
        sessionPath = try c.decode(String.self, forKey: .sessionPath)
        agent = try c.decode(String.self, forKey: .agent)
        driver = (try? c.decode(String.self, forKey: .driver)) ?? "transcript_pty"
        title = try c.decode(String.self, forKey: .title)
        model = try? c.decodeIfPresent(String.self, forKey: .model)
        cwd = try? c.decodeIfPresent(String.self, forKey: .cwd)
        fileBytes = (try? c.decode(UInt64.self, forKey: .fileBytes)) ?? 0
        totalSteps = (try? c.decode(Int.self, forKey: .totalSteps)) ?? 0
        turns = (try? c.decode([AgentTurn].self, forKey: .turns)) ?? []
        availableSessions = (try? c.decode([AgentSessionCandidate].self, forKey: .availableSessions)) ?? []
        liveTailLines = (try? c.decode([String].self, forKey: .liveTailLines)) ?? []
        tasks = (try? c.decode([AgentTaskItem].self, forKey: .tasks)) ?? []
        usage = try? c.decodeIfPresent(AgentUsageSummary.self, forKey: .usage)
        vtScreenLines = (try? c.decode([String].self, forKey: .vtScreenLines)) ?? []
        pendingApproval = try? c.decodeIfPresent(AgentPendingApproval.self, forKey: .pendingApproval)
        hasEarlierHistory = (try? c.decode(Bool.self, forKey: .hasEarlierHistory)) ?? false
        earlierBytes = (try? c.decode(UInt64.self, forKey: .earlierBytes)) ?? 0
        snapshotRev = try? c.decodeIfPresent(UInt64.self, forKey: .snapshotRev)
    }

    var agentDisplayName: String {
        switch agent {
        case "claude": return "Claude Code"
        case "codex": return "Codex"
        case "agy": return "Antigravity"
        case "opencode": return "OpenCode"
        case "hermes": return "Hermes"
        case "omp": return "Oh My Pi"
        case "pi": return "Pi"
        default: return "Agent"
        }
    }

    var agentGlyph: String {
        switch agent {
        case "claude": return "claude"
        case "codex": return "codex"
        case "agy": return "antigravity"
        case "opencode": return "opencode"
        case "hermes": return "hermes"
        case "omp", "pi": return "pi"
        default: return "terminal"
        }
    }
}

// MARK: - Async Bridge Helpers (dispatched off the MainActor)

private struct DispatchEnvelope: Decodable {
    let ok: Bool
    let value: String?
    let error: String?
}

private struct SessionListEnvelope: Decodable {
    let sessions: [AgentSessionCandidate]
}

private struct ThumbEnvelope: Decodable {
    let base64: String
}

enum AgentChatBridgeError: LocalizedError {
    case message(String)
    var errorDescription: String? {
        switch self {
        case .message(let m): return m
        }
    }
}

extension RettyBridge {
    private func dispatchAsync(_ payload: [String: Any]) async throws -> String {
        try await Task.detached(priority: .userInitiated) { [weak self] in
            guard let self else {
                throw AgentChatBridgeError.message("Bridge unavailable")
            }
            let raw = self.dispatch(payload)
            guard let data = raw.data(using: .utf8),
                  let env = try? JSONDecoder().decode(DispatchEnvelope.self, from: data)
            else {
                throw AgentChatBridgeError.message("Invalid bridge response")
            }
            if !env.ok {
                throw AgentChatBridgeError.message(env.error ?? "Unknown error")
            }
            return env.value ?? ""
        }.value
    }

    func listAgentSessions(
        hostId: String,
        blockId: String?,
        agentHint: String?
    ) async throws -> [AgentSessionCandidate] {
        var payload: [String: Any] = [
            "type": "agent_chat_list_sessions",
            "host_id": hostId,
        ]
        if let blockId, !blockId.isEmpty { payload["block_id"] = blockId }
        if let agentHint, !agentHint.isEmpty { payload["agent_hint"] = agentHint }
        let jsonStr = try await dispatchAsync(payload)
        guard let data = jsonStr.data(using: .utf8) else { return [] }
        let res = try JSONDecoder().decode(SessionListEnvelope.self, from: data)
        return res.sessions
    }

    private struct FileListEnvelope: Decodable {
        let files: [String]
    }

    func listAgentFiles(
        hostId: String,
        blockId: String
    ) async throws -> [String] {
        let payload: [String: Any] = [
            "type": "agent_chat_list_files",
            "host_id": hostId,
            "block_id": blockId,
        ]
        let jsonStr = try await dispatchAsync(payload)
        guard let data = jsonStr.data(using: .utf8) else { return [] }
        let res = try JSONDecoder().decode(FileListEnvelope.self, from: data)
        return res.files
    }

    func fetchAgentChatSnapshotIfChanged(
        hostId: String,
        blockId: String,
        sessionId: String? = nil,
        sessionPath: String? = nil,
        agentKind: String? = nil,
        forceReload: Bool = false,
        knownRev: UInt64? = nil,
        loadEarlier: Bool = false,
        userSelected: Bool = false
    ) async throws -> AgentConversationSnapshot? {
        var payload: [String: Any] = [
            "type": "agent_chat_snapshot",
            "host_id": hostId,
            "block_id": blockId,
            "force_reload": forceReload,
        ]
        if let sessionId, !sessionId.isEmpty { payload["session_id"] = sessionId }
        if let sessionPath, !sessionPath.isEmpty { payload["session_path"] = sessionPath }
        if let agentKind, !agentKind.isEmpty { payload["agent_kind"] = agentKind }
        if loadEarlier { payload["load_earlier"] = true }
        if userSelected { payload["user_selected"] = true }
        if !forceReload && !loadEarlier, let knownRev { payload["known_rev"] = knownRev }
        let jsonStr = try await dispatchAsync(payload)
        if jsonStr.hasPrefix("{\"unchanged\":true") {
            return nil
        }
        guard let data = jsonStr.data(using: .utf8) else {
            throw AgentChatBridgeError.message("Empty conversation response")
        }
        return try JSONDecoder().decode(AgentConversationSnapshot.self, from: data)
    }

    func fetchAgentChatSnapshot(
        hostId: String,
        blockId: String,
        sessionId: String? = nil,
        sessionPath: String? = nil,
        agentKind: String? = nil,
        forceReload: Bool = false
    ) async throws -> AgentConversationSnapshot {
        guard let snap = try await fetchAgentChatSnapshotIfChanged(
            hostId: hostId,
            blockId: blockId,
            sessionId: sessionId,
            sessionPath: sessionPath,
            agentKind: agentKind,
            forceReload: forceReload,
            knownRev: nil
        ) else {
            throw AgentChatBridgeError.message("Unexpected unchanged conversation response")
        }
        return snap
    }

    func sendAgentChatPrompt(
        hostId: String,
        sessionId: String,
        blockId: String,
        text: String,
        submitKey: String? = nil
    ) async throws {
        var payload: [String: Any] = [
            "type": "agent_chat_send_prompt",
            "host_id": hostId,
            "session_id": sessionId,
            "block_id": blockId,
            "text": text,
        ]
        if let submitKey, !submitKey.isEmpty {
            payload["submit_key"] = submitKey
        }
        _ = try await dispatchAsync(payload)
    }

    func interruptAgentChat(
        hostId: String,
        sessionId: String,
        blockId: String
    ) async throws {
        _ = try await dispatchAsync([
            "type": "agent_chat_interrupt",
            "host_id": hostId,
            "session_id": sessionId,
            "block_id": blockId,
        ])
    }

    func sendAgentQuickInput(
        hostId: String,
        sessionId: String,
        blockId: String,
        sequence: String
    ) async throws {
        _ = try await dispatchAsync([
            "type": "agent_chat_quick_input",
            "host_id": hostId,
            "session_id": sessionId,
            "block_id": blockId,
            "sequence": sequence,
        ])
    }

    func probeAgentChatUsage(
        hostId: String,
        sessionId: String,
        blockId: String,
        agentKind: String? = nil,
        activeModel: String? = nil,
        manual: Bool = true
    ) async -> AgentUsageSummary? {
        var payload: [String: Any] = [
            "type": "agent_chat_probe_usage",
            "host_id": hostId,
            "session_id": sessionId,
            "block_id": blockId,
            "manual": manual,
        ]
        if let agentKind, !agentKind.isEmpty { payload["agent_kind"] = agentKind }
        if let activeModel, !activeModel.isEmpty { payload["active_model"] = activeModel }
        guard let jsonStr = try? await dispatchAsync(payload),
              let data = jsonStr.data(using: .utf8)
        else {
            return nil
        }
        return try? JSONDecoder().decode(AgentUsageSummary.self, from: data)
    }

    func fetchAgentModels(
        hostId: String,
        sessionId: String,
        blockId: String,
        agentKind: String? = nil,
        forceRefresh: Bool = false
    ) async throws -> AgentModelCatalog {
        var payload: [String: Any] = [
            "type": "agent_chat_list_models",
            "host_id": hostId,
            "session_id": sessionId,
            "block_id": blockId,
            "force_refresh": forceRefresh,
        ]
        if let agentKind, !agentKind.isEmpty { payload["agent_kind"] = agentKind }
        let jsonStr = try await dispatchAsync(payload)
        guard let data = jsonStr.data(using: .utf8) else {
            throw AgentChatBridgeError.message("Empty model catalog response")
        }
        return try JSONDecoder().decode(AgentModelCatalog.self, from: data)
    }

    func switchAgentModel(
        hostId: String,
        sessionId: String,
        blockId: String,
        agentKind: String? = nil,
        modelId: String? = nil,
        modelLabel: String? = nil,
        effort: String? = nil
    ) async throws {
        var payload: [String: Any] = [
            "type": "agent_chat_switch_model",
            "host_id": hostId,
            "session_id": sessionId,
            "block_id": blockId,
        ]
        if let agentKind, !agentKind.isEmpty { payload["agent_kind"] = agentKind }
        if let modelId, !modelId.isEmpty { payload["model_id"] = modelId }
        if let modelLabel, !modelLabel.isEmpty { payload["model_label"] = modelLabel }
        if let effort, !effort.isEmpty { payload["effort"] = effort }
        _ = try await dispatchAsync(payload)
    }

    func fetchAgentThumbnail(
        hostId: String,
        blockId: String,
        rawPath: String,
        maxDim: Int = 280
    ) async -> UIImage? {
        guard let jsonStr = try? await dispatchAsync([
            "type": "agent_chat_fetch_thumb",
            "host_id": hostId,
            "block_id": blockId,
            "raw_path": rawPath,
            "max_dim": maxDim,
        ]),
            let data = jsonStr.data(using: .utf8),
            let env = try? JSONDecoder().decode(ThumbEnvelope.self, from: data),
            let imgData = Data(base64Encoded: env.base64)
        else {
            return nil
        }
        return UIImage(data: imgData)
    }
}

struct AgentModelEffortVariant: Codable, Equatable, Identifiable {
    let label: String
    let effort: String
    let modelId: String?

    var id: String { "\(effort):\(modelId ?? "")" }

    enum CodingKeys: String, CodingKey {
        case label
        case effort
        case modelId = "model_id"
    }
}

struct AgentModelOption: Codable, Equatable, Identifiable {
    let id: String
    let label: String
    let group: String?
    let description: String?
    let effortVariants: [AgentModelEffortVariant]
    let defaultEffort: String?

    enum CodingKeys: String, CodingKey {
        case id
        case label
        case group
        case description
        case effortVariants = "effort_variants"
        case defaultEffort = "default_effort"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        label = try c.decode(String.self, forKey: .label)
        group = try c.decodeIfPresent(String.self, forKey: .group)
        description = try c.decodeIfPresent(String.self, forKey: .description)
        effortVariants = try c.decodeIfPresent([AgentModelEffortVariant].self, forKey: .effortVariants) ?? []
        defaultEffort = try c.decodeIfPresent(String.self, forKey: .defaultEffort)
    }
}

struct AgentModelCatalog: Codable, Equatable {
    let agent: String
    let supportsDirectSwitch: Bool
    let currentModel: String?
    let models: [AgentModelOption]
    let effortOptions: [AgentModelEffortVariant]

    enum CodingKeys: String, CodingKey {
        case agent
        case supportsDirectSwitch = "supports_direct_switch"
        case currentModel = "current_model"
        case models
        case effortOptions = "effort_options"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        agent = try c.decodeIfPresent(String.self, forKey: .agent) ?? "unknown"
        supportsDirectSwitch = try c.decodeIfPresent(Bool.self, forKey: .supportsDirectSwitch) ?? true
        currentModel = try c.decodeIfPresent(String.self, forKey: .currentModel)
        models = try c.decodeIfPresent([AgentModelOption].self, forKey: .models) ?? []
        effortOptions = try c.decodeIfPresent([AgentModelEffortVariant].self, forKey: .effortOptions) ?? []
    }
}
