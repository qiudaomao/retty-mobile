package com.retty.mobile.ui

import android.app.Application
import android.content.ClipData
import android.content.ClipboardManager
import android.content.ContentValues
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.content.res.Configuration
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.retty.mobile.BuildConfig
import com.retty.mobile.model.HostState
import com.retty.mobile.model.OrderedPaneRef
import com.retty.mobile.model.SessionState
import com.retty.mobile.model.ThemePalette
import com.retty.mobile.model.WaitingItem
import com.retty.mobile.model.WindowViewState
import com.retty.mobile.model.WorkspaceSnapshot
import com.retty.mobile.nativebridge.AgentNotificationManager
import com.retty.mobile.nativebridge.DetectedLinkKind
import com.retty.mobile.nativebridge.DetectedTerminalLink
import com.retty.mobile.nativebridge.NetworkMonitor
import com.retty.mobile.nativebridge.RettyNativeBridge
import com.retty.mobile.security.SshKeyStore
import com.retty.mobile.update.ApkUpdater
import com.retty.mobile.update.ReleaseHistoryEntry
import com.retty.mobile.update.ReleaseUpdate
import com.retty.mobile.update.UpdateCheckOutcome
import com.retty.mobile.update.UpdateStatus
import kotlinx.coroutines.CancellationException
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONArray
import org.json.JSONObject
import java.io.ByteArrayOutputStream
import java.net.HttpURLConnection
import java.net.URL
import java.util.UUID

enum class CompactLevel {
    SIDEBAR,
    PANE_PAGER,
}

enum class AppIconOption(
    val id: String,
    val aliasClassName: String,
    val previewAssetPath: String,
    val labelKey: String,
) {
    CLASSIC("classic", "com.retty.mobile.LauncherClassic", "app_icons/classic.png", "settings.app_icon_classic"),
    TRICERATOPS_DARK("triceratops-dark", "com.retty.mobile.LauncherDinoDark", "app_icons/triceratops_dark.png", "settings.app_icon_dino_dark"),
    TRICERATOPS_LIGHT("triceratops-light", "com.retty.mobile.LauncherDinoLight", "app_icons/triceratops_light.png", "settings.app_icon_dino_light");

    fun label(lang: AppLanguage): String = L10n.tr(labelKey, lang)

    companion object {
        fun fromId(id: String?): AppIconOption =
            entries.firstOrNull { it.id == id } ?: CLASSIC
    }
}

data class SavedSelectionState(
    val hostId: String?,
    val hostUrl: String?,
    val sessionId: String?,
    val windowId: String?,
    val blockId: String?,
    val inCompactPane: Boolean,
)

data class UiState(
    val workspace: WorkspaceSnapshot = WorkspaceSnapshot(),
    val systemDark: Boolean = true,
    val selectedHostId: String? = null,
    val selectedSessionId: String? = null,
    val selectedWindowId: String? = null,
    val focusedBlockId: String? = null,
    val lastFocusedBlockByWindow: Map<String, String> = emptyMap(),
    val compactLevel: CompactLevel = CompactLevel.SIDEBAR,
    val isWideScreen: Boolean = false,
    val tabletPhoneMode: Boolean = false,
    val sidebarVisibleOnTablet: Boolean = true,
    val sessionSwitcherOpen: Boolean = false,
    val sidebarFilter: String = "",
    val collapsedHosts: Set<String> = emptySet(),
    val smoothScrolling: Boolean = true,
    val copyOnSelect: Boolean = true,
    val autoSwitchAgentChat: Boolean = false,
    val chatFollowLatest: Boolean = true,
    val hostMetricsStyle: String = "bars",
    val cachedHostMetrics: Map<String, com.retty.mobile.model.HostMetricsState> = emptyMap(),
    val terminalInputField: Boolean = false,
    val agentNotifications: Boolean = true,
    val fitWidthOnPhone: Boolean = true,
    val paneIconCutout: Boolean = true,
    val verticalTabs: Boolean = false,
    val workingIconEffect: WorkingIconEffect = WorkingIconEffect.COMET,
    val appIcon: AppIconOption = AppIconOption.CLASSIC,
    val appLanguage: AppLanguage = AppLanguage.SYSTEM,
    val customShortcuts: Map<RettyAction, List<ShortcutBinding>> = emptyMap(),
    val hostErrorTimedOut: Set<String> = emptySet(),
    val ctrlArmed: Boolean = false,
    val altArmed: Boolean = false,
    val selectionActive: Boolean = false,
    val imeVisible: Boolean = false,
    val searchOpen: Boolean = false,
    val searchQuery: String = "",
    val actionMenuOpen: Boolean = false,
    val showHostDialog: Boolean = false,
    val editingHost: HostState? = null,
    val installGuideHost: HostState? = null,
    val showWaitingSheet: Boolean = false,
    val showSettingsSheet: Boolean = false,
    val showShortcutsSheet: Boolean = false,
    val showSessionPanesSheet: Boolean = false,
    val renameTarget: RenameTarget? = null,
    val imagePreview: ImagePreviewState? = null,
    val appVersion: String = "0.1.6",
    val autoCheckUpdates: Boolean = true,
    val updateRepo: String = ApkUpdater.DEFAULT_REPO,
    val hasUpdateToken: Boolean = false,
    val updateStatus: UpdateStatus = UpdateStatus.Idle,
    val showUpdateDialog: Boolean = false,
    val showRecentUpdatesSheet: Boolean = false,
    val recentUpdatesLoading: Boolean = false,
    val recentUpdatesError: String? = null,
    val recentUpdates: List<ReleaseHistoryEntry> = emptyList(),
    val toastMessage: String? = null,
    val agentChatPaneKeys: Set<String> = emptySet(),
    val chatQueues: Map<String, List<QueuedUserMessage>> = emptyMap(),
    val chatQueueSending: Set<String> = emptySet(),
    val chatQueueUploadStatus: Map<String, String> = emptyMap(),
    val chatQueueDispatchTick: Map<String, Int> = emptyMap(),
) {
    fun isAgentChatActive(hostId: String, blockId: String): Boolean =
        agentChatPaneKeys.contains("$hostId:$blockId")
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

    fun shortcutsFor(action: RettyAction): List<ShortcutBinding> =
        customShortcuts[action] ?: action.defaultShortcuts
}

data class JumpHopDraftInput(
    val host: String,
    val password: String = "",
)

data class GeneratedSshKeyInfo(
    val privateKeyPem: String,
    val publicKey: String,
    val fingerprint: String,
)

data class PublicKeyInfo(
    val publicKey: String,
    val fingerprint: String,
)

sealed class ImagePreviewSource {
    data class RemoteFile(val hostId: String, val blockId: String, val rawPath: String) : ImagePreviewSource()
    data class RemoteUrl(val urlString: String) : ImagePreviewSource()
    data class InlineKitty(val title: String) : ImagePreviewSource()
}

data class ImagePreviewState(
    val requestId: String = UUID.randomUUID().toString(),
    val source: ImagePreviewSource,
    val title: String,
    val subtitle: String,
    val isLoading: Boolean,
    val bitmap: Bitmap? = null,
    val rawBytes: ByteArray? = null,
    val errorMessage: String? = null,
) {
    val copyableTarget: String?
        get() = when (source) {
            is ImagePreviewSource.RemoteFile -> subtitle.ifBlank { source.rawPath }
            is ImagePreviewSource.RemoteUrl -> source.urlString
            is ImagePreviewSource.InlineKitty -> null
        }

    val externalUrl: String?
        get() = (source as? ImagePreviewSource.RemoteUrl)?.urlString
}

sealed class RenameTarget {
    data class Session(val hostId: String, val sessionId: String, val current: String) : RenameTarget()
    data class Window(val hostId: String, val sessionId: String, val windowId: String, val current: String) : RenameTarget()
    data class Block(val hostId: String, val sessionId: String, val blockId: String, val current: String) : RenameTarget()
}

class RettyViewModel(app: Application) : AndroidViewModel(app) {
    private val keyStore = SshKeyStore(app)
    private val prefs: SharedPreferences = app.getSharedPreferences("retty_prefs", Context.MODE_PRIVATE)
    private val hostTimeoutJobs = mutableMapOf<String, Job>()
    private var updateJob: Job? = null
    private var pendingRestore: SavedSelectionState? = loadSavedSelection()
    private var backgroundEnteredAtMs: Long? = null
    private var networkMonitor: NetworkMonitor? = null
    private var isInBackground: Boolean = false
    private var pendingNetworkReconnect: Boolean = false
    private var lastNetworkToastMs: Long = 0L
    private var isCompactFormFactor: Boolean = (app.resources.configuration.smallestScreenWidthDp < 600)
    private val pendingInstallGuideHostIds = java.util.Collections.synchronizedSet(mutableSetOf<String>())
    private val seededAgentHosts = mutableSetOf<String>()
    private val knownPaneAgents = mutableMapOf<String, String>()
    private val knownPaneStates = mutableMapOf<String, String?>()

    private data class ChatQueueTarget(val hostId: String, val sessionId: String, val blockId: String)
    private data class ChatQueueDispatchGate(val dispatchedAtMs: Long, val sawBusy: Boolean)

    private val chatQueueTargets = mutableMapOf<String, ChatQueueTarget>()
    private val chatQueueFlushJobs = mutableMapOf<String, Job>()
    private val chatQueueFallbackJobs = mutableMapOf<String, Job>()
    private val chatQueueDispatchState = mutableMapOf<String, ChatQueueDispatchGate>()

    private val _ui = MutableStateFlow(loadInitialUiState(app))
    val ui: StateFlow<UiState> = _ui.asStateFlow()

    init {
        val initial = _ui.value
        L10n.currentLanguage = initial.appLanguage
        ActiveShortcutRegistry.update(initial.customShortcuts)

        val deviceLabel = runCatching {
            android.provider.Settings.Global.getString(
                app.contentResolver,
                android.provider.Settings.Global.DEVICE_NAME,
            )
        }.getOrNull()?.trim()?.takeIf { it.isNotEmpty() && !it.equals("localhost", ignoreCase = true) }
            ?: android.os.Build.MODEL?.trim()?.takeIf { it.isNotEmpty() }
            ?: "Android"
        RettyNativeBridge.nativeSetDeviceLabel(deviceLabel)
        RettyNativeBridge.nativeInit(app.filesDir.absolutePath, initial.systemDark)
        RettyNativeBridge.setHostMetricsEnabled(initial.hostMetricsStyle != "off")
        refreshWorkspace(hydrateKeys = true)

        viewModelScope.launch(Dispatchers.IO) {
            RettyNativeBridge.workspaceChanges.collect {
                refreshWorkspace(hydrateKeys = false)
            }
        }

        // Silent background update check shortly after launch (only in direct GitHub release builds)
        if (BuildConfig.ENABLE_SELF_UPDATE && !BuildConfig.DEBUG && initial.autoCheckUpdates) {
            viewModelScope.launch {
                delay(2_500)
                val lastCheck = prefs.getLong(KEY_LAST_UPDATE_CHECK_MS, 0L)
                if (System.currentTimeMillis() - lastCheck >= UPDATE_CHECK_INTERVAL_MS) {
                    checkForUpdates(manual = false)
                }
            }
        }

        AgentNotificationManager.ensureChannel(app, initial.appLanguage)
        networkMonitor = NetworkMonitor(app) { onNetworkChanged() }.also { it.start() }
    }

    override fun onCleared() {
        networkMonitor?.stop()
        networkMonitor = null
        super.onCleared()
    }

    private fun formFactorPrefix(): String = if (isCompactFormFactor) "phone" else "tablet"
    private fun verticalTabsPrefKey(): String = "${formFactorPrefix()}_$KEY_VERTICAL_TABS"
    private fun fontSizePrefKey(): String = "${formFactorPrefix()}_$KEY_FONT_SIZE"

    private fun readVerticalTabsPref(): Boolean {
        val prefixed = verticalTabsPrefKey()
        return if (prefs.contains(prefixed)) {
            prefs.getBoolean(prefixed, false)
        } else {
            prefs.getBoolean(KEY_VERTICAL_TABS, false)
        }
    }

    private fun applySavedFontSizeForFormFactor() {
        val key = fontSizePrefKey()
        if (prefs.contains(key)) {
            val saved = prefs.getFloat(key, 13f).coerceIn(9f, 28f)
            if (kotlin.math.abs(_ui.value.workspace.fontSize - saved) > 0.2f) {
                dispatch(JSONObject().put("type", "set_font_size").put("font_size", saved.toDouble()))
            }
        }
    }

