package com.retty.mobile.ui

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.net.Uri
import android.provider.OpenableColumns
import android.util.LruCache
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.gestures.scrollBy
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.ime
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.LazyListState
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.rememberScrollState
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.rememberUpdatedState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.selection.SelectionContainer
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.KeyboardArrowRight
import androidx.compose.material.icons.automirrored.rounded.KeyboardReturn
import androidx.compose.material.icons.automirrored.rounded.Notes
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.ArrowDownward
import androidx.compose.material.icons.rounded.ArrowUpward
import androidx.compose.material.icons.rounded.AttachFile
import androidx.compose.material.icons.rounded.AutoAwesome
import androidx.compose.material.icons.rounded.Build
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.Close
import androidx.compose.material.icons.rounded.ContentCopy
import androidx.compose.material.icons.rounded.ContentPaste
import androidx.compose.material.icons.rounded.Description
import androidx.compose.material.icons.rounded.Edit
import androidx.compose.material.icons.rounded.History
import androidx.compose.material.icons.rounded.Image
import androidx.compose.material.icons.rounded.KeyboardArrowDown
import androidx.compose.material.icons.rounded.KeyboardArrowUp
import androidx.compose.material.icons.rounded.KeyboardHide
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.Cancel
import androidx.compose.material.icons.rounded.RadioButtonUnchecked
import androidx.compose.material.icons.rounded.RemoveCircleOutline
import androidx.compose.material.icons.rounded.Adjust
import androidx.compose.material.icons.rounded.Refresh
import androidx.compose.material.icons.rounded.Search
import androidx.compose.material.icons.rounded.Stop
import androidx.compose.material.icons.rounded.SwapHoriz
import androidx.compose.material.icons.rounded.Terminal
import androidx.compose.material.icons.rounded.VerticalAlignBottom
import androidx.compose.material.icons.rounded.Warning
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateListOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.runtime.withFrameNanos
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLayoutResult
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.retty.mobile.model.AgentApprovalOption
import com.retty.mobile.model.AgentConversationSnapshot
import com.retty.mobile.model.AgentImageRef
import com.retty.mobile.model.AgentModelCatalog
import com.retty.mobile.model.AgentModelEffortVariant
import com.retty.mobile.model.AgentModelOption
import com.retty.mobile.model.AgentSessionCandidate
import com.retty.mobile.model.AgentSlashCommand
import com.retty.mobile.model.AgentTaskItem
import com.retty.mobile.model.AgentToolCall
import com.retty.mobile.model.AgentTurn
import com.retty.mobile.model.AgentUsageSummary
import com.retty.mobile.model.BlockMetaState
import com.retty.mobile.model.OrderedPaneRef
import com.retty.mobile.model.ThemePalette
import com.retty.mobile.model.TimelineBlock
import com.retty.mobile.model.rgbColor
import com.retty.mobile.nativebridge.RettyNativeBridge
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.ByteArrayOutputStream
import java.net.HttpURLConnection
import java.net.URL
import java.util.UUID

private data class CachedPaneChat(
    val snapshot: AgentConversationSnapshot,
    val availableSessions: List<AgentSessionCandidate>,
    val selectedSessionId: String?,
    val selectedSessionPath: String?,
    val selectedAgentKind: String?,
    val userSelectedSession: Boolean,
    val lastSnapshotRev: Long?,
)

private object AgentChatMemoryCache {
    private const val MAX_PANES = 24
    private val paneMap = object : LinkedHashMap<String, CachedPaneChat>(32, 0.75f, true) {
        override fun removeEldestEntry(eldest: MutableMap.MutableEntry<String, CachedPaneChat>?): Boolean {
            return size > MAX_PANES
        }
    }

    private val thumbCache = object : LruCache<String, Bitmap>(24 * 1024) {
        override fun sizeOf(key: String, value: Bitmap): Int = (value.byteCount / 1024).coerceAtLeast(1)
    }

    @Synchronized
    fun getPane(paneKey: String): CachedPaneChat? = paneMap[paneKey]

    @Synchronized
    fun putPane(paneKey: String, entry: CachedPaneChat) {
        paneMap[paneKey] = entry
    }

    @Synchronized
    fun clearPane(paneKey: String) {
        paneMap.remove(paneKey)
    }

    fun getThumb(hostId: String, path: String): Bitmap? = thumbCache.get("$hostId:$path")

    fun putThumb(hostId: String, path: String, bmp: Bitmap) {
        thumbCache.put("$hostId:$path", bmp)
    }

    fun cachedThumbsFor(snapshot: AgentConversationSnapshot, hostId: String): Map<String, Bitmap> {
        val out = mutableMapOf<String, Bitmap>()
        fun collect(path: String) {
            if (!out.containsKey(path)) {
                getThumb(hostId, path)?.let { out[path] = it }
            }
        }
        for (turn in snapshot.turns) {
            turn.userImages.forEach { collect(it.path) }
            turn.timeline.forEach { blk ->
                if (blk is TimelineBlock.StepGroup) {
                    blk.images.forEach { collect(it.path) }
                }
            }
            val reply = turn.finalResponse
            if (!reply.isNullOrBlank()) {
                extractMarkdownImageRefs(reply).forEach { collect(it.path) }
            }
        }
        return out
    }
}

class PendingChatAttachment(
    val id: String = UUID.randomUUID().toString(),
    val name: String,
    val bytes: ByteArray,
    val thumbnail: Bitmap?,
    val isImage: Boolean,
)

class QueuedUserMessage(
    val id: String = UUID.randomUUID().toString(),
    val text: String,
    val attachments: List<PendingChatAttachment>,
)

private data class PendingUserPrompt(
    val id: String = UUID.randomUUID().toString(),
    val text: String,
    val attachmentNames: List<String> = emptyList(),
    val attachmentThumbs: List<Bitmap?> = emptyList(),
    val turnCountBefore: Int,
    val sentAtMs: Long = System.currentTimeMillis(),
)

private fun formatAttachmentSize(bytes: Int): String = when {
    bytes >= 1024 * 1024 -> String.format("%.1f MB", bytes.toDouble() / (1024.0 * 1024.0))
    bytes >= 1024 -> "${(bytes + 512) / 1024} KB"
    else -> "$bytes B"
}

