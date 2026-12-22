package com.retty.mobile.model

import androidx.compose.ui.graphics.Color
import org.json.JSONArray
import org.json.JSONObject

fun rgbColor(rgb: Int): Color = Color(0xFF000000L or (rgb.toLong() and 0xFFFFFFL))

data class ThemePalette(
    val id: String,
    val name: String,
    val dark: Boolean,
    val sidebarBg: Int,
    val sidebarHover: Int,
    val sidebarActive: Int,
    val workspaceBg: Int,
    val tabbarBg: Int,
    val tabActiveBg: Int,
    val tabHoverBg: Int,
    val paneBg: Int,
    val paneHeaderBg: Int,
    val border: Int,
    val borderSubtle: Int,
    val text: Int,
    val textDim: Int,
    val textFaint: Int,
    val accent: Int,
    val online: Int,
    val working: Int,
    val blocked: Int,
    val error: Int,
    val termFg: Int,
    val termBg: Int,
    val termCursor: Int,
) {
    companion object {
        val REX_DARK = ThemePalette(
            id = "rex-dark",
            name = "Rex Dark",
            dark = true,
            sidebarBg = 0x242528,
            sidebarHover = 0x2E3034,
            sidebarActive = 0x37393E,
            workspaceBg = 0x242528,
            tabbarBg = 0x242528,
            tabActiveBg = 0x17181B,
            tabHoverBg = 0x2E3034,
            paneBg = 0x17181B,
            paneHeaderBg = 0x17181B,
            border = 0x34363C,
            borderSubtle = 0x2C2E33,
            text = 0xE6E8EC,
            textDim = 0x9599A1,
            textFaint = 0x6A6E76,
            accent = 0x5B9BF8,
            online = 0x4CAF70,
            working = 0x5B9BF8,
            blocked = 0xD98842,
            error = 0xE05D5D,
            termFg = 0xE6E8EC,
            termBg = 0x17181B,
            termCursor = 0x5B9BF8,
        )
    }
}

data class BlockInfoState(
    val blockId: String,
    val label: String?,
)

data class LayoutSplitState(
    val direction: String, // "horizontal" or "vertical"
    val ratio: Double,
    val before: LayoutNodeState,
    val after: LayoutNodeState,
)

data class LayoutNodeState(
    val splitId: String?,
    val blockId: String?,
    val split: LayoutSplitState?,
) {
    fun firstBlockId(): String? = blockId ?: split?.before?.firstBlockId()
    fun lastBlockId(): String? = blockId ?: split?.after?.lastBlockId()
}

data class LayerState(
    val layerId: String,
    val kind: String, // "tiled" or "floating"
    val layout: LayoutNodeState?,
    val blocks: List<BlockInfoState>,
    val bounds: List<Double>,
)

data class WindowViewState(
    val windowId: String,
    val label: String?,
    val focusedBlockId: String?,
    val zoomedBlockId: String?,
    val layers: List<LayerState>,
)

data class OrderedPaneRef(
    val hostId: String,
    val sessionId: String,
    val windowId: String,
    val windowIndex: Int,
    val windowCount: Int,
    val windowTitle: String,
    val blockId: String,
    val paneTitle: String,
    val program: String,
    val pwd: String?,
    val statusState: String?,
    val unseen: Boolean,
    val isFloating: Boolean,
    val paneIndexInWindow: Int,
    val panesInWindow: Int,
    val globalIndex: Int,
    val totalPanes: Int,
)

data class BlockMetaState(
    val blockId: String,
    val sessionId: String,
    val title: String,
    val program: String,
    val glyph: String,
    val pwd: String?,
    val rawPwd: String?,
    val statusState: String?,
    val statusTitle: String?,
    val statusMsg: String?,
    val unseen: Boolean,
    val exited: Boolean,
    val lastActivityMs: Long,
    val gitBranch: String?,
    val gitWorktreeCount: Int,
    val peerOwner: String?,
    val agentChatKind: String? = null,
)