    fun setFormFactorCompact(compact: Boolean) {
        if (isCompactFormFactor == compact) {
            applySavedFontSizeForFormFactor()
            return
        }
        isCompactFormFactor = compact
        val vt = readVerticalTabsPref()
        _ui.update { it.copy(verticalTabs = vt) }
        applySavedFontSizeForFormFactor()
    }

    fun setWideScreen(wide: Boolean) {
        if (_ui.value.isWideScreen == wide) return
        _ui.update { it.copy(isWideScreen = wide) }
    }

    fun setTabletPhoneMode(enabled: Boolean) {
        val cur = _ui.value
        if (cur.tabletPhoneMode == enabled) return
        prefs.edit().putBoolean(KEY_TABLET_PHONE_MODE, enabled).apply()
        val host = cur.activeHost
        val session = cur.activeSession
        val next = if (enabled) {
            if (host != null && session != null) {
                cur.copy(
                    tabletPhoneMode = true,
                    selectedHostId = host.id,
                    selectedSessionId = session.sessionId,
                    compactLevel = CompactLevel.PANE_PAGER,
                    sessionSwitcherOpen = false,
                    searchOpen = false,
                    selectionActive = false,
                )
            } else {
                cur.copy(
                    tabletPhoneMode = true,
                    compactLevel = CompactLevel.SIDEBAR,
                    sessionSwitcherOpen = false,
                    searchOpen = false,
                    selectionActive = false,
                )
            }
        } else {
            cur.copy(
                tabletPhoneMode = false,
                searchOpen = false,
                selectionActive = false,
            )
        }
        _ui.value = next
        persistSelection(next)
    }

    fun toggleTabletPhoneMode() {
        setTabletPhoneMode(!_ui.value.tabletPhoneMode)
    }

    private fun loadInitialUiState(app: Application): UiState {
        val sysDark = isSystemDark(app)
        val lang = AppLanguage.fromCode(prefs.getString(KEY_LANGUAGE, null))
        val glow = WorkingIconEffect.fromId(prefs.getString(KEY_WORKING_GLOW, null))
        val appIcon = detectCurrentAppIcon(app)
        val customShortcuts = loadCustomShortcuts()
        return UiState(
            systemDark = sysDark,
            tabletPhoneMode = prefs.getBoolean(KEY_TABLET_PHONE_MODE, false),
            smoothScrolling = prefs.getBoolean(KEY_SMOOTH_SCROLL, true),
            copyOnSelect = prefs.getBoolean(KEY_COPY_ON_SELECT, true),
            autoSwitchAgentChat = prefs.getBoolean(KEY_AUTO_SWITCH_AGENT_CHAT, false),
            chatFollowLatest = prefs.getBoolean(KEY_CHAT_FOLLOW_LATEST, true),
            hostMetricsStyle = when (prefs.getString(KEY_HOST_METRICS_STYLE, "bars")) {
                "off", "ring", "bars" -> prefs.getString(KEY_HOST_METRICS_STYLE, "bars") ?: "bars"
                else -> "bars"
            },
            terminalInputField = prefs.getBoolean(KEY_TERMINAL_INPUT_FIELD, false),
            agentNotifications = prefs.getBoolean(KEY_AGENT_NOTIFICATIONS, true),
            fitWidthOnPhone = prefs.getBoolean(KEY_FIT_WIDTH, true),
            paneIconCutout = prefs.getBoolean(KEY_PANE_CUTOUT, true),
            verticalTabs = readVerticalTabsPref(),
            workingIconEffect = glow,
            appIcon = appIcon,
            appLanguage = lang,
            customShortcuts = customShortcuts,
            appVersion = ApkUpdater.currentAppVersion(app),
            autoCheckUpdates = prefs.getBoolean(KEY_AUTO_CHECK_UPDATES, true),
            updateRepo = prefs.getString(KEY_UPDATE_REPO, null)?.takeIf { it.isNotBlank() }
                ?: ApkUpdater.DEFAULT_REPO,
            hasUpdateToken = !keyStore.getUpdateToken().isNullOrBlank(),
            agentChatPaneKeys = prefs.getStringSet(KEY_AGENT_CHAT_PANES, emptySet())?.toSet() ?: emptySet(),
        )
    }

    private fun loadCustomShortcuts(): Map<RettyAction, List<ShortcutBinding>> {
        val out = mutableMapOf<RettyAction, List<ShortcutBinding>>()
        for (action in RettyAction.entries) {
            val raw = prefs.getString("$KEY_SHORTCUT_PREFIX${action.id}", null)
            if (raw != null) {
                ShortcutBinding.parseList(raw)?.let { out[action] = it }
            }
        }
        return out
    }

    private fun loadSavedSelection(): SavedSelectionState? {
        val hostId = prefs.getString(KEY_LAST_HOST_ID, null)
        val hostUrl = prefs.getString(KEY_LAST_HOST_URL, null)
        val sessionId = prefs.getString(KEY_LAST_SESSION_ID, null)
        if (hostId.isNullOrBlank() && hostUrl.isNullOrBlank() && sessionId.isNullOrBlank()) return null
        return SavedSelectionState(
            hostId = hostId,
            hostUrl = hostUrl,
            sessionId = sessionId,
            windowId = prefs.getString(KEY_LAST_WINDOW_ID, null),
            blockId = prefs.getString(KEY_LAST_BLOCK_ID, null),
            inCompactPane = prefs.getBoolean(KEY_LAST_IN_PANE, false),
        )
    }

    private fun persistSelection(state: UiState) {
        if (pendingRestore != null) return
        val host = state.workspace.hosts.firstOrNull { it.id == state.selectedHostId }
        prefs.edit()
            .putString(KEY_LAST_HOST_ID, state.selectedHostId)
            .putString(KEY_LAST_HOST_URL, host?.url)
            .putString(KEY_LAST_SESSION_ID, state.selectedSessionId)
            .putString(KEY_LAST_WINDOW_ID, state.selectedWindowId)
            .putString(KEY_LAST_BLOCK_ID, state.focusedBlockId)
            .putBoolean(KEY_LAST_IN_PANE, state.compactLevel == CompactLevel.PANE_PAGER)
            .apply()
    }

    private fun isSystemDark(app: Application): Boolean {
        val mode = app.resources.configuration.uiMode and Configuration.UI_MODE_NIGHT_MASK
        return mode == Configuration.UI_MODE_NIGHT_YES
    }

    fun updateSystemDark(dark: Boolean) {
        val prev = _ui.value
        if (prev.systemDark == dark) return
        _ui.update { it.copy(systemDark = dark) }
        val ws = prev.workspace
        if (ws.appearance.equals("auto", ignoreCase = true) ||
            ws.appearance.equals("system", ignoreCase = true)
        ) {
            dispatch(
                JSONObject()
                    .put("type", "set_appearance")
                    .put("appearance", ws.appearance)
                    .put("light_theme", ws.lightTheme)
                    .put("dark_theme", ws.darkTheme)
                    .put("system_dark", dark)
            )
        }
    }

    fun refreshWorkspace(hydrateKeys: Boolean = false) {
        val json = RettyNativeBridge.nativeGetWorkspaceJson()
        val snap = runCatching { WorkspaceSnapshot.parse(json) }.getOrDefault(WorkspaceSnapshot())
        if (hydrateKeys) {
            keyStore.hydrateAll(snap.hosts.map { it.id })
        }
        reconcileHostErrorTimers(snap.hosts)
        reconcileAutoSwitchAgentChat(snap.hosts)
        reconcileChatQueues(snap.hosts)

        _ui.update { cur ->
            val nextMetricsCache = if (cur.hostMetricsStyle == "off") {
                emptyMap()
            } else {
                val liveIds = snap.hosts.map { it.id }.toSet()
                val merged = cur.cachedHostMetrics.filterKeys { it in liveIds }.toMutableMap()
                for (h in snap.hosts) {
                    if (h.metrics != null) {
                        merged[h.id] = h.metrics
                    }
                }
                merged
            }
            val restore = pendingRestore
            if (restore != null) {
                val restoredHost = snap.hosts.firstOrNull { it.id == restore.hostId }
                    ?: restore.hostUrl?.let { u -> snap.hosts.firstOrNull { it.url == u } }
                if (restoredHost != null && restoredHost.sessions.isNotEmpty()) {
                    val restoredSession = restoredHost.sessions.firstOrNull { it.sessionId == restore.sessionId }
                        ?: restoredHost.sessions.firstOrNull()
                    val restoredWindow = restoredSession?.windows?.firstOrNull { it.windowId == restore.windowId }
                        ?: restoredSession?.windows?.firstOrNull { it.windowId == restoredSession.activeWindowId }
                        ?: restoredSession?.windows?.firstOrNull()
                    val restoredBlock = restoredSession?.orderedPanes?.firstOrNull { it.blockId == restore.blockId }?.blockId
                        ?: restoredWindow?.focusedBlockId
                        ?: restoredSession?.orderedPanes?.firstOrNull()?.blockId
                    pendingRestore = null
                    val nextFocusMap = cur.lastFocusedBlockByWindow.toMutableMap()
                    if (restoredWindow != null && restoredBlock != null) {
                        nextFocusMap[restoredWindow.windowId] = restoredBlock
                    }
                    return@update cur.copy(
                        workspace = snap,
                        cachedHostMetrics = nextMetricsCache,
                        selectedHostId = restoredHost.id,
                        selectedSessionId = restoredSession?.sessionId,
                        selectedWindowId = restoredWindow?.windowId,
                        focusedBlockId = restoredBlock,
                        lastFocusedBlockByWindow = nextFocusMap,
                        compactLevel = if (restore.inCompactPane && restoredSession != null) {
                            CompactLevel.PANE_PAGER
                        } else {
                            cur.compactLevel
                        },
                    )
                }
                // Keep waiting while saved host is still connecting
                if (restoredHost != null && restoredHost.status != "online") {
                    return@update cur.copy(
                        workspace = snap,
                        cachedHostMetrics = nextMetricsCache,
                        selectedHostId = restoredHost.id,
                    )
                }
            }

            val host = snap.hosts.firstOrNull { it.id == cur.selectedHostId } ?: snap.hosts.firstOrNull()
            val session = host?.sessions?.firstOrNull { it.sessionId == cur.selectedSessionId }
                ?: host?.sessions?.firstOrNull()
            val window = session?.windows?.firstOrNull { it.windowId == cur.selectedWindowId }
                ?: session?.windows?.firstOrNull { it.windowId == session.activeWindowId }
                ?: session?.windows?.firstOrNull()
            val blockId = session?.orderedPanes?.firstOrNull { it.blockId == cur.focusedBlockId }?.blockId
                ?: window?.let { cur.lastFocusedBlockByWindow[it.windowId] }
                    ?.takeIf { saved -> session?.orderedPanes?.any { it.blockId == saved } == true }
                ?: window?.focusedBlockId
                ?: session?.orderedPanes?.firstOrNull()?.blockId
            val nextFocusMap = cur.lastFocusedBlockByWindow.toMutableMap()
            if (window != null && blockId != null) {
                nextFocusMap[window.windowId] = blockId
            }
            cur.copy(
                workspace = snap,
                cachedHostMetrics = nextMetricsCache,
                selectedHostId = host?.id,
                selectedSessionId = session?.sessionId,
                selectedWindowId = window?.windowId,
                focusedBlockId = blockId,
                lastFocusedBlockByWindow = nextFocusMap,
            )
        }
    }

