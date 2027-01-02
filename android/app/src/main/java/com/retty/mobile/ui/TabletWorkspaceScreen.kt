package com.retty.mobile.ui

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.view.HapticFeedbackConstants
import android.view.inputmethod.InputMethodManager
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.gestures.detectDragGesturesAfterLongPress
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.ime
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.material3.IconButton
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Forum
import androidx.compose.material.icons.rounded.Terminal
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.compositionLocalOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawWithContent
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.layout.positionInRoot
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.retty.mobile.model.HostState
import com.retty.mobile.model.LayoutNodeState
import com.retty.mobile.model.OrderedPaneRef
import com.retty.mobile.model.SessionState
import com.retty.mobile.model.WindowViewState
import com.retty.mobile.model.rgbColor
import com.retty.mobile.nativebridge.DetectedLinkKind
import com.retty.mobile.nativebridge.DetectedTerminalLink
import com.retty.mobile.nativebridge.RettyNativeBridge
import kotlin.math.roundToInt

private enum class PaneDropZone {
    LEFT, RIGHT, TOP, BOTTOM, CENTER
}

private sealed class ActiveWorkspaceDrag {
    abstract val pointerRoot: Offset
    abstract val title: String
    abstract val glyph: String

    data class Tab(
        val hostId: String,
        val sessionId: String,
        val windowId: String,
        override val title: String,
        override val glyph: String,
        override val pointerRoot: Offset,
        val targetBeforeWindowId: String? = null,
        val insertIndicatorRootRect: Rect? = null,
        val targetOrderChanged: Boolean = false,
    ) : ActiveWorkspaceDrag()

    data class Pane(
        val hostId: String,
        val sessionId: String,
        val sourceWindowId: String,
        val blockId: String,
        override val title: String,
        override val glyph: String,
        override val pointerRoot: Offset,
        val hoverTabWindowId: String? = null,
        val hoverPaneBlockId: String? = null,
        val hoverPaneZone: PaneDropZone? = null,
        val hoverPreviewRootRect: Rect? = null,
    ) : ActiveWorkspaceDrag()
}

private class WorkspaceDragController {
    var rootOrigin by mutableStateOf(Offset.Zero)
    val tabBounds = mutableStateMapOf<String, Rect>()
    val paneBounds = mutableStateMapOf<String, Rect>()
    var active by mutableStateOf<ActiveWorkspaceDrag?>(null)

    fun startTabDrag(
        hostId: String,
        sessionId: String,
        windowId: String,
        title: String,
        glyph: String,
        pointerRoot: Offset,
        orderedWindowIds: List<String>,
    ) {
        active = computeTabDragState(
            ActiveWorkspaceDrag.Tab(
                hostId = hostId,
                sessionId = sessionId,
                windowId = windowId,
                title = title,
                glyph = glyph,
                pointerRoot = pointerRoot,
            ),
            orderedWindowIds,
        )
    }

    fun updateTabDrag(delta: Offset, orderedWindowIds: List<String>) {
        val cur = active as? ActiveWorkspaceDrag.Tab ?: return
        active = computeTabDragState(cur.copy(pointerRoot = cur.pointerRoot + delta), orderedWindowIds)
    }

    private fun computeTabDragState(
        tab: ActiveWorkspaceDrag.Tab,
        orderedWindowIds: List<String>,
    ): ActiveWorkspaceDrag.Tab {
        val x = tab.pointerRoot.x
        val visibleBounds = orderedWindowIds.mapNotNull { wid -> tabBounds[wid]?.let { wid to it } }
        if (visibleBounds.isEmpty()) return tab

        var insertBefore: String? = null
        var indicatorX: Float? = null
        var indicatorTop = visibleBounds.first().second.top
        var indicatorBottom = visibleBounds.first().second.bottom

        for ((wid, rect) in visibleBounds) {
            if (x < rect.center.x) {
                insertBefore = wid
                indicatorX = rect.left
                indicatorTop = rect.top
                indicatorBottom = rect.bottom
                break
            }
        }
        if (indicatorX == null) {
            val last = visibleBounds.last().second
            indicatorX = last.right
            indicatorTop = last.top
            indicatorBottom = last.bottom
            insertBefore = null
        }

        // Check if dropping here would actually change tab order
        val curIdx = orderedWindowIds.indexOf(tab.windowId)
        val changed = when {
            curIdx < 0 -> false
            insertBefore == tab.windowId -> false
            insertBefore == null -> curIdx != orderedWindowIds.lastIndex
            else -> orderedWindowIds.getOrNull(curIdx + 1) != insertBefore
        }

        val indRect = if (changed) {
            Rect(indicatorX - 2f, indicatorTop + 4f, indicatorX + 2f, indicatorBottom - 4f)
        } else {
            null
        }
        return tab.copy(
            targetBeforeWindowId = insertBefore,
            insertIndicatorRootRect = indRect,
            targetOrderChanged = changed,
        )
    }

    fun finishTabDrag(onMoveWindow: (hostId: String, sessionId: String, windowId: String, beforeWindowId: String?) -> Unit) {
        val cur = active as? ActiveWorkspaceDrag.Tab
        active = null
        if (cur != null && cur.targetOrderChanged) {
            onMoveWindow(cur.hostId, cur.sessionId, cur.windowId, cur.targetBeforeWindowId)
        }
    }

    fun startPaneDrag(
        hostId: String,
        sessionId: String,
        sourceWindowId: String,
        blockId: String,
        title: String,
        glyph: String,
        pointerRoot: Offset,
    ) {
        active = computePaneDragState(
            ActiveWorkspaceDrag.Pane(
                hostId = hostId,
                sessionId = sessionId,
                sourceWindowId = sourceWindowId,
                blockId = blockId,
                title = title,
                glyph = glyph,
                pointerRoot = pointerRoot,
            )
        )
    }

    fun updatePaneDrag(delta: Offset) {
        val cur = active as? ActiveWorkspaceDrag.Pane ?: return
        active = computePaneDragState(cur.copy(pointerRoot = cur.pointerRoot + delta))
    }

    private fun computePaneDragState(pane: ActiveWorkspaceDrag.Pane): ActiveWorkspaceDrag.Pane {
        val pt = pane.pointerRoot

        // 1. Check if pointer is hovering over another Tab pill (move pane into that tab!)
        for ((wid, rect) in tabBounds) {
            if (wid != pane.sourceWindowId && rect.inflate(4f).contains(pt)) {
                return pane.copy(
                    hoverTabWindowId = wid,
                    hoverPaneBlockId = null,
                    hoverPaneZone = null,
                    hoverPreviewRootRect = null,
                )
            }
        }

        // 2. Check if pointer is hovering over another Pane card (Left/Right/Top/Bottom split or Center swap)
        for ((bid, rect) in paneBounds) {
            if (bid == pane.blockId || !rect.contains(pt)) continue
            val w = rect.width.coerceAtLeast(1f)
            val h = rect.height.coerceAtLeast(1f)
            val nx = ((pt.x - rect.left) / w).coerceIn(0f, 1f)
            val ny = ((pt.y - rect.top) / h).coerceIn(0f, 1f)

            val dLeft = nx
            val dRight = 1f - nx
            val dTop = ny
            val dBottom = 1f - ny
            val minEdge = minOf(dLeft, dRight, dTop, dBottom)
            val zone = if (minEdge < 0.28f) {
                when (minEdge) {
                    dLeft -> PaneDropZone.LEFT
                    dRight -> PaneDropZone.RIGHT
                    dTop -> PaneDropZone.TOP
                    else -> PaneDropZone.BOTTOM
                }
            } else {
                PaneDropZone.CENTER
            }

            val previewRect = when (zone) {
                PaneDropZone.LEFT -> Rect(rect.left, rect.top, rect.left + w * 0.5f, rect.bottom)
                PaneDropZone.RIGHT -> Rect(rect.left + w * 0.5f, rect.top, rect.right, rect.bottom)
                PaneDropZone.TOP -> Rect(rect.left, rect.top, rect.right, rect.top + h * 0.5f)
                PaneDropZone.BOTTOM -> Rect(rect.left, rect.top + h * 0.5f, rect.right, rect.bottom)
                PaneDropZone.CENTER -> rect
            }

            return pane.copy(
                hoverTabWindowId = null,
                hoverPaneBlockId = bid,
                hoverPaneZone = zone,
                hoverPreviewRootRect = previewRect,
            )
        }

        return pane.copy(
            hoverTabWindowId = null,
            hoverPaneBlockId = null,
            hoverPaneZone = null,
            hoverPreviewRootRect = null,
        )
    }

    fun finishPaneDrag(
        session: SessionState?,
        onMoveBlock: (hostId: String, sessionId: String, blockId: String, anchorBlockId: String, direction: String, side: String) -> Unit,
        onSwapBlocks: (hostId: String, sessionId: String, blockId: String, otherBlockId: String) -> Unit,
        onFocusPane: (hostId: String, sessionId: String, windowId: String, blockId: String) -> Unit,
    ) {
        val cur = active as? ActiveWorkspaceDrag.Pane
        active = null
        if (cur == null) return

        val targetTab = cur.hoverTabWindowId
        if (targetTab != null && session != null) {
            val anchor = session.orderedPanes.firstOrNull { it.windowId == targetTab }?.blockId
            if (anchor != null && anchor != cur.blockId) {
                onMoveBlock(cur.hostId, cur.sessionId, cur.blockId, anchor, "horizontal", "after")
                onFocusPane(cur.hostId, cur.sessionId, targetTab, cur.blockId)
            }
            return
        }

        val targetBlock = cur.hoverPaneBlockId ?: return
        val zone = cur.hoverPaneZone ?: return
        when (zone) {
            PaneDropZone.LEFT ->
                onMoveBlock(cur.hostId, cur.sessionId, cur.blockId, targetBlock, "horizontal", "before")
            PaneDropZone.RIGHT ->
                onMoveBlock(cur.hostId, cur.sessionId, cur.blockId, targetBlock, "horizontal", "after")
            PaneDropZone.TOP ->
                onMoveBlock(cur.hostId, cur.sessionId, cur.blockId, targetBlock, "vertical", "before")
            PaneDropZone.BOTTOM ->
                onMoveBlock(cur.hostId, cur.sessionId, cur.blockId, targetBlock, "vertical", "after")
            PaneDropZone.CENTER ->
                onSwapBlocks(cur.hostId, cur.sessionId, cur.blockId, targetBlock)
        }
        onFocusPane(cur.hostId, cur.sessionId, cur.sourceWindowId, cur.blockId)
    }

