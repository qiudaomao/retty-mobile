package com.retty.mobile.ui

import android.app.Application
import android.content.res.Configuration
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.retty.mobile.model.HostState
import com.retty.mobile.model.OrderedPaneRef
import com.retty.mobile.model.SessionState
import com.retty.mobile.model.ThemePalette
import com.retty.mobile.model.WaitingItem
import com.retty.mobile.model.WindowViewState
import com.retty.mobile.model.WorkspaceSnapshot
import com.retty.mobile.nativebridge.RettyNativeBridge
import com.retty.mobile.security.SshKeyStore
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import org.json.JSONObject

enum class CompactLevel {
    SIDEBAR,
    PANE_PAGER,
}

data class UiState(
    val workspace: WorkspaceSnapshot = WorkspaceSnapshot(),
    val systemDark: Boolean = true,
    val selectedHostId: String? = null,
    val selectedSessionId: String? = null,
    val selectedWindowId: String? = null,
    val focusedBlockId: String? = null,
    val compactLevel: CompactLevel = CompactLevel.SIDEBAR,
    val sidebarVisibleOnTablet: Boolean = true,
    val sidebarFilter: String = "",
    val collapsedHosts: Set<String> = emptySet(),
    val fitWidthOnPhone: Boolean = true,
    val ctrlArmed: Boolean = false,
    val altArmed: Boolean = false,
    val selectionActive: Boolean = false,
    val searchOpen: Boolean = false,
    val searchQuery: String = "",
    val showHostDialog: Boolean = false,
    val editingHost: HostState? = null,
    val showWaitingSheet: Boolean = false,
    val showSettingsSheet: Boolean = false,
    val showSessionPanesSheet: Boolean = false,
    val renameTarget: RenameTarget? = null,
    val toastMessage: String? = null,
) {
    val theme: ThemePalette
        get() = workspace.resolveTheme(systemDark)

    val activeHost: HostState?
        get() = workspace.hosts.firstOrNull { it.id == selectedHostId }
            ?: workspace.hosts.firstOrNull()

    val activeSession: SessionState?
        get() {
            val h = activeHost ?: return null
            return h.sessions.firstOrNull { it.sessionId == selectedSessionId }
                ?: h.sessions.firstOrNull()
        }

    val activeWindow: WindowViewState?
        get() {
            val s = activeSession ?: return null
            return s.windows.firstOrNull { it.windowId == selectedWindowId }
                ?: s.windows.firstOrNull { it.windowId == s.activeWindowId }
                ?: s.windows.firstOrNull()
        }

    val activeOrderedPanes: List<OrderedPaneRef>
        get() = activeSession?.orderedPanes.orEmpty()
}

sealed class RenameTarget {
    data class Session(val hostId: String, val sessionId: String, val current: String) : RenameTarget()
    data class Window(val hostId: String, val sessionId: String, val windowId: String, val current: String) : RenameTarget()
    data class Block(val hostId: String, val sessionId: String, val blockId: String, val current: String) : RenameTarget()
}

class RettyViewModel(app: Application) : AndroidViewModel(app) {
    private val keyStore = SshKeyStore(app)
    private val _ui = MutableStateFlow(
        UiState(systemDark = isSystemDark(app))
    )
    val ui: StateFlow<UiState> = _ui.asStateFlow()

    init {
        val sysDark = isSystemDark(app)
        RettyNativeBridge.nativeInit(app.filesDir.absolutePath, sysDark)
        refreshWorkspace(hydrateKeys = true)

        viewModelScope.launch(Dispatchers.IO) {
            RettyNativeBridge.workspaceChanges.collect {
                refreshWorkspace(hydrateKeys = false)
            }
        }
    }

    private fun isSystemDark(app: Application): Boolean {
        val mode = app.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK
        return mode == Configuration.UI_MODE_NIGHT_YES
    }

    fun updateSystemDark(dark: Boolean) {
        _ui.update { it.copy(systemDark = dark) }
    }

    fun refreshWorkspace(hydrateKeys: Boolean = false) {
        val json = RettyNativeBridge.nativeGetWorkspaceJson()
        val snap = runCatching { WorkspaceSnapshot.parse(json) }.getOrDefault(WorkspaceSnapshot())
        if (hydrateKeys) {
            keyStore.hydrateAll(snap.hosts.map { it.id })
        }
        _ui.update { cur ->
            val host = snap.hosts.firstOrNull { it.id == cur.selectedHostId } ?: snap.hosts.firstOrNull()
            val session = host?.sessions?.firstOrNull { it.sessionId == cur.selectedSessionId }
                ?: host?.sessions?.firstOrNull()
            val window = session?.windows?.firstOrNull { it.windowId == cur.selectedWindowId }
                ?: session?.windows?.firstOrNull { it.windowId == session.activeWindowId }
                ?: session?.windows?.firstOrNull()
            val blockId = session?.orderedPanes?.firstOrNull { it.blockId == cur.focusedBlockId }?.blockId
                ?: window?.focusedBlockId
                ?: session?.orderedPanes?.firstOrNull()?.blockId
            cur.copy(
                workspace = snap,
                selectedHostId = host?.id,
                selectedSessionId = session?.sessionId,
                selectedWindowId = window?.windowId,
                focusedBlockId = blockId,
            )
        }
    }