    /**
     * Breathing yellow indicator with an 8-second grace window before surfacing red error state.
     */
    private fun reconcileHostErrorTimers(hosts: List<HostState>) {
        val currentIds = hosts.map { it.id }.toSet()
        // Cancel timers for removed hosts
        val removed = hostTimeoutJobs.keys.filter { it !in currentIds }
        for (id in removed) {
            hostTimeoutJobs.remove(id)?.cancel()
            pendingInstallGuideHostIds.remove(id)
        }
        if (removed.isNotEmpty()) {
            _ui.update { it.copy(hostErrorTimedOut = it.hostErrorTimedOut - removed.toSet()) }
        }

        for (host in hosts) {
            if (host.status == "online") {
                hostTimeoutJobs.remove(host.id)?.cancel()
                pendingInstallGuideHostIds.remove(host.id)
                if (host.id in _ui.value.hostErrorTimedOut || _ui.value.installGuideHost?.id == host.id) {
                    _ui.update {
                        it.copy(
                            hostErrorTimedOut = it.hostErrorTimedOut - host.id,
                            installGuideHost = if (it.installGuideHost?.id == host.id) null else it.installGuideHost,
                        )
                    }
                }
            } else if (host.missingServer) {
                hostTimeoutJobs.remove(host.id)?.cancel()
                val shouldOpenGuide = pendingInstallGuideHostIds.remove(host.id)
                _ui.update {
                    it.copy(
                        hostErrorTimedOut = it.hostErrorTimedOut + host.id,
                        installGuideHost = if (shouldOpenGuide) host else it.installGuideHost,
                    )
                }
            } else {
                // Start 8s grace timer if not already running and not yet timed out
                if (host.id !in _ui.value.hostErrorTimedOut && !hostTimeoutJobs.containsKey(host.id)) {
                    hostTimeoutJobs[host.id] = viewModelScope.launch {
                        delay(ERROR_GRACE_MS)
                        hostTimeoutJobs.remove(host.id)
                        val latest = _ui.value.workspace.hosts.firstOrNull { it.id == host.id }
                        if (latest != null && latest.status != "online") {
                            _ui.update { it.copy(hostErrorTimedOut = it.hostErrorTimedOut + host.id) }
                        }
                    }
                }
            }
        }
    }

