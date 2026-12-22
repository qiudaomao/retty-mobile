import SwiftUI

struct ThemePalette: Codable, Identifiable, Equatable {
    let id: String
    let name: String
    let dark: Bool
    let workspaceBg: UInt32
    let sidebarBg: UInt32
    let sidebarHover: UInt32
    let sidebarActive: UInt32
    let tabbarBg: UInt32
    let tabActiveBg: UInt32
    let paneBg: UInt32
    let paneHeaderBg: UInt32
    let border: UInt32
    let borderSubtle: UInt32
    let text: UInt32
    let textDim: UInt32
    let textFaint: UInt32
    let accent: UInt32
    let online: UInt32
    let blocked: UInt32
    let working: UInt32
    let error: UInt32

    enum CodingKeys: String, CodingKey {
        case id, name, dark, border, text, accent, online, blocked, working, error
        case workspaceBg = "workspace_bg"
        case sidebarBg = "sidebar_bg"
        case sidebarHover = "sidebar_hover"
        case sidebarActive = "sidebar_active"
        case tabbarBg = "tabbar_bg"
        case tabActiveBg = "tab_active_bg"
        case paneBg = "pane_bg"
        case paneHeaderBg = "pane_header_bg"
        case borderSubtle = "border_subtle"
        case textDim = "text_dim"
        case textFaint = "text_faint"
    }

    static let defaultDark = ThemePalette(
        id: "obsidian",
        name: "Obsidian",
        dark: true,
        workspaceBg: 0x1E1F23,
        sidebarBg: 0x1A1B1F,
        sidebarHover: 0x25272D,
        sidebarActive: 0x2D3038,
        tabbarBg: 0x1A1B1F,
        tabActiveBg: 0x2D3038,
        paneBg: 0x17181B,
        paneHeaderBg: 0x1D1E22,
        border: 0x30333B,
        borderSubtle: 0x26282F,
        text: 0xECEEF2,
        textDim: 0x9CA3AF,
        textFaint: 0x6B7280,
        accent: 0x5B9BF8,
        online: 0x3FB950,
        blocked: 0xE5A93C,
        working: 0x5B9BF8,
        error: 0xE05D5D
    )
}

struct BlockMetaState: Codable, Equatable {
    let blockId: String
    let title: String
    let program: String
    let glyph: String
    let pwd: String?
    let rawPwd: String?
    let statusState: String?
    let statusTitle: String?
    let statusMsg: String?
    let unseen: Bool
    let exited: Bool
    let lastActivityMs: UInt64
    let gitBranch: String?
    let gitWorktreeCount: Int
    let peerOwner: String?
    let agentChatKind: String?

    enum CodingKeys: String, CodingKey {
        case title, program, glyph, pwd, unseen, exited
        case blockId = "block_id"
        case rawPwd = "raw_pwd"
        case statusState = "status_state"
        case statusTitle = "status_title"
        case statusMsg = "status_msg"
        case lastActivityMs = "last_activity_ms"
        case gitBranch = "git_branch"
        case gitWorktreeCount = "git_worktree_count"
        case peerOwner = "peer_owner"
        case agentChatKind = "agent_chat_kind"
    }
}

struct OrderedPaneRef: Codable, Identifiable, Equatable {
    let hostId: String
    let sessionId: String
    let windowId: String
    let windowIndex: Int
    let windowCount: Int
    let windowTitle: String
    let blockId: String
    let paneTitle: String
    let program: String
    let pwd: String?
    let statusState: String?
    let unseen: Bool
    let isFloating: Bool
    let paneIndexInWindow: Int
    let panesInWindow: Int
    let globalIndex: Int
    let totalPanes: Int

    var id: String { "\(hostId):\(blockId)" }

    enum CodingKeys: String, CodingKey {
        case program, pwd, unseen
        case hostId = "host_id"
        case sessionId = "session_id"
        case windowId = "window_id"
        case windowIndex = "window_index"
        case windowCount = "window_count"
        case windowTitle = "window_title"
        case blockId = "block_id"
        case paneTitle = "pane_title"
        case statusState = "status_state"
        case isFloating = "is_floating"
        case paneIndexInWindow = "pane_index_in_window"
        case panesInWindow = "panes_in_window"
        case globalIndex = "global_index"
        case totalPanes = "total_panes"
    }
}

struct BlockPlacementState: Codable, Equatable {
    let blockId: String
    let kind: String?

    enum CodingKeys: String, CodingKey {
        case kind
        case blockId = "block_id"
    }
}

final class SplitNodeState: Codable, Equatable {
    let direction: String
    let ratio: Double
    let before: LayoutNodeState
    let after: LayoutNodeState

    init(direction: String, ratio: Double, before: LayoutNodeState, after: LayoutNodeState) {
        self.direction = direction
        self.ratio = ratio
        self.before = before
        self.after = after
    }

