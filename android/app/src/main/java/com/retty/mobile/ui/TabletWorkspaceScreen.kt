package com.retty.mobile.ui

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectDragGestures
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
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
import kotlin.math.roundToInt

/**
 * Wide / Tablet / Unfolded Foldable Screen (>= 700dp):
 * Exact 3-level layout matching macOS Retty:
 *   Level 1: Collapsible Left Sidebar (Hosts -> Sessions, Eye & Settings in sidebar only)
 *   Level 2: Top Horizontal Capsule Tab Bar + right-side [Add Tab] & [Add Floating Pane] buttons
 *   Level 3: Tiled Recursive Split Panes (with draggable dividers) + Floating Panes
 *            Pane header: left (Glyph + Title + CWD), right-aligned (Branch + Split R/D + Float + Zoom + Close)
 */
@Composable
fun TabletWorkspaceScreen(
    state: UiState,
    viewModel: RettyViewModel,
    modifier: Modifier = Modifier,
) {
    val theme = state.theme
    val host = state.activeHost
    val session = state.activeSession
    val activeWindow = state.activeWindow

    Row(
        modifier = modifier
            .fillMaxSize()
            .background(rgbColor(theme.workspaceBg))
            .statusBarsPadding()
            .navigationBarsPadding()
            .imePadding(),
    ) {
        // Level 1: Collapsible macOS-style Left Sidebar
        if (state.sidebarVisibleOnTablet) {
            SidebarPane(
                state = state,
                viewModel = viewModel,
                isCompact = false,
                modifier = Modifier
                    .width(264.dp)
                    .fillMaxHeight(),
            )
            Box(
                modifier = Modifier
                    .width(1.dp)
                    .fillMaxHeight()
                    .background(rgbColor(theme.border)),
            )
        }

        // Right Workspace: Level 2 (Tab Bar) + Level 3 (Split Panes)
        Column(
            modifier = Modifier
                .weight(1f)
                .fillMaxHeight()
                .background(rgbColor(theme.workspaceBg)),
        ) {
            // Level 2: Horizontal Capsule Tab Bar matching macOS Retty
            TabletTabBar(
                state = state,
                host = host,
                session = session,
                activeWindow = activeWindow,
                viewModel = viewModel,
            )

            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(1.dp)
                    .background(rgbColor(theme.borderSubtle)),
            )

            // Level 3: Tiled & Floating Split Panes
            Box(
                modifier = Modifier
                    .weight(1f)
                    .fillMaxWidth()
                    .padding(6.dp),
            ) {
                if (host == null || session == null || activeWindow == null) {
                    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
                        Text(
                            text = if (state.workspace.hosts.isEmpty()) {
                                "Add a Rex or herdr-core host from the sidebar"
                            } else {
                                "Select or create a session"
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
                                    viewModel = viewModel,
                                    modifier = Modifier
                                        .offset { IntOffset(x, y) }
                                        .size(w, h)
                                        .shadow(10.dp, RoundedCornerShape(10.dp)),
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
private fun TabletTabBar(
    state: UiState,
    host: HostState?,
    session: SessionState?,
    activeWindow: WindowViewState?,
    viewModel: RettyViewModel,
) {
    val theme = state.theme
    val tabScroll = rememberScrollState()

    // Exact macOS Retty unified capsule track styling
    val trackBg = if (theme.dark) {
        rgbColor(theme.paneBg).copy(alpha = 0.66f)
    } else {
        rgbColor(theme.sidebarHover).copy(alpha = 0.7f)
    }
    val trackBorder = if (theme.dark) {
        Color.White.copy(alpha = 0.09f)
    } else {
        rgbColor(theme.border).copy(alpha = 0.45f)
    }
    val activePillBg = if (theme.dark) rgbColor(theme.sidebarActive) else rgbColor(theme.tabActiveBg)
    val activePillBorder = if (theme.dark) {
        Color.White.copy(alpha = 0.11f)
    } else {
        rgbColor(theme.border).copy(alpha = 0.65f)
    }
    val sepColor = if (theme.dark) Color.White.copy(alpha = 0.12f) else Color.Black.copy(alpha = 0.12f)

    Row(
        modifier = Modifier
            .fillMaxWidth()
            .height(44.dp)
            .background(rgbColor(theme.tabbarBg))
            .padding(horizontal = 10.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        // Show Sidebar toggle in Tab Bar ONLY when sidebar is hidden (exact macOS Retty behavior)
        if (!state.sidebarVisibleOnTablet) {
            Box(
                modifier = Modifier
                    .size(28.dp)
                    .clip(RoundedCornerShape(7.dp))
                    .clickable { viewModel.toggleTabletSidebar() },
                contentAlignment = Alignment.Center,
            ) {
                RettyIcons.Sidebar(tint = rgbColor(theme.textDim), size = 15.dp)
            }
            Spacer(Modifier.width(8.dp))
        }

        // Scrollable unified capsule track containing tabs
        Box(
            modifier = Modifier.weight(1f),
            contentAlignment = Alignment.CenterStart,
        ) {
            if (host != null && session != null && session.windows.isNotEmpty()) {
                Row(
                    modifier = Modifier
                        .height(34.dp)
                        .clip(RoundedCornerShape(999.dp))
                        .background(trackBg)
                        .border(0.75.dp, trackBorder, RoundedCornerShape(999.dp))
                        .padding(2.5.dp)
                        .horizontalScroll(tabScroll),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    session.windows.forEachIndexed { idx, win ->
                        val selected = win.windowId == activeWindow?.windowId
                        val prevSelected = idx > 0 && session.windows[idx - 1].windowId == activeWindow?.windowId
                        if (idx > 0 && !selected && !prevSelected) {
                            Box(
                                modifier = Modifier
                                    .width(1.dp)
                                    .height(14.dp)
                                    .background(sepColor),
                            )
                        }

                        val panesInWin = session.orderedPanes.filter { it.windowId == win.windowId }
                        val repPane = panesInWin.firstOrNull { it.blockId == state.focusedBlockId }
                            ?: panesInWin.firstOrNull()
                        val tabTitle = win.label?.takeIf { it.isNotBlank() }
                            ?: repPane?.windowTitle
                            ?: "Tab ${idx + 1}"
                        // Horizontal stack of up to 4 pane glyphs (primary/focused pane first)
                        val tabGlyphs = buildList {
                            if (repPane != null) {
                                add(host.blocks[repPane.blockId]?.glyph ?: "terminal")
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

                        Row(
                            modifier = Modifier
                                .fillMaxHeight()
                                .clip(RoundedCornerShape(999.dp))
                                .then(
                                    if (selected) {
                                        Modifier
                                            .background(activePillBg)
                                            .border(0.75.dp, activePillBorder, RoundedCornerShape(999.dp))
                                    } else {
                                        Modifier
                                    }
                                )
                                .clickable { viewModel.selectWindow(host.id, session.sessionId, win.windowId) }
                                .padding(horizontal = 10.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            HorizontalStackedTabGlyphs(
                                glyphs = tabGlyphs,
                                theme = theme,
                                ringColor = tabRingColor,
                                tileSize = 17.dp,
                                statusColor = badge,
                            )
                            Spacer(Modifier.width(7.dp))
                            Text(
                                text = tabTitle,
                                color = if (selected) rgbColor(theme.text) else rgbColor(theme.textDim),
                                fontSize = 12.sp,
                                fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                            if (panesInWin.size > 1) {
                                Spacer(Modifier.width(5.dp))
                                Text(
                                    text = "${panesInWin.size}",
                                    color = rgbColor(theme.textFaint),
                                    fontSize = 10.sp,
                                )
                            }
                            Spacer(Modifier.width(6.dp))
                            Box(
                                modifier = Modifier
                                    .size(18.dp)
                                    .clip(CircleShape)
                                    .clickable { viewModel.closeWindow(host.id, session.sessionId, win.windowId) },
                                contentAlignment = Alignment.Center,
                            ) {
                                RettyIcons.Close(tint = rgbColor(theme.textFaint), size = 11.dp)
                            }
                        }
                    }
                }
            }
        }

        // Far-right macOS Retty Tab Bar buttons: [Add Tab (+)] and [Add Floating Pane]
        if (host != null && session != null) {
            Spacer(Modifier.width(8.dp))
            Box(
                modifier = Modifier
                    .size(28.dp)
                    .clip(CircleShape)
                    .clickable { viewModel.newTab(host.id, session.sessionId, state.focusedBlockId) },
                contentAlignment = Alignment.Center,
            ) {
                RettyIcons.Plus(tint = rgbColor(theme.textDim), size = 14.5.dp)
            }
            Spacer(Modifier.width(4.dp))
            Box(
                modifier = Modifier
                    .size(28.dp)
                    .clip(CircleShape)
                    .clickable {
                        viewModel.newFloatingPane(
                            host.id,
                            session.sessionId,
                            activeWindow?.windowId,
                            state.focusedBlockId,
                        )
                    },
                contentAlignment = Alignment.Center,
            ) {
                RettyIcons.NewFloat(tint = rgbColor(theme.textDim), size = 14.5.dp)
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
                    viewModel = viewModel,
                    modifier = Modifier.weight(beforeWeight).fillMaxHeight(),
                )
                Box(modifier = dividerModifier, contentAlignment = Alignment.Center) {
                    Box(
                        modifier = Modifier
                            .width(2.dp)
                            .height(28.dp)
                            .clip(RoundedCornerShape(1.dp))
                            .background(rgbColor(theme.border)),
                    )
                }
                RecursiveSplitTree(
                    node = split.after,
                    host = host,
                    session = session,
                    window = window,
                    anchorTiledBlockId = anchorTiledBlockId,
                    state = state,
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
                    viewModel = viewModel,
                    modifier = Modifier.weight(beforeWeight).fillMaxWidth(),
                )
                Box(modifier = dividerModifier, contentAlignment = Alignment.Center) {
                    Box(
                        modifier = Modifier
                            .height(2.dp)
                            .width(28.dp)
                            .clip(RoundedCornerShape(1.dp))
                            .background(rgbColor(theme.border)),
                    )
                }
                RecursiveSplitTree(
                    node = split.after,
                    host = host,
                    session = session,
                    window = window,
                    anchorTiledBlockId = anchorTiledBlockId,
                    state = state,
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
    viewModel: RettyViewModel,
    modifier: Modifier = Modifier,
) {
    val theme = state.theme
    val context = LocalContext.current
    val focused = state.focusedBlockId == blockId
    val meta = host.blocks[blockId]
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

    val borderCol = rgbColor(theme.border)
    val badgeColor = statusBadgeColor(meta?.statusState, meta?.unseen == true, theme)

    Column(
        modifier = modifier
            .clip(RoundedCornerShape(10.dp))
            .background(rgbColor(theme.paneBg))
            .border(0.75.dp, borderCol, RoundedCornerShape(10.dp)),
    ) {
        // Exact macOS Retty Pane Header:
        // Left (weight 1f): [Glyph] [Title] [CWD]
        // Far-right (flush right): [Git Branch Badge] [Split Right] [Split Down] [Float/Dock] [Zoom] [Close]
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .height(34.dp)
                .background(rgbColor(theme.paneHeaderBg))
                .clickable { viewModel.focusPane(host.id, session.sessionId, window.windowId, blockId) }
                .padding(horizontal = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            // Left group fills all remaining width so right-side icons ALWAYS align flush to the right edge!
            Row(
                modifier = Modifier.weight(1f),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                ProgramGlyphCard(
                    glyph = meta?.glyph ?: "terminal",
                    theme = theme,
                    size = 18.dp,
                    statusColor = badgeColor,
                )
                Spacer(Modifier.width(7.dp))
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
                        fontSize = 12.sp,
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

            // Right-aligned group: Git branch badge + Split Right + Split Down + Float/Dock + Zoom + Close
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
                        RettyIcons.GitBranch(tint = rgbColor(theme.textDim), size = 11.5.dp)
                        Spacer(Modifier.width(4.dp))
                        Text(
                            text = if (meta.gitWorktreeCount > 1) "$branch (${meta.gitWorktreeCount})" else branch,
                            color = rgbColor(theme.textDim),
                            fontSize = 10.5.sp,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                    Spacer(Modifier.width(4.dp))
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

        // Terminal surface
        LiveTerminalSurface(
            pane = paneRef,
            isActive = focused,
            fitWidth = true,
            fontSizeSp = state.workspace.fontSize,
            ctrlArmed = state.ctrlArmed,
            altArmed = state.altArmed,
            onConsumeStickyMods = { viewModel.clearStickyMods() },
            onSelectionModeChanged = { viewModel.setSelectionActive(it) },
            onFontSizeChanged = { viewModel.setFontSize(it) },
            onOpenUrl = { url ->
                runCatching {
                    context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)))
                }
            },
            onFocusRequested = {
                if (!focused) {
                    viewModel.focusPane(host.id, session.sessionId, window.windowId, blockId)
                }
            },
            modifier = Modifier.weight(1f).fillMaxWidth(),
        )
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