    private fun resetHostErrorGrace(hostIds: Collection<String>) {
        for (id in hostIds) {
            hostTimeoutJobs.remove(id)?.cancel()
        }
        _ui.update { it.copy(hostErrorTimedOut = it.hostErrorTimedOut - hostIds.toSet()) }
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
    fun showToast(msg: String) = _ui.update { it.copy(toastMessage = msg) }

    // ─── Persistent Per-Pane Agent Chat Queues (Survive Tab/Session/Mode Switches) ───
    private fun chatQueueKey(hostId: String, blockId: String): String = "$hostId:$blockId"

    internal fun enqueueChatMessage(
        hostId: String,
        sessionId: String,
        blockId: String,
        text: String,
        attachments: List<PendingChatAttachment>,
    ) {
        val key = chatQueueKey(hostId, blockId)
        chatQueueTargets[key] = ChatQueueTarget(hostId, sessionId, blockId)
        val item = QueuedUserMessage(text = text, attachments = attachments)
        _ui.update { cur ->
            val nextList = (cur.chatQueues[key].orEmpty()) + item
            cur.copy(chatQueues = cur.chatQueues + (key to nextList))
        }
        reconcileChatQueueForPane(key, _ui.value.workspace.hosts)
    }

    internal fun removeQueuedChatMessage(hostId: String, blockId: String, id: String): QueuedUserMessage? {
        val key = chatQueueKey(hostId, blockId)
        val curList = _ui.value.chatQueues[key] ?: return null
        val idx = curList.indexOfFirst { it.id == id }
        if (idx < 0) return null
        val removed = curList[idx]
        val nextList = curList.toMutableList().apply { removeAt(idx) }
        _ui.update { cur ->
            val nextMap = if (nextList.isEmpty()) {
                cur.chatQueues - key
            } else {
                cur.chatQueues + (key to nextList)
            }
            cur.copy(chatQueues = nextMap)
        }
        if (nextList.isEmpty()) {
            chatQueueFlushJobs.remove(key)?.cancel()
            if (!chatQueueDispatchState.containsKey(key)) {
                chatQueueTargets.remove(key)
            }
        }
        return removed
    }

    internal fun clearChatQueue(hostId: String, blockId: String) {
        clearChatQueueByKey(chatQueueKey(hostId, blockId))
    }

    private fun clearChatQueueByKey(key: String) {
        chatQueueFlushJobs.remove(key)?.cancel()
        chatQueueFallbackJobs.remove(key)?.cancel()
        chatQueueDispatchState.remove(key)
        chatQueueTargets.remove(key)
        _ui.update { cur ->
            cur.copy(
                chatQueues = cur.chatQueues - key,
                chatQueueUploadStatus = cur.chatQueueUploadStatus - key,
            )
        }
    }

    internal fun markChatPromptDispatched(hostId: String, sessionId: String, blockId: String) {
        val key = chatQueueKey(hostId, blockId)
        chatQueueTargets[key] = ChatQueueTarget(hostId, sessionId, blockId)
        val now = System.currentTimeMillis()
        chatQueueDispatchState[key] = ChatQueueDispatchGate(now, sawBusy = false)
        chatQueueFlushJobs.remove(key)?.cancel()
        armChatQueueFallback(key, now)
    }

    internal fun sendQueuedChatMessageNow(
        hostId: String,
        sessionId: String,
        blockId: String,
        id: String,
        agentKey: String,
        isBusy: Boolean,
    ) {
        val key = chatQueueKey(hostId, blockId)
        if (key in _ui.value.chatQueueSending) return
        val item = removeQueuedChatMessage(hostId, blockId, id) ?: return
        chatQueueTargets[key] = ChatQueueTarget(hostId, sessionId, blockId)
        dispatchQueuedChatItem(
            key = key,
            hostId = hostId,
            sessionId = sessionId,
            blockId = blockId,
            item = item,
            sendImmediately = true,
            agentKey = agentKey,
            wasBusy = isBusy,
        )
    }

    private fun armChatQueueFallback(key: String, dispatchedAtMs: Long) {
        chatQueueFallbackJobs.remove(key)?.cancel()
        chatQueueFallbackJobs[key] = viewModelScope.launch {
            delay(6_500L)
            chatQueueFallbackJobs.remove(key)
            val gate = chatQueueDispatchState[key]
            if (gate != null && gate.dispatchedAtMs == dispatchedAtMs) {
                reconcileChatQueueForPane(key, _ui.value.workspace.hosts)
            }
        }
    }

    private fun dispatchQueuedChatItem(
        key: String,
        hostId: String,
        sessionId: String,
        blockId: String,
        item: QueuedUserMessage,
        sendImmediately: Boolean,
        agentKey: String,
        wasBusy: Boolean,
    ) {
        chatQueueFlushJobs.remove(key)?.cancel()
        _ui.update { it.copy(chatQueueSending = it.chatQueueSending + key) }
        val useAltM = sendImmediately && agentKey == "agy" && wasBusy
        val isZh = _ui.value.appLanguage.resolvedCode == "zh-Hans"

        viewModelScope.launch {
            try {
                if (item.attachments.isNotEmpty()) {
                    val total = item.attachments.size
                    item.attachments.forEachIndexed { idx, att ->
                        val msg = if (isZh) {
                            "正在上传附件 ${idx + 1}/$total: ${att.name}…"
                        } else {
                            "Uploading ${idx + 1}/$total: ${att.name}…"
                        }
                        _ui.update { it.copy(chatQueueUploadStatus = it.chatQueueUploadStatus + (key to msg)) }
                        RettyNativeBridge.attachFileAndWait(hostId, sessionId, blockId, att.name, att.bytes)
                            .getOrThrow()
                    }
                    delay(450L)
                    _ui.update { it.copy(chatQueueUploadStatus = it.chatQueueUploadStatus - key) }
                }

                if (item.text.isNotEmpty()) {
                    val payload = if (item.attachments.isEmpty()) item.text else " ${item.text}"
                    RettyNativeBridge.sendAgentChatPrompt(
                        hostId = hostId,
                        sessionId = sessionId,
                        blockId = blockId,
                        text = payload,
                        submitKey = if (useAltM) "alt_m" else null,
                    ).onFailure { showToast(it.message ?: "Send failed") }
                } else if (item.attachments.isNotEmpty()) {
                    RettyNativeBridge.sendAgentQuickInput(
                        hostId,
                        sessionId,
                        blockId,
                        if (useAltM) "alt_m" else "enter",
                    ).onFailure { showToast(it.message ?: "Send failed") }
                }

                val now = System.currentTimeMillis()
                chatQueueDispatchState[key] = ChatQueueDispatchGate(now, sawBusy = false)
                _ui.update { cur ->
                    val nextTick = (cur.chatQueueDispatchTick[key] ?: 0) + 1
                    cur.copy(chatQueueDispatchTick = cur.chatQueueDispatchTick + (key to nextTick))
                }
                armChatQueueFallback(key, now)
            } catch (ce: CancellationException) {
                throw ce
            } catch (e: Exception) {
                showToast(e.message ?: "Send failed")
            } finally {
                _ui.update {
                    it.copy(
                        chatQueueUploadStatus = it.chatQueueUploadStatus - key,
                        chatQueueSending = it.chatQueueSending - key,
                    )
                }
            }
        }
    }

    private fun reconcileChatQueues(hosts: List<HostState>) {
        val keys = (_ui.value.chatQueues.keys + chatQueueDispatchState.keys).toSet()
        if (keys.isEmpty()) return
        for (key in keys) {
            reconcileChatQueueForPane(key, hosts)
        }
    }

    private fun reconcileChatQueueForPane(key: String, hosts: List<HostState>) {
        val target = chatQueueTargets[key]
        if (target == null) {
            clearChatQueueByKey(key)
            return
        }
        val host = hosts.firstOrNull { it.id == target.hostId }
        if (host == null) {
            clearChatQueueByKey(key)
            return
        }
        if (host.status != "online") {
            chatQueueFlushJobs.remove(key)?.cancel()
            return
        }
        val meta = host.blocks[target.blockId]
        val agentKind = meta?.agentChatKind
        if (meta == null || agentKind == null) {
            // Foreground agent exited back to raw shell or block closed — clear queued AI prompts safely.
            clearChatQueueByKey(key)
            return
        }
        val resolvedSessionId = host.sessions
            .firstOrNull { s -> s.orderedPanes.any { it.blockId == target.blockId } }
            ?.sessionId
            ?: target.sessionId
        chatQueueTargets[key] = target.copy(sessionId = resolvedSessionId)

        val isBusy = meta.statusState == "working" || meta.statusState == "blocked"
        if (isBusy) {
            chatQueueFlushJobs.remove(key)?.cancel()
            val gate = chatQueueDispatchState[key]
            if (gate != null && !gate.sawBusy) {
                chatQueueDispatchState[key] = gate.copy(sawBusy = true)
            }
            return
        }

        val gate = chatQueueDispatchState[key]
        if (gate != null) {
            if (gate.sawBusy || (System.currentTimeMillis() - gate.dispatchedAtMs) >= 6_000L) {
                chatQueueDispatchState.remove(key)
                chatQueueFallbackJobs.remove(key)?.cancel()
            } else {
                return
            }
        }

        val queue = _ui.value.chatQueues[key].orEmpty()
        if (queue.isEmpty()) {
            if (!chatQueueDispatchState.containsKey(key)) {
                chatQueueTargets.remove(key)
            }
            return
        }
        if (key in _ui.value.chatQueueSending || chatQueueFlushJobs.containsKey(key)) return

        val hid = target.hostId
        val bid = target.blockId
        chatQueueFlushJobs[key] = viewModelScope.launch {
            delay(650L)
            chatQueueFlushJobs.remove(key)
            val curState = _ui.value
            val latestHost = curState.workspace.hosts.firstOrNull { it.id == hid } ?: return@launch
            if (latestHost.status != "online") return@launch
            val latestMeta = latestHost.blocks[bid] ?: return@launch
            val latestKind = latestMeta.agentChatKind ?: return@launch
            if (latestMeta.statusState == "working" || latestMeta.statusState == "blocked") return@launch
            if (key in curState.chatQueueSending || chatQueueDispatchState.containsKey(key)) return@launch
            val latestQueue = curState.chatQueues[key].orEmpty()
            if (latestQueue.isEmpty()) return@launch

            val next = latestQueue.first()
            val remaining = latestQueue.drop(1)
            _ui.update { cur ->
                val nextMap = if (remaining.isEmpty()) cur.chatQueues - key else cur.chatQueues + (key to remaining)
                cur.copy(chatQueues = nextMap)
            }
            val latestSid = latestHost.sessions
                .firstOrNull { s -> s.orderedPanes.any { it.blockId == bid } }
                ?.sessionId
                ?: resolvedSessionId
            dispatchQueuedChatItem(
                key = key,
                hostId = hid,
                sessionId = latestSid,
                blockId = bid,
                item = next,
                sendImmediately = false,
                agentKey = latestKind,
                wasBusy = false,
            )
        }
    }

    fun setSidebarFilter(q: String) = _ui.update { it.copy(sidebarFilter = q) }

    fun toggleHostCollapsed(hostId: String) = _ui.update { cur ->
        val next = if (hostId in cur.collapsedHosts) cur.collapsedHosts - hostId else cur.collapsedHosts + hostId
        cur.copy(collapsedHosts = next)
    }

    fun toggleTabletSidebar() = _ui.update { cur ->
        val nextVisible = !cur.sidebarVisibleOnTablet
        cur.copy(
            sidebarVisibleOnTablet = nextVisible,
            sessionSwitcherOpen = if (nextVisible) false else cur.sessionSwitcherOpen,
        )
    }

    fun setSessionSwitcherOpen(open: Boolean) = _ui.update { it.copy(sessionSwitcherOpen = open) }

    // Preferences
    fun setSmoothScrolling(enabled: Boolean) {
        prefs.edit().putBoolean(KEY_SMOOTH_SCROLL, enabled).apply()
        _ui.update { it.copy(smoothScrolling = enabled) }
    }

    fun setCopyOnSelect(enabled: Boolean) {
        prefs.edit().putBoolean(KEY_COPY_ON_SELECT, enabled).apply()
        _ui.update { it.copy(copyOnSelect = enabled) }
    }

    fun setAutoSwitchAgentChat(enabled: Boolean) {
        prefs.edit().putBoolean(KEY_AUTO_SWITCH_AGENT_CHAT, enabled).apply()
        _ui.update { it.copy(autoSwitchAgentChat = enabled) }
    }

    fun setChatFollowLatest(enabled: Boolean) {
        prefs.edit().putBoolean(KEY_CHAT_FOLLOW_LATEST, enabled).apply()
        _ui.update { it.copy(chatFollowLatest = enabled) }
    }

    fun setHostMetricsStyle(style: String) {
        val clean = when (style) {
            "off", "ring", "bars" -> style
            else -> "bars"
        }
        prefs.edit().putString(KEY_HOST_METRICS_STYLE, clean).apply()
        _ui.update {
            it.copy(
                hostMetricsStyle = clean,
                cachedHostMetrics = if (clean == "off") emptyMap() else it.cachedHostMetrics,
            )
        }
        RettyNativeBridge.setHostMetricsEnabled(clean != "off")
    }

    fun setTerminalInputField(enabled: Boolean) {
        prefs.edit().putBoolean(KEY_TERMINAL_INPUT_FIELD, enabled).apply()
        _ui.update { it.copy(terminalInputField = enabled) }
    }

    fun toggleTerminalInputField() {
        setTerminalInputField(!_ui.value.terminalInputField)
    }

    fun setAgentNotifications(enabled: Boolean) {
        prefs.edit().putBoolean(KEY_AGENT_NOTIFICATIONS, enabled).apply()
        _ui.update { it.copy(agentNotifications = enabled) }
    }

    private fun reconcileAutoSwitchAgentChat(hosts: List<HostState>) {
        val curUi = _ui.value
        val autoEnabled = curUi.autoSwitchAgentChat
        val notifyEnabled = curUi.agentNotifications
        for (h in hosts) {
            if (h.status != "online") continue
            val isFirstLoad = h.id !in seededAgentHosts
            val currentKeys = mutableSetOf<String>()
            for ((bid, meta) in h.blocks) {
                val k = "${h.id}::$bid"
                currentKeys.add(k)
                val curKind = meta.agentChatKind
                val prevKind = knownPaneAgents[k]
                if (!isFirstLoad && autoEnabled && curKind != null && prevKind == null) {
                    setAgentChatActive(true, h.id, bid)
                }
                if (curKind == null && (isFirstLoad || prevKind != null)) {
                    if (_ui.value.isAgentChatActive(h.id, bid)) {
                        setAgentChatActive(false, h.id, bid)
                    }
                    TerminalAgentUsageCache.clear(h.id, bid)
                }
                if (curKind != null) {
                    knownPaneAgents[k] = curKind
                } else {
                    knownPaneAgents.remove(k)
                }

                // Detect agent blocked / done / error state transitions for local notifications
                val curState = meta.statusState
                val prevState = knownPaneStates[k]
                if (!isFirstLoad && notifyEnabled && curState != prevState) {
                    val isBlockedTransition = curState == "blocked"
                    val isDoneOrErrorTransition = prevState == "working" && (curState == "done" || curState == "error")
                    if (isBlockedTransition || isDoneOrErrorTransition) {
                        val isFocusedVisible = !isInBackground &&
                            curUi.selectedHostId == h.id &&
                            curUi.focusedBlockId == bid &&
                            (!(isCompactFormFactor || curUi.tabletPhoneMode) || curUi.compactLevel == CompactLevel.PANE_PAGER)
                        if (!isFocusedVisible) {
                            val located = locatePane(h, bid)
                            if (located != null) {
                                val agentName = when (curKind) {
                                    "claude" -> "Claude Code"
                                    "codex" -> "Codex"
                                    "agy" -> "Antigravity"
                                    "opencode" -> "OpenCode"
                                    "hermes" -> "Hermes"
                                    "omp" -> "Oh My Pi"
                                    "pi" -> "Pi"
                                    else -> meta.program.ifBlank { "Agent" }
                                }
                                AgentNotificationManager.postAgentNotification(
                                    context = getApplication(),
                                    hostId = h.id,
                                    sessionId = located.first.sessionId,
                                    windowId = located.second.windowId,
                                    blockId = bid,
                                    agentName = agentName,
                                    state = curState ?: "done",
                                    sessionLabel = located.first.label,
                                    paneTitle = located.second.paneTitle,
                                    statusTitle = meta.statusTitle,
                                    statusMsg = meta.statusMsg,
                                    lang = curUi.appLanguage,
                                )
                            }
                        }
                    }
                }
                knownPaneStates[k] = curState
            }
            val prefix = "${h.id}::"
            knownPaneAgents.keys.removeAll { it.startsWith(prefix) && it !in currentKeys }
            knownPaneStates.keys.removeAll { it.startsWith(prefix) && it !in currentKeys }
            seededAgentHosts.add(h.id)
        }
    }

    private fun locatePane(host: HostState, blockId: String): Pair<SessionState, OrderedPaneRef>? {
        for (sess in host.sessions) {
            val pane = sess.orderedPanes.firstOrNull { it.blockId == blockId }
            if (pane != null) return sess to pane
        }
        return null
    }

    fun setFitWidthOnPhone(enabled: Boolean) {
        prefs.edit().putBoolean(KEY_FIT_WIDTH, enabled).apply()
        _ui.update { it.copy(fitWidthOnPhone = enabled) }
    }

    fun toggleFitWidth() = setFitWidthOnPhone(!_ui.value.fitWidthOnPhone)

    fun setPaneIconCutout(enabled: Boolean) {
        prefs.edit().putBoolean(KEY_PANE_CUTOUT, enabled).apply()
        _ui.update { it.copy(paneIconCutout = enabled) }
    }

    fun setVerticalTabs(enabled: Boolean) {
        prefs.edit().putBoolean(verticalTabsPrefKey(), enabled).apply()
        _ui.update { it.copy(verticalTabs = enabled) }
    }

    fun setWorkingIconEffect(effect: WorkingIconEffect) {
        prefs.edit().putString(KEY_WORKING_GLOW, effect.id).apply()
        _ui.update { it.copy(workingIconEffect = effect) }
    }

    private fun detectCurrentAppIcon(app: Application): AppIconOption {
        val pm = app.packageManager
        for (opt in AppIconOption.entries) {
            val state = runCatching {
                pm.getComponentEnabledSetting(android.content.ComponentName(app.packageName, opt.aliasClassName))
            }.getOrDefault(android.content.pm.PackageManager.COMPONENT_ENABLED_STATE_DEFAULT)
            if (state == android.content.pm.PackageManager.COMPONENT_ENABLED_STATE_ENABLED) {
                return opt
            }
        }
        return AppIconOption.fromId(prefs.getString(KEY_APP_ICON, null))
    }

    fun setAppIcon(option: AppIconOption) {
        if (_ui.value.appIcon == option) return
        val app = getApplication<Application>()
        val pm = app.packageManager
        runCatching {
            // Enable target alias first so there is always an active launcher component.
            pm.setComponentEnabledSetting(
                android.content.ComponentName(app.packageName, option.aliasClassName),
                android.content.pm.PackageManager.COMPONENT_ENABLED_STATE_ENABLED,
                android.content.pm.PackageManager.DONT_KILL_APP,
            )
            for (other in AppIconOption.entries) {
                if (other == option) continue
                pm.setComponentEnabledSetting(
                    android.content.ComponentName(app.packageName, other.aliasClassName),
                    android.content.pm.PackageManager.COMPONENT_ENABLED_STATE_DISABLED,
                    android.content.pm.PackageManager.DONT_KILL_APP,
                )
            }
            prefs.edit().putString(KEY_APP_ICON, option.id).apply()
            _ui.update { it.copy(appIcon = option) }
        }
    }

    fun setAppLanguage(lang: AppLanguage) {
        L10n.currentLanguage = lang
        prefs.edit().putString(KEY_LANGUAGE, lang.code).apply()
        _ui.update { it.copy(appLanguage = lang) }
    }

    // Multi-shortcut customization with conflict resolution
    fun setShortcut(action: RettyAction, binding: ShortcutBinding, replaceIndex: Int?) {
        _ui.update { cur ->
            val nextMap = cur.customShortcuts.toMutableMap()
            // Remove conflicting binding from any other action
            for (other in RettyAction.entries) {
                if (other == action) continue
                val existing = nextMap[other] ?: other.defaultShortcuts
                if (existing.contains(binding)) {
                    val cleaned = existing.filter { it != binding }
                    nextMap[other] = cleaned
                    prefs.edit().putString("$KEY_SHORTCUT_PREFIX${other.id}", ShortcutBinding.serializeList(cleaned)).apply()
                }
            }
            val currentList = (nextMap[action] ?: action.defaultShortcuts).toMutableList()
            if (replaceIndex != null && replaceIndex in currentList.indices) {
                currentList[replaceIndex] = binding
            } else if (!currentList.contains(binding)) {
                currentList.add(binding)
            }
            val dedup = currentList.distinct()
            if (dedup == action.defaultShortcuts) {
                nextMap.remove(action)
                prefs.edit().remove("$KEY_SHORTCUT_PREFIX${action.id}").apply()
            } else {
                nextMap[action] = dedup
                prefs.edit().putString("$KEY_SHORTCUT_PREFIX${action.id}", ShortcutBinding.serializeList(dedup)).apply()
            }
            ActiveShortcutRegistry.update(nextMap)
            cur.copy(customShortcuts = nextMap)
        }
    }

    fun removeShortcut(action: RettyAction, index: Int) {
        _ui.update { cur ->
            val nextMap = cur.customShortcuts.toMutableMap()
            val list = (nextMap[action] ?: action.defaultShortcuts).toMutableList()
            if (index in list.indices) {
                list.removeAt(index)
            }
            if (list == action.defaultShortcuts) {
                nextMap.remove(action)
                prefs.edit().remove("$KEY_SHORTCUT_PREFIX${action.id}").apply()
            } else {
                nextMap[action] = list
                prefs.edit().putString("$KEY_SHORTCUT_PREFIX${action.id}", ShortcutBinding.serializeList(list)).apply()
            }
            ActiveShortcutRegistry.update(nextMap)
            cur.copy(customShortcuts = nextMap)
        }
    }

    fun resetShortcuts(action: RettyAction) {
        _ui.update { cur ->
            val nextMap = cur.customShortcuts.toMutableMap()
            nextMap.remove(action)
            prefs.edit().remove("$KEY_SHORTCUT_PREFIX${action.id}").apply()
            ActiveShortcutRegistry.update(nextMap)
            cur.copy(customShortcuts = nextMap)
        }
    }

    fun resetAllShortcuts() {
        val editor = prefs.edit()
        for (action in RettyAction.entries) {
            editor.remove("$KEY_SHORTCUT_PREFIX${action.id}")
        }
        editor.apply()
        ActiveShortcutRegistry.update(emptyMap())
        _ui.update { it.copy(customShortcuts = emptyMap()) }
    }

    fun toggleCtrlArmed() = _ui.update { it.copy(ctrlArmed = !it.ctrlArmed) }
    fun toggleAltArmed() = _ui.update { it.copy(altArmed = !it.altArmed) }
    fun clearStickyMods() = _ui.update { it.copy(ctrlArmed = false, altArmed = false) }
    fun setSelectionActive(active: Boolean) = _ui.update { it.copy(selectionActive = active) }

    fun openSession(hostId: String, sessionId: String, enterCompactPane: Boolean) {
        pendingRestore = null
        _ui.update { cur ->
            val host = cur.workspace.hosts.firstOrNull { it.id == hostId }
            val session = host?.sessions?.firstOrNull { it.sessionId == sessionId }
            val window = session?.windows?.firstOrNull { it.windowId == session.activeWindowId }
                ?: session?.windows?.firstOrNull()
            val blockId = window?.let { cur.lastFocusedBlockByWindow[it.windowId] }
                ?.takeIf { saved -> session?.orderedPanes?.any { it.blockId == saved } == true }
                ?: window?.focusedBlockId
                ?: session?.orderedPanes?.firstOrNull()?.blockId
            val nextFocusMap = cur.lastFocusedBlockByWindow.toMutableMap()
            if (window != null && blockId != null) {
                nextFocusMap[window.windowId] = blockId
            }
            cur.copy(
                selectedHostId = hostId,
                selectedSessionId = sessionId,
                selectedWindowId = window?.windowId,
                focusedBlockId = blockId,
                lastFocusedBlockByWindow = nextFocusMap,
                compactLevel = if (enterCompactPane) CompactLevel.PANE_PAGER else cur.compactLevel,
                searchOpen = false,
                selectionActive = false,
            )
        }
        persistSelection(_ui.value)
        val b = _ui.value.focusedBlockId
        if (b != null) {
            markSeen(hostId, b)
        }
    }

    fun backToSidebar() {
        pendingRestore = null
        _ui.update {
            it.copy(
                compactLevel = CompactLevel.SIDEBAR,
                sessionSwitcherOpen = false,
                searchOpen = false,
                selectionActive = false,
            )
        }
        persistSelection(_ui.value)
    }

    fun selectWindow(hostId: String, sessionId: String, windowId: String, enterCompactPane: Boolean = false) {
        pendingRestore = null
        _ui.update { cur ->
            val host = cur.workspace.hosts.firstOrNull { it.id == hostId }
            val session = host?.sessions?.firstOrNull { it.sessionId == sessionId }
            val win = session?.windows?.firstOrNull { it.windowId == windowId }
            val panesInWin = session?.orderedPanes?.filter { it.windowId == windowId }.orEmpty()
            val blockId = cur.lastFocusedBlockByWindow[windowId]
                ?.takeIf { saved -> panesInWin.any { it.blockId == saved } }
                ?: win?.focusedBlockId
                ?: panesInWin.firstOrNull()?.blockId
            val nextFocusMap = cur.lastFocusedBlockByWindow.toMutableMap()
            if (blockId != null) nextFocusMap[windowId] = blockId
            cur.copy(
                selectedHostId = hostId,
                selectedSessionId = sessionId,
                selectedWindowId = windowId,
                focusedBlockId = blockId,
                lastFocusedBlockByWindow = nextFocusMap,
                compactLevel = if (enterCompactPane) CompactLevel.PANE_PAGER else cur.compactLevel,
            )
        }
        persistSelection(_ui.value)
        dispatch(
            JSONObject()
                .put("type", "focus_window")
                .put("host_id", hostId)
                .put("session_id", sessionId)
                .put("window_id", windowId)
        )
    }

    fun focusPane(hostId: String, sessionId: String, windowId: String, blockId: String, enterCompactPane: Boolean = false) {
        pendingRestore = null
        _ui.update { cur ->
            val nextFocusMap = cur.lastFocusedBlockByWindow.toMutableMap()
            nextFocusMap[windowId] = blockId
            cur.copy(
                selectedHostId = hostId,
                selectedSessionId = sessionId,
                selectedWindowId = windowId,
                focusedBlockId = blockId,
                lastFocusedBlockByWindow = nextFocusMap,
                compactLevel = if (enterCompactPane) CompactLevel.PANE_PAGER else cur.compactLevel,
            )
        }
        persistSelection(_ui.value)
        markSeen(hostId, blockId)
        AgentNotificationManager.cancelForPane(getApplication(), hostId, blockId)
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

    fun jumpToPaneFromNotification(hostId: String, sessionId: String, windowId: String, blockId: String) {
        _ui.update {
            it.copy(
                showWaitingSheet = false,
                showSettingsSheet = false,
                showSessionPanesSheet = false,
                actionMenuOpen = false,
            )
        }
        focusPane(hostId, sessionId, windowId, blockId, enterCompactPane = true)
    }

    fun markSeen(hostId: String, blockId: String) {
        dispatch(
            JSONObject()
                .put("type", "mark_seen")
                .put("host_id", hostId)
                .put("block_id", blockId)
        )
    }

    // Background / Foreground lifecycle with smart reconnect grace + instant network-switch recovery
    fun onNetworkChanged() {
        val cur = _ui.value
        if (cur.workspace.hosts.isEmpty()) return
        if (isInBackground) {
            pendingNetworkReconnect = true
            return
        }
        reconnectAllOnForeground()
        val now = System.currentTimeMillis()
        if (now - lastNetworkToastMs >= 15_000L) {
            lastNetworkToastMs = now
            showToast(L10n.tr("network.reconnecting_toast", cur.appLanguage))
        }
        val h = cur.selectedHostId
        val s = cur.selectedSessionId
        val b = cur.focusedBlockId
        if (h != null && s != null && b != null) {
            viewModelScope.launch {
                delay(650L)
                RettyNativeBridge.nativeEnsureTerminal(h, s, b)
            }
        }
    }

    fun onBackground() {
        isInBackground = true
        backgroundEnteredAtMs = System.currentTimeMillis()
        persistSelection(_ui.value)
    }

    fun onForeground() {
        isInBackground = false
        // Re-sync system dark/light mode in case the user toggled it while backgrounded
        updateSystemDark(isSystemDark(getApplication()))

        // If the user just returned from granting "Install unknown apps", resume installation immediately
        if (BuildConfig.ENABLE_SELF_UPDATE) {
            val st = _ui.value.updateStatus
            if (st is UpdateStatus.NeedsInstallPermission && ApkUpdater.canInstallPackages(getApplication())) {
                installDownloadedApk(st.update, st.apkFile)
            }
        }

        val leftAt = backgroundEnteredAtMs
        backgroundEnteredAtMs = null
        val networkSwitched = pendingNetworkReconnect
        pendingNetworkReconnect = false
        val elapsed = if (leftAt != null) System.currentTimeMillis() - leftAt else Long.MAX_VALUE
        val hosts = _ui.value.workspace.hosts
        if (!networkSwitched && elapsed < QUICK_SWITCH_GRACE_MS) {
            // Preserve healthy online connections; only reconnect dropped hosts
            val dropped = hosts.filter { it.status != "online" }
            if (dropped.isNotEmpty()) {
                resetHostErrorGrace(dropped.map { it.id })
                dropped.forEach { reconnectHost(it.id) }
            }
        } else {
            reconnectAllOnForeground()
        }
    }

    // Action Menu & keyboard shortcut runner
    fun setActionMenuOpen(open: Boolean) = _ui.update { it.copy(actionMenuOpen = open) }
    fun openShortcutsSheet(show: Boolean) = _ui.update { it.copy(showShortcutsSheet = show) }

    fun selectTabNumber(oneBasedIndex: Int) {
        val cur = _ui.value
        val host = cur.activeHost ?: return
        val session = cur.activeSession ?: return
        val win = session.windows.getOrNull(oneBasedIndex - 1) ?: return
        selectWindow(host.id, session.sessionId, win.windowId)
    }

    fun cycleTab(delta: Int) {
        val cur = _ui.value
        val host = cur.activeHost ?: return
        val session = cur.activeSession ?: return
        if (session.windows.size <= 1) return
        val idx = session.windows.indexOfFirst { it.windowId == cur.activeWindow?.windowId }.coerceAtLeast(0)
        val next = (idx + delta + session.windows.size) % session.windows.size
        selectWindow(host.id, session.sessionId, session.windows[next].windowId)
    }

    fun cyclePane(delta: Int) {
        val cur = _ui.value
        val panes = cur.activeOrderedPanes
        if (panes.size <= 1) return
        val idx = panes.indexOfFirst { it.blockId == cur.focusedBlockId }.coerceAtLeast(0)
        val next = panes[(idx + delta + panes.size) % panes.size]
        focusPane(next.hostId, next.sessionId, next.windowId, next.blockId)
    }

    fun toggleFloatFocusedPane() {
        val cur = _ui.value
        val host = cur.activeHost ?: return
        val session = cur.activeSession ?: return
        val win = cur.activeWindow ?: return
        val bid = cur.focusedBlockId ?: return
        val isFloating = win.layers.any { it.kind == "floating" && it.blocks.any { b -> b.blockId == bid } }
        val anchorTiled = win.layers.firstOrNull { it.kind != "floating" }?.blocks?.firstOrNull()?.blockId
        if (isFloating) {
            unfloatPane(host.id, session.sessionId, bid, anchorTiled)
        } else {
            floatPane(host.id, session.sessionId, win.windowId, bid)
        }
    }

    fun copyCurrentPath() {
        val cur = _ui.value
        val host = cur.activeHost ?: return
        val bid = cur.focusedBlockId ?: return
        val meta = host.blocks[bid] ?: return
        val path = meta.rawPwd ?: meta.pwd ?: return
        val cm = getApplication<Application>().getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager
        cm?.setPrimaryClip(ClipData.newPlainText("Path", path))
        _ui.update { it.copy(toastMessage = path) }
    }

    fun stepFontSize(delta: Float) {
        val next = (_ui.value.workspace.fontSize + delta).coerceIn(9f, 26f)
        setFontSize(next)
    }

    fun resetFontSize() = setFontSize(13f)

    fun runAction(action: RettyAction) {
        val cur = _ui.value
        val host = cur.activeHost
        val session = cur.activeSession
        val win = cur.activeWindow
        val bid = cur.focusedBlockId
        when (action) {
            RettyAction.OPEN_ACTION_MENU -> setActionMenuOpen(!cur.actionMenuOpen)
            RettyAction.SHOW_WAITING -> openWaitingSheet(!cur.showWaitingSheet)
            RettyAction.TOGGLE_SIDEBAR -> toggleTabletSidebar()
            RettyAction.NEW_TAB -> if (host != null && session != null) newTab(host.id, session.sessionId, bid)
            RettyAction.NEW_FLOATING_PANE -> if (host != null && session != null) {
                newFloatingPane(host.id, session.sessionId, win?.windowId, bid)
            }
            RettyAction.TOGGLE_FLOAT_PANE -> toggleFloatFocusedPane()
            RettyAction.SPLIT_RIGHT -> if (host != null && session != null && bid != null) {
                splitPane(host.id, session.sessionId, bid, "horizontal")
            }
            RettyAction.SPLIT_DOWN -> if (host != null && session != null && bid != null) {
                splitPane(host.id, session.sessionId, bid, "vertical")
            }
            RettyAction.ZOOM_PANE -> if (host != null && session != null && bid != null) {
                zoomPane(host.id, session.sessionId, bid)
            }
            RettyAction.FIND_IN_TERMINAL -> setSearchOpen(!cur.searchOpen)
            RettyAction.COPY_CURRENT_PATH -> copyCurrentPath()
            RettyAction.CLEAR_TERMINAL -> if (host != null && session != null && bid != null) {
                clearPane(host.id, session.sessionId, bid)
            }
            RettyAction.CLOSE_PANE -> if (host != null && session != null && bid != null) {
                closePane(host.id, session.sessionId, bid)
            }
            RettyAction.CLOSE_TAB -> if (host != null && session != null && win != null) {
                closeWindow(host.id, session.sessionId, win.windowId)
            }
            RettyAction.NEXT_PANE -> cyclePane(1)
            RettyAction.PREV_PANE -> cyclePane(-1)
            RettyAction.NEXT_TAB -> cycleTab(1)
            RettyAction.PREV_TAB -> cycleTab(-1)
            RettyAction.NEW_SESSION -> if (host != null) newSession(host.id)
            RettyAction.RENAME_SESSION -> if (host != null && session != null) {
                setRenameTarget(RenameTarget.Session(host.id, session.sessionId, session.label))
            }
            RettyAction.RENAME_TAB -> if (host != null && session != null && win != null) {
                setRenameTarget(RenameTarget.Window(host.id, session.sessionId, win.windowId, win.label ?: ""))
            }
            RettyAction.RENAME_PANE -> if (host != null && session != null && bid != null) {
                setRenameTarget(RenameTarget.Block(host.id, session.sessionId, bid, host.blocks[bid]?.title ?: ""))
            }
            RettyAction.ADD_HOST -> openAddHostDialog()
            RettyAction.RECONNECT_ALL -> reconnectAllOnForeground()
            RettyAction.FONT_INCREASE -> stepFontSize(1f)
            RettyAction.FONT_DECREASE -> stepFontSize(-1f)
            RettyAction.FONT_RESET -> resetFontSize()
            RettyAction.OPEN_SETTINGS -> openSettingsSheet(!cur.showSettingsSheet)
        }
    }

    // Host CRUD & SSH KeyStore
    fun openAddHostDialog() = _ui.update { it.copy(showHostDialog = true, editingHost = null) }
    fun openEditHostDialog(host: HostState) = _ui.update { it.copy(showHostDialog = true, editingHost = host) }
    fun closeHostDialog() = _ui.update { it.copy(showHostDialog = false, editingHost = null) }
    fun openInstallGuide(host: HostState) = _ui.update { it.copy(installGuideHost = host) }
    fun dismissInstallGuide() = _ui.update { it.copy(installGuideHost = null) }

    fun getSavedKeyPem(hostId: String): String? = keyStore.getKeyPem(hostId)
    fun getSavedKeyPassphrase(hostId: String): String? = keyStore.getPassphrase(hostId)

    fun generateSshKey(passphrase: String? = null): GeneratedSshKeyInfo? {
        val obj = JSONObject()
            .put("type", "generate_ssh_key")
            .put("comment", "retty-android")
            .put("passphrase", passphrase?.takeIf { it.isNotEmpty() })
        val raw = RettyNativeBridge.nativeDispatch(obj.toString())
        val outer = runCatching { JSONObject(raw) }.getOrNull() ?: return null
        if (!outer.optBoolean("ok", false)) return null
        val inner = runCatching { JSONObject(outer.optString("value", "")) }.getOrNull() ?: return null
        val pem = inner.optString("private_key_pem")
        val pub = inner.optString("public_key")
        val fp = inner.optString("fingerprint")
        if (pem.isBlank() || pub.isBlank()) return null
        return GeneratedSshKeyInfo(pem, pub, fp)
    }

    fun deriveSshPublicKey(privateKeyPem: String, passphrase: String? = null): PublicKeyInfo? {
        val clean = privateKeyPem.trim()
        if (clean.isEmpty()) return null
        val obj = JSONObject()
            .put("type", "derive_ssh_public_key")
            .put("private_key_pem", clean)
            .put("passphrase", passphrase?.takeIf { it.isNotEmpty() })
        val raw = RettyNativeBridge.nativeDispatch(obj.toString())
        val outer = runCatching { JSONObject(raw) }.getOrNull() ?: return null
        if (!outer.optBoolean("ok", false)) return null
        val inner = runCatching { JSONObject(outer.optString("value", "")) }.getOrNull() ?: return null
        val pub = inner.optString("public_key")
        val fp = inner.optString("fingerprint")
        if (pub.isBlank()) return null
        return PublicKeyInfo(pub, fp)
    }

    fun copyKeyToHostAndTrust(
        hostId: String?,
        url: String,
        jumpHops: List<JumpHopDraftInput>,
        sshPassword: String?,
        sshPrivateKeyPem: String,
        sshKeyPassphrase: String?,
        onComplete: (Result<Int>) -> Unit,
    ) {
        val cleanHops = jumpHops
            .map { JumpHopDraftInput(it.host.trim(), it.password) }
            .filter { it.host.isNotEmpty() }
        val hopsJson = JSONArray().apply {
            cleanHops.forEach { hop ->
                val jo = JSONObject().put("host", hop.host)
                if (hop.password.isNotEmpty()) jo.put("password", hop.password)
                put(jo)
            }
        }
        val obj = JSONObject()
            .put("type", "copy_key_to_host")
            .put("host_id", hostId)
            .put("url", url.trim())
            .put("jump_hops", hopsJson)
            .put("ssh_password", sshPassword?.takeIf { it.isNotEmpty() })
            .put("ssh_private_key", sshPrivateKeyPem.trim())
            .put("ssh_key_passphrase", sshKeyPassphrase?.takeIf { it.isNotEmpty() })

        viewModelScope.launch(Dispatchers.IO) {
            val raw = RettyNativeBridge.nativeDispatch(obj.toString())
            val outer = runCatching { JSONObject(raw) }.getOrNull()
            val result = if (outer != null && outer.optBoolean("ok", false)) {
                val inner = runCatching { JSONObject(outer.optString("value", "")) }.getOrNull()
                Result.success(inner?.optInt("trusted_count", 1) ?: 1)
            } else {
                val err = outer?.optString("error")?.takeIf { it.isNotBlank() }
                    ?: "Failed to copy key to host"
                Result.failure(IllegalStateException(err))
            }
            launch(Dispatchers.Main) {
                onComplete(result)
            }
        }
    }

    private fun canonicalHostDedupeKey(rawUrl: String, backend: String, jumpHost: String?): String {
        val canonBackend = if (backend.equals("herdr", true) || backend.equals("herdr-core", true)) "herdr-core" else "rex"
        val trimmed = rawUrl.trim()
        val low = trimmed.lowercase()
        val withScheme = when {
            low.startsWith("ssh://") -> "ssh://" + trimmed.drop(6).trimEnd('/').lowercase()
            low.startsWith("wss://") -> "https://" + trimmed.drop(6).trimEnd('/').lowercase()
            low.startsWith("ws://") -> "http://" + trimmed.drop(5).trimEnd('/').lowercase()
            low.contains("://") -> trimmed.trimEnd('/').lowercase()
            canonBackend == "herdr-core" -> "ssh://" + trimmed.trimEnd('/').lowercase()
            else -> "https://" + trimmed.trimEnd('/').lowercase()
        }
        val cleanJump = (jumpHost ?: "")
            .split(",")
            .map { it.trim().lowercase() }
            .filter { it.isNotEmpty() }
            .joinToString(",")
        return if (cleanJump.isEmpty()) "$canonBackend|$withScheme" else "$canonBackend|$withScheme|jump:$cleanJump"
    }

    fun findDuplicateHost(
        editingId: String?,
        url: String,
        backend: String,
        jumpHops: List<JumpHopDraftInput>,
    ): HostState? {
        val joinedJump = jumpHops.map { it.host.trim() }.filter { it.isNotEmpty() }.joinToString(",")
        val targetKey = canonicalHostDedupeKey(url, backend, joinedJump.takeIf { it.isNotEmpty() })
        return _ui.value.workspace.hosts.firstOrNull { host ->
            if (host.id == editingId) return@firstOrNull false
            val hostJump = if (host.jumpHops.isNotEmpty()) host.jumpHops.joinToString(",") { it.host } else host.jumpHost
            canonicalHostDedupeKey(host.url, host.backend, hostJump) == targetKey
        }
    }

    fun saveHost(
        editingId: String?,
        label: String,
        url: String,
        backupUrl: String? = null,
        backend: String,
        jumpHops: List<JumpHopDraftInput>,
        sshPassword: String?,
        sshPrivateKeyPem: String?,
        sshKeyPassphrase: String?,
        copyKeyToHostAndTrustOnSave: Boolean = false,
        allowDuplicate: Boolean = false,
    ) {
        val cleanHops = jumpHops
            .map { JumpHopDraftInput(it.host.trim(), it.password) }
            .filter { it.host.isNotEmpty() }
        val hopsJson = JSONArray().apply {
            cleanHops.forEach { hop ->
                val jo = JSONObject().put("host", hop.host)
                if (hop.password.isNotEmpty()) jo.put("password", hop.password)
                put(jo)
            }
        }
        val joinedJump = cleanHops.joinToString(",") { it.host }.takeIf { it.isNotEmpty() }
        val cleanBackupUrl = backupUrl?.trim()?.takeIf { it.isNotEmpty() }

        val obj = JSONObject()
            .put("type", if (editingId == null) "add_host" else "update_host")
            .put("label", label.trim())
            .put("url", url.trim())
            .put("backup_url", cleanBackupUrl)
            .put("backend", backend)
            .put("jump_host", joinedJump)
            .put("jump_hops", hopsJson)
            .put("ssh_password", sshPassword?.takeIf { it.isNotEmpty() })
            .put("ssh_private_key", sshPrivateKeyPem?.takeIf { it.isNotBlank() })
            .put("ssh_key_passphrase", sshKeyPassphrase?.takeIf { it.isNotEmpty() })
            .put("allow_duplicate", allowDuplicate)
        if (editingId != null) {
            obj.put("host_id", editingId)
            resetHostErrorGrace(listOf(editingId))
        }
        closeHostDialog()
        dispatch(obj) { newId ->
            val targetId = editingId ?: newId
            if (targetId.isNotBlank()) {
                pendingInstallGuideHostIds.add(targetId)
                keyStore.saveKey(targetId, sshPrivateKeyPem, sshKeyPassphrase)
            }
            if (copyKeyToHostAndTrustOnSave && !sshPrivateKeyPem.isNullOrBlank()) {
                val lang = _ui.value.appLanguage
                copyKeyToHostAndTrust(
                    hostId = targetId.takeIf { it.isNotBlank() },
                    url = url,
                    jumpHops = cleanHops,
                    sshPassword = sshPassword,
                    sshPrivateKeyPem = sshPrivateKeyPem,
                    sshKeyPassphrase = sshKeyPassphrase,
                ) { res ->
                    res.onSuccess { count ->
                        _ui.update { it.copy(toastMessage = L10n.fmt("host_form.key_trusted", lang, count)) }
                        if (targetId.isNotBlank()) reconnectHost(targetId)
                    }.onFailure { err ->
                        _ui.update { it.copy(toastMessage = err.message ?: "Failed to copy key") }
                    }
                }
            }
        }
    }

    fun removeHost(hostId: String) {
        keyStore.removeKey(hostId)
        resetHostErrorGrace(listOf(hostId))
        dispatch(JSONObject().put("type", "remove_host").put("host_id", hostId))
    }

    fun reconnectHost(hostId: String) {
        resetHostErrorGrace(listOf(hostId))
        dispatch(JSONObject().put("type", "reconnect").put("host_id", hostId))
    }

    fun reconnectAllOnForeground() {
        resetHostErrorGrace(_ui.value.workspace.hosts.map { it.id })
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

    fun moveWindow(
        hostId: String,
        sessionId: String,
        windowId: String,
        beforeWindowId: String?,
    ) {
        dispatch(
            JSONObject()
                .put("type", "move_window")
                .put("host_id", hostId)
                .put("session_id", sessionId)
                .put("window_id", windowId)
                .put("before_window_id", beforeWindowId)
        )
    }

    fun moveBlock(
        hostId: String,
        sessionId: String,
        blockId: String,
        anchorBlockId: String,
        direction: String,
        side: String,
    ) {
        dispatch(
            JSONObject()
                .put("type", "move_block")
                .put("host_id", hostId)
                .put("session_id", sessionId)
                .put("block_id", blockId)
                .put("anchor_block_id", anchorBlockId)
                .put("direction", direction)
                .put("side", side)
        )
    }

    fun swapBlocks(
        hostId: String,
        sessionId: String,
        blockId: String,
        otherBlockId: String,
    ) {
        dispatch(
            JSONObject()
                .put("type", "swap_blocks")
                .put("host_id", hostId)
                .put("session_id", sessionId)
                .put("block_id", blockId)
                .put("other_block_id", otherBlockId)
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
        val clamped = sp.coerceIn(9f, 28f)
        prefs.edit().putFloat(fontSizePrefKey(), clamped).apply()
        dispatch(JSONObject().put("type", "set_font_size").put("font_size", clamped.toDouble()))
    }

    fun openWaitingSheet(show: Boolean) = _ui.update { it.copy(showWaitingSheet = show) }
    fun openSettingsSheet(show: Boolean) = _ui.update { it.copy(showSettingsSheet = show) }
    fun openSessionPanesSheet(show: Boolean) = _ui.update { it.copy(showSessionPanesSheet = show) }
    fun setRenameTarget(target: RenameTarget?) = _ui.update { it.copy(renameTarget = target) }
    fun setImeVisible(visible: Boolean) {
        if (_ui.value.imeVisible != visible) {
            _ui.update { it.copy(imeVisible = visible) }
        }
    }
    fun closeImagePreview() = _ui.update { it.copy(imagePreview = null) }

    // GitHub APK Auto-Updater
    fun setAutoCheckUpdates(enabled: Boolean) {
        prefs.edit().putBoolean(KEY_AUTO_CHECK_UPDATES, enabled).apply()
        _ui.update { it.copy(autoCheckUpdates = enabled) }
    }

    fun saveUpdateConfig(repoRaw: String, token: String?, clearToken: Boolean = false) {
        val repo = ApkUpdater.normalizeRepo(repoRaw)
        prefs.edit().putString(KEY_UPDATE_REPO, repo).apply()
        if (clearToken) {
            keyStore.saveUpdateToken(null)
        } else if (!token.isNullOrBlank()) {
            keyStore.saveUpdateToken(token)
        }
        _ui.update {
            it.copy(
                updateRepo = repo,
                hasUpdateToken = !keyStore.getUpdateToken().isNullOrBlank(),
            )
        }
    }

    fun dismissUpdateDialog() {
        _ui.update { it.copy(showUpdateDialog = false) }
    }

    fun openRecentUpdates() {
        _ui.update { it.copy(showRecentUpdatesSheet = true) }
        if (_ui.value.recentUpdates.isEmpty() && !_ui.value.recentUpdatesLoading) {
            refreshRecentUpdates()
        }
    }

    fun dismissRecentUpdates() {
        _ui.update { it.copy(showRecentUpdatesSheet = false) }
    }

    fun refreshRecentUpdates() {
        if (_ui.value.recentUpdatesLoading) return
        val repo = _ui.value.updateRepo
        val token = keyStore.getUpdateToken()
        _ui.update { it.copy(recentUpdatesLoading = true, recentUpdatesError = null) }
        viewModelScope.launch(Dispatchers.IO) {
            try {
                val list = ApkUpdater.fetchRecentReleases(repo, token, limit = 12)
                _ui.update {
                    it.copy(
                        recentUpdatesLoading = false,
                        recentUpdates = list,
                        recentUpdatesError = null,
                    )
                }
            } catch (e: Throwable) {
                _ui.update {
                    it.copy(
                        recentUpdatesLoading = false,
                        recentUpdatesError = e.message ?: "Failed to load releases",
                    )
                }
            }
        }
    }

    fun skipUpdateVersion(version: String) {
        prefs.edit().putString(KEY_SKIPPED_VERSION, version).apply()
        _ui.update { it.copy(showUpdateDialog = false) }
    }

    fun cancelUpdateDownload() {
        updateJob?.cancel()
        updateJob = null
        val cur = _ui.value.updateStatus
        val restored = when (cur) {
            is UpdateStatus.Downloading -> UpdateStatus.Available(cur.update)
            is UpdateStatus.Verifying -> UpdateStatus.Available(cur.update)
            else -> UpdateStatus.Idle
        }
        _ui.update { it.copy(updateStatus = restored) }
    }

    fun checkForUpdates(manual: Boolean = true) {
        if (!BuildConfig.ENABLE_SELF_UPDATE) return
        if (_ui.value.updateStatus is UpdateStatus.Checking ||
            _ui.value.updateStatus is UpdateStatus.Downloading ||
            _ui.value.updateStatus is UpdateStatus.Verifying
        ) {
            return
        }
        val repo = _ui.value.updateRepo
        val token = keyStore.getUpdateToken()
        val lang = _ui.value.appLanguage
        _ui.update { it.copy(updateStatus = UpdateStatus.Checking) }

        updateJob = viewModelScope.launch(Dispatchers.IO) {
            try {
                val outcome = ApkUpdater.checkLatestRelease(getApplication(), repo, token)
                prefs.edit().putLong(KEY_LAST_UPDATE_CHECK_MS, System.currentTimeMillis()).apply()
                when (outcome) {
                    is UpdateCheckOutcome.UpToDate -> {
                        _ui.update {
                            it.copy(
                                updateStatus = UpdateStatus.UpToDate(outcome.latest),
                                toastMessage = if (manual) L10n.tr("update.up_to_date", lang) else it.toastMessage,
                            )
                        }
                    }
                    is UpdateCheckOutcome.Available -> {
                        val skipped = prefs.getString(KEY_SKIPPED_VERSION, null)
                        val shouldShowDialog = manual || skipped != outcome.update.version
                        _ui.update {
                            it.copy(
                                updateStatus = UpdateStatus.Available(outcome.update),
                                showUpdateDialog = shouldShowDialog,
                            )
                        }
                    }
                }
            } catch (_: CancellationException) {
                // Ignore user cancellation
            } catch (e: Throwable) {
                val msg = e.message ?: L10n.tr("update.check_failed", lang)
                _ui.update {
                    it.copy(
                        updateStatus = if (manual) UpdateStatus.Error(msg) else UpdateStatus.Idle,
                        toastMessage = if (manual) msg else it.toastMessage,
                    )
                }
            }
        }
    }

    fun downloadAndInstallUpdate(update: ReleaseUpdate) {
        if (!BuildConfig.ENABLE_SELF_UPDATE) return
        if (_ui.value.updateStatus is UpdateStatus.Downloading ||
            _ui.value.updateStatus is UpdateStatus.Verifying
        ) {
            return
        }
        val token = keyStore.getUpdateToken()
        val lang = _ui.value.appLanguage
        _ui.update {
            it.copy(
                updateStatus = UpdateStatus.Downloading(update, 0L, update.assetSize),
                showUpdateDialog = true,
            )
        }
        updateJob = viewModelScope.launch(Dispatchers.IO) {
            try {
                val apkFile = ApkUpdater.downloadAndVerifyApk(
                    context = getApplication(),
                    update = update,
                    token = token,
                    onProgress = { downloaded, total ->
                        _ui.update {
                            it.copy(updateStatus = UpdateStatus.Downloading(update, downloaded, total))
                        }
                    },
                    onVerifying = {
                        _ui.update { it.copy(updateStatus = UpdateStatus.Verifying(update)) }
                    },
                )
                installDownloadedApk(update, apkFile)
            } catch (_: CancellationException) {
                // Handled by cancelUpdateDownload
            } catch (e: Throwable) {
                val msg = e.message ?: L10n.tr("update.download_failed", lang)
                _ui.update {
                    it.copy(
                        updateStatus = UpdateStatus.Error(msg),
                        toastMessage = msg,
                    )
                }
            }
        }
    }

    fun installDownloadedApk(update: ReleaseUpdate, apkFile: java.io.File) {
        if (!BuildConfig.ENABLE_SELF_UPDATE) return
        val lang = _ui.value.appLanguage
        val launched = runCatching { ApkUpdater.launchApkInstaller(getApplication(), apkFile) }
        launched.onSuccess { ok ->
            if (ok) {
                _ui.update { it.copy(updateStatus = UpdateStatus.ReadyToInstall(update, apkFile)) }
            } else {
                _ui.update {
                    it.copy(
                        updateStatus = UpdateStatus.NeedsInstallPermission(update, apkFile),
                        toastMessage = L10n.tr("update.grant_permission_hint", lang),
                    )
                }
            }
        }.onFailure { err ->
            val msg = err.message ?: L10n.tr("update.install_failed", lang)
            _ui.update {
                it.copy(
                    updateStatus = UpdateStatus.Error(msg),
                    toastMessage = msg,
                )
            }
        }
    }

    // Terminal Link Opening & Zoomable Image Preview (Desktop Parity)
    fun openTerminalLink(hostId: String, blockId: String, link: DetectedTerminalLink) {
        val target = link.target.trim()
        val lang = _ui.value.appLanguage
        when (link.kind) {
            DetectedLinkKind.URL -> {
                val normalized = extractHttpUrl(target) ?: target
                if ((normalized.startsWith("http://", ignoreCase = true) ||
                        normalized.startsWith("https://", ignoreCase = true)) &&
                    !isValidHttpUrl(normalized)
                ) {
                    _ui.update { it.copy(toastMessage = L10n.tr("preview.invalid_url", lang)) }
                    return
                }
                val ok = runCatching {
                    val intent = Intent(Intent.ACTION_VIEW, Uri.parse(normalized)).apply {
                        addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                    }
                    getApplication<Application>().startActivity(intent)
                }.isSuccess
                if (!ok) {
                    _ui.update { it.copy(toastMessage = L10n.tr("preview.open_failed", lang)) }
                }
            }
            DetectedLinkKind.IMAGE_URL -> {
                val validUrl = extractHttpUrl(target)
                if (validUrl == null) {
                    _ui.update { it.copy(toastMessage = L10n.tr("preview.invalid_url", lang)) }
                    return
                }
                val req = ImagePreviewState(
                    source = ImagePreviewSource.RemoteUrl(validUrl),
                    title = extractDisplayFilename(validUrl),
                    subtitle = validUrl,
                    isLoading = true,
                )
                _ui.update { it.copy(imagePreview = req) }
                loadRemoteUrlImage(req.requestId, validUrl)
            }
            DetectedLinkKind.IMAGE_PATH -> {
                val unwrappedUrl = extractHttpUrl(target)
                if (unwrappedUrl != null) {
                    val req = ImagePreviewState(
                        source = ImagePreviewSource.RemoteUrl(unwrappedUrl),
                        title = extractDisplayFilename(unwrappedUrl),
                        subtitle = unwrappedUrl,
                        isLoading = true,
                    )
                    _ui.update { it.copy(imagePreview = req) }
                    loadRemoteUrlImage(req.requestId, unwrappedUrl)
                    return
                }
                if (target.startsWith("http://", ignoreCase = true) ||
                    target.startsWith("https://", ignoreCase = true)
                ) {
                    _ui.update { it.copy(toastMessage = L10n.tr("preview.invalid_url", lang)) }
                    return
                }
                val req = ImagePreviewState(
                    source = ImagePreviewSource.RemoteFile(hostId, blockId, target),
                    title = extractDisplayFilename(target),
                    subtitle = target,
                    isLoading = true,
                )
                _ui.update { it.copy(imagePreview = req) }
                loadRemoteFileImage(req.requestId, hostId, blockId, target)
            }
        }
    }

    fun openKittyImage(bitmap: Bitmap, title: String) {
        val req = ImagePreviewState(
            source = ImagePreviewSource.InlineKitty(title),
            title = title,
            subtitle = "",
            isLoading = false,
            bitmap = bitmap,
            rawBytes = null,
            errorMessage = null,
        )
        _ui.update { it.copy(imagePreview = req) }
        viewModelScope.launch(Dispatchers.IO) {
            val png = runCatching {
                ByteArrayOutputStream().use { out ->
                    bitmap.compress(Bitmap.CompressFormat.PNG, 100, out)
                    out.toByteArray()
                }
            }.getOrNull()
            if (png != null) {
                _ui.update { cur ->
                    if (cur.imagePreview?.requestId == req.requestId) {
                        cur.copy(imagePreview = cur.imagePreview.copy(rawBytes = png))
                    } else {
                        cur
                    }
                }
            }
        }
    }

    fun retryImagePreview() {
        val current = _ui.value.imagePreview ?: return
        val next = current.copy(isLoading = true, bitmap = null, rawBytes = null, errorMessage = null)
        _ui.update { it.copy(imagePreview = next) }
        when (val src = next.source) {
            is ImagePreviewSource.RemoteUrl -> loadRemoteUrlImage(next.requestId, src.urlString)
            is ImagePreviewSource.RemoteFile -> loadRemoteFileImage(next.requestId, src.hostId, src.blockId, src.rawPath)
            is ImagePreviewSource.InlineKitty -> Unit
        }
    }

    fun savePreviewImageToGallery() {
        val preview = _ui.value.imagePreview ?: return
        val bmp = preview.bitmap ?: return
        val raw = preview.rawBytes
        val filename = preview.title.ifBlank { "retty-image.png" }
        val lang = _ui.value.appLanguage
        viewModelScope.launch(Dispatchers.IO) {
            val res = runCatching {
                val app = getApplication<Application>()
                val mime = guessImageMime(filename)
                val bytesToWrite = raw ?: ByteArrayOutputStream().use { out ->
                    bmp.compress(Bitmap.CompressFormat.PNG, 100, out)
                    out.toByteArray()
                }
                val values = ContentValues().apply {
                    put(MediaStore.Images.Media.DISPLAY_NAME, filename)
                    put(MediaStore.Images.Media.MIME_TYPE, mime)
                    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                        put(MediaStore.Images.Media.RELATIVE_PATH, "${Environment.DIRECTORY_PICTURES}/Retty")
                        put(MediaStore.Images.Media.IS_PENDING, 1)
                    }
                }
                val resolver = app.contentResolver
                val uri = resolver.insert(MediaStore.Images.Media.EXTERNAL_CONTENT_URI, values)
                    ?: error("Could not create MediaStore entry")
                resolver.openOutputStream(uri)?.use { os ->
                    os.write(bytesToWrite)
                } ?: error("Could not open output stream")
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    values.clear()
                    values.put(MediaStore.Images.Media.IS_PENDING, 0)
                    resolver.update(uri, values, null, null)
                }
            }
            _ui.update {
                it.copy(
                    toastMessage = if (res.isSuccess) {
                        L10n.tr("preview.saved", lang)
                    } else {
                        res.exceptionOrNull()?.message ?: L10n.tr("preview.save_failed", lang)
                    }
                )
            }
        }
    }

    private fun loadRemoteUrlImage(requestId: String, urlString: String) {
        viewModelScope.launch(Dispatchers.IO) {
            val maxBytes = 25 * 1024 * 1024
            var decoded: Bitmap? = null
            var bytes: ByteArray? = null
            var errMsg: String? = null
            try {
                val conn = (URL(urlString).openConnection() as HttpURLConnection).apply {
                    connectTimeout = 20_000
                    readTimeout = 20_000
                    instanceFollowRedirects = true
                }
                try {
                    val code = conn.responseCode
                    if (code !in 200..299) {
                        errMsg = "HTTP $code"
                    } else {
                        val out = ByteArrayOutputStream()
                        conn.inputStream.use { input ->
                            val buf = ByteArray(16 * 1024)
                            while (true) {
                                val n = input.read(buf)
                                if (n <= 0) break
                                if (out.size() + n > maxBytes) {
                                    throw IllegalStateException("Image exceeds 25 MB preview limit")
                                }
                                out.write(buf, 0, n)
                            }
                        }
                        val data = out.toByteArray()
                        if (data.isEmpty()) {
                            errMsg = "Image file is empty"
                        } else {
                            val bmp = BitmapFactory.decodeByteArray(data, 0, data.size)
                            if (bmp != null) {
                                decoded = bmp
                                bytes = data
                            } else {
                                errMsg = "Unsupported or corrupted image data"
                            }
                        }
                    }
                } finally {
                    conn.disconnect()
                }
            } catch (e: Throwable) {
                errMsg = if (e is java.net.SocketTimeoutException) {
                    "Timed out while loading image"
                } else {
                    e.message ?: "Failed to load image"
                }
            }
            _ui.update { cur ->
                if (cur.imagePreview?.requestId == requestId) {
                    cur.copy(
                        imagePreview = cur.imagePreview.copy(
                            isLoading = false,
                            bitmap = decoded,
                            rawBytes = bytes,
                            errorMessage = errMsg?.let { localizeImagePreviewError(it, cur.appLanguage) },
                        )
                    )
                } else {
                    cur
                }
            }
        }
    }

    private fun loadRemoteFileImage(requestId: String, hostId: String, blockId: String, rawPath: String) {
        viewModelScope.launch(Dispatchers.IO) {
            val res = RettyNativeBridge.fetchRemoteImage(hostId, blockId, rawPath)
            var title: String? = null
            var subtitle: String? = null
            var decoded: Bitmap? = null
            var bytes: ByteArray? = null
            var errMsg: String? = null

            res.onSuccess { imgRes ->
                title = imgRes.filename.ifBlank { extractDisplayFilename(imgRes.resolvedPath) }
                subtitle = imgRes.resolvedPath
                if (imgRes.bytes.isEmpty()) {
                    errMsg = "Image file is empty"
                } else {
                    val bmp = BitmapFactory.decodeByteArray(imgRes.bytes, 0, imgRes.bytes.size)
                    if (bmp != null) {
                        decoded = bmp
                        bytes = imgRes.bytes
                    } else {
                        errMsg = "Unsupported or corrupted image file"
                    }
                }
            }.onFailure { err ->
                errMsg = err.message ?: "Failed to load remote image"
            }

            _ui.update { cur ->
                val active = cur.imagePreview
                if (active?.requestId == requestId) {
                    cur.copy(
                        imagePreview = active.copy(
                            title = title ?: active.title,
                            subtitle = subtitle ?: active.subtitle,
                            isLoading = false,
                            bitmap = decoded,
                            rawBytes = bytes,
                            errorMessage = errMsg?.let { localizeImagePreviewError(it, cur.appLanguage) },
                        )
                    )
                } else {
                    cur
                }
            }
        }
    }

    private fun localizeImagePreviewError(raw: String, lang: AppLanguage): String {
        val trimmed = raw.trim()
        return when {
            trimmed.contains("Local file not found") -> L10n.tr("preview.err.not_found_local", lang)
            trimmed.contains("Remote file not found") -> L10n.tr("preview.err.not_found_remote", lang)
            trimmed.contains("Permission denied") -> L10n.tr("preview.err.permission_denied", lang)
            trimmed.contains("Path is a directory") || trimmed.contains("not a regular file") ->
                L10n.tr("preview.err.not_regular_file", lang)
            trimmed.contains("exceeds 25 MB preview limit") -> L10n.tr("preview.err.too_large", lang)
            trimmed.contains("Image file is empty") || trimmed.contains("Empty image response") ->
                L10n.tr("preview.err.empty", lang)
            trimmed.contains("Unsupported or corrupted image") -> L10n.tr("preview.err.unsupported", lang)
            trimmed.contains("Host not found") || trimmed.contains("host is offline") ->
                L10n.tr("preview.err.host_offline", lang)
            trimmed.contains("Timed out") || trimmed.contains("timed out") ->
                L10n.tr("preview.err.timeout", lang)
            trimmed.contains("HTTP 404") -> L10n.tr("preview.err.http_404", lang)
            trimmed.contains("HTTP 403") -> L10n.tr("preview.err.http_403", lang)
            trimmed.contains("HTTP 401") -> L10n.tr("preview.err.http_401", lang)
            else -> trimmed
        }
    }

    private fun extractDisplayFilename(pathOrUrl: String): String {
        val noFrag = pathOrUrl.substringBefore('#')
        val noQuery = noFrag.substringBefore('?')
        val last = noQuery.substringAfterLast('/').substringAfterLast('\\')
        return last.ifBlank { "Image" }
    }

    private fun guessImageMime(filename: String): String = when (filename.substringAfterLast('.', "").lowercase()) {
        "jpg", "jpeg" -> "image/jpeg"
        "webp" -> "image/webp"
        "gif" -> "image/gif"
        "bmp" -> "image/bmp"
        else -> "image/png"
    }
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

    fun setAgentChatActive(active: Boolean, hostId: String, blockId: String) {
        val key = "$hostId:$blockId"
        _ui.update { cur ->
            val updated = if (active) cur.agentChatPaneKeys + key else cur.agentChatPaneKeys - key
            prefs.edit().putStringSet(KEY_AGENT_CHAT_PANES, updated).apply()
            cur.copy(agentChatPaneKeys = updated)
        }
    }

    fun toggleAgentChat(hostId: String, blockId: String) {
        val key = "$hostId:$blockId"
        _ui.update { cur ->
            val updated = if (cur.agentChatPaneKeys.contains(key)) {
                cur.agentChatPaneKeys - key
            } else {
                cur.agentChatPaneKeys + key
            }
            prefs.edit().putStringSet(KEY_AGENT_CHAT_PANES, updated).apply()
            cur.copy(agentChatPaneKeys = updated)
        }
    }

    companion object {
        private const val ERROR_GRACE_MS = 8_000L
        private const val QUICK_SWITCH_GRACE_MS = 25_000L

        private const val KEY_SMOOTH_SCROLL = "smooth_scrolling"
        private const val KEY_COPY_ON_SELECT = "copy_on_select"
        private const val KEY_AUTO_SWITCH_AGENT_CHAT = "auto_switch_agent_chat"
        private const val KEY_CHAT_FOLLOW_LATEST = "chat_follow_latest"
        private const val KEY_HOST_METRICS_STYLE = "host_metrics_style"
        private const val KEY_TERMINAL_INPUT_FIELD = "terminal_input_field"
        private const val KEY_AGENT_NOTIFICATIONS = "agent_notifications"
        private const val KEY_FIT_WIDTH = "fit_width_on_phone"
        private const val KEY_PANE_CUTOUT = "pane_icon_cutout"
        private const val KEY_VERTICAL_TABS = "vertical_tabs"
        private const val KEY_TABLET_PHONE_MODE = "tablet_phone_mode"
        private const val KEY_FONT_SIZE = "font_size"
        private const val KEY_WORKING_GLOW = "working_icon_effect"
        private const val KEY_APP_ICON = "app_icon"
        private const val KEY_LANGUAGE = "app_language"
        private const val KEY_SHORTCUT_PREFIX = "shortcut_"

        private const val KEY_LAST_HOST_ID = "last_host_id"
        private const val KEY_LAST_HOST_URL = "last_host_url"
        private const val KEY_LAST_SESSION_ID = "last_session_id"
        private const val KEY_LAST_WINDOW_ID = "last_window_id"
        private const val KEY_LAST_BLOCK_ID = "last_block_id"
        private const val KEY_LAST_IN_PANE = "last_in_compact_pane"

        private const val KEY_AUTO_CHECK_UPDATES = "auto_check_updates"
        private const val KEY_UPDATE_REPO = "update_github_repo"
        private const val KEY_LAST_UPDATE_CHECK_MS = "last_update_check_ms"
        private const val KEY_SKIPPED_VERSION = "skipped_update_version"
        private const val KEY_AGENT_CHAT_PANES = "agent_chat_pane_keys_v1"
        private const val UPDATE_CHECK_INTERVAL_MS = 6L * 60L * 60L * 1000L
    }
}

internal fun hasEllipsisPathSegment(raw: String): Boolean {
    val noQuery = raw.trim().substringBefore('#').substringBefore('?')
    for (seg in noQuery.split('/', '\\')) {
        val decoded = runCatching { Uri.decode(seg) }.getOrDefault(seg).trim()
        if (decoded.isEmpty()) continue
        if (decoded.all { it == '…' } || (decoded.length >= 3 && decoded.all { it == '.' || it == '…' })) {
            return true
        }
    }
    return false
}

internal fun isValidHttpUrl(raw: String): Boolean {
    val trimmed = raw.trim()
    val low = trimmed.lowercase()
    if (!low.startsWith("https://") && !low.startsWith("http://")) return false
    if (hasEllipsisPathSegment(trimmed)) return false
    val uri = runCatching { Uri.parse(trimmed) }.getOrNull() ?: return false
    val host = uri.host ?: return false
    if (host.isEmpty() ||
        host.startsWith('.') ||
        host.endsWith('.') ||
        host.contains("..") ||
        host.contains('…')
    ) {
        return false
    }
    return host.all { c ->
        c in 'a'..'z' ||
            c in 'A'..'Z' ||
            c in '0'..'9' ||
            c == '-' ||
            c == '.' ||
            c == ':' ||
            c == '[' ||
            c == ']'
    }
}

internal fun extractHttpUrl(raw: String): String? {
    var trimmed = raw.trim()
    if (trimmed.startsWith("<") && trimmed.endsWith(">") && trimmed.length >= 2) {
        trimmed = trimmed.substring(1, trimmed.length - 1).trim()
    }
    if (isValidHttpUrl(trimmed)) return trimmed
    val candidate = if (trimmed.startsWith("file://", ignoreCase = true)) {
        var rest = trimmed.substring(7)
        if (rest.startsWith("localhost/", ignoreCase = true)) {
            rest = rest.substring(9)
        }
        runCatching { Uri.decode(rest) }.getOrDefault(rest)
    } else {
        trimmed
    }
    val lower = candidate.lowercase()
    for (needle in listOf("/https://", "/http://", "\\https://", "\\http://")) {
        val idx = lower.indexOf(needle)
        if (idx >= 0) {
            val part = candidate.substring(idx + 1)
            if (isValidHttpUrl(part)) {
                return part
            }
        }
    }
    return null
}