private fun decodeSampledThumbnail(data: ByteArray, maxDim: Int = 200): Bitmap? {
    return runCatching {
        val opts = BitmapFactory.Options().apply { inJustDecodeBounds = true }
        BitmapFactory.decodeByteArray(data, 0, data.size, opts)
        if (opts.outWidth <= 0 || opts.outHeight <= 0) return@runCatching null
        var sample = 1
        val largest = maxOf(opts.outWidth, opts.outHeight)
        while (largest / sample > maxDim * 2) {
            sample *= 2
        }
        val decOpts = BitmapFactory.Options().apply { inSampleSize = sample }
        BitmapFactory.decodeByteArray(data, 0, data.size, decOpts)
    }.getOrNull()
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun AgentChatView(
    viewModel: RettyViewModel,
    pane: OrderedPaneRef,
    blockMeta: BlockMetaState?,
    theme: ThemePalette,
    lang: AppLanguage,
    isActive: Boolean,
    showUsageFooter: Boolean = true,
    defaultFollowLatest: Boolean = true,
    queuedMessages: List<QueuedUserMessage> = emptyList(),
    isQueueSending: Boolean = false,
    queueUploadStatus: String? = null,
    queueDispatchTick: Int = 0,
    onSwitchToTerminal: () -> Unit,
    onOpenImagePath: (String) -> Unit,
    onToast: (String) -> Unit,
    modifier: Modifier = Modifier,
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val focusManager = LocalFocusManager.current
    val keyboardController = LocalSoftwareKeyboardController.current
    val density = LocalDensity.current

    val paneKey = "${pane.hostId}:${pane.blockId}"
    val cachedPane = remember(paneKey) { AgentChatMemoryCache.getPane(paneKey) }

    var snapshot by remember(paneKey) { mutableStateOf<AgentConversationSnapshot?>(cachedPane?.snapshot) }
    var availableSessions by remember(paneKey) {
        mutableStateOf<List<AgentSessionCandidate>>(cachedPane?.availableSessions.orEmpty())
    }
    var selectedSessionId by remember(paneKey) { mutableStateOf<String?>(cachedPane?.selectedSessionId) }
    var selectedSessionPath by remember(paneKey) { mutableStateOf<String?>(cachedPane?.selectedSessionPath) }
    var selectedAgentKind by remember(paneKey) { mutableStateOf<String?>(cachedPane?.selectedAgentKind) }
    var userSelectedSession by remember(paneKey) { mutableStateOf(cachedPane?.userSelectedSession ?: false) }
    var isLoading by remember(paneKey) { mutableStateOf(false) }
    var isRefreshing by remember(paneKey) { mutableStateOf(false) }
    var isLoadingEarlier by remember(paneKey) { mutableStateOf(false) }
    var loadEarlierError by remember(paneKey, selectedSessionPath) { mutableStateOf(false) }
    var followLatest by remember(paneKey) { mutableStateOf(defaultFollowLatest) }
    var userDisabledFollow by remember(paneKey) { mutableStateOf(false) }
    var visibleTurnLimit by remember(paneKey, selectedSessionPath) { mutableStateOf(20) }
    var pendingAnchor by remember(paneKey, selectedSessionPath) { mutableStateOf<Pair<String, Int>?>(null) }
    var anchorToken by remember(paneKey, selectedSessionPath) { mutableIntStateOf(0) }
    var lastAutoLoadMs by remember(paneKey, selectedSessionPath) { mutableLongStateOf(0L) }
    var lastSnapshotRev by remember(paneKey) { mutableStateOf<Long?>(cachedPane?.lastSnapshotRev) }
    val refreshInFlight = remember(paneKey) { java.util.concurrent.atomic.AtomicBoolean(false) }
    val listState = remember(paneKey, selectedSessionPath) { LazyListState() }

    LaunchedEffect(defaultFollowLatest) {
        followLatest = defaultFollowLatest
        userDisabledFollow = !defaultFollowLatest
    }
    var errorMessage by remember(paneKey) { mutableStateOf<String?>(null) }
    var draftText by remember(paneKey) { mutableStateOf("") }
    var isSending by remember(paneKey) { mutableStateOf(false) }
    var composerFocused by remember(paneKey) { mutableStateOf(false) }
    var burstUntilMs by remember(paneKey) { mutableLongStateOf(0L) }
    var didAutoExpandTurnId by remember(paneKey) { mutableStateOf<String?>(null) }
    var inspectedGroup by remember(paneKey) { mutableStateOf<TimelineBlock.StepGroup?>(null) }
    var modelPickerOpen by remember(paneKey) { mutableStateOf(false) }
    var sessionMenuExpanded by remember(paneKey) { mutableStateOf(false) }
    var attachMenuExpanded by remember(paneKey) { mutableStateOf(false) }
    var tasksExpandedOverride by remember(paneKey) { mutableStateOf<Boolean?>(null) }
    var inlineVtOpen by remember(paneKey) { mutableStateOf(false) }
    var liveActivityExpanded by remember(paneKey) { mutableStateOf(false) }
    var inlineVtCmdLabel by remember(paneKey) { mutableStateOf<String?>(null) }
    var uploadStatusText by remember(paneKey) { mutableStateOf<String?>(null) }
    var workspaceFiles by remember(paneKey) { mutableStateOf<List<String>>(emptyList()) }
    var workspaceFilesCwd by remember(paneKey) { mutableStateOf<String?>(null) }
    var workspaceFilesLoading by remember(paneKey) { mutableStateOf(false) }

    val pendingAttachments = remember(paneKey) { mutableStateListOf<PendingChatAttachment>() }
    val pendingPrompts = remember(paneKey) { mutableStateListOf<PendingUserPrompt>() }
    val anySending = isSending || isQueueSending
    val expandedTurnIds = remember(paneKey) {
        mutableStateMapOf<String, Boolean>().apply {
            val lastTurn = cachedPane?.snapshot?.turns?.lastOrNull()
            if (lastTurn?.workSummary != null) {
                put(lastTurn.id, true)
            }
        }
    }
    val thumbBitmaps = remember(paneKey) {
        mutableStateMapOf<String, Bitmap>().apply {
            cachedPane?.snapshot?.let { snap ->
                putAll(AgentChatMemoryCache.cachedThumbsFor(snap, pane.hostId))
            }
        }
    }
    val inFlightThumbs = remember(paneKey) { mutableStateMapOf<String, Boolean>() }

    val statusState = if (blockMeta != null) blockMeta.statusState else pane.statusState
    val isWorking = statusState == "working"
    val isBlocked = statusState == "blocked"
    val isAgentBusy = isWorking || isBlocked

    LaunchedEffect(isWorking) {
        if (!isWorking) {
            liveActivityExpanded = false
        }
    }
    val agentKindHint = blockMeta?.agentChatKind
    val sheetAgentKey = snapshot?.agent ?: agentKindHint ?: "claude"
    var modelCatalog by remember(pane.hostId, sheetAgentKey) { mutableStateOf<AgentModelCatalog?>(null) }
    var modelCatalogLoading by remember(pane.hostId, sheetAgentKey) { mutableStateOf(false) }
    var modelCatalogError by remember(pane.hostId, sheetAgentKey) { mutableStateOf<String?>(null) }

    fun loadModelCatalog(force: Boolean) {
        modelCatalogLoading = true
        modelCatalogError = null
        val agentKey = sheetAgentKey
        scope.launch {
            val res = RettyNativeBridge.fetchAgentModels(
                hostId = pane.hostId,
                sessionId = pane.sessionId,
                blockId = pane.blockId,
                agentKind = agentKey,
                forceRefresh = force,
            )
            modelCatalogLoading = false
            res.onSuccess { cat ->
                modelCatalog = cat
                modelCatalogError = null
            }.onFailure { err ->
                modelCatalogError = err.message ?: "Failed to load models"
            }
        }
    }

    fun switchModelGraphically(modelId: String?, modelLabel: String?, effort: String?) {
        modelPickerOpen = false
        burstUntilMs = System.currentTimeMillis() + 7_000L
        val agentKey = sheetAgentKey
        scope.launch {
            RettyNativeBridge.switchAgentModel(
                hostId = pane.hostId,
                sessionId = pane.sessionId,
                blockId = pane.blockId,
                agentKind = agentKey,
                modelId = modelId,
                modelLabel = modelLabel,
                effort = effort,
            )
        }
    }

    val activeAgentName = remember(snapshot?.agent, agentKindHint, lang) {
        snapshot?.agentDisplayName ?: when (agentKindHint) {
            "claude" -> "Claude Code"
            "codex" -> "Codex"
            "agy" -> "Antigravity"
            "opencode" -> "OpenCode"
            "hermes" -> "Hermes"
            "omp" -> "Oh My Pi"
            "pi" -> "Pi"
            else -> L10n.tr("chat.agent_fallback", lang)
        }
    }

    fun copyToClipboard(text: String) {
        val cm = context.getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager
        cm?.setPrimaryClip(ClipData.newPlainText("Retty", text))
        onToast(L10n.tr("pane.copied", lang))
    }

    suspend fun performRefresh(forceReload: Boolean, initial: Boolean) {
        var effForce = forceReload
        if (!userSelectedSession &&
            !agentKindHint.isNullOrEmpty() &&
            !selectedAgentKind.isNullOrEmpty() &&
            selectedAgentKind != agentKindHint
        ) {
            selectedSessionId = null
            selectedSessionPath = null
            selectedAgentKind = null
            lastSnapshotRev = null
            snapshot = null
            AgentChatMemoryCache.clearPane(paneKey)
            TerminalAgentUsageCache.clearSession(pane.hostId, pane.blockId)
            effForce = true
        }
        if (!effForce && !refreshInFlight.compareAndSet(false, true)) return
        if (effForce) {
            refreshInFlight.set(true)
            lastSnapshotRev = null
        }
        if (initial) {
            isLoading = true
        } else if (effForce) {
            isRefreshing = true
        }
        try {
            val effectiveKind = if (userSelectedSession) {
                selectedAgentKind ?: agentKindHint
            } else {
                agentKindHint ?: selectedAgentKind
            }
            val res = RettyNativeBridge.fetchAgentChatSnapshotIfChanged(
                hostId = pane.hostId,
                blockId = pane.blockId,
                sessionId = selectedSessionId,
                sessionPath = selectedSessionPath,
                agentKind = effectiveKind,
                forceReload = effForce,
                knownRev = if (effForce) null else lastSnapshotRev,
                userSelected = userSelectedSession,
            )
            res.onSuccess { snap ->
                if (snap == null) {
                    // Snapshot unchanged on Rust side — zero JSON decoding & zero recomposition.
                    return@onSuccess
                }
                lastSnapshotRev = snap.snapshotRev
                errorMessage = null
                if (snap.availableSessions.isNotEmpty()) {
                    availableSessions = snap.availableSessions
                } else if (availableSessions.isEmpty()) {
                    scope.launch {
                        RettyNativeBridge.listAgentSessions(pane.hostId, pane.blockId, agentKindHint)
                            .onSuccess { list -> if (list.isNotEmpty()) availableSessions = list }
                    }
                }
                if (!userSelectedSession) {
                    if (snap.sessionPath.isEmpty()) {
                        selectedSessionId = null
                        selectedSessionPath = null
                        TerminalAgentUsageCache.clearSession(pane.hostId, pane.blockId)
                    } else if (selectedSessionPath != snap.sessionPath &&
                        (agentKindHint == null || snap.agent == agentKindHint)
                    ) {
                        selectedSessionId = snap.sessionId
                        selectedSessionPath = snap.sessionPath
                        selectedAgentKind = snap.agent
                    }
                }
                if (snap.sessionPath.isNotEmpty()) {
                    TerminalAgentUsageCache.setSession(
                        pane.hostId,
                        pane.blockId,
                        snap.sessionId,
                        snap.sessionPath,
                        snap.agent,
                    )
                }
                snap.snapshotRev?.let { rev ->
                    TerminalAgentUsageCache.setRev(pane.hostId, pane.blockId, rev)
                }
                if (snapshot != snap) {
                    snapshot = snap
                }
                AgentChatMemoryCache.putPane(
                    paneKey,
                    CachedPaneChat(
                        snapshot = snap,
                        availableSessions = availableSessions,
                        selectedSessionId = selectedSessionId,
                        selectedSessionPath = selectedSessionPath,
                        selectedAgentKind = selectedAgentKind,
                        userSelectedSession = userSelectedSession,
                        lastSnapshotRev = lastSnapshotRev,
                    ),
                )
                val u = snap.usage
                if (u != null && !u.isEmpty) {
                    TerminalAgentUsageCache.set(pane.hostId, pane.blockId, u)
                }
                if (pendingPrompts.isNotEmpty()) {
                    val now = System.currentTimeMillis()
                    val recentTexts = snap.turns.takeLast(4).map { it.userText.trim() }.toSet()
                    pendingPrompts.removeAll { p ->
                        snap.turns.size > p.turnCountBefore ||
                            (p.text.isNotEmpty() && recentTexts.contains(p.text)) ||
                            (now - p.sentAtMs) > 35_000L
                    }
                }
                val lastTurn = snap.turns.lastOrNull()
                if (lastTurn != null && didAutoExpandTurnId != lastTurn.id) {
                    didAutoExpandTurnId = lastTurn.id
                    if (lastTurn.workSummary != null) {
                        expandedTurnIds[lastTurn.id] = true
                    }
                }
            }.onFailure { err ->
                if (snapshot == null) {
                    errorMessage = err.message ?: "Failed to load conversation"
                }
            }
        } finally {
            refreshInFlight.set(false)
            if (isLoading) isLoading = false
            if (isRefreshing) isRefreshing = false
        }
    }

    fun captureTurnAnchor(): Pair<String, Int>? {
        val visible = listState.layoutInfo.visibleItemsInfo
        val item = visible.firstOrNull { info ->
            val k = info.key as? String
            k != null &&
                k != "chat_load_earlier" &&
                k != "agent_chat_bottom" &&
                k != "agent_live_activity"
        } ?: return null
        val key = item.key as? String ?: return null
        return key to item.offset
    }

    suspend fun loadEarlierHistory() {
        if (isLoadingEarlier) return
        isLoadingEarlier = true
        loadEarlierError = false
        val prevCount = snapshot?.turns?.size ?: 0
        try {
            RettyNativeBridge.fetchAgentChatSnapshotIfChanged(
                hostId = pane.hostId,
                blockId = pane.blockId,
                sessionId = selectedSessionId,
                sessionPath = selectedSessionPath,
                agentKind = selectedAgentKind ?: agentKindHint,
                forceReload = false,
                knownRev = null,
                loadEarlier = true,
                userSelected = userSelectedSession,
            ).onSuccess { snap ->
                if (snap != null) {
                    lastSnapshotRev = snap.snapshotRev
                    snap.snapshotRev?.let { TerminalAgentUsageCache.setRev(pane.hostId, pane.blockId, it) }
                    val added = (snap.turns.size - prevCount).coerceAtLeast(0)
                    val anchor = if (added > 0) captureTurnAnchor() else null
                    if (added > 0) {
                        visibleTurnLimit += minOf(16, added)
                    }
                    if (snapshot != snap) {
                        snapshot = snap
                    }
                    if (anchor != null) {
                        pendingAnchor = anchor
                        anchorToken++
                    }
                }
            }.onFailure {
                loadEarlierError = true
            }
        } finally {
            isLoadingEarlier = false
        }
    }

    fun triggerLoadEarlierBatch() {
        val snap = snapshot ?: return
        if (isLoading || isLoadingEarlier || pendingAnchor != null) return
        val startIdx = (snap.turns.size - visibleTurnLimit).coerceAtLeast(0)
        if (startIdx > 0) {
            val anchor = captureTurnAnchor()
            visibleTurnLimit += 16
            if (anchor != null) {
                pendingAnchor = anchor
                anchorToken++
            }
        } else if (snap.hasEarlierHistory) {
            scope.launch { loadEarlierHistory() }
        }
    }

    fun requestThumb(img: AgentImageRef) {
        if (thumbBitmaps.containsKey(img.path)) return
        AgentChatMemoryCache.getThumb(pane.hostId, img.path)?.let { cached ->
            thumbBitmaps[img.path] = cached
            return
        }
        if (inFlightThumbs[img.path] == true) return
        inFlightThumbs[img.path] = true
        val httpUrl = extractHttpUrl(img.path)
        val rawLower = img.path.trim().lowercase()
        if (httpUrl == null && (rawLower.startsWith("http://") || rawLower.startsWith("https://"))) {
            inFlightThumbs.remove(img.path)
            return
        }
        scope.launch {
            val bmp = if (httpUrl != null) {
                withContext(Dispatchers.IO) {
                    runCatching {
                        val maxBytes = 25 * 1024 * 1024
                        val conn = (URL(httpUrl).openConnection() as HttpURLConnection).apply {
                            connectTimeout = 15_000
                            readTimeout = 15_000
                            instanceFollowRedirects = true
                        }
                        try {
                            val code = conn.responseCode
                            if (code !in 200..299) return@runCatching null
                            val out = ByteArrayOutputStream()
                            conn.inputStream.use { input ->
                                val buf = ByteArray(16 * 1024)
                                while (true) {
                                    val n = input.read(buf)
                                    if (n <= 0) break
                                    if (out.size() + n > maxBytes) return@runCatching null
                                    out.write(buf, 0, n)
                                }
                            }
                            decodeSampledThumbnail(out.toByteArray(), maxDim = 640)
                        } finally {
                            conn.disconnect()
                        }
                    }.getOrNull()
                }
            } else {
                RettyNativeBridge.fetchAgentThumbnail(pane.hostId, pane.blockId, img.path, 640)
            }
            inFlightThumbs.remove(img.path)
            if (bmp != null) {
                AgentChatMemoryCache.putThumb(pane.hostId, img.path, bmp)
                thumbBitmaps[img.path] = bmp
            }
        }
    }

    fun stageUri(uri: Uri) {
        scope.launch(Dispatchers.IO) {
            val data = runCatching {
                context.contentResolver.openInputStream(uri)?.use { it.readBytes() }
            }.getOrNull() ?: return@launch
            if (data.isEmpty()) return@launch
            val mime = runCatching { context.contentResolver.getType(uri) }.getOrNull().orEmpty()
            val fallbackExt = when {
                mime.contains("png") -> "png"
                mime.contains("jpeg") || mime.contains("jpg") -> "jpg"
                mime.contains("webp") -> "webp"
                mime.contains("gif") -> "gif"
                else -> "bin"
            }
            val name = runCatching {
                var display: String? = null
                context.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
                    if (c.moveToFirst()) display = c.getString(0)
                }
                display
            }.getOrNull()?.takeIf { it.isNotBlank() } ?: "upload_${System.currentTimeMillis()}.$fallbackExt"
            val thumb = decodeSampledThumbnail(data)
            val isImg = thumb != null || mime.startsWith("image/")
            withContext(Dispatchers.Main) {
                pendingAttachments.add(
                    PendingChatAttachment(
                        name = name,
                        bytes = data,
                        thumbnail = thumb,
                        isImage = isImg,
                    ),
                )
            }
        }
    }

    fun pasteClipboardImage() {
        val cm = context.getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager
        val clip = cm?.primaryClip
        if (clip == null || clip.itemCount == 0) {
            onToast(if (lang.resolvedCode == "zh-Hans") "剪贴板中没有图片" else "No image on clipboard")
            return
        }
        var imageUri: Uri? = null
        for (i in 0 until clip.itemCount) {
            val u = clip.getItemAt(i)?.uri
            if (u != null) {
                imageUri = u
                break
            }
        }
        if (imageUri == null) {
            onToast(if (lang.resolvedCode == "zh-Hans") "剪贴板中没有图片" else "No image on clipboard")
            return
        }
        val targetUri = imageUri
        scope.launch(Dispatchers.IO) {
            val data = runCatching {
                context.contentResolver.openInputStream(targetUri)?.use { it.readBytes() }
            }.getOrNull()
            if (data == null || data.isEmpty()) {
                withContext(Dispatchers.Main) {
                    onToast(if (lang.resolvedCode == "zh-Hans") "无法读取剪贴板图片" else "Failed to read clipboard image")
                }
                return@launch
            }
            val mime = runCatching { context.contentResolver.getType(targetUri) }.getOrNull().orEmpty()
            val ext = when {
                mime.contains("jpeg") || mime.contains("jpg") -> "jpg"
                mime.contains("webp") -> "webp"
                mime.contains("gif") -> "gif"
                else -> "png"
            }
            val name = "clipboard_${System.currentTimeMillis()}.$ext"
            val thumb = decodeSampledThumbnail(data)
            withContext(Dispatchers.Main) {
                pendingAttachments.add(
                    PendingChatAttachment(
                        name = name,
                        bytes = data,
                        thumbnail = thumb,
                        isImage = thumb != null || mime.startsWith("image/"),
                    ),
                )
            }
        }
    }

    val photoPickerLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.PickVisualMedia(),
    ) { uri -> if (uri != null) stageUri(uri) }

    val filePickerLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.OpenDocument(),
    ) { uri -> if (uri != null) stageUri(uri) }

    // Ensure underlying terminal stream is attached + event-driven push streaming via terminalDirty
    LaunchedEffect(paneKey, isActive) {
        RettyNativeBridge.nativeEnsureTerminal(pane.hostId, pane.sessionId, pane.blockId)
        if (!isActive) return@LaunchedEffect
        performRefresh(forceReload = false, initial = snapshot == null)

        // Push subscriber: react within ~180ms to live PTY dirty events for this pane
        var pendingDirtyJob: kotlinx.coroutines.Job? = null
        val dirtyCollector = launch {
            RettyNativeBridge.terminalDirty.collect { ev ->
                if (ev.hostId == pane.hostId && ev.blockId == pane.blockId) {
                    if (pendingDirtyJob?.isActive != true) {
                        pendingDirtyJob = launch {
                            delay(if (inlineVtOpen) 120L else 180L)
                            performRefresh(forceReload = false, initial = false)
                        }
                    }
                }
            }
        }

        // Gentle fallback safety heartbeat (15s idle, 1.5s–2.5s active/burst)
        try {
            while (isActive) {
                val inBurst = System.currentTimeMillis() < burstUntilMs || pendingPrompts.isNotEmpty()
                val delayMs = when {
                    inlineVtOpen -> 600L
                    inBurst -> 1_500L
                    isWorking || isBlocked -> 2_500L
                    else -> 15_000L
                }
                delay(delayMs)
                performRefresh(forceReload = false, initial = false)
            }
        } finally {
            dirtyCollector.cancel()
            pendingDirtyJob?.cancel()
        }
    }

    // Dismiss Chat composer focus & keyboard immediately if the user swipes away or switches to terminal
    LaunchedEffect(isActive) {
        if (!isActive && composerFocused) {
            focusManager.clearFocus(force = true)
            keyboardController?.hide()
        }
    }

    // Immediate refresh when BlockMeta statusState transitions (e.g. working -> blocked / done)
    LaunchedEffect(paneKey, statusState, isActive) {
        if (isActive && snapshot != null) {
            performRefresh(forceReload = false, initial = false)
        }
    }

    // Re-discover immediately if live detected agent disagrees with an auto-selected session
    LaunchedEffect(paneKey, agentKindHint, isActive) {
        if (isActive &&
            !agentKindHint.isNullOrEmpty() &&
            !userSelectedSession &&
            !selectedAgentKind.isNullOrEmpty() &&
            selectedAgentKind != agentKindHint
        ) {
            selectedSessionId = null
            selectedSessionPath = null
            selectedAgentKind = null
            snapshot = null
            AgentChatMemoryCache.clearPane(paneKey)
            TerminalAgentUsageCache.clearSession(pane.hostId, pane.blockId)
            performRefresh(forceReload = true, initial = true)
        }
    }

    // React immediately when BlockMeta.pwd arrives or switches directories
    val panePwd = blockMeta?.rawPwd ?: blockMeta?.pwd
    LaunchedEffect(paneKey, panePwd, isActive) {
        if (isActive && !userSelectedSession && !panePwd.isNullOrBlank()) {
            performRefresh(forceReload = false, initial = snapshot == null)
        }
    }

    // Track whether this client initiated the current turn so post-turn `/usage` runs cleanly.
    var sentPromptThisTurn by remember(paneKey) { mutableStateOf(false) }
    var wasBusyForUsage by remember(paneKey) { mutableStateOf(isAgentBusy) }
    var isProbingUsage by remember(paneKey) { mutableStateOf(false) }
    val latestActiveAgentKey by rememberUpdatedState(snapshot?.agent ?: agentKindHint ?: "")
    val latestAgentKindHint by rememberUpdatedState(agentKindHint)
    val latestIsBusyForUsage by rememberUpdatedState(isAgentBusy)
    val latestIsSendingForUsage by rememberUpdatedState(anySending)
    val latestQueuedMessages by rememberUpdatedState(queuedMessages)

    // After an Antigravity conversation turn settles to idle in Chat mode, run inner `/usage`
    // once inside the pane PTY to refresh 5h/7d quota without any external CLI polling.
    LaunchedEffect(paneKey, isAgentBusy, isActive) {
        val prevBusy = wasBusyForUsage
        wasBusyForUsage = isAgentBusy
        if (prevBusy && !isAgentBusy && isActive && latestActiveAgentKey == "agy" && latestAgentKindHint != null) {
            val initiatedHere = sentPromptThisTurn
            sentPromptThisTurn = false
            // Only auto-probe from the exact Retty client that initiated this turn in Chat Mode.
            if (!initiatedHere) return@LaunchedEffect
            delay(1_200L)
            if (!latestIsBusyForUsage &&
                !latestIsSendingForUsage &&
                !isProbingUsage &&
                latestQueuedMessages.isEmpty() &&
                pendingPrompts.isEmpty() &&
                latestActiveAgentKey == "agy" &&
                latestAgentKindHint != null
            ) {
                isProbingUsage = true
                try {
                    RettyNativeBridge.probeAgentChatUsage(
                        hostId = pane.hostId,
                        sessionId = pane.sessionId,
                        blockId = pane.blockId,
                        agentKind = "agy",
                        activeModel = snapshot?.usage?.model ?: snapshot?.model,
                        manual = false,
                    ).getOrNull()?.let { fresh ->
                        snapshot?.let { cur ->
                            val merged = cur.usage?.mergingQuota(fresh) ?: fresh
                            snapshot = cur.copy(usage = merged)
                            if (!merged.isEmpty) {
                                TerminalAgentUsageCache.set(pane.hostId, pane.blockId, merged)
                            }
                        }
                    }
                    performRefresh(forceReload = true, initial = false)
                } finally {
                    isProbingUsage = false
                }
            }
        }
    }

    fun dispatchPromptNow(
        text: String,
        staged: List<PendingChatAttachment>,
        sendImmediately: Boolean = false,
    ) {
        if ((text.isEmpty() && staged.isEmpty()) || anySending) return
        isSending = true
        val useAltM = sendImmediately && latestActiveAgentKey == "agy" && latestIsBusyForUsage
        val slashInfo = if (staged.isEmpty()) AgentSlashCommand.classify(text) else null
        val isInteractive = slashInfo?.first == true
        val isSessionReset = slashInfo?.second == true
        val isExit = slashInfo?.third == true

        if (isExit) {
            inlineVtOpen = false
            inlineVtCmdLabel = null
            focusManager.clearFocus()
            keyboardController?.hide()
            pendingPrompts.clear()
            viewModel.clearChatQueue(pane.hostId, pane.blockId)
            scope.launch {
                try {
                    RettyNativeBridge.sendAgentChatPrompt(pane.hostId, pane.sessionId, pane.blockId, text)
                } finally {
                    isSending = false
                    onSwitchToTerminal()
                }
            }
            return
        }

        if (isInteractive) {
            inlineVtOpen = true
            inlineVtCmdLabel = text
            focusManager.clearFocus()
            keyboardController?.hide()
            burstUntilMs = System.currentTimeMillis() + 20_000L
        } else if (isSessionReset) {
            inlineVtOpen = false
            inlineVtCmdLabel = null
            selectedSessionId = null
            selectedSessionPath = null
            selectedAgentKind = null
            userSelectedSession = false
            snapshot = null
            pendingPrompts.clear()
            burstUntilMs = System.currentTimeMillis() + 12_000L
        } else {
            sentPromptThisTurn = true
            pendingPrompts.add(
                PendingUserPrompt(
                    text = text,
                    attachmentNames = staged.map { it.name },
                    attachmentThumbs = staged.map { it.thumbnail },
                    turnCountBefore = snapshot?.turns?.size ?: 0,
                ),
            )
            burstUntilMs = System.currentTimeMillis() + 18_000L
            viewModel.markChatPromptDispatched(pane.hostId, pane.sessionId, pane.blockId)
        }
        scope.launch {
            try {
                if (staged.isNotEmpty()) {
                    val total = staged.size
                    staged.forEachIndexed { idx, att ->
                        uploadStatusText = if (lang.resolvedCode == "zh-Hans") {
                            "正在上传附件 ${idx + 1}/$total: ${att.name}…"
                        } else {
                            "Uploading ${idx + 1}/$total: ${att.name}…"
                        }
                        val uploadRes = RettyNativeBridge.attachFileAndWait(
                            pane.hostId,
                            pane.sessionId,
                            pane.blockId,
                            att.name,
                            att.bytes,
                        )
                        if (uploadRes.isFailure) {
                            pendingPrompts.removeAll { it.text == text && it.attachmentNames.size == staged.size }
                            onToast(uploadRes.exceptionOrNull()?.message ?: "Upload failed")
                            return@launch
                        }
                    }
                    delay(450L)
                    uploadStatusText = null
                }

                if (text.isNotEmpty()) {
                    val payload = if (staged.isEmpty()) text else " $text"
                    RettyNativeBridge.sendAgentChatPrompt(
                        hostId = pane.hostId,
                        sessionId = pane.sessionId,
                        blockId = pane.blockId,
                        text = payload,
                        submitKey = if (useAltM) "alt_m" else null,
                    ).onFailure { onToast(it.message ?: "Send failed") }
                } else if (staged.isNotEmpty()) {
                    RettyNativeBridge.sendAgentQuickInput(
                        pane.hostId,
                        pane.sessionId,
                        pane.blockId,
                        if (useAltM) "alt_m" else "enter",
                    ).onFailure { onToast(it.message ?: "Send failed") }
                }
                delay(if (isSessionReset) 750L else 400L)
                performRefresh(forceReload = isSessionReset, initial = isSessionReset)
            } finally {
                uploadStatusText = null
                isSending = false
            }
        }
    }

    fun submitPrompt(overrideText: String? = null) {
        val text = (overrideText ?: draftText).trim()
        val staged = if (overrideText == null) pendingAttachments.toList() else emptyList()
        if ((text.isEmpty() && staged.isEmpty()) || anySending) return
        if (overrideText == null) {
            draftText = ""
            pendingAttachments.clear()
        }
        val slashInfo = if (staged.isEmpty()) AgentSlashCommand.classify(text) else null
        if (slashInfo == null && (isAgentBusy || pendingPrompts.isNotEmpty() || queuedMessages.isNotEmpty())) {
            viewModel.enqueueChatMessage(pane.hostId, pane.sessionId, pane.blockId, text, staged)
            return
        }
        dispatchPromptNow(text, staged)
    }

    fun editQueuedMessage(id: String) {
        val item = viewModel.removeQueuedChatMessage(pane.hostId, pane.blockId, id) ?: return
        if (item.attachments.isNotEmpty()) {
            pendingAttachments.addAll(0, item.attachments)
        }
        val existing = draftText.trim()
        draftText = when {
            existing.isEmpty() -> item.text
            item.text.isEmpty() -> existing
            else -> "${item.text}\n$existing"
        }
    }

    fun sendQueuedMessageNow(id: String) {
        if (anySending) return
        sentPromptThisTurn = true
        viewModel.sendQueuedChatMessageNow(
            hostId = pane.hostId,
            sessionId = pane.sessionId,
            blockId = pane.blockId,
            id = id,
            agentKey = latestActiveAgentKey,
            isBusy = latestIsBusyForUsage,
        )
    }

    LaunchedEffect(queueDispatchTick) {
        if (queueDispatchTick > 0 && isActive) {
            sentPromptThisTurn = true
            burstUntilMs = System.currentTimeMillis() + 12_000L
            delay(400L)
            performRefresh(forceReload = false, initial = false)
        }
    }

    fun sendQuickInput(seq: String) {
        burstUntilMs = System.currentTimeMillis() + 12_000L
        scope.launch {
            RettyNativeBridge.sendAgentQuickInput(pane.hostId, pane.sessionId, pane.blockId, seq)
                .onFailure { onToast(it.message ?: "Input failed") }
            delay(350L)
            performRefresh(forceReload = false, initial = false)
        }
    }

    val totalItemsCount by remember(listState) {
        derivedStateOf { listState.layoutInfo.totalItemsCount }
    }
    val isNearBottom by remember(listState) {
        derivedStateOf {
            val info = listState.layoutInfo
            val total = info.totalItemsCount
            if (total == 0) true
            else {
                val lastVisible = info.visibleItemsInfo.lastOrNull() ?: return@derivedStateOf true
                lastVisible.index >= total - 1 ||
                    (lastVisible.index == total - 2 &&
                        (lastVisible.offset + lastVisible.size) <= info.viewportEndOffset + 120)
            }
        }
    }
    var didInitialScroll by remember(paneKey, selectedSessionPath) { mutableStateOf(false) }
    var pinnedToBottom by remember(paneKey, selectedSessionPath) { mutableStateOf(true) }

    LaunchedEffect(listState) {
        snapshotFlow { listState.isScrollInProgress to isNearBottom }
            .collect { (scrolling, nearBottom) ->
                if (!didInitialScroll) return@collect
                if (nearBottom) {
                    pinnedToBottom = true
                    if (!scrolling && defaultFollowLatest && !userDisabledFollow && !followLatest) {
                        followLatest = true
                    }
                } else if (scrolling) {
                    pinnedToBottom = false
                }
            }
    }

    // Always jump to the bottom (latest message) when entering chat mode or switching sessions
    LaunchedEffect(listState, totalItemsCount) {
        if (!didInitialScroll && totalItemsCount > 0) {
            runCatching { listState.scrollToItem(totalItemsCount - 1) }
            // Wait a frame so newly-composed bottom turns finish measuring, then snap cleanly to the sentinel
            withFrameNanos {}
            val settledCount = listState.layoutInfo.totalItemsCount
            if (settledCount > 0 && !listState.isScrollInProgress) {
                runCatching { listState.scrollToItem(settledCount - 1) }
            }
            didInitialScroll = true
            pinnedToBottom = true
        }
    }

    val viewportHeightPx by remember(listState) { derivedStateOf { listState.layoutInfo.viewportSize.height } }
    var prevViewportHeightPx by remember(paneKey, selectedSessionPath) { mutableStateOf(0) }

    LaunchedEffect(listState, viewportHeightPx) {
        val prevH = prevViewportHeightPx
        if (viewportHeightPx > 0) prevViewportHeightPx = viewportHeightPx
        if (prevH > 0 && viewportHeightPx > 0) {
            val delta = prevH - viewportHeightPx
            if (kotlin.math.abs(delta) > 2) {
                if (pinnedToBottom && totalItemsCount > 0) {
                    runCatching { listState.scrollToItem(totalItemsCount - 1) }
                } else {
                    runCatching { listState.dispatchRawDelta(delta.toFloat()) }
                }
            }
        }
    }

    // Restore exact pixel scroll position after prepending earlier turns at the top
    LaunchedEffect(listState, anchorToken) {
        val anchor = pendingAnchor ?: return@LaunchedEffect
        val snap = snapshot
        if (snap != null) {
            val curStartIdx = (snap.turns.size - visibleTurnLimit).coerceAtLeast(0)
            val curVisible = if (curStartIdx > 0) snap.turns.subList(curStartIdx, snap.turns.size) else snap.turns
            val turnIdx = curVisible.indexOfFirst { it.id == anchor.first }
            if (turnIdx >= 0) {
                val hasHeader = curStartIdx > 0 || snap.hasEarlierHistory
                val listIdx = (if (hasHeader) 1 else 0) + turnIdx
                val itemOffset = anchor.second
                // LazyListState.scrollToItem requires a non-negative scrollOffset; when itemOffset > 0
                // (item started below viewport top), scrollToItem(listIdx, 0) then scrollBy(-itemOffset).
                runCatching { listState.scrollToItem(listIdx, (-itemOffset).coerceAtLeast(0)) }
                if (itemOffset > 0) {
                    runCatching { listState.scrollBy(-itemOffset.toFloat()) }
                }
            }
        }
        pendingAnchor = null
    }

    val hasMoreEarlier by rememberUpdatedState(
        snapshot?.let { s -> (s.turns.size > visibleTurnLimit) || s.hasEarlierHistory } ?: false,
    )
    val latestIsLoadingEarlier by rememberUpdatedState(isLoadingEarlier)
    val latestIsLoading by rememberUpdatedState(isLoading)
    val latestPinnedToBottom by rememberUpdatedState(pinnedToBottom)
    val latestPendingAnchor by rememberUpdatedState(pendingAnchor)

    // Automatically lazy-load earlier history in small chunks as the user scrolls near the top
    LaunchedEffect(listState, didInitialScroll) {
        if (!didInitialScroll) return@LaunchedEffect
        var prevIdx = listState.firstVisibleItemIndex
        var prevOff = listState.firstVisibleItemScrollOffset
        snapshotFlow {
            Triple(
                listState.firstVisibleItemIndex,
                listState.firstVisibleItemScrollOffset,
                listState.isScrollInProgress,
            )
        }.collect { (idx, off, scrolling) ->
            val scrollingUp = idx < prevIdx || (idx == prevIdx && off < prevOff)
            prevIdx = idx
            prevOff = off
            if (scrollingUp && scrolling) {
                if (followLatest) followLatest = false
                if (pinnedToBottom) pinnedToBottom = false
            }
            if (!hasMoreEarlier ||
                latestIsLoading ||
                latestIsLoadingEarlier ||
                latestPinnedToBottom ||
                latestPendingAnchor != null
            ) {
                return@collect
            }
            if (idx <= 2 && (scrollingUp || (idx == 0 && scrolling))) {
                val now = System.currentTimeMillis()
                if (now - lastAutoLoadMs >= 400L) {
                    lastAutoLoadMs = now
                    triggerLoadEarlierBatch()
                }
            }
        }
    }

    val liveSignature = remember(snapshot, pendingPrompts.size, isWorking) {
        val s = snapshot
        val last = s?.turns?.lastOrNull()
        "${last?.id.orEmpty()}:${last?.timeline?.size ?: 0}:${last?.finalResponse?.length ?: 0}:${s?.liveTailLines?.lastOrNull() ?: ""}:${pendingPrompts.size}:$isWorking"
    }

    LaunchedEffect(listState, liveSignature) {
        if (!didInitialScroll || isLoadingEarlier) return@LaunchedEffect
        val count = listState.layoutInfo.totalItemsCount
        if (count > 0 && (followLatest || pendingPrompts.isNotEmpty())) {
            if (pendingPrompts.isNotEmpty() && defaultFollowLatest && !userDisabledFollow) {
                followLatest = true
            }
            pinnedToBottom = true
            withFrameNanos {}
            val latest = listState.layoutInfo.totalItemsCount
            if (latest > 0) {
                runCatching { listState.scrollToItem(latest - 1) }
            }
        }
    }

    Column(
        modifier = modifier
            .fillMaxSize()
            .background(rgbColor(theme.paneBg)),
    ) {
        // 1. Blocked / Structured Permission & Diff Approval Card
        if (isBlocked) {
            val approval = snapshot?.pendingApproval
            val tailLines = snapshot?.liveTailLines.orEmpty()
            val toolBadge = approval?.toolName ?: L10n.tr("chat.waiting_approval", lang)
            val headline = approval?.summary
                ?: blockMeta?.statusTitle
                ?: L10n.tr("chat.waiting_approval", lang)
            val filePath = approval?.filePath?.takeIf { it.isNotBlank() && it != headline }
            val cmdPreview = approval?.commandPreview?.takeIf { it.isNotBlank() }
            val diffPreview = approval?.diffPreview?.takeIf { it.isNotBlank() }
            val showFallbackTail = cmdPreview == null && diffPreview == null && tailLines.isNotEmpty()
            val options = approval?.options?.takeIf { it.isNotEmpty() } ?: listOf(
                AgentApprovalOption(L10n.tr("chat.quick_confirm", lang), "enter", "approve"),
                AgentApprovalOption(L10n.tr("chat.quick_yes", lang), "yes", "allow_session"),
                AgentApprovalOption(L10n.tr("chat.quick_no", lang), "no", "reject"),
                AgentApprovalOption("Esc", "esc", "neutral"),
            )

            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .background(rgbColor(theme.blocked).copy(alpha = if (theme.dark) 0.13f else 0.09f)),
                contentAlignment = Alignment.Center,
            ) {
                Column(
                    modifier = Modifier
                        .widthIn(max = 720.dp)
                        .fillMaxWidth()
                        .padding(horizontal = 14.dp, vertical = 9.dp),
                    verticalArrangement = Arrangement.spacedBy(7.dp),
                ) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(7.dp),
                ) {
                    Icon(
                        imageVector = Icons.Rounded.Warning,
                        contentDescription = null,
                        tint = rgbColor(theme.blocked),
                        modifier = Modifier.size(15.dp),
                    )
                    Text(
                        text = toolBadge,
                        color = rgbColor(theme.blocked),
                        fontSize = 10.5.sp,
                        fontWeight = FontWeight.Bold,
                        modifier = Modifier
                            .clip(RoundedCornerShape(5.dp))
                            .background(rgbColor(theme.blocked).copy(alpha = if (theme.dark) 0.24f else 0.16f))
                            .padding(horizontal = 6.dp, vertical = 2.dp),
                    )
                    Text(
                        text = headline,
                        color = rgbColor(theme.text),
                        fontSize = 12.5.sp,
                        fontWeight = FontWeight.SemiBold,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f),
                    )
                    Text(
                        text = L10n.tr("chat.open_terminal", lang),
                        color = rgbColor(theme.text),
                        fontSize = 11.sp,
                        fontWeight = FontWeight.SemiBold,
                        modifier = Modifier
                            .clip(CircleShape)
                            .background(if (theme.dark) Color.White.copy(alpha = 0.10f) else Color.Black.copy(alpha = 0.07f))
                            .clickable { onSwitchToTerminal() }
                            .padding(horizontal = 9.dp, vertical = 4.5.dp),
                    )
                }

                if (filePath != null) {
                    Text(
                        text = filePath,
                        color = rgbColor(theme.textDim),
                        fontFamily = FontFamily.Monospace,
                        fontSize = 11.sp,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }

                if (cmdPreview != null) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .height(IntrinsicSize.Min)
                            .clip(RoundedCornerShape(8.dp))
                            .background(rgbColor(theme.paneBg).copy(alpha = 0.84f)),
                    ) {
                        Box(
                            modifier = Modifier
                                .width(2.5.dp)
                                .fillMaxHeight()
                                .background(rgbColor(theme.blocked)),
                        )
                        Text(
                            text = "$ $cmdPreview",
                            color = rgbColor(theme.text),
                            fontFamily = FontFamily.Monospace,
                            fontSize = 11.5.sp,
                            maxLines = 5,
                            overflow = TextOverflow.Ellipsis,
                            modifier = Modifier
                                .weight(1f)
                                .padding(horizontal = 9.dp, vertical = 6.dp),
                        )
                    }
                }

                if (diffPreview != null) {
                    val diffLines = remember(diffPreview) { diffPreview.lines().take(22) }
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .heightIn(max = 155.dp)
                            .clip(RoundedCornerShape(8.dp))
                            .background(rgbColor(theme.paneBg).copy(alpha = 0.86f))
                            .border(0.6.dp, rgbColor(theme.borderSubtle), RoundedCornerShape(8.dp))
                            .verticalScroll(rememberScrollState())
                            .padding(vertical = 4.dp),
                    ) {
                        diffLines.forEach { line ->
                            val isAdd = line.startsWith("+") && !line.startsWith("+++")
                            val isDel = line.startsWith("-") && !line.startsWith("---")
                            val isHunk = line.startsWith("@@")
                            val fg = when {
                                isAdd -> rgbColor(theme.online)
                                isDel -> rgbColor(theme.error)
                                isHunk -> rgbColor(theme.accent)
                                else -> rgbColor(theme.textDim)
                            }
                            val bg = when {
                                isAdd -> rgbColor(theme.online).copy(alpha = if (theme.dark) 0.16f else 0.12f)
                                isDel -> rgbColor(theme.error).copy(alpha = if (theme.dark) 0.16f else 0.12f)
                                isHunk -> rgbColor(theme.accent).copy(alpha = if (theme.dark) 0.12f else 0.08f)
                                else -> Color.Transparent
                            }
                            Text(
                                text = line,
                                color = fg,
                                fontFamily = FontFamily.Monospace,
                                fontSize = 10.5.sp,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .background(bg)
                                    .padding(horizontal = 7.dp, vertical = 1.dp),
                            )
                        }
                    }
                }

                if (showFallbackTail) {
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(8.dp))
                            .background(rgbColor(theme.paneBg).copy(alpha = 0.78f))
                            .padding(horizontal = 9.dp, vertical = 6.dp),
                        verticalArrangement = Arrangement.spacedBy(2.dp),
                    ) {
                        tailLines.takeLast(3).forEach { line ->
                            Text(
                                text = line,
                                color = rgbColor(theme.textDim),
                                fontFamily = FontFamily.Monospace,
                                fontSize = 11.sp,
                                maxLines = 2,
                                overflow = TextOverflow.Ellipsis,
                            )
                        }
                    }
                }

                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .horizontalScroll(rememberScrollState()),
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    options.forEach { opt ->
                        val (tint, filled, icon) = when (opt.style) {
                            "approve" -> Triple(rgbColor(theme.online), true, Icons.Rounded.Check)
                            "allow_session" -> Triple(rgbColor(theme.accent), false, Icons.Rounded.CheckCircle)
                            "reject" -> Triple(rgbColor(theme.error), false, Icons.Rounded.Close)
                            else -> Triple(rgbColor(theme.textDim), false, null)
                        }
                        QuickActionPill(
                            title = opt.label,
                            icon = icon,
                            tint = tint,
                            filled = filled,
                            dark = theme.dark,
                        ) { sendQuickInput(opt.inputSeq) }
                    }
                }
                }
            }
            HorizontalDivider(thickness = 0.6.dp, color = rgbColor(theme.blocked).copy(alpha = 0.35f))
        }

        // 3. Main Conversation Feed + Floating Scroll-to-Bottom
        Box(
            modifier = Modifier
                .weight(1f)
                .fillMaxWidth(),
        ) {
            val snap = snapshot
            when {
                isLoading && snap == null -> {
                    Column(
                        modifier = Modifier.align(Alignment.Center),
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.spacedBy(12.dp),
                    ) {
                        CircularProgressIndicator(
                            modifier = Modifier.size(26.dp),
                            strokeWidth = 2.5.dp,
                            color = rgbColor(theme.accent),
                        )
                        Text(
                            text = L10n.tr("chat.loading_transcript", lang),
                            color = rgbColor(theme.textDim),
                            fontSize = 14.sp,
                        )
                    }
                }
                errorMessage != null && snap == null -> {
                    Column(
                        modifier = Modifier
                            .align(Alignment.Center)
                            .padding(horizontal = 28.dp),
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.spacedBy(12.dp),
                    ) {
                        Text(
                            text = errorMessage ?: "",
                            color = rgbColor(theme.textDim),
                            fontSize = 14.sp,
                            textAlign = TextAlign.Center,
                        )
                        Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                            Text(
                                text = L10n.tr("chat.retry", lang),
                                color = Color.White,
                                fontSize = 13.5.sp,
                                fontWeight = FontWeight.SemiBold,
                                modifier = Modifier
                                    .clip(CircleShape)
                                    .background(rgbColor(theme.accent))
                                    .clickable {
                                        scope.launch { performRefresh(forceReload = true, initial = true) }
                                    }
                                    .padding(horizontal = 16.dp, vertical = 8.dp),
                            )
                            Text(
                                text = L10n.tr("chat.open_terminal", lang),
                                color = rgbColor(theme.text),
                                fontSize = 13.5.sp,
                                fontWeight = FontWeight.Medium,
                                modifier = Modifier
                                    .clip(CircleShape)
                                    .background(if (theme.dark) Color.White.copy(alpha = 0.08f) else Color.Black.copy(alpha = 0.06f))
                                    .clickable { onSwitchToTerminal() }
                                    .padding(horizontal = 16.dp, vertical = 8.dp),
                            )
                        }
                    }
                }
                snap != null && snap.turns.isEmpty() && pendingPrompts.isEmpty() -> {
                    Column(
                        modifier = Modifier.align(Alignment.Center),
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.spacedBy(10.dp),
                    ) {
                        ProgramGlyphCard(
                            glyph = snap.agentGlyph,
                            theme = theme,
                            size = 38.dp,
                            statusColor = null,
                            ringColor = rgbColor(theme.paneBg),
                        )
                        Text(
                            text = L10n.tr("chat.empty_session", lang),
                            color = rgbColor(theme.textDim),
                            fontSize = 14.5.sp,
                        )
                    }
                }
                snap != null -> {
                    val totalTurns = snap.turns.size
                    val startIdx = (totalTurns - visibleTurnLimit).coerceAtLeast(0)
                    val visibleTurns = if (startIdx > 0) snap.turns.subList(startIdx, totalTurns) else snap.turns
                    LazyColumn(
                        state = listState,
                        contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 14.dp, bottom = 4.dp),
                        verticalArrangement = Arrangement.spacedBy(20.dp),
                        horizontalAlignment = Alignment.CenterHorizontally,
                        modifier = Modifier
                            .fillMaxSize()
                            .graphicsLayer { alpha = if (didInitialScroll) 1f else 0f },
                    ) {
                        if (startIdx > 0 || snap.hasEarlierHistory) {
                            item(key = "chat_load_earlier") {
                                val isZh = lang.resolvedCode == "zh-Hans"
                                val label = when {
                                    isLoadingEarlier -> if (isZh) "正在加载更早历史…" else "Loading earlier history…"
                                    loadEarlierError -> if (isZh) "加载失败，点击重试" else "Failed to load — tap to retry"
                                    startIdx > 0 -> {
                                        val step = minOf(startIdx, 16)
                                        if (isZh) "上滑或点击显示更早 $step 轮（共 $startIdx 轮）" else "Scroll up or tap for $step earlier ($startIdx hidden)"
                                    }
                                    else -> {
                                        val mb = snap.earlierBytes.toDouble() / (1024.0 * 1024.0)
                                        val sz = if (mb >= 1.0) String.format(java.util.Locale.US, "%.1f MB", mb)
                                        else "${maxOf(1L, snap.earlierBytes / 1024L)} KB"
                                        if (isZh) "上滑或点击加载更早历史（约 $sz）" else "Scroll up or tap to load earlier (~$sz)"
                                    }
                                }
                                Box(
                                    modifier = Modifier.fillMaxWidth(),
                                    contentAlignment = Alignment.Center,
                                ) {
                                    Row(
                                        verticalAlignment = Alignment.CenterVertically,
                                        horizontalArrangement = Arrangement.spacedBy(6.dp),
                                        modifier = Modifier
                                            .clip(CircleShape)
                                            .background(rgbColor(theme.paneHeaderBg))
                                            .border(
                                                0.8.dp,
                                                when {
                                                    isLoadingEarlier -> rgbColor(theme.accent)
                                                    loadEarlierError -> rgbColor(theme.error)
                                                    else -> rgbColor(theme.border)
                                                },
                                                CircleShape,
                                            )
                                            .clickable(enabled = !isLoadingEarlier) {
                                                triggerLoadEarlierBatch()
                                            }
                                            .padding(horizontal = 13.dp, vertical = 6.dp),
                                    ) {
                                        if (isLoadingEarlier) {
                                            CircularProgressIndicator(
                                                modifier = Modifier.size(13.dp),
                                                strokeWidth = 1.8.dp,
                                                color = rgbColor(theme.accent),
                                            )
                                        } else {
                                            Icon(
                                                imageVector = if (loadEarlierError) Icons.Rounded.Refresh else Icons.Rounded.History,
                                                contentDescription = null,
                                                tint = if (loadEarlierError) rgbColor(theme.error) else rgbColor(theme.textDim),
                                                modifier = Modifier.size(14.dp),
                                            )
                                        }
                                        Text(
                                            text = label,
                                            color = when {
                                                isLoadingEarlier -> rgbColor(theme.accent)
                                                loadEarlierError -> rgbColor(theme.error)
                                                else -> rgbColor(theme.textDim)
                                            },
                                            fontSize = 12.sp,
                                            fontWeight = FontWeight.Medium,
                                        )
                                    }
                                }
                            }
                        }

                        items(visibleTurns, key = { it.id }) { turn ->
                            AgentTurnItem(
                                turn = turn,
                                agentGlyph = snap.agentGlyph,
                                theme = theme,
                                lang = lang,
                                isTimelineExpanded = expandedTurnIds[turn.id] == true,
                                thumbBitmaps = thumbBitmaps,
                                onToggleTimeline = {
                                    expandedTurnIds[turn.id] = !(expandedTurnIds[turn.id] == true)
                                },
                                onInspectGroup = { inspectedGroup = it },
                                onNeedThumb = { requestThumb(it) },
                                onTapImage = { onOpenImagePath(it.path) },
                                onCopy = { copyToClipboard(it) },
                            )
                        }

                        items(pendingPrompts, key = { it.id }) { pending ->
                            Column(
                                verticalArrangement = Arrangement.spacedBy(10.dp),
                                modifier = Modifier
                                    .widthIn(max = 780.dp)
                                    .fillMaxWidth(),
                            ) {
                                Row(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .padding(start = 42.dp),
                                    horizontalArrangement = Arrangement.End,
                                ) {
                                    Column(
                                        horizontalAlignment = Alignment.Start,
                                        verticalArrangement = Arrangement.spacedBy(6.dp),
                                        modifier = Modifier
                                            .clip(RoundedCornerShape(18.dp))
                                            .background(if (theme.dark) Color.White.copy(alpha = 0.09f) else Color.Black.copy(alpha = 0.055f))
                                            .padding(horizontal = 14.dp, vertical = 10.dp),
                                    ) {
                                        if (pending.attachmentNames.isNotEmpty()) {
                                            Row(
                                                horizontalArrangement = Arrangement.spacedBy(6.dp),
                                                modifier = Modifier.horizontalScroll(rememberScrollState()),
                                            ) {
                                                pending.attachmentNames.forEachIndexed { idx, name ->
                                                    val bmp = pending.attachmentThumbs.getOrNull(idx)
                                                    if (bmp != null) {
                                                        Image(
                                                            bitmap = bmp.asImageBitmap(),
                                                            contentDescription = name,
                                                            contentScale = ContentScale.Crop,
                                                            modifier = Modifier
                                                                .size(62.dp)
                                                                .clip(RoundedCornerShape(10.dp))
                                                                .border(0.6.dp, rgbColor(theme.border), RoundedCornerShape(10.dp)),
                                                        )
                                                    } else {
                                                        Row(
                                                            verticalAlignment = Alignment.CenterVertically,
                                                            horizontalArrangement = Arrangement.spacedBy(4.dp),
                                                            modifier = Modifier
                                                                .clip(RoundedCornerShape(8.dp))
                                                                .background(if (theme.dark) Color.White.copy(alpha = 0.12f) else Color.Black.copy(alpha = 0.07f))
                                                                .padding(horizontal = 8.dp, vertical = 5.dp),
                                                        ) {
                                                            Icon(
                                                                imageVector = Icons.Rounded.AttachFile,
                                                                contentDescription = null,
                                                                tint = rgbColor(theme.textDim),
                                                                modifier = Modifier.size(12.dp),
                                                            )
                                                            Text(
                                                                text = name,
                                                                color = rgbColor(theme.text),
                                                                fontSize = 11.5.sp,
                                                                maxLines = 1,
                                                                overflow = TextOverflow.Ellipsis,
                                                            )
                                                        }
                                                    }
                                                }
                                            }
                                        }
                                        if (pending.text.isNotEmpty()) {
                                            Text(
                                                text = pending.text,
                                                color = rgbColor(theme.text),
                                                fontSize = 15.sp,
                                            )
                                        }
                                    }
                                }
                                Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                    CircularProgressIndicator(
                                        modifier = Modifier.size(14.dp),
                                        strokeWidth = 2.dp,
                                        color = rgbColor(theme.accent),
                                    )
                                    Text(
                                        text = if (pending.attachmentNames.isNotEmpty() && uploadStatusText != null) {
                                            uploadStatusText ?: L10n.tr("chat.thinking", lang)
                                        } else {
                                            L10n.tr("chat.thinking", lang)
                                        },
                                        color = rgbColor(theme.textDim),
                                        fontSize = 13.5.sp,
                                    )
                                }
                            }
                        }

                        if (isWorking && !inlineVtOpen) {
                            item(key = "agent_live_activity") {
                                val lastLine = snap.liveTailLines.lastOrNull().orEmpty()
                                Column(
                                    modifier = Modifier
                                        .widthIn(max = 780.dp)
                                        .fillMaxWidth()
                                        .clip(RoundedCornerShape(11.dp))
                                        .background(rgbColor(theme.paneHeaderBg))
                                        .border(0.8.dp, rgbColor(theme.working).copy(alpha = 0.30f), RoundedCornerShape(11.dp))
                                        .padding(horizontal = 11.dp, vertical = 7.5.dp),
                                    verticalArrangement = Arrangement.spacedBy(5.dp),
                                ) {
                                    Row(
                                        verticalAlignment = Alignment.CenterVertically,
                                        horizontalArrangement = Arrangement.spacedBy(6.dp),
                                    ) {
                                        Row(
                                            verticalAlignment = Alignment.CenterVertically,
                                            horizontalArrangement = Arrangement.spacedBy(6.dp),
                                            modifier = Modifier
                                                .weight(1f)
                                                .clickable { liveActivityExpanded = !liveActivityExpanded },
                                        ) {
                                            CircularProgressIndicator(
                                                modifier = Modifier.size(11.dp),
                                                strokeWidth = 1.6.dp,
                                                color = rgbColor(theme.working),
                                            )
                                            Text(
                                                text = L10n.tr("chat.live_terminal_activity", lang),
                                                color = rgbColor(theme.working),
                                                fontSize = 11.5.sp,
                                                fontWeight = FontWeight.SemiBold,
                                                maxLines = 1,
                                            )
                                            if (!liveActivityExpanded && lastLine.isNotEmpty()) {
                                                Text(
                                                    text = lastLine,
                                                    color = rgbColor(theme.textDim),
                                                    fontFamily = FontFamily.Monospace,
                                                    fontSize = 10.5.sp,
                                                    maxLines = 1,
                                                    overflow = TextOverflow.Ellipsis,
                                                    modifier = Modifier.weight(1f),
                                                )
                                            } else {
                                                Spacer(Modifier.weight(1f))
                                            }
                                            Icon(
                                                imageVector = if (liveActivityExpanded) {
                                                    Icons.Rounded.KeyboardArrowDown
                                                } else {
                                                    Icons.AutoMirrored.Rounded.KeyboardArrowRight
                                                },
                                                contentDescription = null,
                                                tint = rgbColor(theme.textFaint),
                                                modifier = Modifier.size(15.dp),
                                            )
                                        }
                                        Box(
                                            modifier = Modifier
                                                .size(22.dp)
                                                .clip(CircleShape)
                                                .clickable { onSwitchToTerminal() },
                                            contentAlignment = Alignment.Center,
                                        ) {
                                            Icon(
                                                imageVector = Icons.Rounded.Terminal,
                                                contentDescription = null,
                                                tint = rgbColor(theme.textDim),
                                                modifier = Modifier.size(13.dp),
                                            )
                                        }
                                    }
                                    if (liveActivityExpanded && snap.liveTailLines.isNotEmpty()) {
                                        snap.liveTailLines.takeLast(5).forEach { line ->
                                            Text(
                                                text = line,
                                                color = rgbColor(theme.textDim),
                                                fontFamily = FontFamily.Monospace,
                                                fontSize = 11.sp,
                                                maxLines = 1,
                                                overflow = TextOverflow.Ellipsis,
                                            )
                                        }
                                    }
                                }
                            }
                        }
                        item(key = "agent_chat_bottom") {
                            Spacer(Modifier.height(1.dp))
                        }
                    }

                    if (didInitialScroll && !isNearBottom) {
                        Box(
                            modifier = Modifier
                                .align(Alignment.BottomCenter)
                                .widthIn(max = 780.dp)
                                .fillMaxWidth()
                                .padding(end = 14.dp, bottom = 12.dp),
                            contentAlignment = Alignment.BottomEnd,
                        ) {
                            Row(
                                horizontalArrangement = Arrangement.spacedBy(8.dp),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                Box(
                                    modifier = Modifier
                                        .size(36.dp)
                                        .shadow(6.dp, CircleShape)
                                        .clip(CircleShape)
                                        .background(
                                            if (followLatest) {
                                                rgbColor(theme.accent).copy(alpha = if (theme.dark) 0.24f else 0.16f)
                                            } else {
                                                rgbColor(theme.paneHeaderBg)
                                            },
                                        )
                                        .border(
                                            0.8.dp,
                                            if (followLatest) rgbColor(theme.accent).copy(alpha = 0.6f) else rgbColor(theme.border),
                                            CircleShape,
                                        )
                                        .clickable {
                                            followLatest = !followLatest
                                            userDisabledFollow = !followLatest
                                            if (followLatest) {
                                                pinnedToBottom = true
                                                val count = listState.layoutInfo.totalItemsCount
                                                if (count > 0) {
                                                    scope.launch { listState.animateScrollToItem(count - 1) }
                                                }
                                            }
                                        },
                                    contentAlignment = Alignment.Center,
                                ) {
                                    Icon(
                                        imageVector = Icons.Rounded.VerticalAlignBottom,
                                        contentDescription = L10n.tr("settings.chat_follow_latest", lang),
                                        tint = if (followLatest) rgbColor(theme.accent) else rgbColor(theme.textDim),
                                        modifier = Modifier.size(16.dp),
                                    )
                                }

                                Box(
                                    modifier = Modifier
                                        .size(36.dp)
                                        .shadow(6.dp, CircleShape)
                                        .clip(CircleShape)
                                        .background(rgbColor(theme.paneHeaderBg))
                                        .border(0.8.dp, rgbColor(theme.border), CircleShape)
                                        .clickable {
                                            if (defaultFollowLatest && !userDisabledFollow) {
                                                followLatest = true
                                            }
                                            pinnedToBottom = true
                                            val count = listState.layoutInfo.totalItemsCount
                                            if (count > 0) {
                                                scope.launch { listState.animateScrollToItem(count - 1) }
                                            }
                                        },
                                    contentAlignment = Alignment.Center,
                                ) {
                                    Icon(
                                        imageVector = Icons.Rounded.ArrowDownward,
                                        contentDescription = null,
                                        tint = rgbColor(theme.text),
                                        modifier = Modifier.size(16.dp),
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }

        val liveTasks = snapshot?.tasks.orEmpty()
        Box(
            modifier = Modifier.fillMaxWidth(),
            contentAlignment = Alignment.Center,
        ) {
        Column(
            modifier = Modifier
                .widthIn(max = 720.dp)
                .fillMaxWidth(),
        ) {
        if (inlineVtOpen) {
            AgentInlineVtCard(
                title = inlineVtCmdLabel ?: "Inline VT",
                lines = snapshot?.vtScreenLines ?: emptyList(),
                theme = theme,
                lang = lang,
                onSendKey = { sendQuickInput(it) },
                onOpenFullTerminal = onSwitchToTerminal,
                onClose = {
                    if (inlineVtCmdLabel != null) {
                        sendQuickInput("esc")
                    }
                    inlineVtOpen = false
                    inlineVtCmdLabel = null
                },
            )
        }

        if (liveTasks.isNotEmpty()) {
            val allDone = liveTasks.all { it.status == "done" || it.status == "skipped" }
            if (!(allDone && pendingPrompts.isNotEmpty())) {
                AgentTasksChecklistCard(
                    tasks = liveTasks,
                    expandedOverride = tasksExpandedOverride,
                    onToggleExpanded = { tasksExpandedOverride = it },
                    theme = theme,
                    lang = lang,
                )
            }
        }

        if (queuedMessages.isNotEmpty()) {
            AgentQueuedMessagesCard(
                items = queuedMessages,
                theme = theme,
                lang = lang,
                onEdit = { editQueuedMessage(it) },
                onSendNow = { sendQueuedMessageNow(it) },
                onRemove = { id -> viewModel.removeQueuedChatMessage(pane.hostId, pane.blockId, id) },
            )
        }

        val activeAtSpan = remember(draftText) { parseActiveAtMentionKt(draftText) }
        val curCwdForFiles = blockMeta?.rawPwd ?: blockMeta?.pwd
        LaunchedEffect(activeAtSpan != null, curCwdForFiles) {
            if (activeAtSpan != null && !workspaceFilesLoading &&
                (workspaceFiles.isEmpty() || workspaceFilesCwd != curCwdForFiles)
            ) {
                workspaceFilesLoading = true
                workspaceFilesCwd = curCwdForFiles
                RettyNativeBridge.listAgentFiles(pane.hostId, pane.blockId).onSuccess { list ->
                    if (list.isNotEmpty()) {
                        workspaceFiles = list
                        workspaceFilesCwd = curCwdForFiles
                    }
                }
                workspaceFilesLoading = false
            }
        }
        val atMatches = remember(activeAtSpan, workspaceFiles) {
            val span = activeAtSpan ?: return@remember emptyList()
            filterAtMentionsKt(workspaceFiles, span.second, 12)
        }
        if (atMatches.isNotEmpty() || (activeAtSpan != null && workspaceFilesLoading)) {
            LazyRow(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 12.dp, vertical = 3.dp),
                horizontalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                if (atMatches.isEmpty() && workspaceFilesLoading) {
                    item(key = "at-loading") {
                        Text(
                            text = if (lang.resolvedCode == "zh-Hans") "扫描工作区文件…" else "Scanning files…",
                            color = rgbColor(theme.textDim),
                            fontSize = 11.5.sp,
                            modifier = Modifier.padding(horizontal = 10.dp, vertical = 6.dp),
                        )
                    }
                } else {
                    items(atMatches, key = { it.path }) { item ->
                        Row(
                            modifier = Modifier
                                .clip(RoundedCornerShape(10.dp))
                                .background(rgbColor(theme.paneHeaderBg))
                                .border(0.7.dp, rgbColor(theme.border), RoundedCornerShape(10.dp))
                                .clickable {
                                    val span = activeAtSpan ?: return@clickable
                                    val prefix = draftText.substring(0, span.first)
                                    val token = if (item.path.any { it.isWhitespace() }) {
                                        "@\"${item.path}\" "
                                    } else {
                                        "@${item.path} "
                                    }
                                    draftText = prefix + token
                                }
                                .padding(horizontal = 9.dp, vertical = 6.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(5.dp),
                        ) {
                            Icon(
                                imageVector = Icons.Rounded.Description,
                                contentDescription = null,
                                tint = rgbColor(theme.accent),
                                modifier = Modifier.size(12.dp),
                            )
                            Text(
                                text = item.name,
                                color = rgbColor(theme.text),
                                fontFamily = FontFamily.Monospace,
                                fontSize = 11.5.sp,
                                fontWeight = FontWeight.Medium,
                                maxLines = 1,
                            )
                            if (item.parent.isNotEmpty()) {
                                Text(
                                    text = item.parent,
                                    color = rgbColor(theme.textFaint),
                                    fontFamily = FontFamily.Monospace,
                                    fontSize = 10.sp,
                                    maxLines = 1,
                                )
                            }
                        }
                    }
                }
            }
        }

        val activeAgentKey = snapshot?.agent ?: agentKindHint ?: "claude"
        val slashMatches = remember(draftText, activeAgentKey) {
            val t = draftText.trimStart()
            if (!t.startsWith("/") || t.contains('\n') || t.contains(' ')) {
                emptyList()
            } else {
                val q = t.lowercase()
                val all = AgentSlashCommand.builtIn(activeAgentKey)
                val prefix = all.filter { it.command.lowercase().startsWith(q) }
                val sub = if (q.length > 1) {
                    val needle = q.drop(1)
                    all.filter {
                        !it.command.lowercase().startsWith(q) &&
                            (it.command.lowercase().contains(needle) || it.description.lowercase().contains(needle))
                    }
                } else emptyList()
                (prefix + sub).take(10)
            }
        }
        if (slashMatches.isNotEmpty()) {
            LazyRow(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 12.dp, vertical = 3.dp),
                horizontalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                items(slashMatches, key = { it.command }) { cmd ->
                    Row(
                        modifier = Modifier
                            .clip(RoundedCornerShape(10.dp))
                            .background(rgbColor(theme.paneHeaderBg))
                            .border(0.7.dp, rgbColor(theme.border), RoundedCornerShape(10.dp))
                            .clickable {
                                if (cmd.takesArgs && !cmd.isInteractive) {
                                    draftText = "${cmd.command} "
                                } else {
                                    submitPrompt(cmd.command)
                                }
                            }
                            .padding(horizontal = 10.dp, vertical = 6.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(5.dp),
                    ) {
                        Text(
                            text = cmd.command,
                            color = rgbColor(theme.accent),
                            fontFamily = FontFamily.Monospace,
                            fontSize = 12.sp,
                            fontWeight = FontWeight.SemiBold,
                        )
                        Text(
                            text = cmd.description,
                            color = rgbColor(theme.textDim),
                            fontSize = 11.sp,
                            maxLines = 1,
                        )
                        if (cmd.isInteractive) {
                            Text(
                                text = "VT",
                                color = rgbColor(theme.textDim),
                                fontFamily = FontFamily.Monospace,
                                fontSize = 9.sp,
                                modifier = Modifier
                                    .clip(RoundedCornerShape(4.dp))
                                    .background(if (theme.dark) Color.White.copy(alpha = 0.10f) else Color.Black.copy(alpha = 0.07f))
                                    .padding(horizontal = 4.dp, vertical = 1.dp),
                            )
                        }
                    }
                }
            }
        }

        // Live upload progress banner above composer
        val activeUploadMsg = uploadStatusText ?: queueUploadStatus
        if (activeUploadMsg != null) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 12.dp, vertical = 3.dp)
                    .clip(RoundedCornerShape(10.dp))
                    .background(rgbColor(theme.accent).copy(alpha = if (theme.dark) 0.16f else 0.10f))
                    .border(0.7.dp, rgbColor(theme.accent).copy(alpha = 0.32f), RoundedCornerShape(10.dp))
                    .padding(horizontal = 11.dp, vertical = 6.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                CircularProgressIndicator(
                    modifier = Modifier.size(13.dp),
                    strokeWidth = 1.8.dp,
                    color = rgbColor(theme.accent),
                )
                Text(
                    text = activeUploadMsg,
                    color = rgbColor(theme.accent),
                    fontSize = 12.sp,
                    fontWeight = FontWeight.Medium,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }

        // 4. Taller 2-Row Composer Card (Centered max 720.dp on Tablet; full width on Phone)
        val trimmedDraft = draftText.trim()
        val canSend = (trimmedDraft.isNotEmpty() || pendingAttachments.isNotEmpty()) && !anySending
        val imeOpen = isActive && (composerFocused || (inlineVtOpen && WindowInsets.ime.getBottom(density) > 0))
        val composerShape = RoundedCornerShape(18.dp)
        val usageSummary = snapshot?.usage
        val isZh = lang.resolvedCode == "zh-Hans"
        val modelText = (usageSummary?.model ?: snapshot?.model)?.let { formatShortModelNameKt(it) }
        val thinkingText = usageSummary?.thinkingLevel
        val modeText = usageSummary?.modeLabel
        var effortMenuExpanded by remember { mutableStateOf(false) }

        fun openModelPicker() {
            focusManager.clearFocus()
            keyboardController?.hide()
            modelPickerOpen = true
            val needsFetch = modelCatalog == null ||
                modelCatalog?.agent != activeAgentKey ||
                modelCatalog?.models.isNullOrEmpty()
            if (needsFetch && !modelCatalogLoading) {
                loadModelCatalog(force = false)
            }
        }

        fun openInteractiveSlash(cmd: String) {
            inlineVtOpen = true
            inlineVtCmdLabel = cmd
            focusManager.clearFocus()
            keyboardController?.hide()
            burstUntilMs = System.currentTimeMillis() + 20_000L
            scope.launch {
                RettyNativeBridge.sendAgentChatPrompt(pane.hostId, pane.sessionId, pane.blockId, cmd)
            }
        }

        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 12.dp, vertical = 6.dp)
                .shadow(4.dp, composerShape)
                .clip(composerShape)
                .background(rgbColor(theme.paneHeaderBg))
                .border(0.8.dp, rgbColor(theme.border), composerShape)
                .padding(horizontal = 10.dp, vertical = 8.dp),
            verticalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            if (pendingAttachments.isNotEmpty()) {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 4.dp, vertical = 2.dp),
                    verticalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Box(
                            modifier = Modifier
                                .size(6.dp)
                                .clip(CircleShape)
                                .background(rgbColor(theme.online)),
                        )
                        Spacer(Modifier.width(6.dp))
                        Text(
                            text = if (lang.resolvedCode == "zh-Hans") {
                                "已附加 ${pendingAttachments.size} 个附件 · 发送时上传"
                            } else {
                                "${pendingAttachments.size} attached · uploads on send"
                            },
                            color = rgbColor(theme.textDim),
                            fontSize = 11.sp,
                            fontWeight = FontWeight.Medium,
                            modifier = Modifier.weight(1f),
                        )
                        Text(
                            text = if (lang.resolvedCode == "zh-Hans") "清空" else "Clear",
                            color = rgbColor(theme.textFaint),
                            fontSize = 11.sp,
                            fontWeight = FontWeight.Medium,
                            modifier = Modifier
                                .clip(RoundedCornerShape(4.dp))
                                .clickable { pendingAttachments.clear() }
                                .padding(horizontal = 4.dp, vertical = 1.dp),
                        )
                    }

                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .horizontalScroll(rememberScrollState()),
                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        pendingAttachments.forEach { att ->
                            if (att.isImage && att.thumbnail != null) {
                                Box(modifier = Modifier.size(64.dp)) {
                                    Box(
                                        modifier = Modifier
                                            .size(60.dp)
                                            .align(Alignment.BottomStart)
                                            .clip(RoundedCornerShape(10.dp))
                                            .border(0.7.dp, rgbColor(theme.border), RoundedCornerShape(10.dp)),
                                    ) {
                                        Image(
                                            bitmap = att.thumbnail.asImageBitmap(),
                                            contentDescription = att.name,
                                            contentScale = ContentScale.Crop,
                                            modifier = Modifier.fillMaxSize(),
                                        )
                                        Text(
                                            text = formatAttachmentSize(att.bytes.size),
                                            color = Color.White,
                                            fontFamily = FontFamily.Monospace,
                                            fontSize = 8.5.sp,
                                            fontWeight = FontWeight.SemiBold,
                                            modifier = Modifier
                                                .align(Alignment.BottomStart)
                                                .padding(3.dp)
                                                .clip(RoundedCornerShape(4.dp))
                                                .background(Color.Black.copy(alpha = 0.68f))
                                                .padding(horizontal = 4.dp, vertical = 1.dp),
                                        )
                                    }
                                    Box(
                                        modifier = Modifier
                                            .size(18.dp)
                                            .align(Alignment.TopEnd)
                                            .clip(CircleShape)
                                            .background(Color.Black.copy(alpha = 0.78f))
                                            .clickable { pendingAttachments.removeAll { it.id == att.id } },
                                        contentAlignment = Alignment.Center,
                                    ) {
                                        Icon(
                                            imageVector = Icons.Rounded.Close,
                                            contentDescription = null,
                                            tint = Color.White,
                                            modifier = Modifier.size(11.dp),
                                        )
                                    }
                                }
                            } else {
                                Row(
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(5.dp),
                                    modifier = Modifier
                                        .clip(RoundedCornerShape(9.dp))
                                        .background(rgbColor(theme.paneBg))
                                        .border(0.7.dp, rgbColor(theme.borderSubtle), RoundedCornerShape(9.dp))
                                        .padding(horizontal = 9.dp, vertical = 6.dp),
                                ) {
                                    Icon(
                                        imageVector = Icons.Rounded.AttachFile,
                                        contentDescription = null,
                                        tint = rgbColor(theme.textDim),
                                        modifier = Modifier.size(13.dp),
                                    )
                                    Text(
                                        text = att.name,
                                        color = rgbColor(theme.text),
                                        fontSize = 11.5.sp,
                                        fontWeight = FontWeight.Medium,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis,
                                        modifier = Modifier.widthIn(max = 140.dp),
                                    )
                                    Text(
                                        text = formatAttachmentSize(att.bytes.size),
                                        color = rgbColor(theme.textFaint),
                                        fontFamily = FontFamily.Monospace,
                                        fontSize = 9.5.sp,
                                    )
                                    Icon(
                                        imageVector = Icons.Rounded.Close,
                                        contentDescription = null,
                                        tint = rgbColor(theme.textFaint),
                                        modifier = Modifier
                                            .size(14.dp)
                                            .clickable { pendingAttachments.removeAll { it.id == att.id } },
                                    )
                                }
                            }
                        }
                    }
                }
            }

            // Top row inside composer card: full-width multiline input
            BasicTextField(
                value = draftText,
                onValueChange = { draftText = it },
                maxLines = 6,
                textStyle = TextStyle(
                    color = rgbColor(theme.text),
                    fontSize = 15.sp,
                    lineHeight = 20.sp,
                ),
                cursorBrush = SolidColor(rgbColor(theme.accent)),
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(min = 36.dp)
                    .padding(horizontal = 4.dp, vertical = 2.dp)
                    .onFocusChanged { composerFocused = it.isFocused },
                decorationBox = { inner ->
                    if (draftText.isEmpty()) {
                        Text(
                            text = L10n.fmt("chat.message_agent_placeholder", lang, activeAgentName),
                            color = rgbColor(theme.textFaint),
                            fontSize = 15.sp,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                    inner()
                },
            )

            // Bottom toolbar inside composer card:
            // Left: + (attach/session), Inline VT, Mode pill; Right: Model, Thinking, Keyboard hide, Send/Stop
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                Box {
                    Box(
                        modifier = Modifier
                            .size(30.dp)
                            .clip(CircleShape)
                            .background(if (theme.dark) Color.White.copy(alpha = 0.08f) else Color.Black.copy(alpha = 0.05f))
                            .clickable { attachMenuExpanded = true },
                        contentAlignment = Alignment.Center,
                    ) {
                        Icon(
                            imageVector = Icons.Rounded.Add,
                            contentDescription = null,
                            tint = rgbColor(theme.text),
                            modifier = Modifier.size(18.dp),
                        )
                    }
                    DropdownMenu(
                        expanded = attachMenuExpanded,
                        onDismissRequest = { attachMenuExpanded = false },
                        modifier = Modifier.background(rgbColor(theme.paneHeaderBg)),
                    ) {
                        DropdownMenuItem(
                            text = {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Icon(Icons.Rounded.ContentPaste, null, tint = rgbColor(theme.textDim), modifier = Modifier.size(17.dp))
                                    Spacer(Modifier.width(8.dp))
                                    Text(
                                        if (isZh) "粘贴剪贴板图片" else "Paste Clipboard Image",
                                        color = rgbColor(theme.text),
                                        fontSize = 13.5.sp,
                                    )
                                }
                            },
                            onClick = {
                                attachMenuExpanded = false
                                pasteClipboardImage()
                            },
                        )
                        DropdownMenuItem(
                            text = {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Icon(Icons.Rounded.Image, null, tint = rgbColor(theme.textDim), modifier = Modifier.size(17.dp))
                                    Spacer(Modifier.width(8.dp))
                                    Text(L10n.tr("chat.attach_photo", lang), color = rgbColor(theme.text), fontSize = 13.5.sp)
                                }
                            },
                            onClick = {
                                attachMenuExpanded = false
                                photoPickerLauncher.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))
                            },
                        )
                        DropdownMenuItem(
                            text = {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Icon(Icons.Rounded.Description, null, tint = rgbColor(theme.textDim), modifier = Modifier.size(17.dp))
                                    Spacer(Modifier.width(8.dp))
                                    Text(L10n.tr("chat.attach_file", lang), color = rgbColor(theme.text), fontSize = 13.5.sp)
                                }
                            },
                            onClick = {
                                attachMenuExpanded = false
                                filePickerLauncher.launch(arrayOf("*/*"))
                            },
                        )
                        HorizontalDivider(color = rgbColor(theme.borderSubtle))
                        DropdownMenuItem(
                            text = {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Icon(Icons.Rounded.SwapHoriz, null, tint = rgbColor(theme.textDim), modifier = Modifier.size(17.dp))
                                    Spacer(Modifier.width(8.dp))
                                    Text(
                                        if (isZh) "切换会话" else "Switch Session",
                                        color = rgbColor(theme.text),
                                        fontSize = 13.5.sp,
                                    )
                                }
                            },
                            onClick = {
                                attachMenuExpanded = false
                                sessionMenuExpanded = true
                                scope.launch {
                                    RettyNativeBridge.listAgentSessions(pane.hostId, pane.blockId, agentKindHint)
                                        .onSuccess { if (it.isNotEmpty()) availableSessions = it }
                                }
                            },
                        )
                        DropdownMenuItem(
                            text = {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Icon(Icons.Rounded.Refresh, null, tint = rgbColor(theme.textDim), modifier = Modifier.size(17.dp))
                                    Spacer(Modifier.width(8.dp))
                                    Text(L10n.tr("chat.reload_transcript", lang), color = rgbColor(theme.text), fontSize = 13.5.sp)
                                }
                            },
                            onClick = {
                                attachMenuExpanded = false
                                selectedSessionId = null
                                selectedSessionPath = null
                                selectedAgentKind = null
                                userSelectedSession = false
                                scope.launch { performRefresh(forceReload = true, initial = false) }
                            },
                        )
                    }

                    DropdownMenu(
                        expanded = sessionMenuExpanded,
                        onDismissRequest = { sessionMenuExpanded = false },
                        modifier = Modifier.background(rgbColor(theme.paneHeaderBg)),
                    ) {
                        if (availableSessions.isEmpty()) {
                            DropdownMenuItem(
                                text = { Text(L10n.tr("chat.no_other_sessions", lang), color = rgbColor(theme.textDim), fontSize = 13.sp) },
                                onClick = { sessionMenuExpanded = false },
                            )
                        } else {
                            availableSessions.forEach { cand ->
                                DropdownMenuItem(
                                    text = {
                                        Row(verticalAlignment = Alignment.CenterVertically) {
                                            Text(
                                                text = "${cand.agentDisplayName} · ${cand.title}",
                                                color = rgbColor(theme.text),
                                                fontSize = 13.sp,
                                                maxLines = 1,
                                                overflow = TextOverflow.Ellipsis,
                                                modifier = Modifier.weight(1f),
                                            )
                                            if (cand.path == selectedSessionPath) {
                                                Spacer(Modifier.width(8.dp))
                                                Icon(
                                                    imageVector = Icons.Rounded.Check,
                                                    contentDescription = null,
                                                    tint = rgbColor(theme.accent),
                                                    modifier = Modifier.size(15.dp),
                                                )
                                            }
                                        }
                                    },
                                    onClick = {
                                        sessionMenuExpanded = false
                                        selectedSessionId = cand.id
                                        selectedSessionPath = cand.path
                                        selectedAgentKind = cand.agent
                                        userSelectedSession = true
                                        didAutoExpandTurnId = null
                                        expandedTurnIds.clear()
                                        snapshot = null
                                        errorMessage = null
                                        scope.launch { performRefresh(forceReload = true, initial = true) }
                                    },
                                )
                            }
                        }
                    }
                }

                Box(
                    modifier = Modifier
                        .size(30.dp)
                        .clip(CircleShape)
                        .background(
                            if (inlineVtOpen) rgbColor(theme.accent).copy(alpha = if (theme.dark) 0.24f else 0.16f)
                            else if (theme.dark) Color.White.copy(alpha = 0.08f) else Color.Black.copy(alpha = 0.05f),
                        )
                        .clickable {
                            inlineVtOpen = !inlineVtOpen
                            if (inlineVtOpen) {
                                burstUntilMs = System.currentTimeMillis() + 20_000L
                            }
                        },
                    contentAlignment = Alignment.Center,
                ) {
                    Icon(
                        imageVector = Icons.Rounded.Terminal,
                        contentDescription = "Inline VT",
                        tint = if (inlineVtOpen) rgbColor(theme.accent) else rgbColor(theme.textDim),
                        modifier = Modifier.size(15.dp),
                    )
                }

                if (!modeText.isNullOrBlank()) {
                    Text(
                        text = modeText,
                        color = rgbColor(theme.blocked),
                        fontSize = 10.sp,
                        fontWeight = FontWeight.SemiBold,
                        maxLines = 1,
                        modifier = Modifier
                            .clip(RoundedCornerShape(6.dp))
                            .background(rgbColor(theme.blocked).copy(alpha = if (theme.dark) 0.22f else 0.14f))
                            .clickable {
                                burstUntilMs = System.currentTimeMillis() + 5_000L
                                sendQuickInput(if (activeAgentKey == "opencode") "tab" else "shift_tab")
                            }
                            .padding(horizontal = 6.dp, vertical = 3.dp),
                    )
                }

                Spacer(Modifier.weight(1f))

                // Model selector pill with leading circular ctx progress ring
                val modelCtxPct = usageSummary?.contextPercent
                Row(
                    modifier = Modifier
                        .widthIn(max = 152.dp)
                        .clip(RoundedCornerShape(6.dp))
                        .background(if (theme.dark) Color.White.copy(alpha = 0.06f) else Color.Black.copy(alpha = 0.05f)),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    if (modelCtxPct != null) {
                        val clampedPct = modelCtxPct.coerceIn(0, 100)
                        val ringColor = when {
                            clampedPct >= 90 -> rgbColor(theme.error)
                            clampedPct >= 70 -> rgbColor(theme.blocked)
                            else -> rgbColor(theme.online)
                        }
                        val trackColor = if (theme.dark) Color.White.copy(alpha = 0.16f) else Color.Black.copy(alpha = 0.12f)
                        Box(
                            modifier = Modifier
                                .clickable {
                                    val toks = usageSummary.contextTokens
                                    val win = usageSummary.contextWindow ?: 0L
                                    val detail = when {
                                        toks > 0L && win > 0L ->
                                            "ctx $clampedPct% (${formatCompactTokensKt(toks)} / ${formatCompactTokensKt(win)})"
                                        toks > 0L ->
                                            "ctx $clampedPct% (${formatCompactTokensKt(toks)})"
                                        else -> "ctx $clampedPct%"
                                    }
                                    onToast(detail)
                                }
                                .padding(start = 5.5.dp, end = 2.5.dp, top = 3.5.dp, bottom = 3.5.dp),
                            contentAlignment = Alignment.Center,
                        ) {
                            Canvas(modifier = Modifier.size(11.dp)) {
                                val strokePx = 1.6.dp.toPx()
                                drawCircle(
                                    color = trackColor,
                                    style = Stroke(width = strokePx),
                                )
                                drawArc(
                                    color = ringColor,
                                    startAngle = -90f,
                                    sweepAngle = 360f * (clampedPct.coerceAtLeast(2) / 100f),
                                    useCenter = false,
                                    style = Stroke(width = strokePx, cap = StrokeCap.Round),
                                )
                            }
                        }
                    }

                    Row(
                        modifier = Modifier
                            .clickable { openModelPicker() }
                            .padding(
                                start = if (modelCtxPct != null) 2.dp else 6.dp,
                                end = 6.dp,
                                top = 3.5.dp,
                                bottom = 3.5.dp,
                            ),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(2.dp),
                    ) {
                        Text(
                            text = modelText ?: if (isZh) "模型" else "Model",
                            color = rgbColor(theme.textDim),
                            fontSize = 10.5.sp,
                            fontWeight = FontWeight.Medium,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                            modifier = Modifier.weight(1f, fill = false),
                        )
                        Icon(
                            imageVector = Icons.Rounded.KeyboardArrowDown,
                            contentDescription = null,
                            tint = rgbColor(theme.textFaint),
                            modifier = Modifier.size(12.dp),
                        )
                    }
                }

                // Thinking / Effort pill
                Box {
                    Text(
                        text = "✦ ${thinkingText ?: if (isZh) "思考" else "Think"}",
                        color = if (thinkingText != null) rgbColor(theme.accent) else rgbColor(theme.textFaint),
                        fontSize = 10.sp,
                        fontWeight = FontWeight.Medium,
                        maxLines = 1,
                        modifier = Modifier
                            .clip(RoundedCornerShape(6.dp))
                            .background(
                                if (thinkingText != null) {
                                    rgbColor(theme.accent).copy(alpha = if (theme.dark) 0.18f else 0.12f)
                                } else if (theme.dark) {
                                    Color.White.copy(alpha = 0.06f)
                                } else {
                                    Color.Black.copy(alpha = 0.05f)
                                },
                            )
                            .clickable {
                                when (activeAgentKey) {
                                    "pi", "omp" -> {
                                        burstUntilMs = System.currentTimeMillis() + 5_000L
                                        sendQuickInput("shift_tab")
                                    }
                                    "agy", "claude", "hermes", "codex" -> {
                                        effortMenuExpanded = true
                                        if ((activeAgentKey == "agy" || activeAgentKey == "codex") &&
                                            modelCatalog == null && !modelCatalogLoading
                                        ) {
                                            loadModelCatalog(force = false)
                                        }
                                    }
                                    else -> openModelPicker()
                                }
                            }
                            .padding(horizontal = 6.dp, vertical = 3.5.dp),
                    )
                    val isHermes = activeAgentKey == "hermes"
                    val rawActiveModel = usageSummary?.model ?: snapshot?.model ?: ""
                    val effortVariants: List<AgentModelEffortVariant> = remember(modelCatalog, activeAgentKey, rawActiveModel) {
                        val cat = modelCatalog?.takeIf { it.agent == activeAgentKey }
                        val matched = cat?.models?.firstOrNull {
                            it.effortVariants.isNotEmpty() && androidModelMatchesActive(it, rawActiveModel)
                        }
                        when {
                            matched != null -> matched.effortVariants
                            !cat?.effortOptions.isNullOrEmpty() -> cat!!.effortOptions
                            activeAgentKey == "hermes" -> listOf(
                                AgentModelEffortVariant("Off", "none", null),
                                AgentModelEffortVariant("Low", "low", null),
                                AgentModelEffortVariant("Medium", "medium", null),
                                AgentModelEffortVariant("High", "high", null),
                                AgentModelEffortVariant("XHigh", "xhigh", null),
                                AgentModelEffortVariant("Max", "max", null),
                            )
                            activeAgentKey == "agy" -> listOf(
                                AgentModelEffortVariant("Low", "low", null),
                                AgentModelEffortVariant("Medium", "medium", null),
                                AgentModelEffortVariant("High", "high", null),
                                AgentModelEffortVariant("XHigh", "xhigh", null),
                            )
                            activeAgentKey == "codex" -> listOf(
                                AgentModelEffortVariant("Low", "low", null),
                                AgentModelEffortVariant("Medium", "medium", null),
                                AgentModelEffortVariant("High", "high", null),
                                AgentModelEffortVariant("XHigh", "xhigh", null),
                                AgentModelEffortVariant("Max", "max", null),
                            )
                            else -> listOf(
                                AgentModelEffortVariant("Low", "low", null),
                                AgentModelEffortVariant("Medium", "medium", null),
                                AgentModelEffortVariant("High", "high", null),
                                AgentModelEffortVariant("Max", "max", null),
                            )
                        }
                    }
                    DropdownMenu(
                        expanded = effortMenuExpanded,
                        onDismissRequest = { effortMenuExpanded = false },
                        modifier = Modifier.background(rgbColor(theme.paneHeaderBg)),
                    ) {
                        effortVariants.forEach { ev ->
                            val isCur = thinkingText != null && thinkingText.equals(ev.label, ignoreCase = true)
                            val lbl = androidLocalizedEffortLabel(ev.effort, ev.label, isZh)
                            DropdownMenuItem(
                                text = {
                                    Row(
                                        verticalAlignment = Alignment.CenterVertically,
                                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                                    ) {
                                        Text(
                                            lbl,
                                            color = if (isCur) rgbColor(theme.accent) else rgbColor(theme.text),
                                            fontSize = 13.sp,
                                            fontWeight = if (isCur) FontWeight.SemiBold else FontWeight.Normal,
                                            modifier = Modifier.weight(1f),
                                        )
                                        if (isCur) {
                                            Icon(
                                                imageVector = Icons.Rounded.Check,
                                                contentDescription = null,
                                                tint = rgbColor(theme.accent),
                                                modifier = Modifier.size(14.dp),
                                            )
                                        }
                                    }
                                },
                                onClick = {
                                    effortMenuExpanded = false
                                    if (ev.modelId != null) {
                                        switchModelGraphically(ev.modelId, null, null)
                                    } else {
                                        switchModelGraphically(null, null, ev.effort)
                                    }
                                },
                            )
                        }
                        HorizontalDivider(color = rgbColor(theme.borderSubtle))
                        if (activeAgentKey == "claude" || activeAgentKey == "agy") {
                            DropdownMenuItem(
                                text = {
                                    Text(
                                        if (isZh) "切换模式 (⇧Tab)" else "Cycle Mode (⇧Tab)",
                                        color = rgbColor(theme.textDim),
                                        fontSize = 12.5.sp,
                                    )
                                },
                                onClick = {
                                    effortMenuExpanded = false
                                    burstUntilMs = System.currentTimeMillis() + 5_000L
                                    sendQuickInput("shift_tab")
                                },
                            )
                        }
                        DropdownMenuItem(
                            text = {
                                Text(
                                    when {
                                        isHermes -> if (isZh) "在终端中打开 /reasoning…" else "Open /reasoning in terminal…"
                                        activeAgentKey == "codex" -> if (isZh) "在终端中打开 /model…" else "Open /model in terminal…"
                                        else -> if (isZh) "在终端中打开 /effort…" else "Open /effort in terminal…"
                                    },
                                    color = rgbColor(theme.textFaint),
                                    fontSize = 12.sp,
                                )
                            },
                            onClick = {
                                effortMenuExpanded = false
                                openInteractiveSlash(
                                    when {
                                        isHermes -> "/reasoning"
                                        activeAgentKey == "codex" -> "/model"
                                        else -> "/effort"
                                    },
                                )
                            },
                        )
                    }
                }

                if (imeOpen) {
                    Box(
                        modifier = Modifier
                            .size(30.dp)
                            .clip(CircleShape)
                            .background(if (theme.dark) Color.White.copy(alpha = 0.08f) else Color.Black.copy(alpha = 0.05f))
                            .clickable {
                                focusManager.clearFocus(force = true)
                                keyboardController?.hide()
                            },
                        contentAlignment = Alignment.Center,
                    ) {
                        Icon(
                            imageVector = Icons.Rounded.KeyboardHide,
                            contentDescription = null,
                            tint = rgbColor(theme.textDim),
                            modifier = Modifier.size(16.5.dp),
                        )
                    }
                }

                when {
                    canSend -> {
                        Box(
                            modifier = Modifier
                                .size(30.dp)
                                .clip(CircleShape)
                                .background(rgbColor(theme.accent))
                                .clickable { submitPrompt() },
                            contentAlignment = Alignment.Center,
                        ) {
                            Icon(
                                imageVector = Icons.Rounded.ArrowUpward,
                                contentDescription = null,
                                tint = Color.White,
                                modifier = Modifier.size(16.dp),
                            )
                        }
                    }
                    isWorking -> {
                        Box(
                            modifier = Modifier
                                .size(30.dp)
                                .clip(CircleShape)
                                .background(rgbColor(theme.error))
                                .clickable {
                                    scope.launch {
                                        RettyNativeBridge.interruptAgentChat(pane.hostId, pane.sessionId, pane.blockId)
                                        onToast(L10n.tr("chat.interrupt_sent", lang))
                                    }
                                },
                            contentAlignment = Alignment.Center,
                        ) {
                            Icon(
                                imageVector = Icons.Rounded.Stop,
                                contentDescription = L10n.tr("chat.stop_agent", lang),
                                tint = Color.White,
                                modifier = Modifier.size(14.dp),
                            )
                        }
                    }
                    else -> {
                        Box(
                            modifier = Modifier
                                .size(30.dp)
                                .clip(CircleShape)
                                .background(if (theme.dark) Color.White.copy(alpha = 0.07f) else Color.Black.copy(alpha = 0.05f)),
                            contentAlignment = Alignment.Center,
                        ) {
                            Icon(
                                imageVector = Icons.Rounded.ArrowUpward,
                                contentDescription = null,
                                tint = rgbColor(theme.textFaint),
                                modifier = Modifier.size(16.dp),
                            )
                        }
                    }
                }
            }
        }

        if (showUsageFooter) {
            val usageCmd = when (activeAgentKey) {
                "codex" -> "/status"
                "opencode" -> "/sessions"
                "omp", "pi" -> "/session"
                else -> "/usage"
            }
            AgentUsageFooterStrip(
                usage = usageSummary,
                agentKey = activeAgentKey,
                usageCmdHint = usageCmd,
                hasForegroundAgent = agentKindHint != null,
                isProbingUsage = isProbingUsage,
                theme = theme,
                onTapUsage = {
                    if (!isAgentBusy && !isProbingUsage && agentKindHint != null) {
                        scope.launch {
                            isProbingUsage = true
                            try {
                                RettyNativeBridge.probeAgentChatUsage(
                                    hostId = pane.hostId,
                                    sessionId = pane.sessionId,
                                    blockId = pane.blockId,
                                    agentKind = activeAgentKey.ifEmpty { agentKindHint },
                                    activeModel = usageSummary?.model ?: snapshot?.model,
                                    manual = true,
                                ).getOrNull()?.let { fresh ->
                                    snapshot?.let { cur ->
                                        val merged = cur.usage?.mergingQuota(fresh) ?: fresh
                                        snapshot = cur.copy(usage = merged)
                                        if (!merged.isEmpty) {
                                            TerminalAgentUsageCache.set(pane.hostId, pane.blockId, merged)
                                        }
                                    }
                                }
                                performRefresh(forceReload = true, initial = false)
                            } finally {
                                isProbingUsage = false
                            }
                        }
                    }
                },
            )
        }
        }
        }
    }

    // Step Group Inspector Bottom Sheet (with Colored Diffs & Copy)
    val groupToInspect = inspectedGroup
    if (groupToInspect != null) {
        val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
        ModalBottomSheet(
            onDismissRequest = { inspectedGroup = null },
            sheetState = sheetState,
            containerColor = rgbColor(theme.paneBg),
        ) {
            StepGroupInspectorContent(
                group = groupToInspect,
                theme = theme,
                lang = lang,
                onCopy = { copyToClipboard(it) },
                onClose = { inspectedGroup = null },
            )
        }
    }

    // Graphical Model Picker Bottom Sheet
    if (modelPickerOpen) {
        val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
        val rawActiveModel = snapshot?.usage?.model
            ?: snapshot?.model
            ?: modelCatalog?.currentModel
            ?: ""
        val rawActiveEffort = snapshot?.usage?.thinkingLevel ?: ""
        val sheetModelCmd = if (sheetAgentKey == "opencode") "/models" else "/model"
        ModalBottomSheet(
            onDismissRequest = { modelPickerOpen = false },
            sheetState = sheetState,
            containerColor = rgbColor(theme.paneBg),
        ) {
            ModelPickerBottomSheetContent(
                catalog = modelCatalog,
                isLoading = modelCatalogLoading,
                errorMessage = modelCatalogError,
                activeAgentKey = sheetAgentKey,
                activeModelRaw = rawActiveModel,
                activeEffortRaw = rawActiveEffort,
                theme = theme,
                lang = lang,
                onSelect = { mid, mlbl, eff -> switchModelGraphically(mid, mlbl, eff) },
                onRefresh = { loadModelCatalog(force = true) },
                onOpenTerminalPicker = {
                    modelPickerOpen = false
                    inlineVtOpen = true
                    inlineVtCmdLabel = sheetModelCmd
                    burstUntilMs = System.currentTimeMillis() + 20_000L
                    scope.launch {
                        RettyNativeBridge.sendAgentChatPrompt(pane.hostId, pane.sessionId, pane.blockId, sheetModelCmd)
                    }
                },
                onClose = { modelPickerOpen = false },
            )
        }
    }
}