    fun cancel() {
        active = null
    }
}

/**
 * Wide / Tablet / Unfolded Foldable Screen (>= 700dp) matching macOS & iPadOS Retty:
 *   - Seamless unified background (NO split lines between sidebar & panel or tab bar & panes)
 *   - Level 1: Collapsible Left Sidebar with frosted glass header & bottom controls
 *   - Level 2: Dynamic shrinking Capsule Tab Bar with touch-and-hold drag to reorder tabs
 *   - Level 3: Recursive Split Panes with macOS Retty Notched Corner Cutout, WorkingIconGlow,
 *     and touch-and-hold pane header drag to re-layout (Left/Right/Top/Bottom split, Center swap,
 *     or drop onto another tab!)
 */
@Composable
fun TabletWorkspaceScreen(
    state: UiState,
    viewModel: RettyViewModel,
    modifier: Modifier = Modifier,
) {
    val theme = state.theme
    val lang = state.appLanguage
    val host = state.activeHost
    val session = state.activeSession
    val activeWindow = state.activeWindow
    val dragController = remember { WorkspaceDragController() }
    val density = LocalDensity.current
    val context = LocalContext.current
    val rootView = LocalView.current
    val focusManager = LocalFocusManager.current
    val keyboardController = LocalSoftwareKeyboardController.current
    val scope = rememberCoroutineScope()
    val focusedSurfaceRef = remember { arrayOfNulls<com.retty.mobile.terminal.TerminalSurfaceView>(1) }
    val draftsByPane = remember { mutableStateMapOf<String, String>() }
    var inputFocusTick by remember { mutableIntStateOf(0) }

    val activePane = remember(session, activeWindow, state.focusedBlockId) {
        session?.orderedPanes?.firstOrNull { it.blockId == state.focusedBlockId }
            ?: session?.orderedPanes?.firstOrNull { it.windowId == activeWindow?.windowId }
            ?: session?.orderedPanes?.firstOrNull()
    }
    val activePaneChatActive = activePane != null && state.isAgentChatActive(activePane.hostId, activePane.blockId)
    val imeVisible = state.imeVisible || WindowInsets.ime.getBottom(density) > 0
    val showAccessoryBar = activePane != null && imeVisible && !activePaneChatActive

    LaunchedEffect(activePaneChatActive) {
        if (activePaneChatActive) {
            inputFocusTick = 0
        }
    }

    // Clear stale bounds when switching session or tab
    LaunchedEffect(session?.sessionId, activeWindow?.windowId) {
        dragController.paneBounds.clear()
        dragController.tabBounds.clear()
    }

    CompositionLocalProvider(
        LocalTabletInputFieldRequest provides { inputFocusTick++ },
        LocalTabletFocusedSurfaceSink provides { v -> focusedSurfaceRef[0] = v },
    ) {
    Box(
        modifier = modifier
            .fillMaxSize()
            .background(rgbColor(theme.workspaceBg))
            .statusBarsPadding()
            .navigationBarsPadding()
            .imePadding()
            .onGloballyPositioned { coords ->
                dragController.rootOrigin = coords.positionInRoot()
            },
    ) {
        Column(modifier = Modifier.fillMaxSize()) {
            Row(modifier = Modifier.weight(1f).fillMaxWidth()) {
                // Level 1: Collapsible macOS-style Left Sidebar (NO split line!)
            if (state.sidebarVisibleOnTablet) {
                SidebarPane(
                    state = state,
                    viewModel = viewModel,
                    isCompact = false,
                    modifier = Modifier
                        .width(288.dp)
                        .fillMaxHeight(),
                )
            }

            // Right Workspace: Level 2 (Tab Bar — hidden when Vertical Tabs + Sidebar open) + optional Search Bar + Level 3 (Split Panes)
            Column(
                modifier = Modifier
                    .weight(1f)
                    .fillMaxHeight()
                    .background(rgbColor(theme.workspaceBg)),
            ) {
                val showTopBar = !state.verticalTabs || !state.sidebarVisibleOnTablet
                if (showTopBar) {
                    // Level 2: Dynamic Shrinking Horizontal Capsule Tab Bar (or compact collapsed-sidebar bar in Vertical Tabs mode)
                    TabletTabBar(
                        state = state,
                        host = host,
                        session = session,
                        activeWindow = activeWindow,
                        dragController = dragController,
                        viewModel = viewModel,
                    )
                }

                // Optional inline scrollback search bar on tablet
                if (state.searchOpen) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(horizontal = 10.dp, vertical = 4.dp)
                            .clip(RoundedCornerShape(10.dp))
                            .background(rgbColor(theme.sidebarHover))
                            .padding(horizontal = 10.dp, vertical = 5.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        RettyIcons.Search(tint = rgbColor(theme.textFaint), size = 14.dp)
                        Spacer(Modifier.width(8.dp))
                        BasicTextField(
                            value = state.searchQuery,
                            onValueChange = { viewModel.updateSearchQuery(it) },
                            singleLine = true,
                            textStyle = TextStyle(color = rgbColor(theme.text), fontSize = 13.sp),
                            cursorBrush = SolidColor(rgbColor(theme.accent)),
                            modifier = Modifier.weight(1f),
                            decorationBox = { inner ->
                                if (state.searchQuery.isEmpty()) {
                                    Text(
                                        L10n.tr("pane.find_placeholder", lang),
                                        color = rgbColor(theme.textFaint),
                                        fontSize = 13.sp,
                                    )
                                }
                                inner()
                            },
                        )
                        IconButton(onClick = { viewModel.stepSearch(false) }, modifier = Modifier.size(28.dp)) {
                            RettyIcons.ArrowUp(tint = rgbColor(theme.text), size = 13.5.dp)
                        }
                        IconButton(onClick = { viewModel.stepSearch(true) }, modifier = Modifier.size(28.dp)) {
                            RettyIcons.ArrowDown(tint = rgbColor(theme.text), size = 13.5.dp)
                        }
                        IconButton(onClick = { viewModel.setSearchOpen(false) }, modifier = Modifier.size(28.dp)) {
                            RettyIcons.Close(tint = rgbColor(theme.textDim), size = 12.5.dp)
                        }
                    }
                }

                // Level 3: Tiled & Floating Split Panes
                Box(
                    modifier = Modifier
                        .weight(1f)
                        .fillMaxWidth()
                        .padding(
                            start = 6.dp,
                            end = 8.dp,
                            top = if (state.verticalTabs && state.sidebarVisibleOnTablet) 8.dp else 2.dp,
                            bottom = if (showAccessoryBar) 4.dp else 8.dp,
                        ),
                ) {
                    if (host == null || session == null || activeWindow == null) {
                        Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                            Text(
                                text = if (state.workspace.hosts.isEmpty()) {
                                    L10n.tr("tablet.empty_no_hosts", lang)
                                } else {
                                    L10n.tr("tablet.empty_select_session", lang)
                                },
                                color = rgbColor(theme.textDim),
                                fontSize = 14.sp,
                            )
                        }
                    } else {
                        val zoomedId = activeWindow.zoomedBlockId
                        val tiledLayer = activeWindow.layers.firstOrNull { it.kind != "floating" }
                        val floatingLayers = activeWindow.layers.filter { it.kind == "floating" }
                        val anchorTiledId = tiledLayer?.blocks?.firstOrNull()?.blockId

                        if (zoomedId != null) {
                            TabletPaneCard(
                                host = host,
                                session = session,
                                window = activeWindow,
                                blockId = zoomedId,
                                isZoomed = true,
                                isFloating = false,
                                anchorTiledBlockId = anchorTiledId,
                                state = state,
                                dragController = dragController,
                                viewModel = viewModel,
                                modifier = Modifier.fillMaxSize(),
                            )
                        } else if (tiledLayer?.layout != null) {
                            RecursiveSplitTree(
                                node = tiledLayer.layout,
                                host = host,
                                session = session,
                                window = activeWindow,
                                anchorTiledBlockId = anchorTiledId,
                                state = state,
                                dragController = dragController,
                                viewModel = viewModel,
                                modifier = Modifier.fillMaxSize(),
                            )
                        } else {
                            val firstBlock = tiledLayer?.blocks?.firstOrNull()?.blockId
                            if (firstBlock != null) {
                                TabletPaneCard(
                                    host = host,
                                    session = session,
                                    window = activeWindow,
                                    blockId = firstBlock,
                                    isZoomed = false,
                                    isFloating = false,
                                    anchorTiledBlockId = anchorTiledId,
                                    state = state,
                                    dragController = dragController,
                                    viewModel = viewModel,
                                    modifier = Modifier.fillMaxSize(),
                                )
                            }
                        }

                        // Floating pane overlays
                        if (zoomedId == null && floatingLayers.isNotEmpty()) {
                            BoxWithConstraints(modifier = Modifier.fillMaxSize()) {
                                val totalW = constraints.maxWidth.toFloat()
                                val totalH = constraints.maxHeight.toFloat()
                                floatingLayers.forEach { fl ->
                                    val bid = fl.blocks.firstOrNull()?.blockId ?: return@forEach
                                    val x = ((fl.bounds.getOrNull(0) ?: 0.15) * totalW).roundToInt()
                                    val y = ((fl.bounds.getOrNull(1) ?: 0.15) * totalH).roundToInt()
                                    val w = ((fl.bounds.getOrNull(2) ?: 0.55) * maxWidth.value).dp
                                    val h = ((fl.bounds.getOrNull(3) ?: 0.55) * maxHeight.value).dp
                                    TabletPaneCard(
                                        host = host,
                                        session = session,
                                        window = activeWindow,
                                        blockId = bid,
                                        isZoomed = false,
                                        isFloating = true,
                                        anchorTiledBlockId = anchorTiledId,
                                        state = state,
                                        dragController = dragController,
                                        viewModel = viewModel,
                                        modifier = Modifier
                                            .offset { IntOffset(x, y) }
                                            .size(w, h)
                                            .shadow(12.dp, RoundedCornerShape(12.dp)),
                                    )
                                }
                            }
                        }
                    }

                    // Floating Selection Action Pill (overlaid so entering/leaving selection NEVER resizes panes or snaps scrollback to bottom!)
                    if (state.selectionActive && activePane != null) {
                        FloatingSelectionActionPill(
                            theme = theme,
                            lang = lang,
                            onCopy = {
                                val txt = RettyNativeBridge.nativeSelectionText(activePane.hostId, activePane.blockId)
                                if (!txt.isNullOrEmpty()) {
                                    val cm = context.getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager
                                    cm?.setPrimaryClip(ClipData.newPlainText("Terminal", txt))
                                    viewModel.showToast(L10n.tr("pane.copied", lang))
                                }
                                RettyNativeBridge.nativeSelectionClear(activePane.hostId, activePane.blockId)
                                viewModel.setSelectionActive(false)
                            },
                            onClear = {
                                RettyNativeBridge.nativeSelectionClear(activePane.hostId, activePane.blockId)
                                viewModel.setSelectionActive(false)
                            },
                            modifier = Modifier
                                .align(Alignment.BottomCenter)
                                .padding(bottom = 12.dp),
                        )
                    }
                }

                // Keyboard Helper Bar matching iOS (Esc, Tab, Ctrl, Alt, 4-way Arrow Joystick, Paste, ^C, ^D, Clear, /, -, |, Hide Keyboard)
                // Spans full width above the keyboard in both portrait (vertical) and landscape (horizontal) tablet orientations!
            }
        }

        if (activePane != null && state.terminalInputField && !activePaneChatActive) {
            val pKey = "${activePane.hostId}:${activePane.blockId}"
            TerminalInputFieldBar(
                paneKey = pKey,
                value = draftsByPane[pKey].orEmpty(),
                onValueChange = { draftsByPane[pKey] = it },
                theme = theme,
                lang = lang,
                focusRequestTick = inputFocusTick,
                onFocusRequestConsumed = { inputFocusTick = 0 },
                onCommit = { text, sendEnter ->
                    commitTerminalInput(
                        scope = scope,
                        hostId = activePane.hostId,
                        sessionId = activePane.sessionId,
                        blockId = activePane.blockId,
                        text = text,
                        sendEnter = sendEnter,
                        surface = focusedSurfaceRef[0],
                    )
                },
                onCollapse = {
                    val wasImeOpen = imeVisible
                    viewModel.setTerminalInputField(false)
                    focusManager.clearFocus()
                    if (wasImeOpen) {
                        focusedSurfaceRef[0]?.requestFocusAndShowIme()
                    }
                },
            )
        }

        if (showAccessoryBar && activePane != null) {
            TerminalAccessoryBar(
                hostId = activePane.hostId,
                sessionId = activePane.sessionId,
                blockId = activePane.blockId,
                theme = theme,
                lang = lang,
                ctrlArmed = state.ctrlArmed,
                altArmed = state.altArmed,
                selectionActive = state.selectionActive,
                inputFieldEnabled = state.terminalInputField,
                onToggleInputField = {
                    val next = !state.terminalInputField
                    viewModel.setTerminalInputField(next)
                    if (next) {
                        focusedSurfaceRef[0]?.clearFocus()
                        inputFocusTick++
                    } else {
                        focusManager.clearFocus()
                        focusedSurfaceRef[0]?.requestFocusAndShowIme()
                    }
                },
                onToggleCtrl = { viewModel.toggleCtrlArmed() },
                onToggleAlt = { viewModel.toggleAltArmed() },
                onSendKey = { keyName, mods ->
                    val effectiveMods = mods or (if (state.ctrlArmed) 2 else 0) or (if (state.altArmed) 4 else 0)
                    RettyNativeBridge.nativeSendKey(
                        activePane.hostId,
                        activePane.sessionId,
                        activePane.blockId,
                        keyName,
                        effectiveMods,
                        "",
                    )
                    if (mods == 0 && (state.ctrlArmed || state.altArmed)) {
                        viewModel.clearStickyMods()
                    }
                },
                onCopySelection = {
                    val txt = RettyNativeBridge.nativeSelectionText(activePane.hostId, activePane.blockId)
                    if (!txt.isNullOrEmpty()) {
                        val cm = context.getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager
                        cm?.setPrimaryClip(ClipData.newPlainText("Terminal", txt))
                    }
                    RettyNativeBridge.nativeSelectionClear(activePane.hostId, activePane.blockId)
                    viewModel.setSelectionActive(false)
                },
                onPaste = {
                    val cm = context.getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager
                    val txt = cm?.primaryClip?.getItemAt(0)?.coerceToText(context)?.toString()
                    if (!txt.isNullOrEmpty()) {
                        RettyNativeBridge.nativeSendPaste(
                            activePane.hostId,
                            activePane.sessionId,
                            activePane.blockId,
                            txt,
                        )
                    }
                },
                onClear = {
                    viewModel.clearPane(activePane.hostId, activePane.sessionId, activePane.blockId)
                },
                onHideKeyboard = {
                    focusManager.clearFocus()
                    keyboardController?.hide()
                    val imm = context.getSystemService(Context.INPUT_METHOD_SERVICE) as? InputMethodManager
                    imm?.hideSoftInputFromWindow(rootView.windowToken, 0)
                },
            )
        }
        }

        // Collapsed-Sidebar Session Switcher Floating Popup
        if (state.sessionSwitcherOpen && !state.sidebarVisibleOnTablet) {
            TabletSessionSwitcherPopup(
                state = state,
                viewModel = viewModel,
                onDismiss = { viewModel.setSessionSwitcherOpen(false) },
            )
        }

        // Drag-and-Drop Live Preview & Floating Ghost Overlay
        val activeDrag = dragController.active
        if (activeDrag != null) {
            val origin = dragController.rootOrigin
            val accentColor = rgbColor(theme.accent)

            // 1. Tab reorder vertical insertion indicator
            if (activeDrag is ActiveWorkspaceDrag.Tab) {
                activeDrag.insertIndicatorRootRect?.let { r ->
                    val barW = 3.dp
                    val barWPx = with(density) { barW.toPx() }
                    val localLeft = (r.center.x - origin.x - barWPx * 0.5f).roundToInt()
                    val localTop = (r.top - origin.y).roundToInt()
                    val hDp = with(density) { r.height.coerceAtLeast(18f).toDp() }
                    Box(
                        modifier = Modifier
                            .offset { IntOffset(localLeft, localTop) }
                            .size(barW, hDp)
                            .clip(CircleShape)
                            .background(accentColor),
                    )
                }
            }

            // 2. Pane drop-zone split / swap preview highlight
            if (activeDrag is ActiveWorkspaceDrag.Pane) {
                activeDrag.hoverPreviewRootRect?.let { r ->
                    val localLeft = (r.left - origin.x).roundToInt()
                    val localTop = (r.top - origin.y).roundToInt()
                    val wDp = with(density) { r.width.coerceAtLeast(16f).toDp() }
                    val hDp = with(density) { r.height.coerceAtLeast(16f).toDp() }
                    Box(
                        modifier = Modifier
                            .offset { IntOffset(localLeft, localTop) }
                            .size(wDp, hDp)
                            .clip(RoundedCornerShape(12.dp))
                            .background(accentColor.copy(alpha = 0.22f))
                            .border(2.dp, accentColor.copy(alpha = 0.85f), RoundedCornerShape(12.dp)),
                    )
                }
            }

            // 3. Floating drag ghost pill tracking finger (lifted slightly above finger for visibility)
            val ghostX = (activeDrag.pointerRoot.x - origin.x - with(density) { 70.dp.toPx() }).roundToInt()
            val ghostY = (activeDrag.pointerRoot.y - origin.y - with(density) { 46.dp.toPx() }).roundToInt()
            val ghostBg = if (theme.dark) rgbColor(theme.sidebarActive).copy(alpha = 0.94f) else Color.White.copy(alpha = 0.95f)
            Row(
                modifier = Modifier
                    .offset { IntOffset(ghostX, ghostY) }
                    .shadow(14.dp, CircleShape)
                    .clip(CircleShape)
                    .background(ghostBg)
                    .border(1.dp, accentColor.copy(alpha = 0.85f), CircleShape)
                    .padding(horizontal = 12.dp, vertical = 7.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                ProgramGlyphCard(
                    glyph = activeDrag.glyph,
                    theme = theme,
                    size = 18.dp,
                    ringColor = ghostBg,
                )
                Spacer(Modifier.width(7.dp))
                Text(
                    text = activeDrag.title,
                    color = rgbColor(theme.text),
                    fontSize = 12.5.sp,
                    fontWeight = FontWeight.SemiBold,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.widthIn(max = 180.dp),
                )
            }
        }
    }
    }
}