    private fun dispatch(payload: JSONObject, onSuccess: ((String) -> Unit)? = null) {
        viewModelScope.launch(Dispatchers.IO) {
            val resRaw = RettyNativeBridge.nativeDispatch(payload.toString())
            val res = runCatching { JSONObject(resRaw) }.getOrNull()
            if (res != null && res.optBoolean("ok", false)) {
                onSuccess?.invoke(res.optString("value", ""))
            } else if (res != null) {
                val err = res.optString("error", "Command failed")
                _ui.update { it.copy(toastMessage = err) }
            }
            refreshWorkspace()
        }
    }

    fun clearToast() = _ui.update { it.copy(toastMessage = null) }

    fun setSidebarFilter(q: String) = _ui.update { it.copy(sidebarFilter = q) }

    fun toggleHostCollapsed(hostId: String) = _ui.update { cur ->
        val next = if (hostId in cur.collapsedHosts) cur.collapsedHosts - hostId else cur.collapsedHosts + hostId
        cur.copy(collapsedHosts = next)
    }

    fun toggleTabletSidebar() = _ui.update { it.copy(sidebarVisibleOnTablet = !it.sidebarVisibleOnTablet) }

    fun toggleFitWidth() = _ui.update { it.copy(fitWidthOnPhone = !it.fitWidthOnPhone) }

    fun toggleCtrlArmed() = _ui.update { it.copy(ctrlArmed = !it.ctrlArmed) }
    fun toggleAltArmed() = _ui.update { it.copy(altArmed = !it.altArmed) }
    fun clearStickyMods() = _ui.update { it.copy(ctrlArmed = false, altArmed = false) }
    fun setSelectionActive(active: Boolean) = _ui.update { it.copy(selectionActive = active) }

    fun openSession(hostId: String, sessionId: String, enterCompactPane: Boolean) {
        _ui.update { cur ->
            val host = cur.workspace.hosts.firstOrNull { it.id == hostId }
            val session = host?.sessions?.firstOrNull { it.sessionId == sessionId }
            val window = session?.windows?.firstOrNull { it.windowId == session.activeWindowId }
                ?: session?.windows?.firstOrNull()
            val blockId = window?.focusedBlockId ?: session?.orderedPanes?.firstOrNull()?.blockId
            cur.copy(
                selectedHostId = hostId,
                selectedSessionId = sessionId,
                selectedWindowId = window?.windowId,
                focusedBlockId = blockId,
                compactLevel = if (enterCompactPane) CompactLevel.PANE_PAGER else cur.compactLevel,
                searchOpen = false,
                selectionActive = false,
            )
        }
        val b = _ui.value.focusedBlockId
        if (b != null) {
            markSeen(hostId, b)
        }
    }

    fun backToSidebar() = _ui.update {
        it.copy(compactLevel = CompactLevel.SIDEBAR, searchOpen = false, selectionActive = false)
    }

    fun selectWindow(hostId: String, sessionId: String, windowId: String) {
        _ui.update { cur ->
            val host = cur.workspace.hosts.firstOrNull { it.id == hostId }
            val session = host?.sessions?.firstOrNull { it.sessionId == sessionId }
            val win = session?.windows?.firstOrNull { it.windowId == windowId }
            val blockId = win?.focusedBlockId
                ?: session?.orderedPanes?.firstOrNull { it.windowId == windowId }?.blockId
            cur.copy(
                selectedHostId = hostId,
                selectedSessionId = sessionId,
                selectedWindowId = windowId,
                focusedBlockId = blockId,
            )
        }
        dispatch(
            JSONObject()
                .put("type", "focus_window")
                .put("host_id", hostId)
                .put("session_id", sessionId)
                .put("window_id", windowId)
        )
    }