data class SessionState(
    val sessionId: String,
    val label: String,
    val activeWindowId: String?,
    val windows: List<WindowViewState>,
    val orderedPanes: List<OrderedPaneRef>,
    val topStatusState: String?,
    val topStatusTitle: String?,
    val unseen: Boolean,
    val lastActivityMs: Long,
    val glyphs: List<String>,
)

data class JumpHopState(
    val host: String,
    val hasPassword: Boolean,
)

data class HostMetricsState(
    val cpuPercent: Int,
    val memPercent: Int,
    val cpuCores: Int? = null,
    val memUsedBytes: Long? = null,
    val memTotalBytes: Long? = null,
    val loadAvg1m: Float? = null,
) {
    fun formattedDetail(isZh: Boolean): String {
        val parts = mutableListOf<String>()
        if (cpuCores != null && cpuCores > 0) {
            parts.add(if (isZh) "CPU $cpuPercent% (${cpuCores}核)" else "CPU $cpuPercent% (${cpuCores}c)")
        } else {
            parts.add("CPU $cpuPercent%")
        }
        if (memUsedBytes != null && memTotalBytes != null && memTotalBytes > 0L) {
            val gb = 1024.0 * 1024.0 * 1024.0
            val u = String.format(java.util.Locale.US, "%.1f", memUsedBytes / gb)
            val t = String.format(java.util.Locale.US, "%.1f", memTotalBytes / gb)
            parts.add("MEM $memPercent% ($u / $t GB)")
        } else {
            parts.add("MEM $memPercent%")
        }
        if (loadAvg1m != null) {
            val l = String.format(java.util.Locale.US, "%.2f", loadAvg1m)
            parts.add(if (isZh) "负载 $l" else "Load $l")
        }
        return parts.joinToString(" · ")
    }
}

data class HostState(
    val id: String,
    val label: String,
    val url: String,
    val backupUrl: String? = null,
    val activeUrl: String? = null,
    val usingBackup: Boolean = false,
    val backend: String, // "rex" or "herdr-core"
    val jumpHost: String?,
    val jumpHops: List<JumpHopState> = emptyList(),
    val hasPassword: Boolean,
    val hasPrivateKey: Boolean,
    val status: String, // "online", "connecting", "offline"
    val error: String?,
    val missingServer: Boolean = false,
    val metrics: HostMetricsState? = null,
    val sessions: List<SessionState>,
    val blocks: Map<String, BlockMetaState>,
)

data class WaitingItem(
    val hostId: String,
    val hostLabel: String,
    val sessionId: String,
    val sessionLabel: String,
    val windowId: String,
    val blockId: String,
    val title: String,
    val program: String,
    val glyph: String,
    val state: String,
    val statusTitle: String?,
    val statusMsg: String?,
    val updatedMs: Long,
)