private val LocalTabletInputFieldRequest = compositionLocalOf<(() -> Unit)?> { null }
private val LocalTabletFocusedSurfaceSink =
    compositionLocalOf<((com.retty.mobile.terminal.TerminalSurfaceView) -> Unit)?> { null }

@Composable
private fun TabletTabBar(
    state: UiState,
    host: HostState?,
    session: SessionState?,
    activeWindow: WindowViewState?,
    dragController: WorkspaceDragController,
    viewModel: RettyViewModel,
) {
    val theme = state.theme
    val lang = state.appLanguage
    val tabScroll = rememberScrollState()
    val density = LocalDensity.current
    val view = LocalView.current

    val trackBg = if (theme.dark) {
        rgbColor(theme.paneBg).copy(alpha = 0.66f)
    } else {
        rgbColor(theme.sidebarHover).copy(alpha = 0.72f)
    }
    val trackBorder = if (theme.dark) {
        Color.White.copy(alpha = 0.10f)
    } else {
        rgbColor(theme.border).copy(alpha = 0.45f)
    }
    val activePillBg = if (theme.dark) rgbColor(theme.sidebarActive) else Color.White
    val activePillBorder = if (theme.dark) {
        Color.White.copy(alpha = 0.12f)
    } else {
        rgbColor(theme.border).copy(alpha = 0.55f)
    }
    val sepColor = if (theme.dark) Color.White.copy(alpha = 0.12f) else Color.Black.copy(alpha = 0.12f)

    Row(
        modifier = Modifier
            .fillMaxWidth()
            .height(48.dp)
            .background(rgbColor(theme.workspaceBg))
            .padding(horizontal = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (!state.sidebarVisibleOnTablet) {
            FrostedGlassCircleButton(
                theme = theme,
                size = 32.dp,
                onClick = { viewModel.setActionMenuOpen(true) },
            ) {
                RettyIcons.Command(tint = rgbColor(theme.textDim), size = 14.dp)
            }
            Spacer(Modifier.width(6.dp))
            FrostedGlassCircleButton(
                theme = theme,
                size = 32.dp,
                onClick = { viewModel.toggleTabletSidebar() },
            ) {
                RettyIcons.Sidebar(tint = rgbColor(theme.textDim), size = 14.5.dp)
            }
            Spacer(Modifier.width(8.dp))
            TabletSessionSwitcherButton(
                state = state,
                host = host,
                session = session,
                activeWindow = activeWindow,
                onClick = { viewModel.setSessionSwitcherOpen(!state.sessionSwitcherOpen) },
            )
            Spacer(Modifier.width(10.dp))
        }

        BoxWithConstraints(
            modifier = Modifier.weight(1f),
            contentAlignment = Alignment.CenterStart,
        ) {
            val availableW = maxWidth
            val windows = session?.windows.orEmpty()
            val orderedWindowIds = remember(windows) { windows.map { it.windowId } }

            if (!state.verticalTabs && host != null && session != null && windows.isNotEmpty()) {
                val count = windows.size
                val innerPadding = 6.dp
                val maxTabW = 216.dp
                val minTabW = 108.dp
                val idealW = ((availableW - innerPadding) / count.coerceAtLeast(1))
                val tabWidth = idealW.coerceIn(minTabW, maxTabW)
                val capsuleWidth = (tabWidth * count + innerPadding).coerceAtMost(availableW)

                val activeIdx = windows.indexOfFirst { it.windowId == activeWindow?.windowId }.coerceAtLeast(0)
                LaunchedEffect(activeIdx, tabWidth) {
                    val targetPx = with(density) { (tabWidth * activeIdx).toPx() }.roundToInt()
                    if (tabScroll.maxValue > 0) {
                        tabScroll.animateScrollTo(targetPx.coerceIn(0, tabScroll.maxValue))
                    }
                }

                Box(
                    modifier = Modifier
                        .width(capsuleWidth)
                        .height(34.dp)
                        .clip(CircleShape)
                        .background(trackBg)
                        .border(0.75.dp, trackBorder, CircleShape)
                        .padding(2.5.dp),
                ) {
                    Row(
                        modifier = Modifier
                            .fillMaxSize()
                            .clip(CircleShape)
                            .horizontalScroll(tabScroll),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        windows.forEachIndexed { idx, win ->
                            val selected = win.windowId == activeWindow?.windowId
                            val prevSelected = idx > 0 && windows[idx - 1].windowId == activeWindow?.windowId
                            if (idx > 0 && !selected && !prevSelected) {
                                Box(
                                    modifier = Modifier
                                        .width(1.dp)
                                        .height(14.dp)
                                        .background(sepColor),
                                )
                            }

                            val panesInWin = session.orderedPanes.filter { it.windowId == win.windowId }
                            val activeBlockIdForWin = state.lastFocusedBlockByWindow[win.windowId]
                                ?: if (selected) state.focusedBlockId else win.focusedBlockId
                            val repPane = panesInWin.firstOrNull { it.blockId == activeBlockIdForWin }
                                ?: panesInWin.firstOrNull { it.blockId == win.focusedBlockId }
                                ?: panesInWin.firstOrNull()

                            val customWinLabel = win.label?.trim()
                                ?.takeIf { it.isNotEmpty() && !it.startsWith("Window ", ignoreCase = true) }
                            val repMeta = repPane?.let { host.blocks[it.blockId] }
                            val tabTitle = repMeta?.title?.takeIf { it.isNotBlank() }
                                ?: repPane?.paneTitle?.takeIf { it.isNotBlank() }
                                ?: customWinLabel
                                ?: L10n.fmt("common.tab_index", lang, idx + 1)

                            val primaryGlyph = repPane?.let { host.blocks[it.blockId]?.glyph } ?: "terminal"
                            val tabGlyphs = buildList {
                                if (repPane != null) {
                                    add(primaryGlyph)
                                }
                                for (p in panesInWin) {
                                    if (p.blockId != repPane?.blockId) {
                                        add(host.blocks[p.blockId]?.glyph ?: "terminal")
                                    }
                                }
                            }.ifEmpty { listOf("terminal") }

                            val tabRingColor = if (selected) activePillBg else rgbColor(if (theme.dark) theme.paneBg else theme.sidebarHover)
                            val badge = panesInWin
                                .mapNotNull { statusBadgeColor(it.statusState, it.unseen, theme) }
                                .firstOrNull()

                            val isBeingDragged = (dragController.active as? ActiveWorkspaceDrag.Tab)?.windowId == win.windowId
                            val isPaneDropHover = (dragController.active as? ActiveWorkspaceDrag.Pane)?.hoverTabWindowId == win.windowId

                            Row(
                                modifier = Modifier
                                    .width(tabWidth)
                                    .fillMaxHeight()
                                    .onGloballyPositioned { coords ->
                                        dragController.tabBounds[win.windowId] = coords.boundsInRoot()
                                    }
                                    .alpha(if (isBeingDragged) 0.35f else 1f)
                                    .clip(CircleShape)
                                    .then(
                                        when {
                                            isPaneDropHover -> Modifier
                                                .background(rgbColor(theme.accent).copy(alpha = 0.22f))
                                                .border(1.5.dp, rgbColor(theme.accent), CircleShape)
                                            selected -> Modifier
                                                .background(activePillBg)
                                                .border(0.75.dp, activePillBorder, CircleShape)
                                            else -> Modifier
                                        }
                                    )
                                    .pointerInput(host.id, session.sessionId, win.windowId, orderedWindowIds, tabTitle, primaryGlyph) {
                                        detectDragGesturesAfterLongPress(
                                            onDragStart = { localOffset ->
                                                if (windows.size <= 1) return@detectDragGesturesAfterLongPress
                                                view.performHapticFeedback(HapticFeedbackConstants.LONG_PRESS)
                                                val rect = dragController.tabBounds[win.windowId]
                                                val rootPt = if (rect != null) rect.topLeft + localOffset else localOffset
                                                dragController.startTabDrag(
                                                    hostId = host.id,
                                                    sessionId = session.sessionId,
                                                    windowId = win.windowId,
                                                    title = tabTitle,
                                                    glyph = primaryGlyph,
                                                    pointerRoot = rootPt,
                                                    orderedWindowIds = orderedWindowIds,
                                                )
                                            },
                                            onDrag = { change, dragAmount ->
                                                if (dragController.active is ActiveWorkspaceDrag.Tab) {
                                                    change.consume()
                                                    dragController.updateTabDrag(dragAmount, orderedWindowIds)
                                                }
                                            },
                                            onDragEnd = {
                                                dragController.finishTabDrag { hId, sId, wId, beforeId ->
                                                    viewModel.moveWindow(hId, sId, wId, beforeId)
                                                }
                                            },
                                            onDragCancel = { dragController.cancel() },
                                        )
                                    }
                                    .clickable { viewModel.selectWindow(host.id, session.sessionId, win.windowId) }
                                    .padding(horizontal = 9.dp),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                HorizontalStackedTabGlyphs(
                                    glyphs = tabGlyphs,
                                    theme = theme,
                                    ringColor = tabRingColor,
                                    tileSize = 16.5.dp,
                                    statusColor = badge,
                                )
                                Spacer(Modifier.width(6.dp))
                                Text(
                                    text = tabTitle,
                                    color = if (selected) rgbColor(theme.text) else rgbColor(theme.textDim),
                                    fontSize = 12.sp,
                                    fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                    modifier = Modifier.weight(1f),
                                )
                                if (panesInWin.size > 1) {
                                    Spacer(Modifier.width(4.dp))
                                    Text(
                                        text = "${panesInWin.size}",
                                        color = rgbColor(theme.textFaint),
                                        fontSize = 10.sp,
                                    )
                                }
                                Spacer(Modifier.width(4.dp))
                                Box(
                                    modifier = Modifier
                                        .size(18.dp)
                                        .clip(CircleShape)
                                        .clickable { viewModel.closeWindow(host.id, session.sessionId, win.windowId) },
                                    contentAlignment = Alignment.Center,
                                ) {
                                    RettyIcons.Close(tint = rgbColor(theme.textFaint), size = 10.5.dp)
                                }
                            }
                        }
                    }
                }
            }
        }

        if (host != null && session != null) {
            Spacer(Modifier.width(8.dp))
            FrostedGlassCircleButton(
                theme = theme,
                size = 32.dp,
                onClick = { viewModel.newTab(host.id, session.sessionId, state.focusedBlockId) },
            ) {
                RettyIcons.Plus(tint = rgbColor(theme.textDim), size = 14.5.dp)
            }
            Spacer(Modifier.width(6.dp))
            FrostedGlassCircleButton(
                theme = theme,
                size = 32.dp,
                onClick = {
                    viewModel.newFloatingPane(
                        host.id,
                        session.sessionId,
                        activeWindow?.windowId,
                        state.focusedBlockId,
                    )
                },
            ) {
                RettyIcons.NewFloat(tint = rgbColor(theme.textDim), size = 14.5.dp)
            }
        }
        Spacer(Modifier.width(6.dp))
        FrostedGlassCircleButton(
            theme = theme,
            size = 32.dp,
            onClick = { viewModel.setTabletPhoneMode(true) },
        ) {
            RettyIcons.PhoneMode(tint = rgbColor(theme.textDim), size = 14.5.dp)
        }
    }
}

@Composable
private fun TabletSessionSwitcherButton(
    state: UiState,
    host: HostState?,
    session: SessionState?,
    activeWindow: WindowViewState?,
    onClick: () -> Unit,
) {
    val theme = state.theme
    val lang = state.appLanguage
    val open = state.sessionSwitcherOpen
    val verticalTabs = state.verticalTabs

    val pillBg = when {
        open -> if (theme.dark) rgbColor(theme.sidebarActive) else Color.White
        theme.dark -> rgbColor(theme.paneBg).copy(alpha = 0.72f)
        else -> rgbColor(theme.sidebarHover).copy(alpha = 0.80f)
    }
    val pillBorder = when {
        open -> rgbColor(theme.accent)
        theme.dark -> Color.White.copy(alpha = 0.12f)
        else -> rgbColor(theme.border).copy(alpha = 0.55f)
    }

    val repPane = remember(session, activeWindow, state.focusedBlockId) {
        if (session == null || activeWindow == null) null
        else {
            val panes = session.orderedPanes.filter { it.windowId == activeWindow.windowId }
            panes.firstOrNull { it.blockId == state.focusedBlockId } ?: panes.firstOrNull()
        }
    }
    val repMeta = repPane?.let { host?.blocks?.get(it.blockId) }
    val leadGlyph = repMeta?.glyph ?: "terminal"
    val sessionLabel = session?.label ?: L10n.tr("switcher.title", lang)
    val tabLabel = remember(verticalTabs, activeWindow, repMeta, repPane) {
        if (!verticalTabs || activeWindow == null) null
        else {
            activeWindow.label?.trim()?.takeIf { it.isNotEmpty() && !it.startsWith("Window ", ignoreCase = true) }
                ?: repMeta?.statusTitle?.takeIf { it.isNotBlank() }
                ?: repMeta?.title?.takeIf { it.isNotBlank() }
                ?: repPane?.paneTitle?.takeIf { it.isNotBlank() }
        }
    }

    Row(
        modifier = Modifier
            .height(32.dp)
            .widthIn(max = if (verticalTabs) 280.dp else 196.dp)
            .clip(CircleShape)
            .background(pillBg)
            .border(0.75.dp, pillBorder, CircleShape)
            .clickable { onClick() }
            .padding(horizontal = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (session != null) {
            ProgramGlyphCard(
                glyph = leadGlyph,
                theme = theme,
                size = 16.dp,
                ringColor = pillBg,
            )
        } else {
            RettyIcons.Globe(tint = rgbColor(theme.textDim), size = 13.5.dp)
        }
        Spacer(Modifier.width(6.dp))
        Text(
            text = sessionLabel,
            color = rgbColor(theme.text),
            fontSize = 12.sp,
            fontWeight = FontWeight.SemiBold,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = if (tabLabel != null) Modifier.widthIn(max = 110.dp) else Modifier.weight(1f, fill = false),
        )
        if (tabLabel != null) {
            Spacer(Modifier.width(4.dp))
            Text(
                text = "·",
                color = rgbColor(theme.textFaint),
                fontSize = 11.5.sp,
            )
            Spacer(Modifier.width(4.dp))
            Text(
                text = tabLabel,
                color = rgbColor(theme.textDim),
                fontSize = 11.5.sp,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f, fill = false),
            )
        }
        Spacer(Modifier.width(5.dp))
        RettyIcons.ArrowDown(
            tint = rgbColor(if (open) theme.text else theme.textDim),
            size = 11.dp,
        )
    }
}

@Composable
internal fun TabletSessionSwitcherPopup(
    state: UiState,
    viewModel: RettyViewModel,
    onDismiss: () -> Unit,
    enterCompactPane: Boolean = false,
) {
    val theme = state.theme
    val lang = state.appLanguage
    val verticalTabs = state.verticalTabs
    var filterText by remember { mutableStateOf("") }
    val query = filterText.trim().lowercase()

    val visibleHosts = remember(state.workspace.hosts, query) {
        state.workspace.hosts.mapNotNull { host ->
            if (query.isEmpty()) {
                host to host.sessions
            } else {
                val matched = host.sessions.filter { s ->
                    host.label.lowercase().contains(query) ||
                        s.label.lowercase().contains(query) ||
                        s.windows.any { it.label?.lowercase()?.contains(query) == true } ||
                        s.orderedPanes.any { p ->
                            p.paneTitle.lowercase().contains(query) ||
                                p.program.lowercase().contains(query) ||
                                (p.pwd?.lowercase()?.contains(query) == true)
                        }
                }
                if (matched.isNotEmpty() || (host.sessions.isEmpty() && host.label.lowercase().contains(query))) {
                    host to matched
                } else {
                    null
                }
            }
        }
    }

    // Full-screen translucent scrim; tapping outside closes the popup cleanly
    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(Color.Black.copy(alpha = 0.14f))
            .clickable(
                interactionSource = remember { MutableInteractionSource() },
                indication = null,
                onClick = onDismiss,
            ),
    ) {
        Column(
            modifier = Modifier
                .padding(start = 12.dp, end = 12.dp, top = 50.dp)
                .widthIn(max = 380.dp)
                .fillMaxWidth()
                .heightIn(max = 520.dp)
                .shadow(18.dp, RoundedCornerShape(14.dp))
                .clip(RoundedCornerShape(14.dp))
                .background(rgbColor(theme.sidebarBg))
                .border(0.75.dp, rgbColor(theme.border), RoundedCornerShape(14.dp))
                .clickable(
                    interactionSource = remember { MutableInteractionSource() },
                    indication = null,
                    onClick = {},
                ),
        ) {
            // Header
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 14.dp, vertical = 10.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    text = L10n.tr(if (verticalTabs) "switcher.title_with_tabs" else "switcher.title", lang),
                    color = rgbColor(theme.text),
                    fontSize = 13.5.sp,
                    fontWeight = FontWeight.SemiBold,
                    modifier = Modifier.weight(1f),
                )
                Row(
                    modifier = Modifier
                        .clip(RoundedCornerShape(7.dp))
                        .background(rgbColor(theme.sidebarHover))
                        .clickable {
                            onDismiss()
                            if (enterCompactPane) {
                                viewModel.backToSidebar()
                            } else if (!state.sidebarVisibleOnTablet) {
                                viewModel.toggleTabletSidebar()
                            }
                        }
                        .padding(horizontal = 8.dp, vertical = 5.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    RettyIcons.Sidebar(tint = rgbColor(theme.textDim), size = 13.dp)
                    Spacer(Modifier.width(5.dp))
                    Text(
                        text = L10n.tr("switcher.sidebar", lang),
                        color = rgbColor(theme.textDim),
                        fontSize = 11.5.sp,
                        fontWeight = FontWeight.Medium,
                    )
                }
            }

            Box(Modifier.fillMaxWidth().height(0.75.dp).background(rgbColor(theme.borderSubtle)))

            // Filter input
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 12.dp, vertical = 8.dp)
                    .height(34.dp)
                    .clip(RoundedCornerShape(8.dp))
                    .background(rgbColor(theme.paneBg))
                    .border(
                        0.75.dp,
                        rgbColor(if (query.isEmpty()) theme.borderSubtle else theme.accent),
                        RoundedCornerShape(8.dp),
                    )
                    .padding(horizontal = 10.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                RettyIcons.Search(tint = rgbColor(theme.textDim), size = 13.dp)
                Spacer(Modifier.width(7.dp))
                Box(modifier = Modifier.weight(1f), contentAlignment = Alignment.CenterStart) {
                    if (filterText.isEmpty()) {
                        Text(
                            text = L10n.tr(
                                if (verticalTabs) "switcher.filter_with_tabs" else "switcher.filter_placeholder",
                                lang,
                            ),
                            color = rgbColor(theme.textFaint),
                            fontSize = 12.5.sp,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                    BasicTextField(
                        value = filterText,
                        onValueChange = { filterText = it },
                        singleLine = true,
                        textStyle = TextStyle(color = rgbColor(theme.text), fontSize = 12.5.sp),
                        cursorBrush = SolidColor(rgbColor(theme.accent)),
                        modifier = Modifier.fillMaxWidth(),
                    )
                }
                if (filterText.isNotEmpty()) {
                    Box(
                        modifier = Modifier
                            .size(20.dp)
                            .clip(CircleShape)
                            .clickable { filterText = "" },
                        contentAlignment = Alignment.Center,
                    ) {
                        RettyIcons.Close(tint = rgbColor(theme.textDim), size = 10.5.dp)
                    }
                }
            }

            Box(Modifier.fillMaxWidth().height(0.75.dp).background(rgbColor(theme.borderSubtle)))

            // Scrollable Hosts & Sessions (+ nested tabs in Vertical Tabs mode)
            LazyColumn(
                modifier = Modifier
                    .fillMaxWidth()
                    .weight(1f, fill = false)
                    .padding(8.dp),
                verticalArrangement = Arrangement.spacedBy(3.dp),
            ) {
                if (visibleHosts.isEmpty()) {
                    item(key = "sw_empty") {
                        Box(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(vertical = 28.dp),
                            contentAlignment = Alignment.Center,
                        ) {
                            Text(
                                text = L10n.tr(if (query.isEmpty()) "hosts.empty_title" else "switcher.no_matches", lang),
                                color = rgbColor(theme.textDim),
                                fontSize = 13.sp,
                            )
                        }
                    }
                } else {
                    visibleHosts.forEachIndexed { hIdx, (host, sessions) ->
                        val isOnline = host.status == "online"
                        item(key = "sw_host_${host.id}") {
                            Column(modifier = Modifier.fillMaxWidth()) {
                                if (hIdx > 0) {
                                    Box(
                                        Modifier
                                            .fillMaxWidth()
                                            .padding(vertical = 4.dp)
                                            .height(0.75.dp)
                                            .background(rgbColor(theme.borderSubtle))
                                    )
                                }
                                Row(
                                    modifier = Modifier
                                        .fillMaxWidth()
                                        .padding(horizontal = 8.dp, vertical = 4.dp),
                                    verticalAlignment = Alignment.CenterVertically,
                                ) {
                                    Box(modifier = Modifier.size(18.dp), contentAlignment = Alignment.Center) {
                                        RettyIcons.Globe(
                                            tint = if (isOnline) rgbColor(theme.textDim) else rgbColor(theme.textFaint),
                                            size = 13.dp,
                                        )
                                        HostStatusDot(
                                            status = host.status,
                                            errorTimedOut = host.id in state.hostErrorTimedOut,
                                            theme = theme,
                                            size = 5.5.dp,
                                            modifier = Modifier.align(Alignment.BottomEnd),
                                        )
                                    }
                                    Spacer(Modifier.width(7.dp))
                                    Text(
                                        text = host.label,
                                        color = rgbColor(theme.textDim),
                                        fontSize = 11.5.sp,
                                        fontWeight = FontWeight.SemiBold,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis,
                                        modifier = Modifier.weight(1f),
                                    )
                                    if (host.usingBackup && isOnline) {
                                        Text(
                                            text = L10n.tr("host.backup_badge", lang),
                                            color = rgbColor(theme.accent),
                                            fontSize = 9.sp,
                                            fontWeight = FontWeight.SemiBold,
                                            modifier = Modifier
                                                .clip(RoundedCornerShape(4.dp))
                                                .background(rgbColor(theme.accent).copy(alpha = 0.14f))
                                                .padding(horizontal = 5.dp, vertical = 1.dp),
                                        )
                                        Spacer(Modifier.width(4.dp))
                                    }
                                    val displayMetrics = if (state.hostMetricsStyle == "off") {
                                        null
                                    } else {
                                        host.metrics ?: state.cachedHostMetrics[host.id]
                                    }
                                    val hostTimedOut = host.id in state.hostErrorTimedOut
                                    if ((isOnline || !hostTimedOut) && displayMetrics != null) {
                                        Box(modifier = Modifier.graphicsLayer { alpha = if (isOnline) 1f else 0.55f }) {
                                            HostMetricsBadge(
                                                metrics = displayMetrics,
                                                style = state.hostMetricsStyle,
                                                theme = theme,
                                                compact = false,
                                                onTap = {
                                                    val isZh = lang.resolvedCode == "zh-Hans"
                                                    viewModel.showToast("${host.label} · ${displayMetrics.formattedDetail(isZh)}")
                                                },
                                            )
                                        }
                                        Spacer(Modifier.width(4.dp))
                                    }
                                    Box(
                                        modifier = Modifier
                                            .size(24.dp)
                                            .clip(RoundedCornerShape(6.dp))
                                            .clickable {
                                                if (isOnline) {
                                                    onDismiss()
                                                    viewModel.newSession(host.id)
                                                } else {
                                                    viewModel.reconnectHost(host.id)
                                                }
                                            },
                                        contentAlignment = Alignment.Center,
                                    ) {
                                        if (isOnline) {
                                            RettyIcons.Plus(tint = rgbColor(theme.textDim), size = 12.5.dp)
                                        } else {
                                            RettyIcons.Refresh(tint = rgbColor(theme.textDim), size = 12.dp)
                                        }
                                    }
                                }
                            }
                        }

                        sessions.forEach { session ->
                            val isSel = state.selectedHostId == host.id && state.selectedSessionId == session.sessionId
                            if (verticalTabs) {
                                item(key = "sw_sess_${host.id}_${session.sessionId}") {
                                    Row(
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .padding(start = 10.dp, end = 6.dp, top = 5.dp, bottom = 2.dp)
                                            .clickable {
                                                onDismiss()
                                                viewModel.openSession(host.id, session.sessionId, enterCompactPane = enterCompactPane)
                                            },
                                        verticalAlignment = Alignment.CenterVertically,
                                    ) {
                                        Text(
                                            text = session.label,
                                            color = rgbColor(theme.textDim),
                                            fontSize = 12.sp,
                                            fontWeight = FontWeight.Medium,
                                            maxLines = 1,
                                            overflow = TextOverflow.Ellipsis,
                                            modifier = Modifier.weight(1f),
                                        )
                                        if (isSel) {
                                            Box(
                                                modifier = Modifier
                                                    .size(22.dp)
                                                    .clip(RoundedCornerShape(6.dp))
                                                    .clickable {
                                                        onDismiss()
                                                        viewModel.newFloatingPane(
                                                            host.id,
                                                            session.sessionId,
                                                            state.activeWindow?.windowId,
                                                            state.focusedBlockId,
                                                        )
                                                    },
                                                contentAlignment = Alignment.Center,
                                            ) {
                                                RettyIcons.NewFloat(tint = rgbColor(theme.textDim), size = 12.5.dp)
                                            }
                                            Spacer(Modifier.width(2.dp))
                                        }
                                        Box(
                                            modifier = Modifier
                                                .size(22.dp)
                                                .clip(RoundedCornerShape(6.dp))
                                                .clickable {
                                                    onDismiss()
                                                    viewModel.newTab(
                                                        host.id,
                                                        session.sessionId,
                                                        if (isSel) state.focusedBlockId else null,
                                                    )
                                                },
                                            contentAlignment = Alignment.Center,
                                        ) {
                                            RettyIcons.Plus(tint = rgbColor(theme.textDim), size = 12.dp)
                                        }
                                    }
                                }

                                if (session.windows.isNotEmpty()) {
                                    item(key = "sw_vtabs_${host.id}_${session.sessionId}") {
                                        SidebarVerticalTabsList(
                                            host = host,
                                            session = session,
                                            isSessionSelected = isSel,
                                            state = state,
                                            viewModel = viewModel,
                                            modifier = Modifier.padding(bottom = 4.dp),
                                            enterCompactPane = enterCompactPane,
                                            onSelectTab = onDismiss,
                                        )
                                    }
                                }
                            } else {
                                item(key = "sw_sess_${host.id}_${session.sessionId}") {
                                    val badgeColor = statusBadgeColor(session.topStatusState, session.unseen, theme)
                                    val stackEntries = remember(session.orderedPanes, host.blocks, state.focusedBlockId) {
                                        if (session.orderedPanes.isNotEmpty()) {
                                            session.orderedPanes.map { p ->
                                                val meta = host.blocks[p.blockId]
                                                val prio = when (meta?.statusState) {
                                                    "blocked" -> 5
                                                    "error" -> 4
                                                    "working" -> 3
                                                    else -> if (meta?.unseen == true) 2 else if (meta?.statusState == "done") 1 else 0
                                                }
                                                SessionStackEntry(
                                                    glyph = meta?.glyph ?: "terminal",
                                                    statusPriority = prio,
                                                    isActive = p.blockId == state.focusedBlockId,
                                                    lastActivityMs = meta?.lastActivityMs ?: 0L,
                                                )
                                            }
                                        } else {
                                            session.glyphs.ifEmpty { listOf("terminal") }.map { SessionStackEntry(glyph = it) }
                                        }
                                    }
                                    val anyWorking = session.topStatusState == "working" || session.orderedPanes.any { p ->
                                        p.statusState == "working" || host.blocks[p.blockId]?.statusState == "working"
                                    }
                                    val rowBg = if (isSel) rgbColor(theme.sidebarActive) else Color.Transparent

                                    Row(
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .height(36.dp)
                                            .clip(CircleShape)
                                            .background(rowBg)
                                            .clickable {
                                                onDismiss()
                                                viewModel.openSession(host.id, session.sessionId, enterCompactPane = enterCompactPane)
                                            }
                                            .padding(horizontal = 10.dp),
                                        verticalAlignment = Alignment.CenterVertically,
                                    ) {
                                        StackedSessionGlyphs(
                                            entries = stackEntries,
                                            theme = theme,
                                            statusColor = badgeColor,
                                            slotWidth = 26.dp,
                                        )
                                        Spacer(Modifier.width(8.dp))
                                        Text(
                                            text = session.label,
                                            color = if (isSel) rgbColor(theme.text) else rgbColor(theme.textDim),
                                            fontSize = 13.sp,
                                            fontWeight = if (isSel) FontWeight.SemiBold else FontWeight.Normal,
                                            maxLines = 1,
                                            overflow = TextOverflow.Ellipsis,
                                            modifier = Modifier.weight(1f),
                                        )
                                        if (anyWorking) {
                                            Spacer(Modifier.width(4.dp))
                                            SessionWorkingDots(color = rgbColor(theme.working))
                                        }
                                        Spacer(Modifier.width(6.dp))
                                        if (session.windows.isNotEmpty()) {
                                            Text(
                                                text = "${session.windows.size}",
                                                color = rgbColor(theme.textFaint),
                                                fontSize = 10.5.sp,
                                                modifier = Modifier
                                                    .clip(CircleShape)
                                                    .background(rgbColor(theme.sidebarHover))
                                                    .padding(horizontal = 6.dp, vertical = 2.dp),
                                            )
                                        }
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun RecursiveSplitTree(
    node: LayoutNodeState,
    host: HostState,
    session: SessionState,
    window: WindowViewState,
    anchorTiledBlockId: String?,
    state: UiState,
    dragController: WorkspaceDragController,
    viewModel: RettyViewModel,
    modifier: Modifier = Modifier,
) {
    val split = node.split
    if (split == null) {
        val bid = node.blockId ?: return
        TabletPaneCard(
            host = host,
            session = session,
            window = window,
            blockId = bid,
            isZoomed = false,
            isFloating = false,
            anchorTiledBlockId = anchorTiledBlockId,
            state = state,
            dragController = dragController,
            viewModel = viewModel,
            modifier = modifier,
        )
        return
    }

    val theme = state.theme
    val isHorizontal = split.direction == "horizontal"
    var localRatio by remember(node.splitId, split.ratio) { mutableDoubleStateOf(split.ratio.coerceIn(0.15, 0.85)) }
    val density = LocalDensity.current

    BoxWithConstraints(modifier = modifier) {
        val totalPx = with(density) { (if (isHorizontal) maxWidth else maxHeight).toPx() }.coerceAtLeast(1f)
        val beforeWeight = localRatio.toFloat().coerceIn(0.15f, 0.85f)
        val afterWeight = (1f - beforeWeight).coerceAtLeast(0.15f)

        val dividerModifier = Modifier
            .then(
                if (isHorizontal) Modifier.width(8.dp).fillMaxHeight()
                else Modifier.height(8.dp).fillMaxWidth()
            )
            .pointerInput(node.splitId, totalPx) {
                detectDragGestures(
                    onDragEnd = {
                        val bId = split.before.lastBlockId()
                        val aId = split.after.firstBlockId()
                        if (bId != null && aId != null) {
                            viewModel.resizeSplitRatio(
                                host.id,
                                session.sessionId,
                                split.direction,
                                bId,
                                aId,
                                localRatio,
                            )
                        }
                    },
                    onDrag = { change, dragAmount ->
                        change.consume()
                        val delta = if (isHorizontal) dragAmount.x else dragAmount.y
                        localRatio = (localRatio + delta / totalPx).coerceIn(0.15, 0.85)
                    },
                )
            }

        if (isHorizontal) {
            Row(modifier = Modifier.fillMaxSize()) {
                RecursiveSplitTree(
                    node = split.before,
                    host = host,
                    session = session,
                    window = window,
                    anchorTiledBlockId = anchorTiledBlockId,
                    state = state,
                    dragController = dragController,
                    viewModel = viewModel,
                    modifier = Modifier.weight(beforeWeight).fillMaxHeight(),
                )
                Box(modifier = dividerModifier, contentAlignment = Alignment.Center) {
                    Box(
                        modifier = Modifier
                            .width(2.dp)
                            .height(26.dp)
                            .clip(RoundedCornerShape(1.dp))
                            .background(rgbColor(theme.border).copy(alpha = 0.7f)),
                    )
                }
                RecursiveSplitTree(
                    node = split.after,
                    host = host,
                    session = session,
                    window = window,
                    anchorTiledBlockId = anchorTiledBlockId,
                    state = state,
                    dragController = dragController,
                    viewModel = viewModel,
                    modifier = Modifier.weight(afterWeight).fillMaxHeight(),
                )
            }
        } else {
            Column(modifier = Modifier.fillMaxSize()) {
                RecursiveSplitTree(
                    node = split.before,
                    host = host,
                    session = session,
                    window = window,
                    anchorTiledBlockId = anchorTiledBlockId,
                    state = state,
                    dragController = dragController,
                    viewModel = viewModel,
                    modifier = Modifier.weight(beforeWeight).fillMaxWidth(),
                )
                Box(modifier = dividerModifier, contentAlignment = Alignment.Center) {
                    Box(
                        modifier = Modifier
                            .height(2.dp)
                            .width(26.dp)
                            .clip(RoundedCornerShape(1.dp))
                            .background(rgbColor(theme.border).copy(alpha = 0.7f)),
                    )
                }
                RecursiveSplitTree(
                    node = split.after,
                    host = host,
                    session = session,
                    window = window,
                    anchorTiledBlockId = anchorTiledBlockId,
                    state = state,
                    dragController = dragController,
                    viewModel = viewModel,
                    modifier = Modifier.weight(afterWeight).fillMaxWidth(),
                )
            }
        }
    }
}

@Composable
private fun TabletPaneCard(
    host: HostState,
    session: SessionState,
    window: WindowViewState,
    blockId: String,
    isZoomed: Boolean,
    isFloating: Boolean,
    anchorTiledBlockId: String?,
    state: UiState,
    dragController: WorkspaceDragController,
    viewModel: RettyViewModel,
    modifier: Modifier = Modifier,
) {
    val theme = state.theme
    val context = LocalContext.current
    val density = LocalDensity.current
    val view = LocalView.current
    val focused = state.focusedBlockId == blockId
    val meta = host.blocks[blockId]
    val glyph = meta?.glyph ?: "terminal"
    val isWorking = meta?.statusState == "working"
    val cutoutEnabled = state.paneIconCutout

    val paneRef = session.orderedPanes.firstOrNull { it.blockId == blockId }
        ?: OrderedPaneRef(
            hostId = host.id,
            sessionId = session.sessionId,
            windowId = window.windowId,
            windowIndex = 0,
            windowCount = session.windows.size,
            windowTitle = window.label ?: "Tab",
            blockId = blockId,
            paneTitle = meta?.title ?: blockId,
            program = meta?.program ?: "",
            pwd = meta?.pwd,
            statusState = meta?.statusState,
            unseen = meta?.unseen == true,
            isFloating = isFloating,
            paneIndexInWindow = 0,
            panesInWindow = 1,
            globalIndex = 0,
            totalPanes = 1,
        )

    val borderCol = if (theme.dark) {
        Color.White.copy(alpha = 0.09f)
    } else {
        rgbColor(theme.border).copy(alpha = 0.65f)
    }
    val badgeColor = statusBadgeColor(meta?.statusState, meta?.unseen == true, theme)
    val notchedShape = rememberNotchedPaneShape(PaneCutoutMetrics.cornerRadius)
    val cardShape = if (cutoutEnabled) notchedShape else RoundedCornerShape(PaneCutoutMetrics.cornerRadius)
    val isBeingDragged = (dragController.active as? ActiveWorkspaceDrag.Pane)?.blockId == blockId
    var headerBoundsInRoot by remember(blockId) { mutableStateOf(Rect.Zero) }

    Box(
        modifier = modifier
            .onGloballyPositioned { coords ->
                if (!isFloating) {
                    dragController.paneBounds[blockId] = coords.boundsInRoot()
                }
            }
            .alpha(if (isBeingDragged) 0.45f else 1f),
    ) {
        // Main pane card
        Column(
            modifier = Modifier
                .fillMaxSize()
                .clip(cardShape)
                .background(rgbColor(theme.paneBg))
                .drawWithContent {
                    drawContent()
                    val strokeW = 0.85.dp.toPx()
                    if (cutoutEnabled) {
                        val p = buildNotchedPanePath(size, density, PaneCutoutMetrics.cornerRadius, insetPx = strokeW * 0.5f)
                        drawPath(p, color = borderCol, style = Stroke(width = strokeW))
                    } else {
                        val cr = PaneCutoutMetrics.cornerRadius.toPx()
                        drawRoundRect(
                            color = borderCol,
                            cornerRadius = androidx.compose.ui.geometry.CornerRadius(cr, cr),
                            style = Stroke(width = strokeW),
                        )
                    }
                },
        ) {
            // Pane Header (touch & hold to drag & re-layout pane or drop into another tab!)
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(if (cutoutEnabled) PaneCutoutMetrics.headerHeight else 32.dp)
                    .background(rgbColor(theme.paneHeaderBg))
                    .onGloballyPositioned { coords ->
                        headerBoundsInRoot = coords.boundsInRoot()
                    }
                    .pointerInput(host.id, session.sessionId, window.windowId, blockId, paneRef.paneTitle, glyph, isFloating, isZoomed) {
                        detectDragGesturesAfterLongPress(
                            onDragStart = { localOffset ->
                                if (isFloating || isZoomed) return@detectDragGesturesAfterLongPress
                                view.performHapticFeedback(HapticFeedbackConstants.LONG_PRESS)
                                val rootPt = headerBoundsInRoot.topLeft + localOffset
                                dragController.startPaneDrag(
                                    hostId = host.id,
                                    sessionId = session.sessionId,
                                    sourceWindowId = window.windowId,
                                    blockId = blockId,
                                    title = paneRef.paneTitle,
                                    glyph = glyph,
                                    pointerRoot = rootPt,
                                )
                            },
                            onDrag = { change, dragAmount ->
                                if (dragController.active is ActiveWorkspaceDrag.Pane) {
                                    change.consume()
                                    dragController.updatePaneDrag(dragAmount)
                                }
                            },
                            onDragEnd = {
                                dragController.finishPaneDrag(
                                    session = session,
                                    onMoveBlock = { hId, sId, bId, anchor, dir, side ->
                                        viewModel.moveBlock(hId, sId, bId, anchor, dir, side)
                                    },
                                    onSwapBlocks = { hId, sId, bId, other ->
                                        viewModel.swapBlocks(hId, sId, bId, other)
                                    },
                                    onFocusPane = { hId, sId, wId, bId ->
                                        viewModel.focusPane(hId, sId, wId, bId)
                                    },
                                )
                            },
                            onDragCancel = { dragController.cancel() },
                        )
                    }
                    .clickable { viewModel.focusPane(host.id, session.sessionId, window.windowId, blockId) }
                    .padding(
                        start = if (cutoutEnabled) 41.dp else 8.dp,
                        end = 8.dp,
                    ),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Row(
                    modifier = Modifier.weight(1f),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    if (!cutoutEnabled) {
                        Box(
                            modifier = Modifier.size(24.dp),
                            contentAlignment = Alignment.Center,
                        ) {
                            if (isWorking && state.workingIconEffect != WorkingIconEffect.OFF) {
                                WorkingIconGlow(
                                    effect = state.workingIconEffect,
                                    colorRgb = programAccentRgb(glyph, theme.dark, theme.working),
                                    isDark = theme.dark,
                                    size = 24.dp,
                                )
                            }
                            ProgramGlyphCard(
                                glyph = glyph,
                                theme = theme,
                                size = 19.dp,
                                statusColor = badgeColor,
                                ringColor = rgbColor(theme.paneHeaderBg),
                            )
                        }
                        Spacer(Modifier.width(6.dp))
                    }

                    Text(
                        text = paneRef.paneTitle,
                        color = if (focused) rgbColor(theme.text) else rgbColor(theme.textDim),
                        fontSize = 12.5.sp,
                        fontWeight = FontWeight.SemiBold,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                    val pwd = meta?.pwd
                    if (!pwd.isNullOrBlank()) {
                        Spacer(Modifier.width(7.dp))
                        Text(
                            text = pwd,
                            color = rgbColor(theme.textDim).copy(alpha = 0.78f),
                            fontSize = 11.5.sp,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                            modifier = Modifier
                                .weight(1f, fill = false)
                                .clickable {
                                    val raw = meta.rawPwd ?: pwd
                                    val cm = context.getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager
                                    cm?.setPrimaryClip(ClipData.newPlainText("Path", raw))
                                },
                        )
                    }
                }

                Spacer(Modifier.width(8.dp))

                Row(
                    horizontalArrangement = Arrangement.spacedBy(2.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    val branch = meta?.gitBranch
                    if (!branch.isNullOrBlank()) {
                        val badgeBg = if (theme.dark) Color.White.copy(alpha = 0.05f) else Color.Black.copy(alpha = 0.04f)
                        Row(
                            modifier = Modifier
                                .clip(RoundedCornerShape(5.dp))
                                .background(badgeBg)
                                .padding(horizontal = 6.dp, vertical = 2.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            RettyIcons.GitBranch(tint = rgbColor(theme.textDim), size = 11.dp)
                            Spacer(Modifier.width(4.dp))
                            Text(
                                text = if (meta.gitWorktreeCount > 1) "$branch (${meta.gitWorktreeCount})" else branch,
                                color = rgbColor(theme.textDim),
                                fontSize = 10.5.sp,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                                modifier = Modifier.widthIn(max = 110.dp),
                            )
                        }
                        Spacer(Modifier.width(4.dp))
                    }

                    val chatOn = state.isAgentChatActive(host.id, blockId)
                    val agentKind = meta?.agentChatKind
                    val hasAgent = agentKind != null
                    if (agentKind != null) {
                        TerminalAgentUsageHeaderPill(
                            hostId = host.id,
                            sessionId = session.sessionId,
                            blockId = blockId,
                            agentKind = agentKind,
                            isWorking = isWorking,
                            isActive = true,
                            pollEnabled = !chatOn,
                            theme = theme,
                        )
                        Spacer(Modifier.width(3.dp))
                    }
                    if (hasAgent || chatOn) {
                        PaneHeaderIconBtn(onClick = { viewModel.toggleAgentChat(host.id, blockId) }) {
                            Icon(
                                imageVector = if (chatOn) Icons.Rounded.Terminal else Icons.Rounded.Forum,
                                contentDescription = L10n.tr(if (chatOn) "chat.switch_terminal" else "chat.switch_chat", state.appLanguage),
                                tint = rgbColor(theme.accent),
                                modifier = Modifier.size(14.dp),
                            )
                        }
                    }

                    PaneHeaderIconBtn(onClick = { viewModel.splitPane(host.id, session.sessionId, blockId, "horizontal") }) {
                        RettyIcons.SplitRight(tint = rgbColor(theme.textDim), size = 14.dp)
                    }
                    PaneHeaderIconBtn(onClick = { viewModel.splitPane(host.id, session.sessionId, blockId, "vertical") }) {
                        RettyIcons.SplitDown(tint = rgbColor(theme.textDim), size = 14.dp)
                    }
                    PaneHeaderIconBtn(onClick = {
                        if (isFloating) {
                            viewModel.unfloatPane(host.id, session.sessionId, blockId, anchorTiledBlockId)
                        } else {
                            viewModel.floatPane(host.id, session.sessionId, window.windowId, blockId)
                        }
                    }) {
                        RettyIcons.FloatToggle(isFloating = isFloating, tint = rgbColor(theme.textDim), size = 14.dp)
                    }
                    PaneHeaderIconBtn(onClick = { viewModel.zoomPane(host.id, session.sessionId, blockId) }) {
                        RettyIcons.Zoom(
                            zoomed = isZoomed,
                            tint = if (isZoomed) rgbColor(theme.accent) else rgbColor(theme.textDim),
                            size = 13.5.dp,
                        )
                    }
                    PaneHeaderIconBtn(onClick = { viewModel.closePane(host.id, session.sessionId, blockId) }) {
                        RettyIcons.Close(tint = rgbColor(theme.textDim), size = 12.5.dp)
                    }
                }
            }

            if (state.isAgentChatActive(host.id, blockId)) {
                val qKey = "${host.id}:$blockId"
                AgentChatView(
                    viewModel = viewModel,
                    pane = paneRef,
                    blockMeta = meta,
                    theme = theme,
                    lang = state.appLanguage,
                    isActive = focused,
                    showUsageFooter = false,
                    defaultFollowLatest = state.chatFollowLatest,
                    queuedMessages = state.chatQueues[qKey].orEmpty(),
                    isQueueSending = qKey in state.chatQueueSending,
                    queueUploadStatus = state.chatQueueUploadStatus[qKey],
                    queueDispatchTick = state.chatQueueDispatchTick[qKey] ?: 0,
                    onSwitchToTerminal = { viewModel.setAgentChatActive(false, host.id, blockId) },
                    onOpenImagePath = { path ->
                        viewModel.openTerminalLink(
                            host.id,
                            blockId,
                            DetectedTerminalLink(DetectedLinkKind.IMAGE_PATH, path, 0, 0),
                        )
                    },
                    onToast = { viewModel.showToast(it) },
                    modifier = Modifier.weight(1f).fillMaxWidth(),
                )
            } else {
                val inputReq = LocalTabletInputFieldRequest.current
                val surfaceSink = LocalTabletFocusedSurfaceSink.current
                LiveTerminalSurface(
                    pane = paneRef,
                    isActive = focused,
                    resizeEvenWhenInactive = true,
                    peerOwner = meta?.peerOwner,
                    theme = theme,
                    lang = state.appLanguage,
                    smoothScrolling = state.smoothScrolling,
                    copyOnSelect = state.copyOnSelect,
                    selectionActive = state.selectionActive && focused,
                    keyboardVisible = state.imeVisible || WindowInsets.ime.getBottom(LocalDensity.current) > 0,
                    fitWidth = true,
                    fontSizeSp = state.workspace.fontSize,
                    ctrlArmed = state.ctrlArmed,
                    altArmed = state.altArmed,
                    onConsumeStickyMods = { viewModel.clearStickyMods() },
                    onSelectionModeChanged = { active ->
                        if (active && !focused) {
                            viewModel.focusPane(host.id, session.sessionId, window.windowId, blockId)
                        }
                        viewModel.setSelectionActive(active)
                    },
                    onTextCopied = { viewModel.showToast(L10n.tr("pane.copied", state.appLanguage)) },
                    onFontSizeChanged = { viewModel.setFontSize(it) },
                    onOpenUrl = { url ->
                        runCatching {
                            context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)))
                        }
                    },
                    onOpenTerminalLink = { link ->
                        viewModel.openTerminalLink(host.id, blockId, link)
                    },
                    onOpenKittyImage = { bmp, title ->
                        viewModel.openKittyImage(bmp, title)
                    },
                    onFocusRequested = {
                        if (!focused) {
                            viewModel.focusPane(host.id, session.sessionId, window.windowId, blockId)
                        }
                    },
                    onInterceptImeRequest = if (state.terminalInputField) {
                        { inputReq?.invoke() }
                    } else null,
                    onViewReady = { v ->
                        if (focused) {
                            surfaceSink?.invoke(v)
                        }
                    },
                    modifier = Modifier.weight(1f).fillMaxWidth(),
                )
            }
        }

        // Floating top-left 22×22 corner icon nestled in the notched cutout
        if (cutoutEnabled) {
            Box(
                modifier = Modifier
                    .align(Alignment.TopStart)
                    .offset(x = 1.dp, y = 1.dp)
                    .size(28.dp)
                    .clickable { viewModel.focusPane(host.id, session.sessionId, window.windowId, blockId) },
                contentAlignment = Alignment.Center,
            ) {
                if (isWorking && state.workingIconEffect != WorkingIconEffect.OFF) {
                    WorkingIconGlow(
                        effect = state.workingIconEffect,
                        colorRgb = programAccentRgb(glyph, theme.dark, theme.working),
                        isDark = theme.dark,
                        size = 28.dp,
                    )
                }
                ProgramGlyphCard(
                    glyph = glyph,
                    theme = theme,
                    size = PaneCutoutMetrics.cornerIconSize,
                    statusColor = badgeColor,
                    ringColor = rgbColor(theme.workspaceBg),
                )
            }
        }
    }
}

@Composable
private fun PaneHeaderIconBtn(
    onClick: () -> Unit,
    content: @Composable () -> Unit,
) {
    Box(
        modifier = Modifier
            .size(24.dp)
            .clip(RoundedCornerShape(6.dp))
            .clickable { onClick() },
        contentAlignment = Alignment.Center,
    ) {
        content()
    }
}