@Composable
private fun QuickActionPill(
    title: String,
    icon: ImageVector?,
    tint: Color,
    filled: Boolean,
    dark: Boolean,
    onClick: () -> Unit,
) {
    Row(
        modifier = Modifier
            .clip(CircleShape)
            .background(if (filled) tint else tint.copy(alpha = if (dark) 0.16f else 0.12f))
            .clickable(onClick = onClick)
            .padding(horizontal = 10.dp, vertical = 5.5.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(4.dp),
    ) {
        if (icon != null) {
            Icon(
                imageVector = icon,
                contentDescription = null,
                tint = if (filled) Color.White else tint,
                modifier = Modifier.size(13.dp),
            )
        }
        Text(
            text = title,
            color = if (filled) Color.White else tint,
            fontSize = 12.sp,
            fontWeight = FontWeight.SemiBold,
        )
    }
}

@Composable
private fun AgentTurnItem(
    turn: AgentTurn,
    agentGlyph: String,
    theme: ThemePalette,
    lang: AppLanguage,
    isTimelineExpanded: Boolean,
    thumbBitmaps: Map<String, Bitmap>,
    onToggleTimeline: () -> Unit,
    onInspectGroup: (TimelineBlock.StepGroup) -> Unit,
    onNeedThumb: (AgentImageRef) -> Unit,
    onTapImage: (AgentImageRef) -> Unit,
    onCopy: (String) -> Unit,
) {
    Column(
        verticalArrangement = Arrangement.spacedBy(11.dp),
        modifier = Modifier
            .widthIn(max = 780.dp)
            .fillMaxWidth(),
    ) {
        // 1. User message bubble + images
        if (turn.userText.isNotEmpty() || turn.userImages.isNotEmpty()) {
            Column(
                horizontalAlignment = Alignment.End,
                verticalArrangement = Arrangement.spacedBy(6.dp),
                modifier = Modifier.fillMaxWidth(),
            ) {
                if (turn.userImages.isNotEmpty()) {
                    ImageThumbnailCarousel(
                        images = turn.userImages,
                        thumbBitmaps = thumbBitmaps,
                        theme = theme,
                        onNeedThumb = onNeedThumb,
                        onTapImage = onTapImage,
                    )
                }
                if (turn.userText.isNotEmpty()) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(start = 42.dp),
                        horizontalArrangement = Arrangement.End,
                    ) {
                        SelectionContainer {
                            Text(
                                text = turn.userText,
                                color = rgbColor(theme.text),
                                fontSize = 15.sp,
                                modifier = Modifier
                                    .clip(RoundedCornerShape(18.dp))
                                    .background(if (theme.dark) Color.White.copy(alpha = 0.09f) else Color.Black.copy(alpha = 0.055f))
                                    .padding(horizontal = 14.dp, vertical = 10.dp),
                            )
                        }
                    }
                }
            }
        }

        // 2. Collapsible Work Summary Header + Connected Vertical Timeline Rail
        val summary = turn.workSummary
        if (summary != null) {
            Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(8.dp))
                        .clickable { onToggleTimeline() }
                        .padding(vertical = 2.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    ProgramGlyphCard(
                        glyph = agentGlyph,
                        theme = theme,
                        size = 18.dp,
                        statusColor = if (turn.inProgress) rgbColor(theme.working) else null,
                        ringColor = rgbColor(theme.paneBg),
                    )
                    Text(
                        text = summary.headline,
                        color = rgbColor(theme.textDim),
                        fontSize = 13.5.sp,
                        fontWeight = FontWeight.Medium,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f, fill = false),
                    )
                    Icon(
                        imageVector = if (isTimelineExpanded) {
                            Icons.Rounded.KeyboardArrowDown
                        } else {
                            Icons.AutoMirrored.Rounded.KeyboardArrowRight
                        },
                        contentDescription = null,
                        tint = rgbColor(theme.textFaint),
                        modifier = Modifier.size(17.dp),
                    )
                }

                if (isTimelineExpanded && turn.timeline.isNotEmpty()) {
                    Column {
                        turn.timeline.forEachIndexed { idx, block ->
                            val isLast = idx == turn.timeline.lastIndex
                            TimelineRowItem(
                                block = block,
                                showConnectorBelow = !isLast,
                                theme = theme,
                                thumbBitmaps = thumbBitmaps,
                                onInspectGroup = onInspectGroup,
                                onNeedThumb = onNeedThumb,
                                onTapImage = onTapImage,
                            )
                        }
                    }
                }
            }
        } else if (turn.inProgress) {
            Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                CircularProgressIndicator(
                    modifier = Modifier.size(14.dp),
                    strokeWidth = 2.dp,
                    color = rgbColor(theme.accent),
                )
                Text(
                    text = L10n.tr("chat.thinking", lang),
                    color = rgbColor(theme.textDim),
                    fontSize = 13.5.sp,
                )
            }
        }

        // 3. Final Assistant Markdown Reply + Copy Action
        val reply = turn.finalResponse
        if (!reply.isNullOrBlank()) {
            val linkedImages = remember(reply) {
                val inlineSet = extractStandaloneImagePaths(reply)
                extractMarkdownImageRefs(reply).filterNot { it.path in inlineSet }
            }
            Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                AgentMarkdownView(
                    markdown = reply,
                    theme = theme,
                    lang = lang,
                    onCopy = onCopy,
                    thumbBitmaps = thumbBitmaps,
                    onNeedThumb = onNeedThumb,
                    onOpenImagePath = { path ->
                        val fn = path.substringAfterLast('/').substringAfterLast('\\').ifBlank { "image" }
                        onTapImage(AgentImageRef(path = path, filename = fn, mimeType = null))
                    },
                )
                if (linkedImages.isNotEmpty()) {
                    ReplyImageGallery(
                        images = linkedImages,
                        thumbBitmaps = thumbBitmaps,
                        theme = theme,
                        onNeedThumb = onNeedThumb,
                        onTapImage = onTapImage,
                    )
                }
                Row(
                    modifier = Modifier
                        .clip(RoundedCornerShape(6.dp))
                        .clickable { onCopy(reply) }
                        .padding(vertical = 3.dp, horizontal = 2.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(4.dp),
                ) {
                    Icon(
                        imageVector = Icons.Rounded.ContentCopy,
                        contentDescription = null,
                        tint = rgbColor(theme.textFaint),
                        modifier = Modifier.size(13.dp),
                    )
                    Text(
                        text = L10n.tr("common.copy", lang),
                        color = rgbColor(theme.textFaint),
                        fontSize = 11.5.sp,
                        fontWeight = FontWeight.Medium,
                    )
                }
            }
        }
    }
}