    fun focusPane(hostId: String, sessionId: String, windowId: String, blockId: String, enterCompactPane: Boolean = false) {
        _ui.update { cur ->
            cur.copy(
                selectedHostId = hostId,
                selectedSessionId = sessionId,
                selectedWindowId = windowId,
                focusedBlockId = blockId,
                compactLevel = if (enterCompactPane) CompactLevel.PANE_PAGER else cur.compactLevel,
            )
        }
        markSeen(hostId, blockId)
        dispatch(
            JSONObject()
                .put("type", "focus_block")
                .put("host_id", hostId)
                .put("session_id", sessionId)
                .put("block_id", blockId)
        )
    }

    fun jumpToWaitingItem(item: WaitingItem, isCompact: Boolean) {
        _ui.update { it.copy(showWaitingSheet = false) }
        focusPane(item.hostId, item.sessionId, item.windowId, item.blockId, enterCompactPane = isCompact)
    }

    fun markSeen(hostId: String, blockId: String) {
        dispatch(
            JSONObject()
                .put("type", "mark_seen")
                .put("host_id", hostId)
                .put("block_id", blockId)
        )
    }

    // Host CRUD & SSH KeyStore
    fun openAddHostDialog() = _ui.update { it.copy(showHostDialog = true, editingHost = null) }
    fun openEditHostDialog(host: HostState) = _ui.update { it.copy(showHostDialog = true, editingHost = host) }
    fun closeHostDialog() = _ui.update { it.copy(showHostDialog = false, editingHost = null) }

    fun getSavedKeyPem(hostId: String): String? = keyStore.getKeyPem(hostId)
    fun getSavedKeyPassphrase(hostId: String): String? = keyStore.getPassphrase(hostId)

    fun saveHost(
        editingId: String?,
        label: String,
        url: String,
        backend: String,
        jumpHost: String?,
        sshPassword: String?,
        sshPrivateKeyPem: String?,
        sshKeyPassphrase: String?,
    ) {
        val obj = JSONObject()
            .put("type", if (editingId == null) "add_host" else "update_host")
            .put("label", label.trim())
            .put("url", url.trim())
            .put("backend", backend)
            .put("jump_host", jumpHost?.trim()?.takeIf { it.isNotEmpty() })
            .put("ssh_password", sshPassword?.takeIf { it.isNotEmpty() })
            .put("ssh_private_key", sshPrivateKeyPem?.takeIf { it.isNotBlank() })
            .put("ssh_key_passphrase", sshKeyPassphrase?.takeIf { it.isNotEmpty() })
        if (editingId != null) {
            obj.put("host_id", editingId)
        }
        closeHostDialog()
        dispatch(obj) { newId ->
            val targetId = editingId ?: newId
            if (targetId.isNotBlank()) {
                keyStore.saveKey(targetId, sshPrivateKeyPem, sshKeyPassphrase)
            }
        }
    }

    fun removeHost(hostId: String) {
        keyStore.removeKey(hostId)
        dispatch(JSONObject().put("type", "remove_host").put("host_id", hostId))
    }

    fun reconnectHost(hostId: String) {
        dispatch(JSONObject().put("type", "reconnect").put("host_id", hostId))
    }

    fun reconnectAllOnForeground() {
        dispatch(JSONObject().put("type", "reconnect_all"))
    }

    // Session / Tab / Pane mutations
    fun newSession(hostId: String) {
        dispatch(JSONObject().put("type", "new_session").put("host_id", hostId))
    }

    fun newTab(hostId: String, sessionId: String, anchorBlockId: String?) {
        dispatch(
            JSONObject()
                .put("type", "new_window")
                .put("host_id", hostId)
                .put("session_id", sessionId)
                .put("anchor_block_id", anchorBlockId)
        )
    }

    fun newFloatingPane(hostId: String, sessionId: String, windowId: String?, anchorBlockId: String?) {
        dispatch(
            JSONObject()
                .put("type", "new_floating_pane")
                .put("host_id", hostId)
                .put("session_id", sessionId)
                .put("window_id", windowId)
                .put("anchor_block_id", anchorBlockId)
        )
    }

    fun floatPane(hostId: String, sessionId: String, windowId: String?, blockId: String) {
        dispatch(
            JSONObject()
                .put("type", "float_block")
                .put("host_id", hostId)
                .put("session_id", sessionId)
                .put("window_id", windowId)
                .put("block_id", blockId)
        )
    }

    fun unfloatPane(hostId: String, sessionId: String, blockId: String, anchorTiledBlockId: String?) {
        dispatch(
            JSONObject()
                .put("type", "unfloat_block")
                .put("host_id", hostId)
                .put("session_id", sessionId)
                .put("block_id", blockId)
                .put("anchor_tiled_block_id", anchorTiledBlockId)
        )
    }

    fun splitPane(hostId: String, sessionId: String, anchorBlockId: String, direction: String) {
        dispatch(
            JSONObject()
                .put("type", "split_block")
                .put("host_id", hostId)
                .put("session_id", sessionId)
                .put("anchor_block_id", anchorBlockId)
                .put("direction", direction)
        )
    }