    static func == (lhs: SplitNodeState, rhs: SplitNodeState) -> Bool {
        lhs.direction == rhs.direction
            && lhs.ratio == rhs.ratio
            && lhs.before == rhs.before
            && lhs.after == rhs.after
    }
}

final class LayoutNodeState: Codable, Equatable {
    let blockId: String?
    let splitId: String?
    let split: SplitNodeState?

    enum CodingKeys: String, CodingKey {
        case split
        case blockId = "block_id"
        case splitId = "split_id"
    }

    init(blockId: String?, splitId: String?, split: SplitNodeState?) {
        self.blockId = blockId
        self.splitId = splitId
        self.split = split
    }

    func firstBlockId() -> String? {
        if let blockId { return blockId }
        return split?.before.firstBlockId() ?? split?.after.firstBlockId()
    }

    func lastBlockId() -> String? {
        if let blockId { return blockId }
        return split?.after.lastBlockId() ?? split?.before.lastBlockId()
    }

    static func == (lhs: LayoutNodeState, rhs: LayoutNodeState) -> Bool {
        lhs.blockId == rhs.blockId && lhs.splitId == rhs.splitId && lhs.split == rhs.split
    }
}

struct LayerViewState: Codable, Equatable {
    let layerId: String?
    let kind: String?
    let layout: LayoutNodeState?
    let blocks: [BlockPlacementState]
    let bounds: [Double]?

    enum CodingKeys: String, CodingKey {
        case kind, layout, blocks, bounds
        case layerId = "layer_id"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        layerId = try c.decodeIfPresent(String.self, forKey: .layerId)
        kind = try c.decodeIfPresent(String.self, forKey: .kind)
        layout = try c.decodeIfPresent(LayoutNodeState.self, forKey: .layout)
        blocks = (try? c.decodeIfPresent([BlockPlacementState].self, forKey: .blocks)) ?? []
        bounds = try? c.decodeIfPresent([Double].self, forKey: .bounds)
    }
}

struct WindowViewState: Codable, Identifiable, Equatable {
    let windowId: String
    let label: String?
    let zoomedBlockId: String?
    let layers: [LayerViewState]

    var id: String { windowId }

    enum CodingKeys: String, CodingKey {
        case label, layers
        case windowId = "window_id"
        case zoomedBlockId = "zoomed_block_id"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        windowId = try c.decode(String.self, forKey: .windowId)
        label = try c.decodeIfPresent(String.self, forKey: .label)
        zoomedBlockId = try c.decodeIfPresent(String.self, forKey: .zoomedBlockId)
        layers = (try? c.decodeIfPresent([LayerViewState].self, forKey: .layers)) ?? []
    }
}

struct SessionState: Codable, Identifiable, Equatable {
    let sessionId: String
    let label: String
    let activeWindowId: String?
    let windows: [WindowViewState]
    let orderedPanes: [OrderedPaneRef]
    let topStatusState: String?
    let topStatusTitle: String?
    let unseen: Bool
    let lastActivityMs: UInt64
    let glyphs: [String]

    var id: String { sessionId }

    enum CodingKeys: String, CodingKey {
        case label, windows, unseen, glyphs
        case sessionId = "session_id"
        case activeWindowId = "active_window_id"
        case orderedPanes = "ordered_panes"
        case topStatusState = "top_status_state"
        case topStatusTitle = "top_status_title"
        case lastActivityMs = "last_activity_ms"
    }
}

struct JumpHopState: Codable, Equatable {
    let host: String
    let hasPassword: Bool

    enum CodingKeys: String, CodingKey {
        case host
        case hasPassword = "has_password"
    }
}

struct HostMetricsState: Codable, Equatable {
    let cpuPercent: Int
    let memPercent: Int
    let cpuCores: Int?
    let memUsedBytes: UInt64?
    let memTotalBytes: UInt64?
    let loadAvg1m: Double?

    enum CodingKeys: String, CodingKey {
        case cpuPercent = "cpu_percent"
        case memPercent = "mem_percent"
        case cpuCores = "cpu_cores"
        case memUsedBytes = "mem_used_bytes"
        case memTotalBytes = "mem_total_bytes"
        case loadAvg1m = "load_avg_1m"
    }

    func formattedDetail(isZh: Bool) -> String {
        var parts: [String] = []
        if let cores = cpuCores, cores > 0 {
            parts.append(isZh ? "CPU \(cpuPercent)% (\(cores)核)" : "CPU \(cpuPercent)% (\(cores)c)")
        } else {
            parts.append("CPU \(cpuPercent)%")
        }
        if let used = memUsedBytes, let total = memTotalBytes, total > 0 {
            let gb = 1024.0 * 1024.0 * 1024.0
            let uStr = String(format: "%.1f", Double(used) / gb)
            let tStr = String(format: "%.1f", Double(total) / gb)
            parts.append("MEM \(memPercent)% (\(uStr) / \(tStr) GB)")
        } else {
            parts.append("MEM \(memPercent)%")
        }
        if let load = loadAvg1m {
            let lStr = String(format: "%.2f", load)
            parts.append(isZh ? "负载 \(lStr)" : "Load \(lStr)")
        }
        return parts.joined(separator: " · ")
    }
}