@Composable
private fun TimelineRowItem(
    block: TimelineBlock,
    showConnectorBelow: Boolean,
    theme: ThemePalette,
    thumbBitmaps: Map<String, Bitmap>,
    onInspectGroup: (TimelineBlock.StepGroup) -> Unit,
    onNeedThumb: (AgentImageRef) -> Unit,
    onTapImage: (AgentImageRef) -> Unit,
) {
    when (block) {
        is TimelineBlock.StepGroup -> {
            Column {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(IntrinsicSize.Min)
                        .clickable { onInspectGroup(block) },
                ) {
                    Column(
                        horizontalAlignment = Alignment.CenterHorizontally,
                        modifier = Modifier.width(22.dp).fillMaxHeight(),
                    ) {
                        Icon(
                            imageVector = stepIcon(block.iconKind),
                            contentDescription = null,
                            tint = rgbColor(theme.textDim),
                            modifier = Modifier.size(15.dp).padding(top = 2.dp),
                        )
                        if (showConnectorBelow || block.images.isNotEmpty()) {
                            Box(
                                modifier = Modifier
                                    .width(1.dp)
                                    .weight(1f)
                                    .padding(top = 3.dp)
                                    .background(rgbColor(theme.border)),
                            )
                        }
                    }
                    Spacer(Modifier.width(10.dp))
                    Row(
                        modifier = Modifier
                            .weight(1f)
                            .padding(bottom = if (block.images.isEmpty()) 14.dp else 8.dp),
                        verticalAlignment = Alignment.Top,
                    ) {
                        Text(
                            text = block.summary,
                            color = rgbColor(theme.textDim),
                            fontSize = 14.sp,
                            modifier = Modifier.weight(1f),
                        )
                        val dur = block.durationSecs
                        if (dur != null && dur > 0L) {
                            Spacer(Modifier.width(8.dp))
                            Text(
                                text = formatDurationShort(dur),
                                color = rgbColor(theme.textFaint),
                                fontSize = 12.5.sp,
                            )
                        }
                        Icon(
                            imageVector = Icons.AutoMirrored.Rounded.KeyboardArrowRight,
                            contentDescription = null,
                            tint = rgbColor(theme.textFaint),
                            modifier = Modifier.size(17.dp),
                        )
                    }
                }

                if (block.images.isNotEmpty()) {
                    Box(modifier = Modifier.padding(start = 32.dp, bottom = 14.dp)) {
                        ImageThumbnailCarousel(
                            images = block.images,
                            thumbBitmaps = thumbBitmaps,
                            theme = theme,
                            onNeedThumb = onNeedThumb,
                            onTapImage = onTapImage,
                        )
                    }
                }
            }
        }
        is TimelineBlock.AgentNote -> {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(IntrinsicSize.Min),
            ) {
                Column(
                    horizontalAlignment = Alignment.CenterHorizontally,
                    modifier = Modifier.width(22.dp).fillMaxHeight(),
                ) {
                    Icon(
                        imageVector = if (block.isThinking) Icons.Rounded.AutoAwesome else Icons.AutoMirrored.Rounded.Notes,
                        contentDescription = null,
                        tint = rgbColor(theme.textFaint),
                        modifier = Modifier.size(14.dp).padding(top = 3.dp),
                    )
                    if (showConnectorBelow) {
                        Box(
                            modifier = Modifier
                                .width(1.dp)
                                .weight(1f)
                                .padding(top = 3.dp)
                                .background(rgbColor(theme.border)),
                        )
                    }
                }
                Spacer(Modifier.width(10.dp))
                SelectionContainer {
                    Text(
                        text = block.text,
                        color = rgbColor(if (block.isThinking) theme.textDim else theme.text),
                        fontSize = if (block.isThinking) 13.5.sp else 14.5.sp,
                        fontStyle = if (block.isThinking) FontStyle.Italic else FontStyle.Normal,
                        lineHeight = 20.sp,
                        modifier = Modifier
                            .weight(1f)
                            .padding(bottom = 14.dp),
                    )
                }
            }
        }
    }
}