    fun closePane(hostId: String, sessionId: String, blockId: String) {
        dispatch(
            JSONObject()
                .put("type", "close_block")
                .put("host_id", hostId)
                .put("session_id", sessionId)
                .put("block_id", blockId)
        )
    }

    fun closeWindow(hostId: String, sessionId: String, windowId: String) {
        dispatch(
            JSONObject()
                .put("type", "close_window")
                .put("host_id", hostId)
                .put("session_id", sessionId)
                .put("window_id", windowId)
        )
    }

    fun closeSession(hostId: String, sessionId: String) {
        dispatch(
            JSONObject()
                .put("type", "close_session")
                .put("host_id", hostId)
                .put("session_id", sessionId)
        )
    }

    fun zoomPane(hostId: String, sessionId: String, blockId: String) {
        dispatch(
            JSONObject()
                .put("type", "zoom_block")
                .put("host_id", hostId)
                .put("session_id", sessionId)
                .put("block_id", blockId)
        )
    }

    fun clearPane(hostId: String, sessionId: String, blockId: String) {
        dispatch(
            JSONObject()
                .put("type", "clear_block")
                .put("host_id", hostId)
                .put("session_id", sessionId)
                .put("block_id", blockId)
        )
    }

    fun resizeSplitRatio(
        hostId: String,
        sessionId: String,
        direction: String,
        beforeBlockId: String,
        afterBlockId: String,
        ratio: Double,
    ) {
        dispatch(
            JSONObject()
                .put("type", "resize_pane")
                .put("host_id", hostId)
                .put("session_id", sessionId)
                .put("direction", direction)
                .put("before_block_id", beforeBlockId)
                .put("after_block_id", afterBlockId)
                .put("ratio", ratio.coerceIn(0.15, 0.85))
        )
    }

    fun submitRename(target: RenameTarget, newLabel: String) {
        _ui.update { it.copy(renameTarget = null) }
        val trimmed = newLabel.trim()
        if (trimmed.isEmpty()) return
        val obj = when (target) {
            is RenameTarget.Session -> JSONObject()
                .put("type", "rename_session")
                .put("host_id", target.hostId)
                .put("session_id", target.sessionId)
                .put("label", trimmed)
            is RenameTarget.Window -> JSONObject()
                .put("type", "rename_window")
                .put("host_id", target.hostId)
                .put("session_id", target.sessionId)
                .put("window_id", target.windowId)
                .put("label", trimmed)
            is RenameTarget.Block -> JSONObject()
                .put("type", "rename_block")
                .put("host_id", target.hostId)
                .put("session_id", target.sessionId)
                .put("block_id", target.blockId)
                .put("label", trimmed)
        }
        dispatch(obj)
    }

    // Appearance & Settings
    fun setAppearance(appearance: String, lightTheme: String, darkTheme: String) {
        dispatch(
            JSONObject()
                .put("type", "set_appearance")
                .put("appearance", appearance)
                .put("light_theme", lightTheme)
                .put("dark_theme", darkTheme)
                .put("system_dark", _ui.value.systemDark)
        )
    }

    fun setFontSize(sp: Float) {
        dispatch(JSONObject().put("type", "set_font_size").put("font_size", sp.toDouble()))
    }

    fun openWaitingSheet(show: Boolean) = _ui.update { it.copy(showWaitingSheet = show) }
    fun openSettingsSheet(show: Boolean) = _ui.update { it.copy(showSettingsSheet = show) }
    fun openSessionPanesSheet(show: Boolean) = _ui.update { it.copy(showSessionPanesSheet = show) }
    fun setRenameTarget(target: RenameTarget?) = _ui.update { it.copy(renameTarget = target) }
    fun setSearchOpen(open: Boolean) = _ui.update {
        if (!open) {
            val h = it.selectedHostId
            val b = it.focusedBlockId
            if (h != null && b != null) RettyNativeBridge.nativeSearchSet(h, b, "")
        }
        it.copy(searchOpen = open, searchQuery = if (open) it.searchQuery else "")
    }

    fun updateSearchQuery(query: String) {
        _ui.update { it.copy(searchQuery = query) }
        val h = _ui.value.selectedHostId ?: return
        val b = _ui.value.focusedBlockId ?: return
        RettyNativeBridge.nativeSearchSet(h, b, query)
    }

    fun stepSearch(next: Boolean) {
        val h = _ui.value.selectedHostId ?: return
        val b = _ui.value.focusedBlockId ?: return
        RettyNativeBridge.nativeSearchStep(h, b, next)
    }
}