struct HostState: Codable, Identifiable, Equatable {
    let id: String
    let label: String
    let url: String
    let backupUrl: String?
    let activeUrl: String?
    let usingBackup: Bool
    let backend: String
    let jumpHost: String?
    let jumpHops: [JumpHopState]
    let hasPassword: Bool
    let hasPrivateKey: Bool
    let status: String
    let error: String?
    let missingServer: Bool
    let metrics: HostMetricsState?
    let sessions: [SessionState]
    let blocks: [String: BlockMetaState]

    enum CodingKeys: String, CodingKey {
        case id, label, url, backend, status, error, metrics, sessions, blocks
        case backupUrl = "backup_url"
        case activeUrl = "active_url"
        case usingBackup = "using_backup"
        case jumpHost = "jump_host"
        case jumpHops = "jump_hops"
        case hasPassword = "has_password"
        case hasPrivateKey = "has_private_key"
        case missingServer = "missing_server"
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        label = try c.decode(String.self, forKey: .label)
        url = try c.decode(String.self, forKey: .url)
        backupUrl = try c.decodeIfPresent(String.self, forKey: .backupUrl)
        activeUrl = try c.decodeIfPresent(String.self, forKey: .activeUrl)
        usingBackup = (try? c.decodeIfPresent(Bool.self, forKey: .usingBackup)) ?? false
        backend = try c.decode(String.self, forKey: .backend)
        jumpHost = try c.decodeIfPresent(String.self, forKey: .jumpHost)
        jumpHops = (try? c.decodeIfPresent([JumpHopState].self, forKey: .jumpHops)) ?? []
        hasPassword = (try? c.decodeIfPresent(Bool.self, forKey: .hasPassword)) ?? false
        hasPrivateKey = (try? c.decodeIfPresent(Bool.self, forKey: .hasPrivateKey)) ?? false
        status = try c.decode(String.self, forKey: .status)
        error = try c.decodeIfPresent(String.self, forKey: .error)
        missingServer = (try? c.decodeIfPresent(Bool.self, forKey: .missingServer)) ?? false
        metrics = try? c.decodeIfPresent(HostMetricsState.self, forKey: .metrics)
        sessions = (try? c.decodeIfPresent([SessionState].self, forKey: .sessions)) ?? []
        blocks = (try? c.decodeIfPresent([String: BlockMetaState].self, forKey: .blocks)) ?? [:]
    }
}

struct WaitingItem: Codable, Identifiable, Equatable {
    let hostId: String
    let hostLabel: String
    let sessionId: String
    let sessionLabel: String
    let windowId: String
    let blockId: String
    let title: String
    let program: String
    let glyph: String
    let state: String
    let statusTitle: String?
    let statusMsg: String?
    let updatedMs: UInt64

    var id: String { "\(hostId):\(blockId)" }

    enum CodingKeys: String, CodingKey {
        case title, program, glyph, state
        case hostId = "host_id"
        case hostLabel = "host_label"
        case sessionId = "session_id"
        case sessionLabel = "session_label"
        case windowId = "window_id"
        case blockId = "block_id"
        case statusTitle = "status_title"
        case statusMsg = "status_msg"
        case updatedMs = "updated_ms"
    }
}

struct MobileWorkspace: Codable, Equatable {
    let appearance: String
    let lightTheme: String
    let darkTheme: String
    let language: String
    let fontSize: Float
    let hosts: [HostState]
    let waitingItems: [WaitingItem]
    let themes: [ThemePalette]

    enum CodingKeys: String, CodingKey {
        case appearance, language, hosts, themes
        case lightTheme = "light_theme"
        case darkTheme = "dark_theme"
        case fontSize = "font_size"
        case waitingItems = "waiting_items"
    }

    static let empty = MobileWorkspace(
        appearance: "auto",
        lightTheme: "cloud",
        darkTheme: "obsidian",
        language: "en",
        fontSize: 13,
        hosts: [],
        waitingItems: [],
        themes: [.defaultDark]
    )
}

extension Color {
    init(rgb: UInt32, alpha: Double = 1.0) {
        let r = Double((rgb >> 16) & 0xFF) / 255.0
        let g = Double((rgb >> 8) & 0xFF) / 255.0
        let b = Double(rgb & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }
}

extension UIColor {
    convenience init(rgb: UInt32, alpha: CGFloat = 1.0) {
        let r = CGFloat((rgb >> 16) & 0xFF) / 255.0
        let g = CGFloat((rgb >> 8) & 0xFF) / 255.0
        let b = CGFloat(rgb & 0xFF) / 255.0
        self.init(red: r, green: g, blue: b, alpha: alpha)
    }
}