@Composable
private fun ImageThumbnailCarousel(
    images: List<AgentImageRef>,
    thumbBitmaps: Map<String, Bitmap>,
    theme: ThemePalette,
    onNeedThumb: (AgentImageRef) -> Unit,
    onTapImage: (AgentImageRef) -> Unit,
) {
    LazyRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
        items(images, key = { it.path }) { img ->
            LaunchedEffect(img.path) { onNeedThumb(img) }
            val bmp = thumbBitmaps[img.path]
            Box(
                modifier = Modifier
                    .size(width = 66.dp, height = 92.dp)
                    .clip(RoundedCornerShape(10.dp))
                    .background(rgbColor(theme.paneHeaderBg))
                    .border(0.8.dp, rgbColor(theme.borderSubtle), RoundedCornerShape(10.dp))
                    .clickable { onTapImage(img) },
                contentAlignment = Alignment.Center,
            ) {
                if (bmp != null) {
                    Image(
                        bitmap = bmp.asImageBitmap(),
                        contentDescription = img.filename,
                        contentScale = ContentScale.Crop,
                        modifier = Modifier.fillMaxSize(),
                    )
                } else {
                    Column(
                        horizontalAlignment = Alignment.CenterHorizontally,
                        modifier = Modifier.padding(4.dp),
                    ) {
                        Icon(
                            imageVector = Icons.Rounded.Image,
                            contentDescription = null,
                            tint = rgbColor(theme.textFaint),
                            modifier = Modifier.size(18.dp),
                        )
                        Text(
                            text = img.filename,
                            color = rgbColor(theme.textFaint),
                            fontSize = 8.5.sp,
                            maxLines = 2,
                            overflow = TextOverflow.Ellipsis,
                            textAlign = TextAlign.Center,
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun StepGroupInspectorContent(
    group: TimelineBlock.StepGroup,
    theme: ThemePalette,
    lang: AppLanguage,
    onCopy: (String) -> Unit,
    onClose: () -> Unit,
) {
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(max = 580.dp)
            .padding(horizontal = 16.dp)
            .padding(bottom = 20.dp),
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(bottom = 12.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                text = group.summary,
                color = rgbColor(theme.text),
                fontSize = 15.5.sp,
                fontWeight = FontWeight.SemiBold,
                modifier = Modifier.weight(1f),
            )
            Text(
                text = L10n.tr("common.done", lang),
                color = rgbColor(theme.accent),
                fontSize = 14.sp,
                fontWeight = FontWeight.SemiBold,
                modifier = Modifier
                    .clip(RoundedCornerShape(8.dp))
                    .clickable { onClose() }
                    .padding(horizontal = 8.dp, vertical = 4.dp),
            )
        }

        LazyColumn(verticalArrangement = Arrangement.spacedBy(12.dp)) {
            items(group.toolCalls, key = { it.id }) { tc ->
                ToolCallCard(tc = tc, theme = theme, onCopy = onCopy)
            }
        }
    }
}

@Composable
private fun ToolCallCard(
    tc: AgentToolCall,
    theme: ThemePalette,
    onCopy: (String) -> Unit,
) {
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(14.dp))
            .background(rgbColor(theme.paneHeaderBg))
            .border(0.8.dp, rgbColor(theme.borderSubtle), RoundedCornerShape(14.dp))
            .padding(12.dp),
        verticalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        Row(verticalAlignment = Alignment.CenterVertically, horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            Icon(
                imageVector = toolIcon(tc.category),
                contentDescription = null,
                tint = rgbColor(if (tc.isError) theme.error else theme.accent),
                modifier = Modifier.size(15.dp),
            )
            Text(
                text = tc.title,
                color = rgbColor(theme.text),
                fontSize = 14.sp,
                fontWeight = FontWeight.SemiBold,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f),
            )
            val dur = tc.durationSecs
            if (dur != null && dur > 0L) {
                Text(formatDurationShort(dur), color = rgbColor(theme.textFaint), fontSize = 12.sp)
            }
            if (tc.isError) {
                Text(
                    text = "ERR",
                    color = Color.White,
                    fontSize = 10.sp,
                    fontWeight = FontWeight.Bold,
                    modifier = Modifier
                        .clip(CircleShape)
                        .background(rgbColor(theme.error))
                        .padding(horizontal = 5.dp, vertical = 2.dp),
                )
            }
        }

        if (tc.inputPreview.isNotEmpty()) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(10.dp))
                    .background(rgbColor(theme.paneBg))
                    .padding(10.dp),
                verticalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(tc.name, color = rgbColor(theme.textFaint), fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
                    Spacer(Modifier.weight(1f))
                    Icon(
                        imageVector = Icons.Rounded.ContentCopy,
                        contentDescription = null,
                        tint = rgbColor(theme.textDim),
                        modifier = Modifier
                            .size(14.dp)
                            .clickable { onCopy(tc.inputPreview) },
                    )
                }
                Box(modifier = Modifier.horizontalScroll(rememberScrollState())) {
                    SelectionContainer {
                        Text(
                            text = tc.inputPreview,
                            color = rgbColor(theme.text),
                            fontFamily = FontFamily.Monospace,
                            fontSize = 12.sp,
                        )
                    }
                }
            }
        }

        val diff = tc.diffPreview
        if (!diff.isNullOrBlank()) {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(10.dp))
                    .background(rgbColor(theme.paneBg))
                    .padding(10.dp),
                verticalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text("Diff", color = rgbColor(theme.textFaint), fontSize = 11.sp, fontWeight = FontWeight.SemiBold)
                    Spacer(Modifier.weight(1f))
                    Icon(
                        imageVector = Icons.Rounded.ContentCopy,
                        contentDescription = null,
                        tint = rgbColor(theme.textDim),
                        modifier = Modifier
                            .size(14.dp)
                            .clickable { onCopy(diff) },
                    )
                }
                Box(modifier = Modifier.horizontalScroll(rememberScrollState())) {
                    Column(verticalArrangement = Arrangement.spacedBy(1.dp)) {
                        diff.lines().forEach { line ->
                            val isAdd = line.startsWith("+") && !line.startsWith("+++")
                            val isDel = line.startsWith("-") && !line.startsWith("---")
                            val isHunk = line.startsWith("@@")
                            val fg = when {
                                isAdd -> rgbColor(theme.online)
                                isDel -> rgbColor(theme.error)
                                isHunk -> rgbColor(theme.accent)
                                else -> rgbColor(theme.textDim)
                            }
                            val bg = when {
                                isAdd -> rgbColor(theme.online).copy(alpha = if (theme.dark) 0.14f else 0.10f)
                                isDel -> rgbColor(theme.error).copy(alpha = if (theme.dark) 0.14f else 0.10f)
                                else -> Color.Transparent
                            }
                            Text(
                                text = line.ifEmpty { " " },
                                color = fg,
                                fontFamily = FontFamily.Monospace,
                                fontSize = 11.5.sp,
                                modifier = Modifier
                                    .background(bg)
                                    .padding(horizontal = 4.dp, vertical = 1.dp),
                            )
                        }
                    }
                }
            }
        }

        val out = tc.outputPreview
        if (!out.isNullOrBlank()) {
            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(max = 180.dp)
                    .clip(RoundedCornerShape(10.dp))
                    .background(if (theme.dark) Color.White.copy(alpha = 0.035f) else Color.Black.copy(alpha = 0.03f))
                    .horizontalScroll(rememberScrollState())
                    .padding(10.dp),
            ) {
                SelectionContainer {
                    Text(
                        text = out,
                        color = rgbColor(if (tc.isError) theme.error else theme.textDim),
                        fontFamily = FontFamily.Monospace,
                        fontSize = 11.5.sp,
                    )
                }
            }
        }
    }
}

// MARK: - Native Compose Markdown Renderer (Headings, Lists, Blockquotes, GFM Tables, Code Blocks)

private enum class MdAlign { LEADING, CENTER, TRAILING }

private data class MdTableData(
    val headers: List<String>,
    val alignments: List<MdAlign>,
    val rows: List<List<String>>,
)

private sealed class MdBlock {
    data class Heading(val level: Int, val text: String) : MdBlock()
    data class Paragraph(val text: String) : MdBlock()
    data class Bullet(val marker: String, val text: String) : MdBlock()
    data class Quote(val text: String) : MdBlock()
    data object Divider : MdBlock()
    data class Table(val data: MdTableData) : MdBlock()
    data class Code(val language: String, val content: String) : MdBlock()
    data class Image(val alt: String, val target: String) : MdBlock()
}

private val RASTER_IMAGE_EXTS = setOf(
    "png", "jpg", "jpeg", "webp", "gif", "bmp", "tiff", "tif", "heic", "heif", "avif"
)

private fun isRasterImagePath(raw: String): Boolean {
    val trimmed = raw.trim().removePrefix("<").removeSuffix(">")
    if (trimmed.isEmpty() || hasEllipsisPathSegment(trimmed)) return false
    val clean = trimmed.substringBefore('#').substringBefore('?')
    val filename = clean.substringAfterLast('/').substringAfterLast('\\')
    val dotIdx = filename.lastIndexOf('.')
    if (dotIdx <= 0) return false
    val stem = filename.substring(0, dotIdx)
    if (stem.all { it == '.' || it == '…' }) return false
    val ext = filename.substring(dotIdx + 1).lowercase()
    return ext in RASTER_IMAGE_EXTS
}

private fun decodeFileUriPath(raw: String): String {
    extractHttpUrl(raw)?.let { return it }
    var s = raw.trim()
    if (s.startsWith("<") && s.endsWith(">") && s.length >= 2) {
        s = s.substring(1, s.length - 1)
    }
    if (s.startsWith("file://", ignoreCase = true)) {
        var rest = s.substring(7)
        if (rest.startsWith("localhost/", ignoreCase = true)) {
            rest = rest.substring(9)
        }
        val decoded = runCatching { Uri.decode(rest) }.getOrDefault(rest)
        if (decoded.length >= 3 && decoded[0] == '/' && decoded[1].isLetter() && decoded[2] == ':') {
            return decoded.substring(1)
        }
        return decoded
    }
    return s
}

private fun parseMdLinkTarget(text: String, openParenIdx: Int): Pair<String, Int>? {
    var i = openParenIdx + 1
    var depth = 1
    while (i < text.length) {
        val ch = text[i]
        if (ch == '\\' && i + 1 < text.length) {
            i += 2
            continue
        }
        if (ch == '(') {
            depth++
        } else if (ch == ')') {
            depth--
            if (depth == 0) {
                val inner = text.substring(openParenIdx + 1, i).trim()
                val target = when {
                    inner.startsWith("<") && inner.contains(">") -> inner.substring(1, inner.indexOf('>'))
                    else -> {
                        val q = inner.indexOfFirst { it == '"' || it == '\'' }
                        if (q >= 0) inner.substring(0, q).trim() else inner
                    }
                }
                return if (target.isNotEmpty()) Pair(target, i) else null
            }
        }
        i++
    }
    return null
}

private fun parseStandaloneMarkdownImage(line: String): Pair<String, String>? {
    val t = line.trim()
    if (!t.startsWith("![")) return null
    val closeBracket = t.indexOf(']', 2)
    if (closeBracket < 2 || closeBracket + 1 >= t.length || t[closeBracket + 1] != '(') return null
    val (target, closeParen) = parseMdLinkTarget(t, closeBracket + 1) ?: return null
    if (closeParen + 1 != t.length) return null
    val lower = target.lowercase()
    if (!isRasterImagePath(target) && !lower.startsWith("http://") && !lower.startsWith("https://")) {
        return null
    }
    return Pair(t.substring(2, closeBracket).trim(), target)
}

private fun extractStandaloneImagePaths(markdown: String): Set<String> {
    val out = mutableSetOf<String>()
    var inCode = false
    for (line in markdown.lines()) {
        val trimmed = line.trim()
        if (trimmed.startsWith("```")) {
            inCode = !inCode
            continue
        }
        if (inCode) continue
        parseStandaloneMarkdownImage(trimmed)?.let { (_, target) ->
            out.add(decodeFileUriPath(target))
        }
    }
    return out
}

private fun extractMarkdownImageRefs(markdown: String): List<AgentImageRef> {
    val refs = mutableListOf<AgentImageRef>()
    val seen = mutableSetOf<String>()
    var inCode = false
    for (line in markdown.lines()) {
        val trimmed = line.trim()
        if (trimmed.startsWith("```")) {
            inCode = !inCode
            continue
        }
        if (inCode) continue
        var i = 0
        while (i < line.length) {
            if (line[i] == '[') {
                val closeBracket = line.indexOf(']', i + 1)
                if (closeBracket > i && closeBracket + 1 < line.length && line[closeBracket + 1] == '(') {
                    val parsed = parseMdLinkTarget(line, closeBracket + 1)
                    if (parsed != null) {
                        val (target, closeParen) = parsed
                        val decoded = decodeFileUriPath(target)
                        if (isRasterImagePath(decoded) && seen.add(decoded)) {
                            val label = line.substring(i + 1, closeBracket).trim()
                            val fn = decoded.substringAfterLast('/').substringAfterLast('\\')
                                .ifBlank { label.ifBlank { "image" } }
                            refs.add(AgentImageRef(path = decoded, filename = fn, mimeType = null))
                        }
                        i = closeParen + 1
                        continue
                    }
                }
            }
            i++
        }
    }
    return refs
}

@Composable
private fun ReplyImageGallery(
    images: List<AgentImageRef>,
    thumbBitmaps: Map<String, Bitmap>,
    theme: ThemePalette,
    onNeedThumb: (AgentImageRef) -> Unit,
    onTapImage: (AgentImageRef) -> Unit,
) {
    LazyRow(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
        items(images, key = { it.path }) { img ->
            LaunchedEffect(img.path) { onNeedThumb(img) }
            val bmp = thumbBitmaps[img.path]
            Column(
                modifier = Modifier
                    .width(210.dp)
                    .clip(RoundedCornerShape(11.dp))
                    .background(rgbColor(theme.paneHeaderBg))
                    .border(0.8.dp, rgbColor(theme.borderSubtle), RoundedCornerShape(11.dp))
                    .clickable { onTapImage(img) },
            ) {
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(112.dp)
                        .background(rgbColor(theme.paneHeaderBg)),
                    contentAlignment = Alignment.Center,
                ) {
                    if (bmp != null) {
                        Image(
                            bitmap = bmp.asImageBitmap(),
                            contentDescription = img.filename,
                            contentScale = ContentScale.Crop,
                            modifier = Modifier.fillMaxSize(),
                        )
                    } else {
                        Column(
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.spacedBy(6.dp),
                        ) {
                            CircularProgressIndicator(
                                modifier = Modifier.size(16.dp),
                                strokeWidth = 1.8.dp,
                                color = rgbColor(theme.accent),
                            )
                            Icon(
                                imageVector = Icons.Rounded.Image,
                                contentDescription = null,
                                tint = rgbColor(theme.textFaint),
                                modifier = Modifier.size(16.dp),
                            )
                        }
                    }
                }
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 8.dp, vertical = 6.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(5.dp),
                ) {
                    Icon(
                        imageVector = Icons.Rounded.Image,
                        contentDescription = null,
                        tint = rgbColor(theme.textFaint),
                        modifier = Modifier.size(12.dp),
                    )
                    Text(
                        text = img.filename,
                        color = rgbColor(theme.textDim),
                        fontSize = 11.sp,
                        fontWeight = FontWeight.Medium,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                }
            }
        }
    }
}

