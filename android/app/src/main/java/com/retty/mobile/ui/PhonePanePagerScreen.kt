package com.retty.mobile.ui

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import com.retty.mobile.model.OrderedPaneRef
import com.retty.mobile.model.ThemePalette
import com.retty.mobile.model.rgbColor
import com.retty.mobile.nativebridge.RettyNativeBridge
import com.retty.mobile.terminal.TerminalSurfaceView
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.launch

/**
 * Compact / Phone Level 2 Screen:
 * Full-screen single Pane view backed by `HorizontalPager` over ALL panes of ALL tabs
 * in the active session (`orderedPanes`). Swipe left/right smoothly crosses tab boundaries.
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun PhonePanePagerScreen(
    state: UiState,
    viewModel: RettyViewModel,
    modifier: Modifier = Modifier,
) {
    val theme = state.theme
    val host = state.activeHost
    val session = state.activeSession
    val panes = state.activeOrderedPanes
    val context = LocalContext.current

    BackHandler {
        if (state.searchOpen) {
            viewModel.setSearchOpen(false)
        } else {
            viewModel.backToSidebar()
        }
    }

    val initialPage = remember(session?.sessionId, panes.size) {
        panes.indexOfFirst { it.blockId == state.focusedBlockId }.coerceAtLeast(0)
    }
    val pagerState = rememberPagerState(
        initialPage = initialPage.coerceIn(0, (panes.size - 1).coerceAtLeast(0)),
        pageCount = { panes.size.coerceAtLeast(1) },
    )

    // Sync pager when user jumps to a pane from Session Panes Sheet or Waiting Sheet
    LaunchedEffect(state.focusedBlockId, panes) {
        val target = panes.indexOfFirst { it.blockId == state.focusedBlockId }
        if (target >= 0 && target != pagerState.currentPage) {
            pagerState.animateScrollToPage(target)
        }
    }

    // Sync settled page -> ViewModel focus + pre-warm neighbor terminals
    LaunchedEffect(pagerState, panes) {
        snapshotFlow { pagerState.settledPage }
            .distinctUntilChanged()
            .collect { page ->
                val pane = panes.getOrNull(page) ?: return@collect
                if (pane.blockId != state.focusedBlockId) {
                    viewModel.focusPane(pane.hostId, pane.sessionId, pane.windowId, pane.blockId)
                }
                // Warm adjacent panes for zero-latency swipe
                for (delta in -1..1) {
                    val adj = panes.getOrNull(page + delta) ?: continue
                    RettyNativeBridge.nativeEnsureTerminal(adj.hostId, adj.sessionId, adj.blockId)
                }
            }
    }

    val currentPane = panes.getOrNull(pagerState.currentPage)

    Column(
        modifier = modifier
            .fillMaxSize()
            .background(rgbColor(theme.paneBg))
            .statusBarsPadding()
            .navigationBarsPadding()
            .imePadding(),
    ) {
        // Compact Top Bar
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .background(rgbColor(theme.tabbarBg))
                .padding(horizontal = 6.dp, vertical = 6.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            IconButton(
                onClick = { viewModel.backToSidebar() },
                modifier = Modifier.size(34.dp),
            ) {
                RettyIcons.Sidebar(
                    tint = rgbColor(theme.text),
                    size = 16.dp,
                )
            }

            // Center tappable Tab · Pane pill (opens grouped Tab/Pane switcher & actions sheet)
            Row(
                modifier = Modifier
                    .weight(1f)
                    .clip(RoundedCornerShape(10.dp))
                    .background(rgbColor(theme.tabActiveBg))
                    .border(0.5.dp, rgbColor(theme.border), RoundedCornerShape(10.dp))
                    .clickable { viewModel.openSessionPanesSheet(true) }
                    .padding(horizontal = 10.dp, vertical = 6.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                val blockMeta = currentPane?.let { host?.blocks?.get(it.blockId) }
                val badge = statusBadgeColor(currentPane?.statusState, currentPane?.unseen == true, theme)
                if (badge != null) {
                    Box(
                        modifier = Modifier
                            .size(7.dp)
                            .clip(CircleShape)
                            .background(badge),
                    )
                    Spacer(Modifier.width(6.dp))
                }
                Column(modifier = Modifier.weight(1f)) {
                    Text(
                        text = currentPane?.let { "${it.windowTitle} · ${it.paneTitle}" }
                            ?: (session?.label ?: "Terminal"),
                        color = rgbColor(theme.text),
                        fontSize = 13.sp,
                        fontWeight = FontWeight.Medium,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                    val sub = blockMeta?.gitBranch?.let { "⎇ $it  ${currentPane.pwd.orEmpty()}" }
                        ?: currentPane?.pwd
                        ?: (host?.label ?: "")
                    if (sub.isNotBlank()) {
                        Text(
                            text = sub,
                            color = rgbColor(theme.textDim),
                            fontSize = 10.sp,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                }
                if (panes.isNotEmpty()) {
                    Spacer(Modifier.width(6.dp))
                    Text(
                        text = "${pagerState.currentPage + 1}/${panes.size}",
                        color = rgbColor(theme.accent),
                        fontSize = 11.sp,
                        fontWeight = FontWeight.SemiBold,
                    )
                }
                Spacer(Modifier.width(4.dp))
                RettyIcons.ChevronDown(
                    tint = rgbColor(theme.textFaint),
                    size = 13.dp,
                )
            }

            Spacer(Modifier.width(4.dp))

            // Fit Width vs Desktop Width toggle
            Text(
                text = if (state.fitWidthOnPhone) "FIT" else "PAN",
                color = if (state.fitWidthOnPhone) rgbColor(theme.textDim) else rgbColor(theme.accent),
                fontSize = 10.sp,
                fontWeight = FontWeight.Bold,
                modifier = Modifier
                    .clip(RoundedCornerShape(6.dp))
                    .background(rgbColor(theme.sidebarHover))
                    .clickable { viewModel.toggleFitWidth() }
                    .padding(horizontal = 7.dp, vertical = 6.dp),
            )

            IconButton(
                onClick = { viewModel.setSearchOpen(!state.searchOpen) },
                modifier = Modifier.size(32.dp),
            ) {
                RettyIcons.Search(
                    tint = if (state.searchOpen) rgbColor(theme.accent) else rgbColor(theme.textDim),
                    size = 15.dp,
                )
            }
        }

        // Optional inline scrollback search bar
        if (state.searchOpen) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .background(rgbColor(theme.sidebarBg))
                    .padding(horizontal = 10.dp, vertical = 6.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                BasicTextField(
                    value = state.searchQuery,
                    onValueChange = { viewModel.updateSearchQuery(it) },
                    singleLine = true,
                    textStyle = TextStyle(color = rgbColor(theme.text), fontSize = 13.sp),
                    cursorBrush = SolidColor(rgbColor(theme.accent)),
                    modifier = Modifier
                        .weight(1f)
                        .clip(RoundedCornerShape(6.dp))
                        .background(rgbColor(theme.paneBg))
                        .padding(horizontal = 8.dp, vertical = 6.dp),
                    decorationBox = { inner ->
                        if (state.searchQuery.isEmpty()) {
                            Text("Find in terminal scrollback...", color = rgbColor(theme.textFaint), fontSize = 13.sp)
                        }
                        inner()
                    },
                )
                IconButton(onClick = { viewModel.stepSearch(false) }, modifier = Modifier.size(30.dp)) {
                    RettyIcons.ArrowUp(tint = rgbColor(theme.text), size = 14.dp)
                }
                IconButton(onClick = { viewModel.stepSearch(true) }, modifier = Modifier.size(30.dp)) {
                    RettyIcons.ArrowDown(tint = rgbColor(theme.text), size = 14.dp)
                }
                IconButton(onClick = { viewModel.setSearchOpen(false) }, modifier = Modifier.size(30.dp)) {
                    RettyIcons.Close(tint = rgbColor(theme.textDim), size = 13.dp)
                }
            }
        }

        // Swipeable Pane Pager (all panes across all tabs of this session)
        Box(modifier = Modifier.weight(1f).fillMaxWidth()) {
            if (panes.isEmpty()) {
                Box(
                    modifier = Modifier.fillMaxSize(),
                    contentAlignment = Alignment.Center,
                ) {
                    Column(horizontalAlignment = Alignment.CenterHorizontally) {
                        Text(
                            text = if (host?.status == "online") "No open panes in this session" else "Connecting to ${host?.label ?: "host"}...",
                            color = rgbColor(theme.textDim),
                            fontSize = 14.sp,
                        )
                        if (host != null && session != null && host.status == "online") {
                            Spacer(Modifier.height(10.dp))
                            Row(
                                modifier = Modifier
                                    .clip(RoundedCornerShape(8.dp))
                                    .background(rgbColor(theme.accent))
                                    .clickable { viewModel.newTab(host.id, session.sessionId, null) }
                                    .padding(horizontal = 14.dp, vertical = 8.dp),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                RettyIcons.Plus(tint = Color.White, size = 14.dp)
                                Spacer(Modifier.width(4.dp))
                                Text("New Tab", color = Color.White, fontSize = 13.sp, fontWeight = FontWeight.Medium)
                            }
                        }
                    }
                }
            } else {
                HorizontalPager(
                    state = pagerState,
                    beyondBoundsPageCount = 1,
                    userScrollEnabled = !state.selectionActive,
                    modifier = Modifier.fillMaxSize(),
                ) { page ->
                    val pane = panes[page]
                    LiveTerminalSurface(
                        pane = pane,
                        isActive = page == pagerState.settledPage,
                        fitWidth = state.fitWidthOnPhone,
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
                    )
                }
            }
        }

        // Sticky Terminal Accessory Bar above the software keyboard
        if (currentPane != null) {
            TerminalAccessoryBar(
                pane = currentPane,
                theme = theme,
                ctrlArmed = state.ctrlArmed,
                altArmed = state.altArmed,
                selectionActive = state.selectionActive,
                onToggleCtrl = { viewModel.toggleCtrlArmed() },
                onToggleAlt = { viewModel.toggleAltArmed() },
                onSendKey = { keyName, mods ->
                    RettyNativeBridge.nativeSendKey(
                        currentPane.hostId,
                        currentPane.sessionId,
                        currentPane.blockId,
                        keyName,
                        mods,
                        "",
                    )
                },
                onCopySelection = {
                    val txt = RettyNativeBridge.nativeSelectionText(currentPane.hostId, currentPane.blockId)
                    if (!txt.isNullOrEmpty()) {
                        val cm = context.getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager
                        cm?.setPrimaryClip(ClipData.newPlainText("Retty", txt))
                    }
                    RettyNativeBridge.nativeSelectionClear(currentPane.hostId, currentPane.blockId)
                    viewModel.setSelectionActive(false)
                },
                onPaste = {
                    val cm = context.getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager
                    val txt = cm?.primaryClip?.getItemAt(0)?.coerceToText(context)?.toString()
                    if (!txt.isNullOrEmpty()) {
                        RettyNativeBridge.nativeSendPaste(
                            currentPane.hostId,
                            currentPane.sessionId,
                            currentPane.blockId,
                            txt,
                        )
                    }
                },
                onClear = {
                    viewModel.clearPane(currentPane.hostId, currentPane.sessionId, currentPane.blockId)
                },
            )
        }
    }
}

@Composable
fun LiveTerminalSurface(
    pane: OrderedPaneRef,
    isActive: Boolean,
    fitWidth: Boolean,
    fontSizeSp: Float,
    ctrlArmed: Boolean,
    altArmed: Boolean,
    onConsumeStickyMods: () -> Unit,
    onSelectionModeChanged: (Boolean) -> Unit,
    onFontSizeChanged: (Float) -> Unit,
    onOpenUrl: (String) -> Unit,
    onFocusRequested: (() -> Unit)? = null,
    modifier: Modifier = Modifier,
) {
    val viewHolder = remember { arrayOfNulls<TerminalSurfaceView>(1) }

    LaunchedEffect(pane.hostId, pane.blockId) {
        launch {
            RettyNativeBridge.terminalDirty.collect { ev ->
                if (ev.hostId == pane.hostId && ev.blockId == pane.blockId) {
                    viewHolder[0]?.refreshFrame(force = false)
                }
            }
        }
        // Lightweight periodic sync fallback in case an initial dirty signal raced with view creation
        while (true) {
            delay(250)
            viewHolder[0]?.refreshFrame(force = false)
        }
    }

    AndroidView(
        modifier = modifier.fillMaxSize().clipToBounds(),
        factory = { ctx ->
            TerminalSurfaceView(ctx).also { v ->
                v.setPadding(12, 8, 12, 8)
                viewHolder[0] = v
            }
        },
        update = { v ->
            viewHolder[0] = v
            v.fitWidth = fitWidth
            v.ctrlArmed = ctrlArmed
            v.altArmed = altArmed
            v.onConsumeStickyMods = onConsumeStickyMods
            v.onSelectionModeChanged = onSelectionModeChanged
            v.onFontSizeChanged = onFontSizeChanged
            v.onOpenUrl = onOpenUrl
            v.onFocusRequested = onFocusRequested
            v.setFontSizeSp(fontSizeSp)
            v.bind(pane.hostId, pane.sessionId, pane.blockId, active = isActive)
        },
    )
}

@Composable
private fun TerminalAccessoryBar(
    pane: OrderedPaneRef,
    theme: ThemePalette,
    ctrlArmed: Boolean,
    altArmed: Boolean,
    selectionActive: Boolean,
    onToggleCtrl: () -> Unit,
    onToggleAlt: () -> Unit,
    onSendKey: (String, Int) -> Unit,
    onCopySelection: () -> Unit,
    onPaste: () -> Unit,
    onClear: () -> Unit,
) {
    val scroll = rememberScrollState()
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .background(rgbColor(theme.sidebarBg))
            .border(0.5.dp, rgbColor(theme.border))
            .horizontalScroll(scroll)
            .padding(horizontal = 6.dp, vertical = 5.dp),
        horizontalArrangement = Arrangement.spacedBy(5.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        if (selectionActive) {
            AccessoryKeyChip("Copy", theme, active = true, onClick = onCopySelection)
        }
        AccessoryKeyChip("Esc", theme) { onSendKey("escape", 0) }
        AccessoryKeyChip("Tab", theme) { onSendKey("tab", 0) }
        AccessoryKeyChip("Ctrl", theme, active = ctrlArmed, onClick = onToggleCtrl)
        AccessoryKeyChip("Alt", theme, active = altArmed, onClick = onToggleAlt)
        AccessoryKeyChip("←", theme) { onSendKey("left", 0) }
        AccessoryKeyChip("↓", theme) { onSendKey("down", 0) }
        AccessoryKeyChip("↑", theme) { onSendKey("up", 0) }
        AccessoryKeyChip("→", theme) { onSendKey("right", 0) }
        AccessoryKeyChip("^C", theme) { onSendKey("c", 2) }
        AccessoryKeyChip("^D", theme) { onSendKey("d", 2) }
        AccessoryKeyChip("^L", theme) { onClear() }
        AccessoryKeyChip("Paste", theme, onClick = onPaste)
        AccessoryKeyChip("/", theme) {
            RettyNativeBridge.nativeSendText(pane.hostId, pane.sessionId, pane.blockId, "/")
        }
        AccessoryKeyChip("-", theme) {
            RettyNativeBridge.nativeSendText(pane.hostId, pane.sessionId, pane.blockId, "-")
        }
        AccessoryKeyChip("|", theme) {
            RettyNativeBridge.nativeSendText(pane.hostId, pane.sessionId, pane.blockId, "|")
        }
    }
}

@Composable
private fun AccessoryKeyChip(
    label: String,
    theme: ThemePalette,
    active: Boolean = false,
    onClick: () -> Unit,
) {
    val bg = if (active) rgbColor(theme.accent) else rgbColor(theme.sidebarHover)
    val fg = if (active) Color.White else rgbColor(theme.text)
    Box(
        modifier = Modifier
            .clip(RoundedCornerShape(6.dp))
            .background(bg)
            .border(0.5.dp, rgbColor(theme.border), RoundedCornerShape(6.dp))
            .clickable { onClick() }
            .padding(horizontal = 10.dp, vertical = 6.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            text = label,
            color = fg,
            fontSize = 12.sp,
            fontWeight = FontWeight.Medium,
        )
    }
}