data class WorkspaceSnapshot(
    val appearance: String = "auto",
    val lightTheme: String = "rex-light",
    val darkTheme: String = "rex-dark",
    val language: String = "auto",
    val fontSize: Float = 13f,
    val hosts: List<HostState> = emptyList(),
    val waitingItems: List<WaitingItem> = emptyList(),
    val themes: List<ThemePalette> = listOf(ThemePalette.REX_DARK),
) {
    fun resolveTheme(systemDark: Boolean): ThemePalette {
        val useDark = when (appearance) {
            "dark" -> true
            "light" -> false
            else -> systemDark
        }
        val targetId = if (useDark) darkTheme else lightTheme
        return themes.firstOrNull { it.id == targetId }
            ?: themes.firstOrNull { it.dark == useDark }
            ?: ThemePalette.REX_DARK
    }

    companion object {
        fun parse(jsonStr: String): WorkspaceSnapshot {
            if (jsonStr.isBlank() || jsonStr == "{}") return WorkspaceSnapshot()
            val root = JSONObject(jsonStr)
            val themes = parseThemes(root.optJSONArray("themes"))
            val hosts = parseHosts(root.optJSONArray("hosts"))
            val waiting = parseWaiting(root.optJSONArray("waiting_items"))
            return WorkspaceSnapshot(
                appearance = root.optString("appearance", "auto"),
                lightTheme = root.optString("light_theme", "rex-light"),
                darkTheme = root.optString("dark_theme", "rex-dark"),
                language = root.optString("language", "auto"),
                fontSize = root.optDouble("font_size", 13.0).toFloat(),
                hosts = hosts,
                waitingItems = waiting,
                themes = if (themes.isEmpty()) listOf(ThemePalette.REX_DARK) else themes,
            )
        }

        private fun JSONObject.optNonNullString(key: String): String? =
            if (isNull(key)) null else optString(key).takeIf { it.isNotEmpty() }

        private fun parseThemes(arr: JSONArray?): List<ThemePalette> {
            if (arr == null) return emptyList()
            return (0 until arr.length()).map { i ->
                val o = arr.getJSONObject(i)
                ThemePalette(
                    id = o.optString("id"),
                    name = o.optString("name"),
                    dark = o.optBoolean("dark", true),
                    sidebarBg = o.optInt("sidebar_bg"),
                    sidebarHover = o.optInt("sidebar_hover"),
                    sidebarActive = o.optInt("sidebar_active"),
                    workspaceBg = o.optInt("workspace_bg"),
                    tabbarBg = o.optInt("tabbar_bg"),
                    tabActiveBg = o.optInt("tab_active_bg"),
                    tabHoverBg = o.optInt("tab_hover_bg"),
                    paneBg = o.optInt("pane_bg"),
                    paneHeaderBg = o.optInt("pane_header_bg"),
                    border = o.optInt("border"),
                    borderSubtle = o.optInt("border_subtle"),
                    text = o.optInt("text"),
                    textDim = o.optInt("text_dim"),
                    textFaint = o.optInt("text_faint"),
                    accent = o.optInt("accent"),
                    online = o.optInt("online"),
                    working = o.optInt("working"),
                    blocked = o.optInt("blocked"),
                    error = o.optInt("error"),
                    termFg = o.optInt("term_fg"),
                    termBg = o.optInt("term_bg"),
                    termCursor = o.optInt("term_cursor"),
                )
            }
        }

        private fun parseHosts(arr: JSONArray?): List<HostState> {
            if (arr == null) return emptyList()
            return (0 until arr.length()).map { i ->
                val o = arr.getJSONObject(i)
                val blocksMap = mutableMapOf<String, BlockMetaState>()
                val blocksObj = o.optJSONObject("blocks")
                if (blocksObj != null) {
                    val keys = blocksObj.keys()
                    while (keys.hasNext()) {
                        val k = keys.next()
                        val b = blocksObj.getJSONObject(k)
                        blocksMap[k] = BlockMetaState(
                            blockId = b.optString("block_id", k),
                            sessionId = b.optString("session_id"),
                            title = b.optString("title"),
                            program = b.optString("program"),
                            glyph = b.optString("glyph", "terminal"),
                            pwd = b.optNonNullString("pwd"),
                            rawPwd = b.optNonNullString("raw_pwd"),
                            statusState = b.optNonNullString("status_state"),
                            statusTitle = b.optNonNullString("status_title"),
                            statusMsg = b.optNonNullString("status_msg"),
                            unseen = b.optBoolean("unseen", false),
                            exited = b.optBoolean("exited", false),
                            lastActivityMs = b.optLong("last_activity_ms", 0L),
                            gitBranch = b.optNonNullString("git_branch"),
                            gitWorktreeCount = b.optInt("git_worktree_count", 0),
                            peerOwner = b.optNonNullString("peer_owner"),
                            agentChatKind = b.optNonNullString("agent_chat_kind"),
                        )
                    }
                }
                val jumpHopsArr = o.optJSONArray("jump_hops")
                val jumpHops = if (jumpHopsArr != null) {
                    (0 until jumpHopsArr.length()).mapNotNull { j ->
                        val jo = jumpHopsArr.optJSONObject(j) ?: return@mapNotNull null
                        val h = jo.optString("host").trim()
                        if (h.isEmpty()) null
                        else JumpHopState(host = h, hasPassword = jo.optBoolean("has_password", false))
                    }
                } else {
                    emptyList()
                }
                val metricsObj = o.optJSONObject("metrics")
                val metrics = if (metricsObj != null) {
                    HostMetricsState(
                        cpuPercent = metricsObj.optInt("cpu_percent", 0),
                        memPercent = metricsObj.optInt("mem_percent", 0),
                        cpuCores = if (metricsObj.has("cpu_cores") && !metricsObj.isNull("cpu_cores")) metricsObj.optInt("cpu_cores") else null,
                        memUsedBytes = if (metricsObj.has("mem_used_bytes") && !metricsObj.isNull("mem_used_bytes")) metricsObj.optLong("mem_used_bytes") else null,
                        memTotalBytes = if (metricsObj.has("mem_total_bytes") && !metricsObj.isNull("mem_total_bytes")) metricsObj.optLong("mem_total_bytes") else null,
                        loadAvg1m = if (metricsObj.has("load_avg_1m") && !metricsObj.isNull("load_avg_1m")) metricsObj.optDouble("load_avg_1m").toFloat() else null,
                    )
                } else {
                    null
                }
                HostState(
                    id = o.optString("id"),
                    label = o.optString("label"),
                    url = o.optString("url"),
                    backupUrl = o.optNonNullString("backup_url"),
                    activeUrl = o.optNonNullString("active_url"),
                    usingBackup = o.optBoolean("using_backup", false),
                    backend = o.optString("backend", "rex"),
                    jumpHost = o.optNonNullString("jump_host"),
                    jumpHops = jumpHops,
                    hasPassword = o.optBoolean("has_password", false),
                    hasPrivateKey = o.optBoolean("has_private_key", false),
                    status = o.optString("status", "offline"),
                    error = o.optNonNullString("error"),
                    missingServer = o.optBoolean("missing_server", false),
                    metrics = metrics,
                    sessions = parseSessions(o.optJSONArray("sessions")),
                    blocks = blocksMap,
                )
            }
        }

        private fun parseSessions(arr: JSONArray?): List<SessionState> {
            if (arr == null) return emptyList()
            return (0 until arr.length()).map { i ->
                val o = arr.getJSONObject(i)
                val glyphsArr = o.optJSONArray("glyphs")
                val glyphs = if (glyphsArr != null) {
                    (0 until glyphsArr.length()).map { glyphsArr.getString(it) }
                } else {
                    listOf("terminal")
                }
                SessionState(
                    sessionId = o.optString("session_id"),
                    label = o.optString("label"),
                    activeWindowId = o.optNonNullString("active_window_id"),
                    windows = parseWindows(o.optJSONArray("windows")),
                    orderedPanes = parseOrderedPanes(o.optJSONArray("ordered_panes")),
                    topStatusState = o.optNonNullString("top_status_state"),
                    topStatusTitle = o.optNonNullString("top_status_title"),
                    unseen = o.optBoolean("unseen", false),
                    lastActivityMs = o.optLong("last_activity_ms", 0L),
                    glyphs = glyphs,
                )
            }
        }

        private fun parseWindows(arr: JSONArray?): List<WindowViewState> {
            if (arr == null) return emptyList()
            return (0 until arr.length()).map { i ->
                val o = arr.getJSONObject(i)
                WindowViewState(
                    windowId = o.optString("window_id"),
                    label = o.optNonNullString("label"),
                    focusedBlockId = o.optNonNullString("focused_block_id"),
                    zoomedBlockId = o.optNonNullString("zoomed_block_id"),
                    layers = parseLayers(o.optJSONArray("layers")),
                )
            }
        }

        private fun parseLayers(arr: JSONArray?): List<LayerState> {
            if (arr == null) return emptyList()
            return (0 until arr.length()).map { i ->
                val o = arr.getJSONObject(i)
                val blocksArr = o.optJSONArray("blocks")
                val blocks = if (blocksArr != null) {
                    (0 until blocksArr.length()).map { j ->
                        val bo = blocksArr.getJSONObject(j)
                        BlockInfoState(
                            blockId = bo.optString("block_id"),
                            label = bo.optNonNullString("label"),
                        )
                    }
                } else {
                    emptyList()
                }
                val boundsArr = o.optJSONArray("bounds")
                val bounds = if (boundsArr != null) {
                    (0 until boundsArr.length()).map { boundsArr.optDouble(it, 0.0) }
                } else {
                    emptyList()
                }
                LayerState(
                    layerId = o.optString("layer_id"),
                    kind = o.optString("kind", "tiled"),
                    layout = o.optJSONObject("layout")?.let { parseLayoutNode(it) },
                    blocks = blocks,
                    bounds = bounds,
                )
            }
        }

        private fun parseLayoutNode(o: JSONObject): LayoutNodeState {
            val splitObj = o.optJSONObject("split")
            val split = if (splitObj != null) {
                LayoutSplitState(
                    direction = splitObj.optString("direction", "horizontal"),
                    ratio = splitObj.optDouble("ratio", 0.5),
                    before = parseLayoutNode(splitObj.getJSONObject("before")),
                    after = parseLayoutNode(splitObj.getJSONObject("after")),
                )
            } else {
                null
            }
            return LayoutNodeState(
                splitId = o.optNonNullString("split_id"),
                blockId = o.optNonNullString("block_id"),
                split = split,
            )
        }

        private fun parseOrderedPanes(arr: JSONArray?): List<OrderedPaneRef> {
            if (arr == null) return emptyList()
            return (0 until arr.length()).map { i ->
                val o = arr.getJSONObject(i)
                OrderedPaneRef(
                    hostId = o.optString("host_id"),
                    sessionId = o.optString("session_id"),
                    windowId = o.optString("window_id"),
                    windowIndex = o.optInt("window_index", 0),
                    windowCount = o.optInt("window_count", 1),
                    windowTitle = o.optString("window_title"),
                    blockId = o.optString("block_id"),
                    paneTitle = o.optString("pane_title"),
                    program = o.optString("program"),
                    pwd = o.optNonNullString("pwd"),
                    statusState = o.optNonNullString("status_state"),
                    unseen = o.optBoolean("unseen", false),
                    isFloating = o.optBoolean("is_floating", false),
                    paneIndexInWindow = o.optInt("pane_index_in_window", 0),
                    panesInWindow = o.optInt("panes_in_window", 1),
                    globalIndex = o.optInt("global_index", i),
                    totalPanes = o.optInt("total_panes", arr.length()),
                )
            }
        }

        private fun parseWaiting(arr: JSONArray?): List<WaitingItem> {
            if (arr == null) return emptyList()
            return (0 until arr.length()).map { i ->
                val o = arr.getJSONObject(i)
                WaitingItem(
                    hostId = o.optString("host_id"),
                    hostLabel = o.optString("host_label"),
                    sessionId = o.optString("session_id"),
                    sessionLabel = o.optString("session_label"),
                    windowId = o.optString("window_id"),
                    blockId = o.optString("block_id"),
                    title = o.optString("title"),
                    program = o.optString("program"),
                    glyph = o.optString("glyph", "terminal"),
                    state = o.optString("state"),
                    statusTitle = o.optNonNullString("status_title"),
                    statusMsg = o.optNonNullString("status_msg"),
                    updatedMs = o.optLong("updated_ms", 0L),
                )
            }
        }
    }
}