@Composable
private fun LinkableMarkdownText(
    text: AnnotatedString,
    color: Color,
    fontSize: androidx.compose.ui.unit.TextUnit,
    lineHeight: androidx.compose.ui.unit.TextUnit = androidx.compose.ui.unit.TextUnit.Unspecified,
    fontWeight: FontWeight? = null,
    textAlign: TextAlign? = null,
    modifier: Modifier = Modifier,
    onOpenUrl: (String) -> Unit,
) {
    var layoutResult by remember(text) { mutableStateOf<TextLayoutResult?>(null) }
    val hasLinks = remember(text) { text.getStringAnnotations("URL", 0, text.length).isNotEmpty() }
    val tapMod = if (hasLinks) {
        Modifier.pointerInput(text, onOpenUrl) {
            detectTapGestures { pos ->
                layoutResult?.let { layout ->
                    val offset = layout.getOffsetForPosition(pos)
                    text.getStringAnnotations(tag = "URL", start = offset, end = offset)
                        .firstOrNull()
                        ?.let { onOpenUrl(it.item) }
                }
            }
        }
    } else {
        Modifier
    }
    Text(
        text = text,
        color = color,
        fontSize = fontSize,
        lineHeight = lineHeight,
        fontWeight = fontWeight,
        textAlign = textAlign,
        onTextLayout = { layoutResult = it },
        modifier = modifier.then(tapMod),
    )
}

@Composable
internal fun AgentMarkdownView(
    markdown: String,
    theme: ThemePalette,
    lang: AppLanguage,
    onCopy: (String) -> Unit,
    compact: Boolean = false,
    thumbBitmaps: Map<String, Bitmap> = emptyMap(),
    onNeedThumb: ((AgentImageRef) -> Unit)? = null,
    onOpenImagePath: ((String) -> Unit)? = null,
) {
    val blocks = remember(markdown) { parseMarkdownBlocks(markdown) }
    val codeBg = if (theme.dark) Color.White.copy(alpha = 0.10f) else Color.Black.copy(alpha = 0.07f)
    val accent = rgbColor(theme.accent)
    val uriHandler = LocalUriHandler.current
    val handleLink: (String) -> Unit = remember(uriHandler, onOpenImagePath, onCopy) {
        { rawUrl ->
            val trimmed = rawUrl.trim().removePrefix("<").removeSuffix(">")
            val validHttp = extractHttpUrl(trimmed)
            if (validHttp != null) {
                if (isRasterImagePath(validHttp) && onOpenImagePath != null) {
                    onOpenImagePath(validHttp)
                } else {
                    runCatching { uriHandler.openUri(validHttp) }.onFailure { onCopy(validHttp) }
                }
            } else if (trimmed.startsWith("http://", ignoreCase = true) || trimmed.startsWith("https://", ignoreCase = true)) {
                onCopy(trimmed)
            } else {
                val decoded = decodeFileUriPath(trimmed)
                if (isRasterImagePath(decoded) && onOpenImagePath != null) {
                    onOpenImagePath(decoded)
                } else if (decoded.isNotEmpty()) {
                    onCopy(decoded)
                }
            }
        }
    }

    SelectionContainer {
        Column(verticalArrangement = Arrangement.spacedBy(if (compact) 6.dp else 10.dp)) {
            blocks.forEach { block ->
                when (block) {
                    is MdBlock.Heading -> {
                        LinkableMarkdownText(
                            text = parseInlineMarkdown(block.text, codeBg, accent),
                            color = rgbColor(theme.text),
                            fontSize = if (compact) {
                                when (block.level) {
                                    1 -> 15.sp
                                    2 -> 14.sp
                                    3 -> 13.sp
                                    else -> 12.5.sp
                                }
                            } else {
                                when (block.level) {
                                    1 -> 19.sp
                                    2 -> 17.sp
                                    3 -> 15.5.sp
                                    else -> 14.5.sp
                                }
                            },
                            fontWeight = FontWeight.Bold,
                            modifier = Modifier.padding(top = if (block.level <= 2) (if (compact) 2.dp else 4.dp) else (if (compact) 1.dp else 2.dp)),
                            onOpenUrl = handleLink,
                        )
                    }
                    is MdBlock.Paragraph -> {
                        LinkableMarkdownText(
                            text = parseInlineMarkdown(block.text, codeBg, accent),
                            color = if (compact) rgbColor(theme.textDim) else rgbColor(theme.text),
                            fontSize = if (compact) 12.5.sp else 15.sp,
                            lineHeight = if (compact) 18.sp else 22.sp,
                            onOpenUrl = handleLink,
                        )
                    }
                    is MdBlock.Bullet -> {
                        Row(
                            modifier = Modifier.padding(start = if (compact) 2.dp else 4.dp),
                            horizontalArrangement = Arrangement.spacedBy(if (compact) 6.dp else 7.dp),
                        ) {
                            Text(
                                text = block.marker,
                                color = rgbColor(theme.textDim),
                                fontSize = if (compact) 12.sp else 14.sp,
                                fontWeight = FontWeight.SemiBold,
                            )
                            LinkableMarkdownText(
                                text = parseInlineMarkdown(block.text, codeBg, accent),
                                color = if (compact) rgbColor(theme.textDim) else rgbColor(theme.text),
                                fontSize = if (compact) 12.5.sp else 14.5.sp,
                                lineHeight = if (compact) 18.sp else 21.sp,
                                modifier = Modifier.weight(1f),
                                onOpenUrl = handleLink,
                            )
                        }
                    }
                    is MdBlock.Quote -> {
                        Row(
                            modifier = Modifier.height(IntrinsicSize.Min).padding(vertical = 2.dp),
                            horizontalArrangement = Arrangement.spacedBy(if (compact) 8.dp else 10.dp),
                        ) {
                            Box(
                                modifier = Modifier
                                    .width(3.dp)
                                    .fillMaxHeight()
                                    .clip(RoundedCornerShape(2.dp))
                                    .background(accent.copy(alpha = 0.65f)),
                            )
                            LinkableMarkdownText(
                                text = parseInlineMarkdown(block.text, codeBg, accent),
                                color = rgbColor(theme.textDim),
                                fontSize = if (compact) 12.sp else 14.5.sp,
                                lineHeight = if (compact) 17.5.sp else 20.sp,
                                onOpenUrl = handleLink,
                            )
                        }
                    }
                    is MdBlock.Divider -> {
                        HorizontalDivider(
                            modifier = Modifier.padding(vertical = 4.dp),
                            thickness = 0.8.dp,
                            color = rgbColor(theme.borderSubtle),
                        )
                    }
                    is MdBlock.Table -> {
                        MarkdownTableCard(
                            table = block.data,
                            theme = theme,
                            codeBg = codeBg,
                            accent = accent,
                            onOpenUrl = handleLink,
                        )
                    }
                    is MdBlock.Image -> {
                        val decodedPath = decodeFileUriPath(block.target)
                        val isRemoteHttp = extractHttpUrl(decodedPath) != null
                        val filename = decodedPath.substringAfterLast('/').substringAfterLast('\\')
                            .ifBlank { block.alt.ifBlank { "image" } }
                        val caption = block.alt.ifBlank { filename }
                        val imgRef = remember(decodedPath) {
                            AgentImageRef(path = decodedPath, filename = filename, mimeType = null)
                        }
                        LaunchedEffect(decodedPath) {
                            onNeedThumb?.invoke(imgRef)
                        }
                        val bmp = thumbBitmaps[decodedPath]
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(12.dp))
                                .background(rgbColor(theme.paneHeaderBg))
                                .border(0.8.dp, rgbColor(theme.borderSubtle), RoundedCornerShape(12.dp))
                                .clickable {
                                    if (onOpenImagePath != null) {
                                        onOpenImagePath.invoke(decodedPath)
                                    } else {
                                        handleLink(decodedPath)
                                    }
                                },
                        ) {
                            Box(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .heightIn(min = 100.dp, max = 240.dp)
                                    .background(rgbColor(theme.paneHeaderBg)),
                                contentAlignment = Alignment.Center,
                            ) {
                                if (bmp != null) {
                                    Image(
                                        bitmap = bmp.asImageBitmap(),
                                        contentDescription = caption,
                                        contentScale = ContentScale.Fit,
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .heightIn(max = 240.dp),
                                    )
                                } else {
                                    Column(
                                        horizontalAlignment = Alignment.CenterHorizontally,
                                        verticalArrangement = Arrangement.spacedBy(6.dp),
                                        modifier = Modifier.padding(16.dp),
                                    ) {
                                        if (!isRemoteHttp) {
                                            CircularProgressIndicator(
                                                modifier = Modifier.size(18.dp),
                                                strokeWidth = 2.dp,
                                                color = rgbColor(theme.accent),
                                            )
                                        } else {
                                            Icon(
                                                imageVector = Icons.Rounded.Image,
                                                contentDescription = null,
                                                tint = rgbColor(theme.textFaint),
                                                modifier = Modifier.size(20.dp),
                                            )
                                        }
                                        Text(
                                            text = filename,
                                            color = rgbColor(theme.textFaint),
                                            fontSize = 11.5.sp,
                                            maxLines = 1,
                                            overflow = TextOverflow.Ellipsis,
                                        )
                                    }
                                }
                            }
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(horizontal = 10.dp, vertical = 7.dp),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(6.dp),
                            ) {
                                Icon(
                                    imageVector = Icons.Rounded.Image,
                                    contentDescription = null,
                                    tint = rgbColor(theme.textFaint),
                                    modifier = Modifier.size(13.dp),
                                )
                                Text(
                                    text = caption,
                                    color = rgbColor(theme.textDim),
                                    fontSize = 11.5.sp,
                                    fontWeight = FontWeight.Medium,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                    modifier = Modifier.weight(1f),
                                )
                            }
                        }
                    }
                    is MdBlock.Code -> {
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(12.dp))
                                .background(rgbColor(theme.paneHeaderBg))
                                .border(0.8.dp, rgbColor(theme.borderSubtle), RoundedCornerShape(12.dp)),
                        ) {
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .background(if (theme.dark) Color.White.copy(alpha = 0.05f) else Color.Black.copy(alpha = 0.04f))
                                    .padding(horizontal = 12.dp, vertical = 7.dp),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                Text(
                                    text = block.language.ifBlank { "code" },
                                    color = rgbColor(theme.textFaint),
                                    fontSize = 11.sp,
                                    fontWeight = FontWeight.SemiBold,
                                )
                                Spacer(Modifier.weight(1f))
                                Row(
                                    modifier = Modifier
                                        .clip(RoundedCornerShape(6.dp))
                                        .clickable { onCopy(block.content) }
                                        .padding(horizontal = 4.dp, vertical = 2.dp),
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(4.dp),
                                ) {
                                    Icon(
                                        imageVector = Icons.Rounded.ContentCopy,
                                        contentDescription = null,
                                        tint = rgbColor(theme.textDim),
                                        modifier = Modifier.size(12.dp),
                                    )
                                    Text(
                                        text = L10n.tr("common.copy", lang),
                                        color = rgbColor(theme.textDim),
                                        fontSize = 11.sp,
                                        fontWeight = FontWeight.Medium,
                                    )
                                }
                            }
                            Box(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .horizontalScroll(rememberScrollState())
                                    .padding(12.dp),
                            ) {
                                Text(
                                    text = block.content,
                                    color = rgbColor(theme.text),
                                    fontFamily = FontFamily.Monospace,
                                    fontSize = 12.sp,
                                    lineHeight = 17.sp,
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun MarkdownTableCard(
    table: MdTableData,
    theme: ThemePalette,
    codeBg: Color,
    accent: Color,
    onOpenUrl: (String) -> Unit,
) {
    val colCount = table.headers.size
    if (colCount == 0) return
    val colWidths = remember(table) {
        List(colCount) { col ->
            var maxChars = table.headers[col].length
            for (r in table.rows) {
                if (col < r.size) maxChars = maxOf(maxChars, r[col].length)
            }
            when {
                maxChars <= 10 -> 96.dp
                maxChars <= 24 -> 148.dp
                maxChars <= 48 -> 190.dp
                else -> 230.dp
            }
        }
    }
    val headerBg = if (theme.dark) Color.White.copy(alpha = 0.06f) else Color.Black.copy(alpha = 0.045f)
    val stripeBg = if (theme.dark) Color.White.copy(alpha = 0.025f) else Color.Black.copy(alpha = 0.02f)

    Box(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(12.dp))
            .background(rgbColor(theme.paneHeaderBg))
            .border(0.8.dp, rgbColor(theme.borderSubtle), RoundedCornerShape(12.dp))
            .horizontalScroll(rememberScrollState()),
    ) {
        Column {
            // Header Row
            Row(
                modifier = Modifier
                    .height(IntrinsicSize.Min)
                    .background(headerBg),
            ) {
                for (col in 0 until colCount) {
                    val align = table.alignments.getOrElse(col) { MdAlign.LEADING }
                    LinkableMarkdownText(
                        text = parseInlineMarkdown(table.headers[col], codeBg, accent),
                        color = rgbColor(theme.text),
                        fontSize = 13.sp,
                        fontWeight = FontWeight.SemiBold,
                        textAlign = align.toTextAlign(),
                        modifier = Modifier
                            .width(colWidths[col])
                            .padding(horizontal = 10.dp, vertical = 9.dp),
                        onOpenUrl = onOpenUrl,
                    )
                    if (col < colCount - 1) {
                        Box(
                            modifier = Modifier
                                .width(0.6.dp)
                                .fillMaxHeight()
                                .background(rgbColor(theme.borderSubtle)),
                        )
                    }
                }
            }
            HorizontalDivider(thickness = 0.8.dp, color = rgbColor(theme.border))

            // Body Rows
            table.rows.forEachIndexed { rIdx, row ->
                Row(
                    modifier = Modifier
                        .height(IntrinsicSize.Min)
                        .background(if (rIdx % 2 == 0) Color.Transparent else stripeBg),
                ) {
                    for (col in 0 until colCount) {
                        val align = table.alignments.getOrElse(col) { MdAlign.LEADING }
                        val cell = row.getOrElse(col) { "" }
                        LinkableMarkdownText(
                            text = parseInlineMarkdown(cell, codeBg, accent),
                            color = rgbColor(theme.text),
                            fontSize = 13.sp,
                            lineHeight = 18.sp,
                            textAlign = align.toTextAlign(),
                            modifier = Modifier
                                .width(colWidths[col])
                                .padding(horizontal = 10.dp, vertical = 9.dp),
                            onOpenUrl = onOpenUrl,
                        )
                        if (col < colCount - 1) {
                            Box(
                                modifier = Modifier
                                    .width(0.6.dp)
                                    .fillMaxHeight()
                                    .background(rgbColor(theme.borderSubtle)),
                            )
                        }
                    }
                }
                if (rIdx < table.rows.lastIndex) {
                    HorizontalDivider(thickness = 0.6.dp, color = rgbColor(theme.borderSubtle))
                }
            }
        }
    }
}

private fun MdAlign.toTextAlign(): TextAlign = when (this) {
    MdAlign.LEADING -> TextAlign.Start
    MdAlign.CENTER -> TextAlign.Center
    MdAlign.TRAILING -> TextAlign.End
}

private fun parseInlineMarkdown(raw: String, codeBg: Color, accent: Color): AnnotatedString {
    val text = raw
        .replace("<br/>", "\n", ignoreCase = true)
        .replace("<br />", "\n", ignoreCase = true)
        .replace("<br>", "\n", ignoreCase = true)
    return buildAnnotatedString {
        var i = 0
        while (i < text.length) {
            when {
                // Inline code `...`
                text[i] == '`' -> {
                    val end = text.indexOf('`', i + 1)
                    if (end > i + 1) {
                        pushStyle(SpanStyle(fontFamily = FontFamily.Monospace, background = codeBg))
                        append(text.substring(i + 1, end))
                        pop()
                        i = end + 1
                    } else {
                        append(text[i])
                        i++
                    }
                }
                // Bold **...**
                text.startsWith("**", i) -> {
                    val end = text.indexOf("**", i + 2)
                    if (end > i + 2) {
                        pushStyle(SpanStyle(fontWeight = FontWeight.Bold))
                        append(text.substring(i + 2, end))
                        pop()
                        i = end + 2
                    } else {
                        append(text[i])
                        i++
                    }
                }
                // Inline Markdown image ![alt](url) or link [label](url)
                text.startsWith("![", i) || text[i] == '[' -> {
                    val isImg = text.startsWith("![", i)
                    val labelStart = if (isImg) i + 2 else i + 1
                    val closeBracket = text.indexOf(']', labelStart)
                    if (closeBracket >= labelStart && closeBracket + 1 < text.length && text[closeBracket + 1] == '(') {
                        val parsed = parseMdLinkTarget(text, closeBracket + 1)
                        if (parsed != null) {
                            val (url, closeParen) = parsed
                            val rawLabel = text.substring(labelStart, closeBracket)
                            val label = rawLabel.ifBlank {
                                url.substringAfterLast('/').substringAfterLast('\\').ifBlank { url }
                            }
                            pushStringAnnotation(tag = "URL", annotation = url)
                            pushStyle(SpanStyle(color = accent, textDecoration = TextDecoration.Underline))
                            append(label)
                            pop()
                            pop()
                            i = closeParen + 1
                            continue
                        }
                    }
                    append(text[i])
                    i++
                }
                // Italic *...* (single star)
                text[i] == '*' && !text.startsWith("**", i) -> {
                    val end = text.indexOf('*', i + 1)
                    if (end > i + 1 && (end + 1 >= text.length || text[end + 1] != '*')) {
                        pushStyle(SpanStyle(fontStyle = FontStyle.Italic))
                        append(text.substring(i + 1, end))
                        pop()
                        i = end + 1
                    } else {
                        append(text[i])
                        i++
                    }
                }
                else -> {
                    append(text[i])
                    i++
                }
            }
        }
    }
}

private fun splitTableRow(line: String): List<String> {
    var s = line.trim()
    if (s.startsWith("|")) s = s.drop(1)
    if (s.endsWith("|") && !s.endsWith("\\|")) s = s.dropLast(1)
    val cells = mutableListOf<String>()
    val cur = StringBuilder()
    var escaped = false
    for (ch in s) {
        when {
            escaped -> {
                cur.append(ch)
                escaped = false
            }
            ch == '\\' -> escaped = true
            ch == '|' -> {
                cells.add(cur.toString().trim())
                cur.clear()
            }
            else -> cur.append(ch)
        }
    }
    if (escaped) cur.append('\\')
    cells.add(cur.toString().trim())
    return cells
}

private fun parseTableSeparator(line: String): List<MdAlign>? {
    val trimmed = line.trim()
    if (!trimmed.contains("|") && !trimmed.contains("-")) return null
    val cells = splitTableRow(trimmed)
    if (cells.isEmpty()) return null
    val aligns = mutableListOf<MdAlign>()
    var sawDash = false
    for (cell in cells) {
        val c = cell.trim()
        if (c.isEmpty()) return null
        val left = c.startsWith(":")
        val right = c.endsWith(":")
        val core = c.trim(':')
        if (core.isEmpty() || !core.all { it == '-' }) return null
        sawDash = true
        aligns.add(
            when {
                left && right -> MdAlign.CENTER
                right -> MdAlign.TRAILING
                else -> MdAlign.LEADING
            },
        )
    }
    return if (sawDash) aligns else null
}

private fun isHorizontalRule(trimmed: String): Boolean {
    val stripped = trimmed.replace(" ", "")
    if (stripped.length < 3) return false
    return stripped.all { it == '-' } || stripped.all { it == '*' } || stripped.all { it == '_' }
}

private fun parseMarkdownBlocks(raw: String): List<MdBlock> {
    val out = mutableListOf<MdBlock>()
    val lines = raw.lines()
    var i = 0
    val paraBuf = mutableListOf<String>()

    fun flushPara() {
        val joined = paraBuf.joinToString("\n").trim()
        paraBuf.clear()
        if (joined.isNotEmpty()) out.add(MdBlock.Paragraph(joined))
    }

    while (i < lines.size) {
        val line = lines[i]
        val trimmed = line.trim()

        if (trimmed.startsWith("```")) {
            flushPara()
            val langTag = trimmed.drop(3).trim()
            val codeLines = mutableListOf<String>()
            i++
            while (i < lines.size && !lines[i].trim().startsWith("```")) {
                codeLines.add(lines[i])
                i++
            }
            out.add(MdBlock.Code(langTag, codeLines.joinToString("\n")))
            i++
            continue
        }

        if (trimmed.isEmpty()) {
            flushPara()
            i++
            continue
        }

        if (trimmed.contains("|") && i + 1 < lines.size) {
            val aligns = parseTableSeparator(lines[i + 1])
            if (aligns != null) {
                val rawHeaders = splitTableRow(trimmed)
                val colCount = maxOf(rawHeaders.size, aligns.size)
                if (colCount >= 1) {
                    flushPara()
                    val headers = rawHeaders.toMutableList()
                    while (headers.size < colCount) headers.add("")
                    val normAligns = aligns.toMutableList()
                    while (normAligns.size < colCount) normAligns.add(MdAlign.LEADING)

                    val rows = mutableListOf<List<String>>()
                    i += 2
                    while (i < lines.size) {
                        val rt = lines[i].trim()
                        if (rt.isEmpty() || !rt.contains("|")) break
                        val cells = splitTableRow(rt).toMutableList()
                        while (cells.size < colCount) cells.add("")
                        rows.add(cells.take(colCount))
                        i++
                    }
                    out.add(MdBlock.Table(MdTableData(headers.take(colCount), normAligns.take(colCount), rows)))
                    continue
                }
            }
        }

        if (isHorizontalRule(trimmed)) {
            flushPara()
            out.add(MdBlock.Divider)
            i++
            continue
        }

        val standaloneImg = parseStandaloneMarkdownImage(trimmed)
        if (standaloneImg != null) {
            flushPara()
            out.add(MdBlock.Image(standaloneImg.first, standaloneImg.second))
            i++
            continue
        }

        when {
            trimmed.startsWith("#### ") -> { flushPara(); out.add(MdBlock.Heading(4, trimmed.drop(5))); i++; continue }
            trimmed.startsWith("### ") -> { flushPara(); out.add(MdBlock.Heading(3, trimmed.drop(4))); i++; continue }
            trimmed.startsWith("## ") -> { flushPara(); out.add(MdBlock.Heading(2, trimmed.drop(3))); i++; continue }
            trimmed.startsWith("# ") -> { flushPara(); out.add(MdBlock.Heading(1, trimmed.drop(2))); i++; continue }
            trimmed.startsWith("> ") -> { flushPara(); out.add(MdBlock.Quote(trimmed.drop(2))); i++; continue }
            trimmed.startsWith("- ") || trimmed.startsWith("* ") -> {
                flushPara(); out.add(MdBlock.Bullet("•", trimmed.drop(2))); i++; continue
            }
        }

        val dotIdx = trimmed.indexOf('.')
        if (dotIdx > 0 && trimmed.substring(0, dotIdx).all { it.isDigit() } &&
            dotIdx + 1 < trimmed.length && trimmed[dotIdx + 1] == ' '
        ) {
            flushPara()
            out.add(MdBlock.Bullet(trimmed.substring(0, dotIdx + 1), trimmed.substring(dotIdx + 2)))
            i++
            continue
        }

        paraBuf.add(line)
        i++
    }
    flushPara()
    return out
}

private fun stepIcon(iconKind: String): ImageVector = when (iconKind) {
    "command" -> Icons.Rounded.Terminal
    "image" -> Icons.Rounded.Image
    "file" -> Icons.Rounded.Description
    "search" -> Icons.Rounded.Search
    else -> Icons.Rounded.Build
}

private fun toolIcon(category: String): ImageVector = when (category) {
    "command" -> Icons.Rounded.Terminal
    "read_image" -> Icons.Rounded.Image
    "read_file" -> Icons.Rounded.Description
    "write_file" -> Icons.Rounded.Edit
    "search", "web" -> Icons.Rounded.Search
    else -> Icons.Rounded.Build
}

private fun formatDurationShort(secs: Long): String = when {
    secs < 60L -> "${secs}s"
    secs < 3600L -> {
        val m = secs / 60L
        val s = secs % 60L
        if (s == 0L) "${m}m" else "${m}m ${s}s"
    }
    else -> {
        val h = secs / 3600L
        val m = (secs % 3600L) / 60L
        if (m == 0L) "${h}h" else "${h}h ${m}m"
    }
}


@Composable
private fun AgentTasksChecklistCard(
    tasks: List<AgentTaskItem>,
    expandedOverride: Boolean?,
    onToggleExpanded: (Boolean) -> Unit,
    theme: ThemePalette,
    lang: AppLanguage,
) {
    val total = tasks.size
    val doneCount = tasks.count { it.status == "done" || it.status == "skipped" }
    val activeItem = tasks.firstOrNull { it.status == "in_progress" }
    val allDone = doneCount == total
    val expanded = expandedOverride ?: (activeItem != null)
    val badgeColor = when {
        allDone -> rgbColor(theme.online)
        activeItem != null -> rgbColor(theme.accent)
        else -> rgbColor(theme.textDim)
    }
    val headerTitle = when {
        activeItem != null -> activeItem.activeForm ?: activeItem.title
        allDone -> L10n.fmt("chat.tasks_all_done", lang, total.toString())
        else -> L10n.fmt("chat.tasks_title", lang, doneCount.toString(), total.toString())
    }

    Column(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 12.dp)
            .padding(top = 4.dp)
            .clip(RoundedCornerShape(12.dp))
            .background(rgbColor(theme.paneHeaderBg))
            .border(0.7.dp, rgbColor(theme.borderSubtle), RoundedCornerShape(12.dp)),
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .clickable { onToggleExpanded(!expanded) }
                .padding(horizontal = 11.dp, vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(8.dp),
        ) {
            Text(
                text = "$doneCount/$total",
                color = badgeColor,
                fontSize = 11.sp,
                fontWeight = FontWeight.SemiBold,
                modifier = Modifier
                    .clip(RoundedCornerShape(99.dp))
                    .background(badgeColor.copy(alpha = if (theme.dark) 0.22f else 0.14f))
                    .padding(horizontal = 7.dp, vertical = 2.dp),
            )
            Text(
                text = headerTitle,
                color = if (activeItem != null) rgbColor(theme.text) else rgbColor(theme.textDim),
                fontSize = 12.5.sp,
                fontWeight = FontWeight.Medium,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f),
            )
            Icon(
                imageVector = if (expanded) Icons.Rounded.KeyboardArrowDown else Icons.Rounded.KeyboardArrowUp,
                contentDescription = null,
                tint = rgbColor(theme.textFaint),
                modifier = Modifier.size(16.dp),
            )
        }

        if (expanded) {
            HorizontalDivider(thickness = 0.6.dp, color = rgbColor(theme.borderSubtle))
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .heightIn(max = 152.dp)
                    .verticalScroll(rememberScrollState())
                    .padding(horizontal = 8.dp, vertical = 7.dp),
                verticalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                tasks.forEach { item ->
                    val inProg = item.status == "in_progress"
                    val isDone = item.status == "done" || item.status == "skipped"
                    val label = if (inProg) (item.activeForm ?: item.title) else item.title
                    val textColor = when {
                        inProg -> rgbColor(theme.text)
                        item.status == "failed" -> rgbColor(theme.error)
                        isDone -> rgbColor(theme.textFaint)
                        else -> rgbColor(theme.textDim)
                    }
                    val (iconVec, iconTint) = when (item.status) {
                        "done" -> Icons.Rounded.CheckCircle to rgbColor(theme.online)
                        "in_progress" -> Icons.Rounded.Adjust to rgbColor(theme.accent)
                        "failed" -> Icons.Rounded.Cancel to rgbColor(theme.error)
                        "skipped" -> Icons.Rounded.RemoveCircleOutline to rgbColor(theme.textFaint)
                        else -> Icons.Rounded.RadioButtonUnchecked to rgbColor(theme.border)
                    }
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(7.dp))
                            .background(
                                if (inProg) rgbColor(theme.accent).copy(alpha = if (theme.dark) 0.14f else 0.09f)
                                else Color.Transparent,
                            )
                            .padding(horizontal = 6.dp, vertical = 4.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        Icon(
                            imageVector = iconVec,
                            contentDescription = null,
                            tint = iconTint,
                            modifier = Modifier.size(14.dp),
                        )
                        Text(
                            text = label,
                            color = textColor,
                            fontSize = 12.5.sp,
                            fontWeight = if (inProg) FontWeight.Medium else FontWeight.Normal,
                            textDecoration = if (isDone) TextDecoration.LineThrough else TextDecoration.None,
                            maxLines = 2,
                            overflow = TextOverflow.Ellipsis,
                            modifier = Modifier.weight(1f),
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun AgentInlineVtCard(
    title: String,
    lines: List<String>,
    theme: ThemePalette,
    lang: AppLanguage,
    onSendKey: (String) -> Unit,
    onOpenFullTerminal: () -> Unit,
    onClose: () -> Unit,
) {
    val keyItems = remember {
        listOf(
            Triple("↑", "up", false),
            Triple("↓", "down", false),
            Triple("←", "left", false),
            Triple("→", "right", false),
            Triple("Tab", "tab", false),
            Triple("⇧Tab", "shift_tab", false),
            Triple("Space", "space", false),
            Triple("⏎", "enter", true),
            Triple("Esc", "esc", false),
            Triple("Ctrl+C", "ctrl_c", false),
        )
    }
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 12.dp, vertical = 3.dp)
            .clip(RoundedCornerShape(12.dp))
            .background(rgbColor(theme.paneHeaderBg))
            .border(0.9.dp, rgbColor(theme.accent).copy(alpha = 0.42f), RoundedCornerShape(12.dp)),
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 10.dp, vertical = 6.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(7.dp),
        ) {
            Box(
                modifier = Modifier
                    .size(7.dp)
                    .clip(CircleShape)
                    .background(rgbColor(theme.online)),
            )
            Text(
                text = title,
                color = rgbColor(theme.text),
                fontFamily = FontFamily.Monospace,
                fontSize = 11.5.sp,
                fontWeight = FontWeight.SemiBold,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f),
            )
            Text(
                text = L10n.tr("chat.open_terminal", lang),
                color = rgbColor(theme.textDim),
                fontSize = 10.5.sp,
                fontWeight = FontWeight.Medium,
                modifier = Modifier
                    .clip(CircleShape)
                    .background(if (theme.dark) Color.White.copy(alpha = 0.08f) else Color.Black.copy(alpha = 0.06f))
                    .clickable { onOpenFullTerminal() }
                    .padding(horizontal = 8.dp, vertical = 3.dp),
            )
            Box(
                modifier = Modifier
                    .size(24.dp)
                    .clip(CircleShape)
                    .clickable { onClose() },
                contentAlignment = Alignment.Center,
            ) {
                Icon(
                    imageVector = Icons.Rounded.Close,
                    contentDescription = "Close",
                    tint = rgbColor(theme.textDim),
                    modifier = Modifier.size(14.dp),
                )
            }
        }
        HorizontalDivider(color = rgbColor(theme.borderSubtle), thickness = 0.6.dp)
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(min = 56.dp, max = 185.dp)
                .background(Color(0xFF0C0F16))
                .verticalScroll(rememberScrollState())
                .horizontalScroll(rememberScrollState())
                .padding(horizontal = 10.dp, vertical = 7.dp),
        ) {
            Text(
                text = if (lines.isEmpty()) "…" else lines.joinToString("\n"),
                color = Color(0xFFDCE4F0),
                fontFamily = FontFamily.Monospace,
                fontSize = 10.5.sp,
                lineHeight = 14.5.sp,
            )
        }
        HorizontalDivider(color = rgbColor(theme.borderSubtle), thickness = 0.6.dp)
        LazyRow(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 8.dp, vertical = 5.dp),
            horizontalArrangement = Arrangement.spacedBy(5.dp),
        ) {
            items(keyItems) { (label, seq, isAccent) ->
                Text(
                    text = label,
                    color = if (isAccent) Color.White else rgbColor(theme.text),
                    fontFamily = FontFamily.Monospace,
                    fontSize = 11.sp,
                    fontWeight = FontWeight.Medium,
                    modifier = Modifier
                        .clip(RoundedCornerShape(7.dp))
                        .background(
                            if (isAccent) rgbColor(theme.accent)
                            else if (theme.dark) Color.White.copy(alpha = 0.10f) else Color.Black.copy(alpha = 0.07f),
                        )
                        .clickable { onSendKey(seq) }
                        .padding(horizontal = 9.dp, vertical = 5.dp),
                )
            }
        }
    }
}

@Composable
private fun AgentQueuedMessagesCard(
    items: List<QueuedUserMessage>,
    theme: ThemePalette,
    lang: AppLanguage,
    onEdit: (String) -> Unit,
    onSendNow: (String) -> Unit,
    onRemove: (String) -> Unit,
) {
    val isZh = lang.resolvedCode == "zh-Hans"
    val shape = RoundedCornerShape(12.dp)
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 12.dp)
            .padding(top = 4.dp)
            .clip(shape)
            .background(rgbColor(theme.paneHeaderBg))
            .border(0.8.dp, rgbColor(theme.accent).copy(alpha = 0.32f), shape),
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .background(rgbColor(theme.accent).copy(alpha = if (theme.dark) 0.11f else 0.07f))
                .padding(horizontal = 10.dp, vertical = 4.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(5.dp),
        ) {
            Box(
                modifier = Modifier
                    .size(5.5.dp)
                    .clip(CircleShape)
                    .background(rgbColor(theme.accent)),
            )
            Text(
                text = if (isZh) "待发送队列 (${items.size})" else "Queued (${items.size})",
                color = rgbColor(theme.text),
                fontSize = 11.sp,
                fontWeight = FontWeight.SemiBold,
                modifier = Modifier.weight(1f),
            )
            Text(
                text = if (isZh) "空闲时自动发送" else "Auto-sends when idle",
                color = rgbColor(theme.textFaint),
                fontSize = 10.sp,
            )
        }
        HorizontalDivider(thickness = 0.6.dp, color = rgbColor(theme.borderSubtle))
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(max = 106.dp)
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 7.dp, vertical = 5.dp),
            verticalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            items.forEachIndexed { idx, q ->
                val firstThumb = q.attachments.firstNotNullOfOrNull { it.thumbnail }
                val attCount = q.attachments.size
                val preview = when {
                    q.text.isNotEmpty() -> q.text
                    isZh -> "[$attCount 个附件]"
                    else -> "[$attCount ${if (attCount == 1) "attachment" else "attachments"}]"
                }
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(8.dp))
                        .background(if (theme.dark) Color.White.copy(alpha = 0.04f) else Color.Black.copy(alpha = 0.03f))
                        .padding(horizontal = 8.dp, vertical = 5.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(7.dp),
                ) {
                    Text(
                        text = "${idx + 1}.",
                        color = rgbColor(theme.textFaint),
                        fontSize = 11.sp,
                        fontWeight = FontWeight.SemiBold,
                        modifier = Modifier.width(16.dp),
                    )
                    if (firstThumb != null) {
                        Image(
                            bitmap = firstThumb.asImageBitmap(),
                            contentDescription = null,
                            contentScale = ContentScale.Crop,
                            modifier = Modifier
                                .size(24.dp)
                                .clip(RoundedCornerShape(5.dp)),
                        )
                    }
                    if (attCount > 0) {
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(2.dp),
                            modifier = Modifier
                                .clip(RoundedCornerShape(5.dp))
                                .background(if (theme.dark) Color.White.copy(alpha = 0.08f) else Color.Black.copy(alpha = 0.06f))
                                .padding(horizontal = 4.5.dp, vertical = 2.dp),
                        ) {
                            Icon(
                                imageVector = Icons.Rounded.AttachFile,
                                contentDescription = null,
                                tint = rgbColor(theme.textDim),
                                modifier = Modifier.size(10.dp),
                            )
                            Text(
                                text = "$attCount",
                                color = rgbColor(theme.textDim),
                                fontSize = 10.sp,
                                fontWeight = FontWeight.Medium,
                            )
                        }
                    }
                    Text(
                        text = preview,
                        color = rgbColor(theme.text),
                        fontSize = 12.5.sp,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f),
                    )
                    Box(
                        modifier = Modifier
                            .size(26.dp)
                            .clip(RoundedCornerShape(7.dp))
                            .background(if (theme.dark) Color.White.copy(alpha = 0.07f) else Color.Black.copy(alpha = 0.05f))
                            .clickable { onEdit(q.id) },
                        contentAlignment = Alignment.Center,
                    ) {
                        Icon(
                            imageVector = Icons.Rounded.Edit,
                            contentDescription = "Edit",
                            tint = rgbColor(theme.textDim),
                            modifier = Modifier.size(13.dp),
                        )
                    }
                    Row(
                        modifier = Modifier
                            .height(26.dp)
                            .clip(RoundedCornerShape(7.dp))
                            .background(rgbColor(theme.accent).copy(alpha = if (theme.dark) 0.22f else 0.14f))
                            .clickable { onSendNow(q.id) }
                            .padding(horizontal = 7.5.dp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(3.dp),
                    ) {
                        Icon(
                            imageVector = Icons.Rounded.ArrowUpward,
                            contentDescription = "Send now",
                            tint = rgbColor(theme.accent),
                            modifier = Modifier.size(12.dp),
                        )
                        Text(
                            text = if (isZh) "发送" else "Send",
                            color = rgbColor(theme.accent),
                            fontSize = 11.sp,
                            fontWeight = FontWeight.SemiBold,
                        )
                    }
                    Box(
                        modifier = Modifier
                            .size(22.dp)
                            .clip(RoundedCornerShape(6.dp))
                            .clickable { onRemove(q.id) },
                        contentAlignment = Alignment.Center,
                    ) {
                        Icon(
                            imageVector = Icons.Rounded.Close,
                            contentDescription = "Remove",
                            tint = rgbColor(theme.textFaint),
                            modifier = Modifier.size(13.dp),
                        )
                    }
                }
            }
        }
    }
}

private fun formatCompactResetHintKt(raw: String): String {
    val trimmed = raw.trim()
    if (trimmed.isEmpty()) return ""
    val toks = trimmed.split(Regex("\\s+"))
    val isDuration = toks.isNotEmpty() && toks.all { tok ->
        tok.length >= 2 &&
            tok.last().lowercaseChar() in listOf('d', 'h', 'm') &&
            tok.dropLast(1).all { it.isDigit() }
    }
    if (isDuration) {
        val sb = StringBuilder()
        var kept = 0
        for (tok in toks) {
            val num = tok.dropLast(1).toLongOrNull() ?: 0L
            if (num == 0L) continue
            sb.append(num).append(tok.last().lowercaseChar())
            kept += 1
            if (kept >= 2) break
        }
        if (sb.isNotEmpty()) return sb.toString()
    }
    return trimmed
}

@Composable
private fun AgentUsageFooterStrip(
    usage: AgentUsageSummary?,
    agentKey: String,
    usageCmdHint: String,
    hasForegroundAgent: Boolean = true,
    isProbingUsage: Boolean = false,
    theme: ThemePalette,
    onTapUsage: () -> Unit,
) {
    val hasUsageMetrics = usage != null && (
        !usage.planLabel.isNullOrBlank() ||
            usage.contextPercent != null ||
            usage.contextTokens > 0L ||
            usage.quotaWindows.isNotEmpty()
        )
    val supportsSlashUsage = agentKey == "agy" || agentKey == "claude" || agentKey == "codex"
    if (!hasForegroundAgent || (!hasUsageMetrics && !supportsSlashUsage)) return

    val ctxPct = usage?.contextPercent
    val ctxTokens = usage?.contextTokens ?: 0L
    val ctxWin = usage?.contextWindow ?: 0L
    val costText = usage?.costLabel?.trim()?.takeIf { it.isNotEmpty() && it != "$0.00" }
    val ctxSummaryText = when {
        ctxPct != null && ctxTokens > 0L && ctxWin > 0L ->
            "$ctxPct% · ${formatCompactTokensKt(ctxTokens)}/${formatCompactTokensKt(ctxWin)}"
        ctxPct != null && ctxTokens > 0L ->
            "$ctxPct% · ${formatCompactTokensKt(ctxTokens)}"
        ctxPct != null -> "ctx $ctxPct%"
        ctxTokens > 0L && ctxWin > 0L ->
            "${formatCompactTokensKt(ctxTokens)}/${formatCompactTokensKt(ctxWin)}"
        ctxTokens > 0L -> "${formatCompactTokensKt(ctxTokens)} tok"
        else -> null
    }

    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 12.dp)
            .padding(bottom = 6.dp)
            .clip(RoundedCornerShape(6.dp))
            .background(
                if (isProbingUsage) {
                    rgbColor(theme.accent).copy(alpha = if (theme.dark) 0.22f else 0.14f)
                } else {
                    Color.Transparent
                },
            )
            .clickable(enabled = !isProbingUsage) { onTapUsage() }
            .padding(horizontal = 4.dp, vertical = 2.dp),
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
    ) {
        // Left cluster: plan badge + context token/window + non-zero cost
        Row(
            modifier = Modifier
                .weight(1f)
                .horizontalScroll(rememberScrollState()),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(6.dp),
        ) {
            if (!usage?.planLabel.isNullOrBlank()) {
                Text(
                    text = usage!!.planLabel!!,
                    color = rgbColor(theme.accent),
                    fontSize = 9.5.sp,
                    fontWeight = FontWeight.SemiBold,
                    maxLines = 1,
                    modifier = Modifier
                        .clip(RoundedCornerShape(4.dp))
                        .background(rgbColor(theme.accent).copy(alpha = if (theme.dark) 0.22f else 0.14f))
                        .padding(horizontal = 5.dp, vertical = 1.dp),
                )
            }
            if (ctxSummaryText != null) {
                Text(
                    text = ctxSummaryText,
                    color = rgbColor(theme.textDim),
                    fontFamily = FontFamily.Monospace,
                    fontSize = 9.5.sp,
                    maxLines = 1,
                )
            }
            if (costText != null) {
                Text(
                    text = costText,
                    color = rgbColor(theme.textFaint),
                    fontFamily = FontFamily.Monospace,
                    fontSize = 9.5.sp,
                    maxLines = 1,
                )
            }
        }

        // Right cluster: quota windows with fuller reset text + probing / usage command hint
        Row(
            modifier = Modifier.horizontalScroll(rememberScrollState()),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(9.dp),
        ) {
            (usage?.quotaWindows ?: emptyList()).take(2).forEach { qw ->
                val fullReset = qw.resetHint?.trim()?.takeIf { it.isNotEmpty() }
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(4.dp),
                ) {
                    UsageMiniProgressBar(percent = qw.usedPercent, widthDp = 22f, theme = theme)
                    Text(
                        text = "${qw.label} ${qw.usedPercent}%",
                        color = if (qw.usedPercent >= 85) rgbColor(theme.blocked) else rgbColor(theme.textDim),
                        fontFamily = FontFamily.Monospace,
                        fontSize = 9.5.sp,
                        maxLines = 1,
                    )
                    if (fullReset != null) {
                        Text(
                            text = fullReset,
                            color = rgbColor(theme.textFaint),
                            fontFamily = FontFamily.Monospace,
                            fontSize = 9.5.sp,
                            maxLines = 1,
                        )
                    }
                }
            }
            if (isProbingUsage) {
                Text(
                    text = "...",
                    color = rgbColor(theme.accent),
                    fontFamily = FontFamily.Monospace,
                    fontSize = 9.5.sp,
                    modifier = Modifier
                        .clip(RoundedCornerShape(4.dp))
                        .background(if (theme.dark) Color.White.copy(alpha = 0.08f) else Color.Black.copy(alpha = 0.06f))
                        .padding(horizontal = 5.dp, vertical = 1.dp),
                )
            } else if (usage == null || usage.quotaWindows.isEmpty()) {
                Text(
                    text = usageCmdHint,
                    color = rgbColor(theme.textFaint),
                    fontFamily = FontFamily.Monospace,
                    fontSize = 9.5.sp,
                    modifier = Modifier
                        .clip(RoundedCornerShape(4.dp))
                        .background(if (theme.dark) Color.White.copy(alpha = 0.08f) else Color.Black.copy(alpha = 0.06f))
                        .padding(horizontal = 5.dp, vertical = 1.dp),
                )
            }
        }
    }
    }

@Composable
private fun UsageMiniProgressBar(
    percent: Int,
    widthDp: Float,
    theme: ThemePalette,
) {
    val clamped = percent.coerceIn(0, 100)
    val fillColor = when {
        clamped >= 90 -> rgbColor(theme.error)
        clamped >= 70 -> rgbColor(theme.blocked)
        else -> rgbColor(theme.online)
    }
    val frac = (clamped / 100f).coerceIn(0f, 1f)
    Box(
        modifier = Modifier
            .width(widthDp.dp)
            .height(4.5.dp)
            .clip(CircleShape)
            .background(if (theme.dark) Color.White.copy(alpha = 0.14f) else Color.Black.copy(alpha = 0.11f)),
    ) {
        if (clamped > 0) {
            Box(
                modifier = Modifier
                    .fillMaxHeight()
                    .fillMaxWidth(frac.coerceAtLeast(0.06f))
                    .clip(CircleShape)
                    .background(fillColor),
            )
        }
    }
}

private fun formatCompactTokensKt(tokens: Long): String = when {
    tokens >= 1_000_000L -> String.format("%.1fM", tokens / 1_000_000.0)
    tokens >= 10_000L -> "${(tokens + 500L) / 1_000L}K"
    tokens >= 1_000L -> String.format("%.1fK", tokens / 1_000.0)
    else -> tokens.toString()
}

private data class AtMentionCandidateKt(
    val path: String,
    val name: String,
    val parent: String,
)

private fun parseActiveAtMentionKt(draft: String): Pair<Int, String>? {
    var i = draft.length - 1
    while (i >= 0) {
        val ch = draft[i]
        if (ch == '@') {
            val prevOk = i == 0 || draft[i - 1].isWhitespace() || draft[i - 1] in "([{\"'`"
            if (!prevOk) return null
            val q = draft.substring(i + 1)
            if (q.contains('\n') || q.contains('\r')) return null
            return i to q
        }
        if (ch.isWhitespace()) return null
        i -= 1
    }
    return null
}

private fun filterAtMentionsKt(
    files: List<String>,
    query: String,
    limit: Int,
): List<AtMentionCandidateKt> {
    if (files.isEmpty() || limit <= 0) return emptyList()
    val q = query.trim().removePrefix("./").lowercase()
    val scored = mutableListOf<Triple<Int, Int, String>>()
    for (p in files) {
        val depth = p.count { it == '/' }
        if (q.isEmpty()) {
            scored.add(Triple(0, depth, p))
            continue
        }
        val low = p.lowercase()
        val nameLow = low.substringAfterLast('/')
        val score = when {
            nameLow == q -> 1000
            nameLow.startsWith(q) -> 850 - nameLow.length.coerceAtMost(80)
            nameLow.contains(q) -> 650 - nameLow.indexOf(q).coerceAtMost(80) - nameLow.length.coerceAtMost(80)
            low.contains(q) -> 450 - low.indexOf(q).coerceAtMost(120) - depth.coerceAtMost(20) * 5
            else -> continue
        }
        scored.add(Triple(score, depth, p))
    }
    scored.sortWith(compareByDescending<Triple<Int, Int, String>> { it.first }.thenBy { it.second }.thenBy { it.third })
    return scored.take(limit).map { (_, _, p) ->
        val slash = p.lastIndexOf('/')
        if (slash >= 0) {
            AtMentionCandidateKt(p, p.substring(slash + 1), p.substring(0, slash))
        } else {
            AtMentionCandidateKt(p, p, "")
        }
    }
}

private fun formatShortModelNameKt(raw: String): String {
    val low = raw.trim().lowercase()
    if (low.startsWith("claude-")) {
        val parts = low.removePrefix("claude-").split("-")
        if (parts.size >= 3 && parts[1].all { it.isDigit() }) {
            return "${parts[0].replaceFirstChar { it.uppercase() }} ${parts[1]}.${parts[2]}"
        }
    }
    if (low.startsWith("gemini-")) {
        return raw.split("-").take(3).joinToString(" ") { it.replaceFirstChar { c -> c.uppercase() } }
    }
    return raw.take(24)
}

internal object TerminalAgentUsageCache {
    data class CachedSession(
        val sessionId: String,
        val sessionPath: String,
        val agentKind: String,
        val cachedAtMs: Long,
    )

    private val map = mutableStateMapOf<String, AgentUsageSummary>()
    private val sessions = java.util.concurrent.ConcurrentHashMap<String, CachedSession>()
    private val revs = java.util.concurrent.ConcurrentHashMap<String, Long>()

    fun get(hostId: String, blockId: String): AgentUsageSummary? = map["$hostId:$blockId"]

    fun set(hostId: String, blockId: String, usage: AgentUsageSummary) {
        val key = "$hostId:$blockId"
        if (map[key] != usage) {
            map[key] = usage
        }
    }

    fun getSession(
        hostId: String,
        blockId: String,
        agentKind: String,
        maxAgeMs: Long = 30_000L,
    ): CachedSession? {
        val item = sessions["$hostId:$blockId"] ?: return null
        if (item.agentKind != agentKind) return null
        if (System.currentTimeMillis() - item.cachedAtMs >= maxAgeMs) return null
        return item
    }

    fun setSession(
        hostId: String,
        blockId: String,
        sessionId: String,
        sessionPath: String,
        agentKind: String,
    ) {
        if (sessionPath.isEmpty()) return
        sessions["$hostId:$blockId"] = CachedSession(
            sessionId = sessionId,
            sessionPath = sessionPath,
            agentKind = agentKind,
            cachedAtMs = System.currentTimeMillis(),
        )
    }

    fun clearSession(hostId: String, blockId: String) {
        val key = "$hostId:$blockId"
        sessions.remove(key)
        revs.remove(key)
    }

    fun getRev(hostId: String, blockId: String): Long? = revs["$hostId:$blockId"]

    fun setRev(hostId: String, blockId: String, rev: Long) {
        revs["$hostId:$blockId"] = rev
    }

    fun clear(hostId: String, blockId: String) {
        val key = "$hostId:$blockId"
        map.remove(key)
        sessions.remove(key)
        revs.remove(key)
    }
}

/**
 * Compact bottom usage & quota strip shown in Terminal mode ONLY when a supported AI agent
 * (`claude`, `codex`, `agy`) is running in the pane.
 */
@Composable
fun TerminalAgentUsageBar(
    hostId: String,
    sessionId: String,
    blockId: String,
    agentKind: String,
    isWorking: Boolean,
    isActive: Boolean,
    theme: ThemePalette,
    modifier: Modifier = Modifier,
) {
    val paneKey = "$hostId:$blockId"
    var usage by remember(paneKey) { mutableStateOf(TerminalAgentUsageCache.get(hostId, blockId)) }
    var isProbingUsage by remember(paneKey) { mutableStateOf(false) }
    var wasWorking by remember(paneKey) { mutableStateOf(isWorking) }
    val latestIsWorking by rememberUpdatedState(isWorking)
    val scope = rememberCoroutineScope()
    val usageCmd = when (agentKind) {
        "codex" -> "/status"
        "omp", "pi" -> "/session"
        else -> "/usage"
    }

    suspend fun pollOnce(forceDiscover: Boolean = false) {
        val cached = if (forceDiscover) null else TerminalAgentUsageCache.getSession(hostId, blockId, agentKind)
        val knownRev = if (forceDiscover) null else TerminalAgentUsageCache.getRev(hostId, blockId)
        RettyNativeBridge.fetchAgentChatSnapshotIfChanged(
            hostId = hostId,
            blockId = blockId,
            sessionId = cached?.sessionId,
            sessionPath = cached?.sessionPath,
            agentKind = agentKind,
            forceReload = false,
            knownRev = knownRev,
        ).onSuccess { snap ->
            if (snap == null) return@onSuccess
            if (snap.sessionPath.isNotEmpty()) {
                TerminalAgentUsageCache.setSession(hostId, blockId, snap.sessionId, snap.sessionPath, snap.agent)
            } else {
                TerminalAgentUsageCache.clearSession(hostId, blockId)
            }
            snap.snapshotRev?.let { TerminalAgentUsageCache.setRev(hostId, blockId, it) }
            val u = snap.usage
            if (u != null && !u.isEmpty) {
                TerminalAgentUsageCache.set(hostId, blockId, u)
                if (usage != u) {
                    usage = u
                }
            }
        }.onFailure {
            TerminalAgentUsageCache.clearSession(hostId, blockId)
        }
    }

    LaunchedEffect(paneKey, agentKind, isActive) {
        TerminalAgentUsageCache.get(hostId, blockId)?.let { usage = it }
        if (!isActive) return@LaunchedEffect
        pollOnce()
        while (true) {
            val delayMs = if (latestIsWorking) 4_000L else 15_000L
            delay(delayMs)
            pollOnce()
        }
    }

    LaunchedEffect(isWorking, isActive) {
        val prev = wasWorking
        wasWorking = isWorking
        if (prev && !isWorking && isActive) {
            delay(900L)
            pollOnce(forceDiscover = true)
        }
    }

    val currentUsage = usage
    if (currentUsage != null && !currentUsage.isEmpty) {
        Column(
            modifier = modifier
                .fillMaxWidth()
                .background(rgbColor(theme.paneBg)),
        ) {
            HorizontalDivider(
                thickness = 0.5.dp,
                color = rgbColor(theme.border).copy(alpha = if (theme.dark) 0.5f else 0.7f),
            )
            val onTapTerminalUsage: () -> Unit = {
                if (!latestIsWorking && !isProbingUsage) {
                    scope.launch {
                        isProbingUsage = true
                        try {
                            RettyNativeBridge.probeAgentChatUsage(
                                hostId = hostId,
                                sessionId = sessionId,
                                blockId = blockId,
                                agentKind = agentKind,
                                activeModel = currentUsage.model,
                                manual = true,
                            ).getOrNull()?.let { fresh ->
                                val merged = currentUsage.mergingQuota(fresh)
                                if (!merged.isEmpty) {
                                    TerminalAgentUsageCache.set(hostId, blockId, merged)
                                    usage = merged
                                }
                            }
                            pollOnce()
                        } finally {
                            isProbingUsage = false
                        }
                    }
                }
            }
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .clickable(enabled = !isProbingUsage) { onTapTerminalUsage() }
                    .padding(horizontal = 10.dp, vertical = 4.5.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                Row(
                    modifier = Modifier.weight(1f),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(5.dp),
                ) {
                    if (!currentUsage.planLabel.isNullOrBlank()) {
                        Text(
                            text = currentUsage.planLabel,
                            color = rgbColor(theme.accent),
                            fontSize = 9.sp,
                            fontWeight = FontWeight.SemiBold,
                            maxLines = 1,
                            modifier = Modifier
                                .clip(RoundedCornerShape(4.dp))
                                .background(rgbColor(theme.accent).copy(alpha = if (theme.dark) 0.22f else 0.14f))
                                .padding(horizontal = 4.5.dp, vertical = 1.dp),
                        )
                    }
                    if (!currentUsage.model.isNullOrBlank()) {
                        Text(
                            text = formatShortModelNameKt(currentUsage.model),
                            color = rgbColor(theme.textDim),
                            fontSize = 9.5.sp,
                            fontWeight = FontWeight.Medium,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                }

                Row(
                    modifier = Modifier.horizontalScroll(rememberScrollState()),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(6.5.dp),
                ) {
                    val ctxPct = currentUsage.contextPercent
                    val ctxTokens = currentUsage.contextTokens
                    if (ctxPct != null) {
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(3.dp),
                        ) {
                            UsageMiniProgressBar(percent = ctxPct, widthDp = 14f, theme = theme)
                            Text(
                                text = if (ctxTokens > 0L) "ctx $ctxPct% ${formatCompactTokensKt(ctxTokens)}" else "ctx $ctxPct%",
                                color = rgbColor(theme.textDim),
                                fontFamily = FontFamily.Monospace,
                                fontSize = 9.sp,
                                maxLines = 1,
                            )
                        }
                    } else if (ctxTokens > 0L) {
                        Text(
                            text = "${formatCompactTokensKt(ctxTokens)} tok",
                            color = rgbColor(theme.textDim),
                            fontFamily = FontFamily.Monospace,
                            fontSize = 9.sp,
                            maxLines = 1,
                        )
                    }

                    currentUsage.quotaWindows.take(2).forEach { qw ->
                        val compactReset = qw.resetHint?.let { formatCompactResetHintKt(it) }?.takeIf { it.isNotEmpty() }
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(3.dp),
                        ) {
                            UsageMiniProgressBar(percent = qw.usedPercent, widthDp = 14f, theme = theme)
                            Text(
                                text = "${qw.label} ${qw.usedPercent}%",
                                color = if (qw.usedPercent >= 85) rgbColor(theme.blocked) else rgbColor(theme.textDim),
                                fontFamily = FontFamily.Monospace,
                                fontSize = 9.sp,
                                maxLines = 1,
                            )
                            if (compactReset != null) {
                                Text(
                                    text = compactReset,
                                    color = rgbColor(theme.textFaint),
                                    fontFamily = FontFamily.Monospace,
                                    fontSize = 8.5.sp,
                                    maxLines = 1,
                                )
                            }
                        }
                    }

                    if (isProbingUsage) {
                        Text(
                            text = "...",
                            color = rgbColor(theme.accent),
                            fontFamily = FontFamily.Monospace,
                            fontSize = 9.sp,
                        )
                    } else if (currentUsage.quotaWindows.isEmpty()) {
                        Text(
                            text = usageCmd,
                            color = rgbColor(theme.textFaint),
                            fontFamily = FontFamily.Monospace,
                            fontSize = 9.sp,
                            modifier = Modifier
                                .clip(RoundedCornerShape(4.dp))
                                .background(if (theme.dark) Color.White.copy(alpha = 0.08f) else Color.Black.copy(alpha = 0.06f))
                                .padding(horizontal = 5.dp, vertical = 1.dp),
                        )
                    }
                }
            }
        }
    }
}

/**
 * Compact Desktop-style stacked 2–3 row progress-bar pill rendered inside the Android Tablet
 * pane titlebar in Terminal mode ONLY when a supported AI agent (`claude`, `codex`, `agy`) is running.
 */
@Composable
fun TerminalAgentUsageHeaderPill(
    hostId: String,
    sessionId: String,
    blockId: String,
    agentKind: String,
    isWorking: Boolean,
    isActive: Boolean,
    pollEnabled: Boolean = true,
    theme: ThemePalette,
    modifier: Modifier = Modifier,
) {
    val paneKey = "$hostId:$blockId"
    val usage = TerminalAgentUsageCache.get(hostId, blockId)
    var isProbingUsage by remember(paneKey) { mutableStateOf(false) }
    var wasWorking by remember(paneKey) { mutableStateOf(isWorking) }
    val latestIsWorking by rememberUpdatedState(isWorking)
    val scope = rememberCoroutineScope()
    val usageCmd = when (agentKind) {
        "codex" -> "/status"
        "omp", "pi" -> "/session"
        else -> "/usage"
    }

    suspend fun pollOnce(forceDiscover: Boolean = false) {
        val cached = if (forceDiscover) null else TerminalAgentUsageCache.getSession(hostId, blockId, agentKind)
        val knownRev = if (forceDiscover) null else TerminalAgentUsageCache.getRev(hostId, blockId)
        RettyNativeBridge.fetchAgentChatSnapshotIfChanged(
            hostId = hostId,
            blockId = blockId,
            sessionId = cached?.sessionId,
            sessionPath = cached?.sessionPath,
            agentKind = agentKind,
            forceReload = false,
            knownRev = knownRev,
        ).onSuccess { snap ->
            if (snap == null) return@onSuccess
            if (snap.sessionPath.isNotEmpty()) {
                TerminalAgentUsageCache.setSession(hostId, blockId, snap.sessionId, snap.sessionPath, snap.agent)
            } else {
                TerminalAgentUsageCache.clearSession(hostId, blockId)
            }
            snap.snapshotRev?.let { TerminalAgentUsageCache.setRev(hostId, blockId, it) }
            val u = snap.usage
            if (u != null && !u.isEmpty) {
                TerminalAgentUsageCache.set(hostId, blockId, u)
            }
        }.onFailure {
            TerminalAgentUsageCache.clearSession(hostId, blockId)
        }
    }

    LaunchedEffect(paneKey, agentKind, isActive, pollEnabled) {
        if (!isActive) return@LaunchedEffect
        if (!pollEnabled) {
            if (TerminalAgentUsageCache.get(hostId, blockId) == null) {
                pollOnce()
            }
            return@LaunchedEffect
        }
        pollOnce()
        while (true) {
            val delayMs = if (latestIsWorking) 4_000L else 15_000L
            delay(delayMs)
            pollOnce()
        }
    }

    LaunchedEffect(isWorking, isActive, pollEnabled) {
        val prev = wasWorking
        wasWorking = isWorking
        if (prev && !isWorking && isActive && pollEnabled) {
            delay(900L)
            pollOnce(forceDiscover = true)
        }
    }

    val currentUsage = usage
    if (currentUsage != null && !currentUsage.isEmpty) {
        val rows = buildList {
            currentUsage.contextPercent?.let { pct ->
                val tokHint = if (currentUsage.contextTokens > 0L) formatCompactTokensKt(currentUsage.contextTokens) else null
                add(Triple("ctx", pct, tokHint))
            }
            currentUsage.quotaWindows.take(2).forEach { qw ->
                val rh = qw.resetHint?.let { formatCompactResetHintKt(it) }?.takeIf { it.isNotEmpty() }
                add(Triple(qw.label, qw.usedPercent, rh))
            }
        }
        val hasAnyHint = rows.any { it.third != null }
        val rowCount = rows.size
        val rowHDp = when {
            rowCount >= 3 -> 8.5.dp
            rowCount == 2 -> 10.dp
            else -> 18.dp
        }
        val barWDp = if (rowCount >= 3) 24.dp else 28.dp
        val barHDp = when {
            rowCount >= 3 -> 3.dp
            rowCount == 2 -> 3.5.dp
            else -> 4.dp
        }
        val fontSp = when {
            rowCount >= 3 -> 8.sp
            rowCount == 2 -> 8.5.sp
            else -> 9.5.sp
        }
        val lineHeightSp = when {
            rowCount >= 3 -> 8.5.sp
            rowCount == 2 -> 10.sp
            else -> 12.sp
        }
        val rowGapDp = when {
            rowCount >= 3 -> 0.5.dp
            rowCount == 2 -> 1.5.dp
            else -> 0.dp
        }
        val pillBg = if (isProbingUsage) {
            rgbColor(theme.accent).copy(alpha = if (theme.dark) 0.22f else 0.14f)
        } else if (theme.dark) {
            Color.White.copy(alpha = 0.06f)
        } else {
            Color.Black.copy(alpha = 0.05f)
        }

        Column(
            modifier = modifier
                .clip(RoundedCornerShape(5.5.dp))
                .background(pillBg)
                .clickable(enabled = !isProbingUsage) {
                    if (!latestIsWorking && !isProbingUsage) {
                        scope.launch {
                            isProbingUsage = true
                            try {
                                RettyNativeBridge.probeAgentChatUsage(
                                    hostId = hostId,
                                    sessionId = sessionId,
                                    blockId = blockId,
                                    agentKind = agentKind,
                                    activeModel = currentUsage.model,
                                    manual = true,
                                ).getOrNull()?.let { fresh ->
                                    val merged = currentUsage.mergingQuota(fresh)
                                    if (!merged.isEmpty) {
                                        TerminalAgentUsageCache.set(hostId, blockId, merged)
                                    }
                                }
                                pollOnce()
                            } finally {
                                isProbingUsage = false
                            }
                        }
                    }
                }
                .padding(horizontal = 6.dp, vertical = if (rowCount >= 3) 1.dp else 2.dp),
            verticalArrangement = Arrangement.spacedBy(rowGapDp),
        ) {
            if (rows.isNotEmpty()) {
                rows.forEach { (lbl, rawPct, hint) ->
                    val pct = rawPct.coerceIn(0, 100)
                    val fillColor = when {
                        pct >= 90 -> rgbColor(theme.error)
                        pct >= 70 -> rgbColor(theme.blocked)
                        else -> rgbColor(theme.online)
                    }
                    val pctColor = if (pct >= 85) rgbColor(theme.blocked) else rgbColor(theme.textDim)
                    val frac = (pct / 100f).coerceIn(0f, 1f)
                    Row(
                        modifier = Modifier.height(rowHDp),
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(3.5.dp),
                    ) {
                        Text(
                            text = lbl,
                            color = rgbColor(theme.textFaint),
                            fontFamily = FontFamily.Monospace,
                            fontSize = fontSp,
                            lineHeight = lineHeightSp,
                            maxLines = 1,
                            modifier = Modifier.width(if (rowCount >= 2) 15.dp else 18.dp),
                        )
                        Box(
                            modifier = Modifier
                                .width(barWDp)
                                .height(barHDp)
                                .clip(CircleShape)
                                .background(if (theme.dark) Color.White.copy(alpha = 0.14f) else Color.Black.copy(alpha = 0.11f)),
                        ) {
                            if (pct > 0) {
                                Box(
                                    modifier = Modifier
                                        .fillMaxHeight()
                                        .fillMaxWidth(frac.coerceAtLeast(0.07f))
                                        .clip(CircleShape)
                                        .background(fillColor),
                                )
                            }
                        }
                        Text(
                            text = "$pct%",
                            color = pctColor,
                            fontFamily = FontFamily.Monospace,
                            fontSize = fontSp,
                            lineHeight = lineHeightSp,
                            maxLines = 1,
                            textAlign = TextAlign.End,
                            modifier = Modifier.width(if (rowCount >= 2) 21.dp else 25.dp),
                        )
                        if (hasAnyHint) {
                            Text(
                                text = hint ?: "",
                                color = rgbColor(theme.textFaint),
                                fontFamily = FontFamily.Monospace,
                                fontSize = (fontSp.value - 0.5f).coerceAtLeast(7f).sp,
                                lineHeight = lineHeightSp,
                                maxLines = 1,
                                textAlign = TextAlign.End,
                                modifier = Modifier.widthIn(min = if (rowCount >= 2) 30.dp else 36.dp),
                            )
                        }
                    }
                }
            } else {
                Text(
                    text = if (currentUsage.contextTokens > 0L) {
                        "${formatCompactTokensKt(currentUsage.contextTokens)} tok"
                    } else {
                        usageCmd
                    },
                    color = rgbColor(theme.textDim),
                    fontFamily = FontFamily.Monospace,
                    fontSize = 9.5.sp,
                    maxLines = 1,
                )
            }
        }
    }
}

private fun androidLocalizedEffortLabel(effort: String, fallback: String, isZh: Boolean): String {
    if (!isZh) return fallback
    return when (effort.lowercase()) {
        "none" -> "关闭 (Off)"
        "minimal" -> "极低 (Minimal)"
        "low" -> "低 (Low)"
        "medium" -> "中 (Medium)"
        "high" -> "高 (High)"
        "xhigh" -> "极高 (XHigh)"
        "max" -> "最高 (Max)"
        "ultra" -> "极限 (Ultra)"
        else -> fallback
    }
}

private fun androidModelMatchesActive(opt: AgentModelOption, activeRaw: String): Boolean {
    val active = activeRaw.trim()
    if (active.isEmpty()) return false
    val aLow = active.lowercase()
    val idLow = opt.id.trim().lowercase()
    val lblLow = opt.label.trim().lowercase()
    if (aLow == idLow || aLow == lblLow) return true
    if (opt.effortVariants.any { it.modelId?.equals(active, ignoreCase = true) == true }) {
        return true
    }
    val aBase = aLow.substringBefore('(').trim()
    if (aBase.isNotEmpty() && aBase == lblLow) return true
    val aShort = formatShortModelNameKt(active).lowercase()
    val lblShort = formatShortModelNameKt(opt.label).lowercase()
    val idShort = formatShortModelNameKt(opt.id).lowercase()
    return aShort.isNotEmpty() && (aShort == lblShort || aShort == idShort)
}

@Composable
private fun ModelPickerBottomSheetContent(
    catalog: AgentModelCatalog?,
    isLoading: Boolean,
    errorMessage: String?,
    activeAgentKey: String,
    activeModelRaw: String,
    activeEffortRaw: String,
    theme: ThemePalette,
    lang: AppLanguage,
    onSelect: (String?, String?, String?) -> Unit,
    onRefresh: () -> Unit,
    onOpenTerminalPicker: () -> Unit,
    onClose: () -> Unit,
) {
    val isZh = lang.resolvedCode == "zh-Hans"
    var searchQuery by remember { mutableStateOf("") }
    val allModels = catalog?.models.orEmpty()
    val filteredModels = remember(allModels, searchQuery) {
        val q = searchQuery.trim().lowercase()
        if (q.isEmpty()) allModels
        else allModels.filter { opt ->
            opt.label.lowercase().contains(q) ||
                opt.id.lowercase().contains(q) ||
                (opt.group?.lowercase()?.contains(q) == true) ||
                (opt.description?.lowercase()?.contains(q) == true)
        }
    }

    Column(
        modifier = Modifier
            .fillMaxWidth()
            .heightIn(max = 560.dp)
            .padding(horizontal = 16.dp)
            .padding(bottom = 20.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp),
    ) {
        // Header
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                text = if (isZh) "切换模型" else "Switch Model",
                color = rgbColor(theme.text),
                fontSize = 16.sp,
                fontWeight = FontWeight.SemiBold,
                modifier = Modifier.weight(1f),
            )
            Box(
                modifier = Modifier
                    .clip(RoundedCornerShape(7.dp))
                    .clickable(enabled = !isLoading) { onRefresh() }
                    .padding(horizontal = 8.dp, vertical = 5.dp),
                contentAlignment = Alignment.Center,
            ) {
                if (isLoading) {
                    CircularProgressIndicator(
                        modifier = Modifier.size(14.dp),
                        strokeWidth = 1.8.dp,
                        color = rgbColor(theme.accent),
                    )
                } else {
                    Icon(
                        imageVector = Icons.Rounded.Refresh,
                        contentDescription = null,
                        tint = rgbColor(theme.textDim),
                        modifier = Modifier.size(17.dp),
                    )
                }
            }
            Spacer(Modifier.width(4.dp))
            Box(
                modifier = Modifier
                    .clip(RoundedCornerShape(7.dp))
                    .clickable { onClose() }
                    .padding(horizontal = 8.dp, vertical = 5.dp),
            ) {
                Text(
                    text = if (isZh) "关闭" else "Done",
                    color = rgbColor(theme.accent),
                    fontSize = 13.5.sp,
                    fontWeight = FontWeight.Medium,
                )
            }
        }

        // Optional Search Field for large catalogs
        if (allModels.size > 8) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(10.dp))
                    .background(rgbColor(theme.paneHeaderBg))
                    .border(0.7.dp, rgbColor(theme.borderSubtle), RoundedCornerShape(10.dp))
                    .padding(horizontal = 10.dp, vertical = 8.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                Icon(
                    imageVector = Icons.Rounded.Search,
                    contentDescription = null,
                    tint = rgbColor(theme.textFaint),
                    modifier = Modifier.size(16.dp),
                )
                Box(modifier = Modifier.weight(1f)) {
                    if (searchQuery.isEmpty()) {
                        Text(
                            text = if (isZh) "筛选模型…" else "Filter models…",
                            color = rgbColor(theme.textFaint),
                            fontSize = 13.5.sp,
                        )
                    }
                    BasicTextField(
                        value = searchQuery,
                        onValueChange = { searchQuery = it },
                        singleLine = true,
                        textStyle = TextStyle(color = rgbColor(theme.text), fontSize = 13.5.sp),
                        cursorBrush = SolidColor(rgbColor(theme.accent)),
                        modifier = Modifier.fillMaxWidth(),
                    )
                }
                if (searchQuery.isNotEmpty()) {
                    Icon(
                        imageVector = Icons.Rounded.Close,
                        contentDescription = null,
                        tint = rgbColor(theme.textFaint),
                        modifier = Modifier
                            .size(16.dp)
                            .clickable { searchQuery = "" },
                    )
                }
            }
        }

        // Model List
        LazyColumn(
            modifier = Modifier
                .fillMaxWidth()
                .weight(1f, fill = false),
            verticalArrangement = Arrangement.spacedBy(7.dp),
        ) {
            if (isLoading && filteredModels.isEmpty()) {
                item {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(vertical = 26.dp),
                        horizontalArrangement = Arrangement.Center,
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        CircularProgressIndicator(
                            modifier = Modifier.size(16.dp),
                            strokeWidth = 2.dp,
                            color = rgbColor(theme.accent),
                        )
                        Spacer(Modifier.width(10.dp))
                        Text(
                            text = if (isZh) "正在获取可用模型…" else "Fetching available models…",
                            color = rgbColor(theme.textDim),
                            fontSize = 13.sp,
                        )
                    }
                }
            } else if (filteredModels.isEmpty()) {
                item {
                    Text(
                        text = errorMessage ?: if (isZh) "未发现可用模型" else "No available models found",
                        color = rgbColor(theme.textFaint),
                        fontSize = 13.sp,
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(vertical = 20.dp),
                        textAlign = TextAlign.Center,
                    )
                }
            } else {
                var lastGroup: String? = null
                filteredModels.forEachIndexed { idx, opt ->
                    if (opt.group != lastGroup) {
                        lastGroup = opt.group
                        val grp = opt.group
                        if (!grp.isNullOrBlank()) {
                            item(key = "grp-$idx-$grp") {
                                Text(
                                    text = grp,
                                    color = rgbColor(theme.textFaint),
                                    fontSize = 11.sp,
                                    fontWeight = FontWeight.SemiBold,
                                    modifier = Modifier.padding(
                                        start = 4.dp,
                                        top = if (idx == 0) 2.dp else 6.dp,
                                        bottom = 1.dp,
                                    ),
                                )
                            }
                        }
                    }
                    item(key = "opt-$idx-${opt.id}") {
                        val isCur = androidModelMatchesActive(opt, activeModelRaw)
                        val defaultVariant = if (opt.effortVariants.isNotEmpty()) {
                            opt.effortVariants.firstOrNull {
                                activeEffortRaw.isNotEmpty() && it.label.equals(activeEffortRaw, ignoreCase = true)
                            } ?: opt.defaultEffort?.let { de ->
                                opt.effortVariants.firstOrNull { it.effort.equals(de, ignoreCase = true) }
                            } ?: opt.effortVariants.first()
                        } else {
                            null
                        }
                        val cardShape = RoundedCornerShape(11.dp)
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(cardShape)
                                .background(
                                    if (isCur) {
                                        rgbColor(theme.accent).copy(alpha = if (theme.dark) 0.16f else 0.10f)
                                    } else {
                                        rgbColor(theme.paneHeaderBg)
                                    },
                                )
                                .border(
                                    0.7.dp,
                                    if (isCur) rgbColor(theme.accent).copy(alpha = 0.45f) else rgbColor(theme.borderSubtle),
                                    cardShape,
                                )
                                .clickable {
                                    val targetId = defaultVariant?.modelId ?: opt.id
                                    val targetEffort = if (activeAgentKey == "codex") defaultVariant?.effort else null
                                    onSelect(targetId, opt.label, targetEffort)
                                }
                                .padding(horizontal = 12.dp, vertical = 10.dp),
                            verticalArrangement = Arrangement.spacedBy(7.dp),
                        ) {
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(8.dp),
                            ) {
                                Column(modifier = Modifier.weight(1f)) {
                                    Text(
                                        text = opt.label,
                                        color = if (isCur) rgbColor(theme.accent) else rgbColor(theme.text),
                                        fontSize = 14.sp,
                                        fontWeight = if (isCur) FontWeight.SemiBold else FontWeight.Medium,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis,
                                    )
                                    if (!opt.description.isNullOrBlank()) {
                                        Text(
                                            text = opt.description,
                                            color = rgbColor(theme.textFaint),
                                            fontSize = 11.5.sp,
                                            maxLines = 1,
                                            overflow = TextOverflow.Ellipsis,
                                        )
                                    }
                                }
                                if (isCur) {
                                    Icon(
                                        imageVector = Icons.Rounded.Check,
                                        contentDescription = null,
                                        tint = rgbColor(theme.accent),
                                        modifier = Modifier.size(16.dp),
                                    )
                                }
                            }

                            if (opt.effortVariants.isNotEmpty()) {
                                Row(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .horizontalScroll(rememberScrollState()),
                                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                                ) {
                                    opt.effortVariants.forEach { ev ->
                                        val evActive = isCur &&
                                            activeEffortRaw.isNotEmpty() &&
                                            ev.label.equals(activeEffortRaw, ignoreCase = true)
                                        Text(
                                            text = ev.label,
                                            color = if (evActive) Color.White else rgbColor(theme.textDim),
                                            fontSize = 11.5.sp,
                                            fontWeight = if (evActive) FontWeight.SemiBold else FontWeight.Medium,
                                            modifier = Modifier
                                                .clip(CircleShape)
                                                .background(
                                                    if (evActive) {
                                                        rgbColor(theme.accent)
                                                    } else if (theme.dark) {
                                                        Color.White.copy(alpha = 0.09f)
                                                    } else {
                                                        Color.Black.copy(alpha = 0.06f)
                                                    },
                                                )
                                                .clickable {
                                                    val mid = ev.modelId ?: opt.id
                                                    val eff = if (ev.modelId == null) ev.effort else null
                                                    onSelect(mid, opt.label, eff)
                                                }
                                                .padding(horizontal = 10.dp, vertical = 4.5.dp),
                                        )
                                    }
                                }
                            }
                        }
                    }
                }
            }

            item(key = "open-terminal-fallback") {
                HorizontalDivider(
                    color = rgbColor(theme.borderSubtle),
                    modifier = Modifier.padding(vertical = 4.dp),
                )
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(8.dp))
                        .clickable { onOpenTerminalPicker() }
                        .padding(horizontal = 8.dp, vertical = 10.dp),
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    Icon(
                        imageVector = Icons.Rounded.Terminal,
                        contentDescription = null,
                        tint = rgbColor(theme.textFaint),
                        modifier = Modifier.size(15.dp),
                    )
                    Text(
                        text = if (activeAgentKey == "opencode") {
                            if (isZh) "在终端中打开 /models…" else "Open /models in terminal…"
                        } else {
                            if (isZh) "在终端中打开 /model…" else "Open /model in terminal…"
                        },
                        color = rgbColor(theme.textFaint),
                        fontSize = 13.sp,
                    )
                }
            }
        }
    }
}
