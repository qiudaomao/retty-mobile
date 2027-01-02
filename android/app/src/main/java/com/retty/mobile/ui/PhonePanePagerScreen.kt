package com.retty.mobile.ui

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.net.Uri
import android.view.HapticFeedbackConstants
import android.view.inputmethod.InputMethodManager
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.awaitEachGesture
import androidx.compose.foundation.gestures.awaitFirstDown
import androidx.compose.foundation.gestures.detectDragGesturesAfterLongPress
import androidx.compose.foundation.horizontalScroll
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
import androidx.compose.foundation.layout.ime
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.rounded.ArrowForward
import androidx.compose.material.icons.automirrored.rounded.KeyboardReturn
import androidx.compose.material.icons.rounded.EditNote
import androidx.compose.material.icons.rounded.Forum
import androidx.compose.material.icons.rounded.Terminal
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateMapOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.alpha
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.clipToBounds
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.focus.onFocusChanged
import androidx.compose.ui.geometry.Rect
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.boundsInRoot
import androidx.compose.ui.layout.onGloballyPositioned
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.platform.LocalFocusManager
import androidx.compose.ui.platform.LocalSoftwareKeyboardController
import androidx.compose.ui.platform.LocalView
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.viewinterop.AndroidView
import com.retty.mobile.model.HostState
import com.retty.mobile.model.LayoutNodeState
import com.retty.mobile.model.OrderedPaneRef
import com.retty.mobile.model.SessionState
import com.retty.mobile.model.ThemePalette
import com.retty.mobile.model.WindowViewState
import com.retty.mobile.model.rgbColor
import com.retty.mobile.nativebridge.DetectedLinkKind
import com.retty.mobile.nativebridge.DetectedTerminalLink
import com.retty.mobile.nativebridge.RettyNativeBridge
import com.retty.mobile.terminal.TerminalSurfaceView
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.distinctUntilChanged
import kotlinx.coroutines.isActive
import kotlinx.coroutines.launch
import kotlin.math.abs

/**
 * Compact / Phone Level 2 Screen matching iPhone Retty:
 * - Compact translucent header: [< Back]  [Process Icon + superscript status dot + glow] Title/Subtitle  [Search]
 *   (No FIT/PAN button, no 1/N text)
 * - Full-screen swipeable HorizontalPager across ALL panes of ALL tabs (`orderedPanes`)
 * - Bottom visual `SessionLayoutIndicatorBar` drawing real miniature split-pane wireframes
 *   with violet tint for running AI agents, top-left agent status dots, and tap-to-jump
 * - Modernized symbol Keyboard Accessory Bar with merged 4-way drag/hold Arrow Joystick
 *   and pinned-right Hide Keyboard button.
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun PhonePanePagerScreen(
    state: UiState,
    viewModel: RettyViewModel,
    modifier: Modifier = Modifier,
) {
    val theme = state.theme
    val lang = state.appLanguage
    val host = state.activeHost
    val session = state.activeSession
    val panes = state.activeOrderedPanes
    val context = LocalContext.current
    val keyboardController = LocalSoftwareKeyboardController.current
    val focusManager = LocalFocusManager.current
    val localView = LocalView.current
    val scope = rememberCoroutineScope()
    val surfacesByPaneKey = remember { mutableMapOf<String, TerminalSurfaceView>() }
    val draftsByPane = remember { mutableStateMapOf<String, String>() }
    var inputFocusTick by remember { mutableIntStateOf(0) }

    BackHandler {
        if (state.sessionSwitcherOpen) {
            viewModel.setSessionSwitcherOpen(false)
        } else if (state.searchOpen) {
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

    // Sync pager when user jumps via SessionLayoutIndicatorBar, SessionPanesSheet, or WaitingSheet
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
                for (delta in -1..1) {
                    val adj = panes.getOrNull(page + delta) ?: continue
                    RettyNativeBridge.nativeEnsureTerminal(adj.hostId, adj.sessionId, adj.blockId)
                }
            }
    }

    val currentPane = panes.getOrNull(pagerState.currentPage)
    val settledPane = panes.getOrNull(pagerState.settledPage)
    val settledPaneKey = settledPane?.let { "${it.hostId}:${it.blockId}" } ?: ""
    val settledChatActive = settledPane != null && state.isAgentChatActive(settledPane.hostId, settledPane.blockId)
    val currentChatActive = currentPane != null && state.isAgentChatActive(currentPane.hostId, currentPane.blockId)
    val imeVisible = state.imeVisible || WindowInsets.ime.getBottom(LocalDensity.current) > 0
    val currentSurface = currentPane?.let { surfacesByPaneKey["${it.hostId}:${it.blockId}"] }

    var lastSettledPaneKey by remember { mutableStateOf("") }
    var lastSettledWasChat by remember { mutableStateOf<Boolean?>(null) }
    var suppressTerminalAccessoryUntilImeHidden by remember { mutableStateOf(false) }

    LaunchedEffect(imeVisible) {
        if (!imeVisible) {
            suppressTerminalAccessoryUntilImeHidden = false
        }
    }

    LaunchedEffect(settledPaneKey, settledChatActive) {
        if (settledPaneKey.isEmpty()) return@LaunchedEffect
        val prevKey = lastSettledPaneKey
        val prevWasChat = lastSettledWasChat
        lastSettledPaneKey = settledPaneKey
        lastSettledWasChat = settledChatActive
        if (prevWasChat == null || (prevKey == settledPaneKey && prevWasChat == settledChatActive)) {
            return@LaunchedEffect
        }

        inputFocusTick = 0

        fun hideAllIme() {
            surfacesByPaneKey[prevKey]?.hideIme()
            surfacesByPaneKey.values.forEach { s ->
                if (s.hasFocus()) s.hideIme()
            }
            focusManager.clearFocus(force = true)
            keyboardController?.hide()
            val imm = context.getSystemService(Context.INPUT_METHOD_SERVICE) as? InputMethodManager
            imm?.hideSoftInputFromWindow(localView.windowToken, 0)
        }

        when {
            !prevWasChat && !settledChatActive -> {
                // Terminal -> Terminal
                if (prevKey != settledPaneKey) {
                    val oldSurface = surfacesByPaneKey[prevKey]
                    if (state.terminalInputField) {
                        oldSurface?.clearFocus()
                    } else if (imeVisible || oldSurface?.hasFocus() == true) {
                        var newSurface = surfacesByPaneKey[settledPaneKey]
                        if (newSurface == null) {
                            delay(16L)
                            newSurface = surfacesByPaneKey[settledPaneKey]
                        }
                        if (newSurface != null) {
                            newSurface.requestFocusAndShowIme()
                        } else {
                            hideAllIme()
                        }
                    } else {
                        oldSurface?.clearFocus()
                    }
                }
            }
            !prevWasChat && settledChatActive -> {
                // Terminal -> Chat (swipe or mode toggle)
                hideAllIme()
            }
            prevWasChat && !settledChatActive -> {
                // Chat -> Terminal (swipe or mode toggle)
                if (imeVisible) {
                    suppressTerminalAccessoryUntilImeHidden = true
                }
                hideAllIme()
            }
            else -> {
                // Chat -> Chat
                hideAllIme()
            }
        }
    }

    val currentMeta = currentPane?.let { host?.blocks?.get(it.blockId) }
    val currentGlyph = currentMeta?.glyph ?: "terminal"
    val currentBadge = statusBadgeColor(currentPane?.statusState, currentPane?.unseen == true, theme)
    val currentWorking = currentPane?.statusState == "working"

    Box(
        modifier = modifier
            .fillMaxSize()
            .background(rgbColor(theme.paneBg))
            .statusBarsPadding()
            .navigationBarsPadding()
            .imePadding(),
    ) {
    Column(
        modifier = Modifier.fillMaxSize(),
    ) {
        // Compact Phone Top Bar: [< Back] [Sessions Popover] | Icon+Title/Subtitle | [Chat] [Tablet] [Search]
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .background(rgbColor(theme.paneBg))
                .padding(horizontal = 10.dp, vertical = 6.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            FrostedGlassCircleButton(
                theme = theme,
                size = 34.dp,
                onClick = { viewModel.backToSidebar() },
            ) {
                RettyIcons.ChevronLeft(tint = rgbColor(theme.text), size = 16.dp)
            }

            if (state.isWideScreen && state.tabletPhoneMode) {
                Spacer(Modifier.width(6.dp))

                FrostedGlassCircleButton(
                    theme = theme,
                    size = 34.dp,
                    onClick = { viewModel.setSessionSwitcherOpen(!state.sessionSwitcherOpen) },
                ) {
                    RettyIcons.Sidebar(
                        tint = if (state.sessionSwitcherOpen) rgbColor(theme.accent) else rgbColor(theme.text),
                        size = 15.dp,
                    )
                }
            }

            Spacer(Modifier.width(8.dp))

            // Center tappable pane header: running process icon + superscript status dot + glow on left of title
            Row(
                modifier = Modifier
                    .weight(1f)
                    .clip(RoundedCornerShape(10.dp))
                    .clickable { viewModel.openSessionPanesSheet(true) }
                    .padding(horizontal = 6.dp, vertical = 3.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Box(
                    modifier = Modifier.size(26.dp),
                    contentAlignment = Alignment.Center,
                ) {
                    if (currentWorking && state.workingIconEffect != WorkingIconEffect.OFF) {
                        val glowRgb = programAccentRgb(currentGlyph, theme.dark, theme.working)
                        WorkingIconGlow(
                            effect = state.workingIconEffect,
                            colorRgb = glowRgb,
                            isDark = theme.dark,
                            size = 26.dp,
                        )
                    }
                    ProgramGlyphCard(
                        glyph = currentGlyph,
                        theme = theme,
                        size = 21.dp,
                        statusColor = currentBadge,
                        ringColor = rgbColor(theme.paneBg),
                    )
                }

                Spacer(Modifier.width(8.dp))

                Column(modifier = Modifier.weight(1f)) {
                    val title = currentPane?.let {
                        val winPart = it.windowTitle.takeIf { wt -> wt.isNotBlank() && wt != it.paneTitle }
                        if (winPart != null) "$winPart · ${it.paneTitle}" else it.paneTitle
                    } ?: (session?.label ?: L10n.tr("common.terminal", lang))

                    Text(
                        text = title,
                        color = rgbColor(theme.text),
                        fontSize = 13.5.sp,
                        fontWeight = FontWeight.SemiBold,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                    val sub = currentMeta?.gitBranch?.let { "⎇ $it  ${currentPane.pwd.orEmpty()}" }
                        ?: currentPane?.pwd
                        ?: (host?.label ?: "")
                    if (sub.isNotBlank()) {
                        Text(
                            text = sub,
                            color = rgbColor(theme.textDim),
                            fontSize = 10.5.sp,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                }
            }

            Spacer(Modifier.width(8.dp))

            if (currentPane != null) {
                val chatOn = state.isAgentChatActive(currentPane.hostId, currentPane.blockId)
                val hasAgent = currentMeta?.agentChatKind != null
                if (hasAgent || chatOn) {
                    FrostedGlassCircleButton(
                        theme = theme,
                        size = 34.dp,
                        onClick = { viewModel.toggleAgentChat(currentPane.hostId, currentPane.blockId) },
                    ) {
                        Icon(
                            imageVector = if (chatOn) Icons.Rounded.Terminal else Icons.Rounded.Forum,
                            contentDescription = L10n.tr(if (chatOn) "chat.switch_terminal" else "chat.switch_chat", lang),
                            tint = rgbColor(theme.accent),
                            modifier = Modifier.size(16.dp),
                        )
                    }
                    Spacer(Modifier.width(6.dp))
                }
            }

            if (state.isWideScreen && state.tabletPhoneMode) {
                FrostedGlassCircleButton(
                    theme = theme,
                    size = 34.dp,
                    onClick = { viewModel.setTabletPhoneMode(false) },
                ) {
                    RettyIcons.TabletMode(tint = rgbColor(theme.accent), size = 15.dp)
                }
                Spacer(Modifier.width(6.dp))
            }

            FrostedGlassCircleButton(
                theme = theme,
                size = 34.dp,
                onClick = { viewModel.setSearchOpen(!state.searchOpen) },
            ) {
                RettyIcons.Search(
                    tint = if (state.searchOpen) rgbColor(theme.accent) else rgbColor(theme.text),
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
                        .clip(RoundedCornerShape(8.dp))
                        .background(rgbColor(theme.paneBg))
                        .padding(horizontal = 9.dp, vertical = 6.dp),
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
                            text = if (host?.status == "online") {
                                L10n.tr("pane.empty_in_session", lang)
                            } else {
                                L10n.fmt("pane.connecting_host", lang, host?.label ?: "host")
                            },
                            color = rgbColor(theme.textDim),
                            fontSize = 14.sp,
                        )
                        if (host != null && session != null && host.status == "online") {
                            Spacer(Modifier.height(10.dp))
                            Row(
                                modifier = Modifier
                                    .clip(RoundedCornerShape(10.dp))
                                    .background(rgbColor(theme.accent))
                                    .clickable { viewModel.newTab(host.id, session.sessionId, null) }
                                    .padding(horizontal = 14.dp, vertical = 8.dp),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                RettyIcons.Plus(tint = Color.White, size = 14.dp)
                                Spacer(Modifier.width(5.dp))
                                Text(
                                    L10n.tr("cmd.new_tab", lang),
                                    color = Color.White,
                                    fontSize = 13.sp,
                                    fontWeight = FontWeight.Medium,
                                )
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
                    val active = page == pagerState.settledPage
                    val chatActive = state.isAgentChatActive(pane.hostId, pane.blockId)
                    if (chatActive) {
                        val qKey = "${pane.hostId}:${pane.blockId}"
                        AgentChatView(
                            viewModel = viewModel,
                            pane = pane,
                            blockMeta = host?.blocks?.get(pane.blockId),
                            theme = theme,
                            lang = lang,
                            isActive = active,
                            defaultFollowLatest = state.chatFollowLatest,
                            queuedMessages = state.chatQueues[qKey].orEmpty(),
                            isQueueSending = qKey in state.chatQueueSending,
                            queueUploadStatus = state.chatQueueUploadStatus[qKey],
                            queueDispatchTick = state.chatQueueDispatchTick[qKey] ?: 0,
                            onSwitchToTerminal = {
                                viewModel.setAgentChatActive(false, pane.hostId, pane.blockId)
                            },
                            onOpenImagePath = { path ->
                                viewModel.openTerminalLink(
                                    pane.hostId,
                                    pane.blockId,
                                    DetectedTerminalLink(DetectedLinkKind.IMAGE_PATH, path, 0, 0),
                                )
                            },
                            onToast = { viewModel.showToast(it) },
                            modifier = Modifier.fillMaxSize(),
                        )
                    } else {
                        val paneKey = "${pane.hostId}:${pane.blockId}"
                        var pageSurface by remember(paneKey) { mutableStateOf<TerminalSurfaceView?>(null) }
                        DisposableEffect(paneKey) {
                            onDispose {
                                if (pageSurface != null && surfacesByPaneKey[paneKey] === pageSurface) {
                                    surfacesByPaneKey.remove(paneKey)
                                }
                            }
                        }
                        val paneMeta = host?.blocks?.get(pane.blockId)
                        Column(modifier = Modifier.fillMaxSize()) {
                            LiveTerminalSurface(
                                pane = pane,
                                isActive = active,
                                resizeEvenWhenInactive = false,
                                peerOwner = paneMeta?.peerOwner,
                                theme = theme,
                                lang = lang,
                                smoothScrolling = state.smoothScrolling,
                                copyOnSelect = state.copyOnSelect,
                                selectionActive = state.selectionActive && active,
                                keyboardVisible = imeVisible,
                                fitWidth = state.fitWidthOnPhone,
                                fontSizeSp = state.workspace.fontSize,
                                ctrlArmed = state.ctrlArmed,
                                altArmed = state.altArmed,
                                onConsumeStickyMods = { viewModel.clearStickyMods() },
                                onSelectionModeChanged = { viewModel.setSelectionActive(it) },
                                onTextCopied = { viewModel.showToast(L10n.tr("pane.copied", lang)) },
                                onFontSizeChanged = { viewModel.setFontSize(it) },
                                onOpenUrl = { url ->
                                    runCatching {
                                        context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)))
                                    }
                                },
                                onOpenTerminalLink = { link ->
                                    viewModel.openTerminalLink(pane.hostId, pane.blockId, link)
                                },
                                onOpenKittyImage = { bmp, title ->
                                    viewModel.openKittyImage(bmp, title)
                                },
                                onFocusRequested = {
                                    suppressTerminalAccessoryUntilImeHidden = false
                                },
                                onInterceptImeRequest = if (state.terminalInputField) {
                                    {
                                        suppressTerminalAccessoryUntilImeHidden = false
                                        inputFocusTick++
                                    }
                                } else null,
                                onViewReady = { v ->
                                    pageSurface = v
                                    surfacesByPaneKey[paneKey] = v
                                },
                                modifier = Modifier.weight(1f).fillMaxWidth(),
                            )
                            val agentKind = paneMeta?.agentChatKind
                            if (agentKind != null) {
                                TerminalAgentUsageBar(
                                    hostId = pane.hostId,
                                    sessionId = pane.sessionId,
                                    blockId = pane.blockId,
                                    agentKind = agentKind,
                                    isWorking = pane.statusState == "working" || paneMeta.statusState == "working",
                                    isActive = active,
                                    theme = theme,
                                )
                            }
                        }
                    }
                }
            }

            // Floating Selection Action Pill (overlaid so entering/leaving selection NEVER resizes the terminal or snaps scrollback to bottom!)
            if (state.selectionActive && currentPane != null) {
                FloatingSelectionActionPill(
                    theme = theme,
                    lang = lang,
                    onCopy = {
                        val txt = RettyNativeBridge.nativeSelectionText(currentPane.hostId, currentPane.blockId)
                        if (!txt.isNullOrEmpty()) {
                            val cm = context.getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager
                            cm?.setPrimaryClip(ClipData.newPlainText("Terminal", txt))
                            viewModel.showToast(L10n.tr("pane.copied", lang))
                        }
                        RettyNativeBridge.nativeSelectionClear(currentPane.hostId, currentPane.blockId)
                        viewModel.setSelectionActive(false)
                    },
                    onClear = {
                        RettyNativeBridge.nativeSelectionClear(currentPane.hostId, currentPane.blockId)
                        viewModel.setSelectionActive(false)
                    },
                    modifier = Modifier
                        .align(Alignment.BottomCenter)
                        .padding(bottom = 12.dp),
                )
            }
        }

        // Optional bottom terminal input field (buffered compose before committing to terminal)
        if (currentPane != null && state.terminalInputField && !currentChatActive) {
            val pKey = "${currentPane.hostId}:${currentPane.blockId}"
            TerminalInputFieldBar(
                paneKey = pKey,
                value = draftsByPane[pKey].orEmpty(),
                onValueChange = { draftsByPane[pKey] = it },
                theme = theme,
                lang = lang,
                focusRequestTick = inputFocusTick,
                onFocusRequestConsumed = { inputFocusTick = 0 },
                onInputFocused = { suppressTerminalAccessoryUntilImeHidden = false },
                onCommit = { text, sendEnter ->
                    commitTerminalInput(
                        scope = scope,
                        hostId = currentPane.hostId,
                        sessionId = currentPane.sessionId,
                        blockId = currentPane.blockId,
                        text = text,
                        sendEnter = sendEnter,
                        surface = currentSurface,
                    )
                },
                onCollapse = {
                    val wasImeOpen = imeVisible
                    viewModel.setTerminalInputField(false)
                    focusManager.clearFocus()
                    if (wasImeOpen) {
                        currentSurface?.requestFocusAndShowIme()
                    }
                },
            )
        }

        // Bottom Visual Wireframe Session Layout Indicator Bar ([ ] [][] [ ])
        if (host != null && session != null && panes.isNotEmpty()) {
            SessionLayoutIndicatorBar(
                host = host,
                session = session,
                focusedBlockId = currentPane?.blockId ?: state.focusedBlockId,
                theme = theme,
                onSelectBlock = { windowId, blockId ->
                    viewModel.focusPane(host.id, session.sessionId, windowId, blockId, enterCompactPane = true)
                },
                onMoveWindow = { windowId, beforeWindowId ->
                    viewModel.moveWindow(host.id, session.sessionId, windowId, beforeWindowId)
                },
            )
        }

        // Modernized Symbol Keyboard Accessory Bar (terminal mode only; Agent Chat has its own composer + hide keyboard button)
        val showTerminalAccessory = currentPane != null &&
            imeVisible &&
            !currentChatActive &&
            !settledChatActive &&
            !suppressTerminalAccessoryUntilImeHidden
        if (showTerminalAccessory && currentPane != null) {
            TerminalAccessoryBar(
                hostId = currentPane.hostId,
                sessionId = currentPane.sessionId,
                blockId = currentPane.blockId,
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
                        currentSurface?.clearFocus()
                        suppressTerminalAccessoryUntilImeHidden = false
                        inputFocusTick++
                    } else {
                        focusManager.clearFocus()
                        currentSurface?.requestFocusAndShowIme()
                    }
                },
                onToggleCtrl = { viewModel.toggleCtrlArmed() },
                onToggleAlt = { viewModel.toggleAltArmed() },
                onSendKey = { keyName, mods ->
                    currentSurface?.ensureSizeOwnershipOnInput()
                    val effectiveMods = mods or (if (state.ctrlArmed) 2 else 0) or (if (state.altArmed) 4 else 0)
                    RettyNativeBridge.nativeSendKey(
                        currentPane.hostId,
                        currentPane.sessionId,
                        currentPane.blockId,
                        keyName,
                        effectiveMods,
                        "",
                    )
                    if (mods == 0 && (state.ctrlArmed || state.altArmed)) {
                        viewModel.clearStickyMods()
                    }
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
                        currentSurface?.ensureSizeOwnershipOnInput()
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
                onHideKeyboard = {
                    currentSurface?.hideIme()
                    focusManager.clearFocus(force = true)
                    keyboardController?.hide()
                    val imm = context.getSystemService(Context.INPUT_METHOD_SERVICE) as? InputMethodManager
                    imm?.hideSoftInputFromWindow(localView.windowToken, 0)
                },
            )
        }
    }

        if (state.sessionSwitcherOpen) {
            TabletSessionSwitcherPopup(
                state = state,
                viewModel = viewModel,
                enterCompactPane = true,
                onDismiss = { viewModel.setSessionSwitcherOpen(false) },
            )
        }
    }
}

/**
 * Miniature split-pane wireframe strip directly above the keyboard accessory bar (matching iPhone Retty):
 * Each tab renders its actual split layout (`[ ] [][] [ ]`), highlighting the focused pane in accent
 * (or violet when running an AI coding agent) and drawing top-left agent status dots.
 */
@Composable
private fun SessionLayoutIndicatorBar(
    host: HostState,
    session: SessionState,
    focusedBlockId: String?,
    theme: ThemePalette,
    onSelectBlock: (windowId: String, blockId: String) -> Unit,
    onMoveWindow: (windowId: String, beforeWindowId: String?) -> Unit,
) {
    val scroll = rememberScrollState()
    val view = LocalView.current
    val windows = session.windows
    if (windows.isEmpty()) return

    val orderedIds = remember(windows) { windows.map { it.windowId } }
    val thumbBounds = remember(session.sessionId) { mutableStateMapOf<String, Rect>() }
    var draggingWindowId by remember { mutableStateOf<String?>(null) }
    var dragPointerX by remember { mutableFloatStateOf(0f) }
    var insertBeforeId by remember { mutableStateOf<String?>(null) }
    var insertChanged by remember { mutableStateOf(false) }

    fun recomputeInsertTarget(dragId: String, xRoot: Float) {
        val visible = orderedIds.mapNotNull { id -> thumbBounds[id]?.let { id to it } }
        if (visible.isEmpty()) return
        var before: String? = null
        for ((id, r) in visible) {
            if (xRoot < r.center.x) {
                before = id
                break
            }
        }
        val curIdx = orderedIds.indexOf(dragId)
        val changed = when {
            curIdx < 0 -> false
            before == dragId -> false
            before == null -> curIdx != orderedIds.lastIndex
            else -> orderedIds.getOrNull(curIdx + 1) != before
        }
        insertBeforeId = before
        insertChanged = changed
    }

    BoxWithConstraints(
        modifier = Modifier
            .fillMaxWidth()
            .background(rgbColor(theme.paneBg))
            .padding(vertical = 6.dp),
    ) {
        val containerW = maxWidth
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .horizontalScroll(scroll),
        ) {
            Row(
                modifier = Modifier
                    .widthIn(min = containerW)
                    .padding(horizontal = 12.dp),
                horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.CenterHorizontally),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                windows.forEach { win ->
                    val showBarBefore = draggingWindowId != null && insertChanged && insertBeforeId == win.windowId
                    if (showBarBefore) {
                        Box(
                            modifier = Modifier
                                .width(2.5.dp)
                                .height(22.dp)
                                .clip(CircleShape)
                                .background(rgbColor(theme.accent)),
                        )
                    }
                    Box(
                        modifier = Modifier
                            .onGloballyPositioned { coords ->
                                thumbBounds[win.windowId] = coords.boundsInRoot()
                            }
                            .alpha(if (draggingWindowId == win.windowId) 0.4f else 1f)
                            .pointerInput(win.windowId, orderedIds) {
                                detectDragGesturesAfterLongPress(
                                    onDragStart = { localOffset ->
                                        if (windows.size <= 1) return@detectDragGesturesAfterLongPress
                                        view.performHapticFeedback(HapticFeedbackConstants.LONG_PRESS)
                                        draggingWindowId = win.windowId
                                        val rect = thumbBounds[win.windowId]
                                        dragPointerX = (rect?.left ?: 0f) + localOffset.x
                                        recomputeInsertTarget(win.windowId, dragPointerX)
                                    },
                                    onDrag = { change, dragAmount ->
                                        val activeId = draggingWindowId ?: return@detectDragGesturesAfterLongPress
                                        change.consume()
                                        dragPointerX += dragAmount.x
                                        recomputeInsertTarget(activeId, dragPointerX)
                                    },
                                    onDragEnd = {
                                        val activeId = draggingWindowId
                                        val before = insertBeforeId
                                        val changed = insertChanged
                                        draggingWindowId = null
                                        insertBeforeId = null
                                        insertChanged = false
                                        if (activeId != null && changed) {
                                            onMoveWindow(activeId, before)
                                        }
                                    },
                                    onDragCancel = {
                                        draggingWindowId = null
                                        insertBeforeId = null
                                        insertChanged = false
                                    },
                                )
                            },
                    ) {
                        TabWireframeThumbnail(
                            host = host,
                            window = win,
                            focusedBlockId = focusedBlockId,
                            theme = theme,
                            onSelectBlock = { bid -> onSelectBlock(win.windowId, bid) },
                        )
                    }
                }
                if (draggingWindowId != null && insertChanged && insertBeforeId == null) {
                    Box(
                        modifier = Modifier
                            .width(2.5.dp)
                            .height(22.dp)
                            .clip(CircleShape)
                            .background(rgbColor(theme.accent)),
                    )
                }
            }
        }
    }
}

@Composable
private fun TabWireframeThumbnail(
    host: HostState,
    window: WindowViewState,
    focusedBlockId: String?,
    theme: ThemePalette,
    onSelectBlock: (String) -> Unit,
) {
    val tiledLayer = window.layers.firstOrNull { it.kind != "floating" }
    val floatingLayers = window.layers.filter { it.kind == "floating" }
    val layout = tiledLayer?.layout
    val fallbackBlock = tiledLayer?.blocks?.firstOrNull()?.blockId
        ?: floatingLayers.firstOrNull()?.blocks?.firstOrNull()?.blockId

    Box(
        modifier = Modifier
            .size(width = 40.dp, height = 24.dp),
    ) {
        if (layout != null) {
            WireframeNode(
                node = layout,
                host = host,
                focusedBlockId = focusedBlockId,
                theme = theme,
                onSelectBlock = onSelectBlock,
                modifier = Modifier.fillMaxSize(),
            )
        } else if (fallbackBlock != null) {
            WireframePaneCell(
                blockId = fallbackBlock,
                host = host,
                focused = fallbackBlock == focusedBlockId,
                theme = theme,
                onClick = { onSelectBlock(fallbackBlock) },
                modifier = Modifier.fillMaxSize(),
            )
        }

        // Floating pane overlay miniature if present
        floatingLayers.firstOrNull()?.blocks?.firstOrNull()?.blockId?.let { fBid ->
            if (layout != null || fallbackBlock != fBid) {
                WireframePaneCell(
                    blockId = fBid,
                    host = host,
                    focused = fBid == focusedBlockId,
                    theme = theme,
                    onClick = { onSelectBlock(fBid) },
                    modifier = Modifier
                        .align(Alignment.BottomEnd)
                        .padding(2.dp)
                        .size(width = 16.dp, height = 10.dp),
                )
            }
        }
    }
}

@Composable
private fun WireframeNode(
    node: LayoutNodeState,
    host: HostState,
    focusedBlockId: String?,
    theme: ThemePalette,
    onSelectBlock: (String) -> Unit,
    modifier: Modifier = Modifier,
) {
    val split = node.split
    if (split == null) {
        val bid = node.blockId ?: return
        WireframePaneCell(
            blockId = bid,
            host = host,
            focused = bid == focusedBlockId,
            theme = theme,
            onClick = { onSelectBlock(bid) },
            modifier = modifier,
        )
        return
    }
    val w1 = split.ratio.toFloat().coerceIn(0.2f, 0.8f)
    val w2 = (1f - w1).coerceAtLeast(0.2f)
    if (split.direction == "horizontal") {
        Row(
            modifier = modifier,
            horizontalArrangement = Arrangement.spacedBy(2.dp),
        ) {
            WireframeNode(split.before, host, focusedBlockId, theme, onSelectBlock, Modifier.weight(w1).fillMaxHeight())
            WireframeNode(split.after, host, focusedBlockId, theme, onSelectBlock, Modifier.weight(w2).fillMaxHeight())
        }
    } else {
        Column(
            modifier = modifier,
            verticalArrangement = Arrangement.spacedBy(2.dp),
        ) {
            WireframeNode(split.before, host, focusedBlockId, theme, onSelectBlock, Modifier.weight(w1).fillMaxWidth())
            WireframeNode(split.after, host, focusedBlockId, theme, onSelectBlock, Modifier.weight(w2).fillMaxWidth())
        }
    }
}

@Composable
private fun WireframePaneCell(
    blockId: String,
    host: HostState,
    focused: Boolean,
    theme: ThemePalette,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val meta = host.blocks[blockId]
    val isAgent = isAgentGlyph(meta?.glyph ?: "")
    val statusDot = statusBadgeColor(meta?.statusState, meta?.unseen == true, theme)

    val agentTint = Color(0xFF9E77ED)
    val fill = when {
        focused && isAgent -> agentTint.copy(alpha = 0.88f)
        focused -> rgbColor(theme.accent).copy(alpha = 0.88f)
        isAgent -> agentTint.copy(alpha = if (theme.dark) 0.28f else 0.22f)
        else -> if (theme.dark) Color.White.copy(alpha = 0.08f) else Color.Black.copy(alpha = 0.07f)
    }
    val stroke = when {
        focused && isAgent -> agentTint
        focused -> rgbColor(theme.accent)
        isAgent -> agentTint.copy(alpha = 0.65f)
        else -> if (theme.dark) Color.White.copy(alpha = 0.24f) else Color.Black.copy(alpha = 0.22f)
    }

    Box(
        modifier = modifier
            .clip(RoundedCornerShape(4.dp))
            .background(fill)
            .border(if (focused) 1.2.dp else 0.8.dp, stroke, RoundedCornerShape(4.dp))
            .clickable(onClick = onClick),
    ) {
        if (statusDot != null) {
            Box(
                modifier = Modifier
                    .align(Alignment.TopStart)
                    .padding(2.dp)
                    .size(4.dp)
                    .clip(CircleShape)
                    .background(statusDot),
            )
        }
    }
}

@Composable
internal fun FloatingSelectionActionPill(
    theme: ThemePalette,
    lang: AppLanguage,
    onCopy: () -> Unit,
    onClear: () -> Unit,
    modifier: Modifier = Modifier,
) {
    Row(
        modifier = modifier,
        horizontalArrangement = Arrangement.spacedBy(8.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Row(
            modifier = Modifier
                .shadow(10.dp, CircleShape)
                .clip(CircleShape)
                .background(rgbColor(theme.accent))
                .clickable { onCopy() }
                .padding(horizontal = 16.dp, vertical = 9.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            RettyIcons.Copy(tint = Color.White, size = 13.5.dp)
            Spacer(Modifier.width(6.dp))
            Text(
                text = L10n.tr("pane.copy_selection", lang),
                color = Color.White,
                fontSize = 13.sp,
                fontWeight = FontWeight.SemiBold,
            )
        }
        FrostedGlassCircleButton(
            theme = theme,
            size = 36.dp,
            onClick = onClear,
        ) {
            RettyIcons.Close(tint = rgbColor(theme.text), size = 13.dp)
        }
    }
}

@Composable
fun LiveTerminalSurface(
    pane: OrderedPaneRef,
    isActive: Boolean,
    resizeEvenWhenInactive: Boolean = false,
    peerOwner: String? = null,
    theme: ThemePalette,
    lang: AppLanguage,
    smoothScrolling: Boolean = true,
    copyOnSelect: Boolean = true,
    selectionActive: Boolean = false,
    keyboardVisible: Boolean = false,
    fitWidth: Boolean,
    fontSizeSp: Float,
    ctrlArmed: Boolean,
    altArmed: Boolean,
    onConsumeStickyMods: () -> Unit,
    onSelectionModeChanged: (Boolean) -> Unit,
    onTextCopied: ((String) -> Unit)? = null,
    onFontSizeChanged: (Float) -> Unit,
    onOpenUrl: (String) -> Unit,
    onOpenTerminalLink: ((DetectedTerminalLink) -> Unit)? = null,
    onOpenKittyImage: ((Bitmap, String) -> Unit)? = null,
    onFocusRequested: (() -> Unit)? = null,
    onInterceptImeRequest: (() -> Unit)? = null,
    onViewReady: ((TerminalSurfaceView) -> Unit)? = null,
    modifier: Modifier = Modifier,
) {
    val viewHolder = remember { arrayOfNulls<TerminalSurfaceView>(1) }
    var mismatchShown by remember(pane.hostId, pane.blockId) { mutableStateOf(false) }
    var mismatchCols by remember(pane.hostId, pane.blockId) { mutableStateOf(0) }
    var mismatchRows by remember(pane.hostId, pane.blockId) { mutableStateOf(0) }

    LaunchedEffect(pane.hostId, pane.blockId) {
        launch {
            RettyNativeBridge.terminalDirty.collect { ev ->
                if (ev.hostId == pane.hostId && ev.blockId == pane.blockId) {
                    viewHolder[0]?.refreshFrame(force = false)
                }
            }
        }
        while (true) {
            delay(250)
            viewHolder[0]?.refreshFrame(force = false)
        }
    }

    Box(modifier = modifier.fillMaxSize().clipToBounds()) {
        AndroidView(
            modifier = Modifier.fillMaxSize(),
            factory = { ctx ->
                TerminalSurfaceView(ctx).also { v ->
                    v.setPadding(12, 6, 12, 6)
                    viewHolder[0] = v
                    onViewReady?.invoke(v)
                }
            },
            update = { v ->
                viewHolder[0] = v
                onViewReady?.invoke(v)
                v.resizeEvenWhenInactive = resizeEvenWhenInactive
                v.peerOwner = peerOwner
                v.smoothScrolling = smoothScrolling
                v.copyOnSelect = copyOnSelect
                v.keyboardVisible = keyboardVisible
                v.fitWidth = fitWidth
                v.ctrlArmed = ctrlArmed
                v.altArmed = altArmed
                v.onConsumeStickyMods = onConsumeStickyMods
                v.onSelectionModeChanged = onSelectionModeChanged
                v.onTextCopied = onTextCopied
                v.onFontSizeChanged = onFontSizeChanged
                v.onOpenUrl = onOpenUrl
                v.onOpenTerminalLink = onOpenTerminalLink
                v.onOpenKittyImage = onOpenKittyImage
                v.onFocusRequested = onFocusRequested
                v.onInterceptImeRequest = onInterceptImeRequest
                v.onSizeMismatchChanged = { shown, cols, rows ->
                    mismatchShown = shown
                    mismatchCols = cols
                    mismatchRows = rows
                }
                v.syncSelectionActive(selectionActive)
                v.setFontSizeSp(fontSizeSp)
                v.bind(pane.hostId, pane.sessionId, pane.blockId, active = isActive)
            },
        )

        if (mismatchShown) {
            val pillBg = rgbColor(if (theme.dark) theme.sidebarActive else theme.sidebarHover).copy(alpha = 0.94f)
            Row(
                modifier = Modifier
                    .align(Alignment.BottomCenter)
                    .padding(horizontal = 12.dp, vertical = 10.dp)
                    .clip(CircleShape)
                    .background(pillBg)
                    .border(0.75.dp, rgbColor(theme.borderSubtle), CircleShape)
                    .clickable { viewHolder[0]?.takeOverSize() }
                    .padding(horizontal = 12.dp, vertical = 6.dp),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(4.dp),
            ) {
                val owner = peerOwner?.takeIf { it.isNotBlank() }
                if (owner != null) {
                    val prefix = L10n.tr("pane.sized_by_prefix", lang)
                    val suffix = L10n.tr("pane.sized_by_suffix", lang)
                    if (prefix.isNotEmpty()) {
                        Text(text = prefix, color = rgbColor(theme.textDim), fontSize = 11.5.sp, maxLines = 1)
                    }
                    Text(
                        text = owner,
                        color = rgbColor(theme.text),
                        fontSize = 11.5.sp,
                        fontWeight = FontWeight.Medium,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f, fill = false),
                    )
                    if (suffix.isNotEmpty()) {
                        Text(text = suffix, color = rgbColor(theme.textDim), fontSize = 11.5.sp, maxLines = 1)
                    }
                } else {
                    Text(
                        text = L10n.tr("pane.sized_by_other", lang),
                        color = rgbColor(theme.textDim),
                        fontSize = 11.5.sp,
                        maxLines = 1,
                    )
                }
                Text(text = "·", color = rgbColor(theme.textFaint), fontSize = 11.5.sp)
                Text(text = "${mismatchCols}×${mismatchRows}", color = rgbColor(theme.textDim), fontSize = 11.5.sp)
                Text(text = "·", color = rgbColor(theme.textFaint), fontSize = 11.5.sp)
                Text(
                    text = L10n.tr("pane.take_over", lang),
                    color = rgbColor(theme.accent),
                    fontSize = 11.5.sp,
                    fontWeight = FontWeight.SemiBold,
                    maxLines = 1,
                )
            }
        }
    }
}

/**
 * Symbol Keyboard Accessory Bar matching iOS Retty:
 * Left scrollable symbol keys + merged 4-way drag/hold Arrow Joystick,
 * with Hide Keyboard pinned flush to the right edge.
 */
@Composable
internal fun TerminalAccessoryBar(
    hostId: String,
    sessionId: String,
    blockId: String,
    theme: ThemePalette,
    lang: AppLanguage,
    ctrlArmed: Boolean,
    altArmed: Boolean,
    selectionActive: Boolean,
    inputFieldEnabled: Boolean = false,
    onToggleInputField: (() -> Unit)? = null,
    onToggleCtrl: () -> Unit,
    onToggleAlt: () -> Unit,
    onSendKey: (String, Int) -> Unit,
    onCopySelection: () -> Unit,
    onPaste: () -> Unit,
    onClear: () -> Unit,
    onHideKeyboard: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val scroll = rememberScrollState()
    val barBg = rgbColor(theme.sidebarBg)
    val dividerColor = if (theme.dark) Color.White.copy(alpha = 0.08f) else Color.Black.copy(alpha = 0.08f)

    Row(
        modifier = modifier
            .fillMaxWidth()
            .background(barBg)
            .border(0.5.dp, dividerColor)
            .padding(horizontal = 6.dp, vertical = 5.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        // Scrollable symbol chips
        Row(
            modifier = Modifier
                .weight(1f)
                .horizontalScroll(scroll),
            horizontalArrangement = Arrangement.spacedBy(5.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            if (selectionActive) {
                AccessoryTextChip(
                    label = L10n.tr("pane.copy_selection", lang),
                    theme = theme,
                    active = true,
                    onClick = onCopySelection,
                )
            }
            AccessoryTextChip("⎋", theme) { onSendKey("escape", 0) }
            AccessoryTextChip("⇥", theme) { onSendKey("tab", 0) }
            AccessoryTextChip("⌃", theme, active = ctrlArmed, onClick = onToggleCtrl)
            AccessoryTextChip("⌥", theme, active = altArmed, onClick = onToggleAlt)

            // Merged 4-way drag & hold Arrow Joystick
            ArrowJoystickChip(
                theme = theme,
                onArrow = { dir -> onSendKey(dir, 0) },
            )

            AccessoryIconChip(theme = theme, onClick = onPaste) { tint ->
                RettyIcons.Copy(tint = tint, size = 15.dp)
            }
            AccessoryTextChip("^C", theme) { onSendKey("c", 2) }
            AccessoryTextChip("^D", theme) { onSendKey("d", 2) }
            AccessoryIconChip(theme = theme, onClick = onClear) { tint ->
                RettyIcons.Eraser(tint = tint, size = 15.dp)
            }
            AccessoryTextChip("/", theme) {
                RettyNativeBridge.nativeSendText(hostId, sessionId, blockId, "/")
            }
            AccessoryTextChip("-", theme) {
                RettyNativeBridge.nativeSendText(hostId, sessionId, blockId, "-")
            }
            AccessoryTextChip("|", theme) {
                RettyNativeBridge.nativeSendText(hostId, sessionId, blockId, "|")
            }
        }

        Spacer(Modifier.width(6.dp))

        // Subtle separator + Pinned-right Quick Toggle (Input Field) & Hide Keyboard button
        Box(
            modifier = Modifier
                .width(0.75.dp)
                .height(22.dp)
                .background(dividerColor),
        )
        Spacer(Modifier.width(6.dp))
        if (onToggleInputField != null) {
            AccessoryIconChip(
                theme = theme,
                active = inputFieldEnabled,
                onClick = onToggleInputField,
            ) { tint ->
                Icon(
                    imageVector = Icons.Rounded.EditNote,
                    contentDescription = L10n.tr("terminal.input_toggle", lang),
                    tint = tint,
                    modifier = Modifier.size(18.dp),
                )
            }
            Spacer(Modifier.width(5.dp))
        }
        AccessoryIconChip(theme = theme, onClick = onHideKeyboard) { tint ->
            RettyIcons.KeyboardHide(tint = tint, size = 16.dp)
        }
    }
}

internal fun commitTerminalInput(
    scope: kotlinx.coroutines.CoroutineScope,
    hostId: String,
    sessionId: String,
    blockId: String,
    text: String,
    sendEnter: Boolean,
    surface: TerminalSurfaceView? = null,
) {
    surface?.ensureSizeOwnershipOnInput()
    if (text.isNotEmpty()) {
        if (text.contains('\n')) {
            RettyNativeBridge.nativeSendPaste(hostId, sessionId, blockId, text)
        } else {
            RettyNativeBridge.nativeSendText(hostId, sessionId, blockId, text)
        }
    }
    if (sendEnter) {
        if (text.contains('\n')) {
            scope.launch {
                delay(35L)
                RettyNativeBridge.nativeSendKey(hostId, sessionId, blockId, "enter", 0, "")
            }
        } else {
            RettyNativeBridge.nativeSendKey(hostId, sessionId, blockId, "enter", 0, "")
        }
    }
}

@Composable
internal fun TerminalInputFieldBar(
    paneKey: String,
    value: String,
    onValueChange: (String) -> Unit,
    theme: ThemePalette,
    lang: AppLanguage,
    focusRequestTick: Int,
    onFocusRequestConsumed: () -> Unit = {},
    onInputFocused: () -> Unit = {},
    onCommit: (text: String, sendEnter: Boolean) -> Unit,
    onCollapse: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val focusRequester = remember { FocusRequester() }
    val keyboardController = LocalSoftwareKeyboardController.current
    val dividerColor = if (theme.dark) Color.White.copy(alpha = 0.08f) else Color.Black.copy(alpha = 0.08f)
    val pillBg = if (theme.dark) Color.White.copy(alpha = 0.07f) else Color.Black.copy(alpha = 0.05f)
    val pillBorder = if (theme.dark) Color.White.copy(alpha = 0.12f) else Color.Black.copy(alpha = 0.10f)

    LaunchedEffect(focusRequestTick) {
        if (focusRequestTick > 0) {
            delay(20L)
            runCatching { focusRequester.requestFocus() }
            keyboardController?.show()
            onFocusRequestConsumed()
        }
    }

    Row(
        modifier = modifier
            .fillMaxWidth()
            .background(rgbColor(theme.paneBg))
            .border(0.5.dp, dividerColor)
            .padding(horizontal = 8.dp, vertical = 6.dp),
        verticalAlignment = Alignment.Bottom,
        horizontalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        // Collapse back to direct terminal input
        Box(
            modifier = Modifier
                .size(34.dp)
                .clip(CircleShape)
                .background(pillBg)
                .border(0.5.dp, pillBorder, CircleShape)
                .clickable(onClick = onCollapse),
            contentAlignment = Alignment.Center,
        ) {
            Icon(
                imageVector = Icons.Rounded.Terminal,
                contentDescription = L10n.tr("terminal.input_toggle", lang),
                tint = rgbColor(theme.textDim),
                modifier = Modifier.size(16.dp),
            )
        }

        // Buffered text field
        Box(
            modifier = Modifier
                .weight(1f)
                .clip(RoundedCornerShape(17.dp))
                .background(pillBg)
                .border(0.6.dp, pillBorder, RoundedCornerShape(17.dp))
                .padding(horizontal = 12.dp, vertical = 8.dp),
            contentAlignment = Alignment.CenterStart,
        ) {
            BasicTextField(
                value = value,
                onValueChange = onValueChange,
                textStyle = TextStyle(
                    color = rgbColor(theme.text),
                    fontSize = 14.sp,
                ),
                cursorBrush = SolidColor(rgbColor(theme.accent)),
                maxLines = 4,
                modifier = Modifier
                    .fillMaxWidth()
                    .focusRequester(focusRequester)
                    .onFocusChanged { if (it.isFocused) onInputFocused() },
                decorationBox = { inner ->
                    if (value.isEmpty()) {
                        Text(
                            text = L10n.tr("terminal.input_placeholder", lang),
                            color = rgbColor(theme.textFaint),
                            fontSize = 14.sp,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                    inner()
                },
            )
        }

        // Optional secondary button: Insert text without Enter
        if (value.isNotEmpty()) {
            Box(
                modifier = Modifier
                    .size(34.dp)
                    .clip(CircleShape)
                    .background(pillBg)
                    .border(0.5.dp, pillBorder, CircleShape)
                    .clickable {
                        val txt = value
                        onValueChange("")
                        onCommit(txt, false)
                    },
                contentAlignment = Alignment.Center,
            ) {
                Icon(
                    imageVector = Icons.AutoMirrored.Rounded.ArrowForward,
                    contentDescription = L10n.tr("terminal.input_insert", lang),
                    tint = rgbColor(theme.text),
                    modifier = Modifier.size(16.dp),
                )
            }
        }

        // Primary button: Commit text + Enter (or bare Enter when empty)
        val hasText = value.isNotEmpty()
        Box(
            modifier = Modifier
                .size(34.dp)
                .clip(CircleShape)
                .background(if (hasText) rgbColor(theme.accent) else pillBg)
                .border(
                    width = if (hasText) 0.dp else 0.5.dp,
                    color = if (hasText) Color.Transparent else pillBorder,
                    shape = CircleShape,
                )
                .clickable {
                    val txt = value
                    if (txt.isNotEmpty()) onValueChange("")
                    onCommit(txt, true)
                },
            contentAlignment = Alignment.Center,
        ) {
            Icon(
                imageVector = Icons.AutoMirrored.Rounded.KeyboardReturn,
                contentDescription = L10n.tr("terminal.input_send", lang),
                tint = if (hasText) Color.White else rgbColor(theme.textDim),
                modifier = Modifier.size(16.dp),
            )
        }
    }
}

/**
 * Merged 4-way Arrow Joystick button: press & drag in any cardinal direction to trigger
 * Up/Down/Left/Right, and keep holding to repeat continuously at 85ms intervals!
 */
@Composable
private fun ArrowJoystickChip(
    theme: ThemePalette,
    onArrow: (String) -> Unit,
) {
    val scope = rememberCoroutineScope()
    val view = LocalView.current
    var activeDir by remember { mutableStateOf<String?>(null) }

    val bg = if (activeDir != null) rgbColor(theme.accent) else rgbColor(theme.sidebarHover)
    val fg = if (activeDir != null) Color.White else rgbColor(theme.text)
    val rim = if (theme.dark) Color.White.copy(alpha = 0.10f) else Color.Black.copy(alpha = 0.08f)

    Box(
        modifier = Modifier
            .height(34.dp)
            .width(42.dp)
            .clip(RoundedCornerShape(8.dp))
            .background(bg)
            .border(0.5.dp, rim, RoundedCornerShape(8.dp))
            .pointerInput(Unit) {
                awaitEachGesture {
                    val down = awaitFirstDown(requireUnconsumed = false)
                    val start = down.position
                    var currentDir: String? = null
                    var repeatJob: Job? = null

                    fun setDir(dir: String?) {
                        if (dir == currentDir) return
                        currentDir = dir
                        activeDir = dir
                        repeatJob?.cancel()
                        repeatJob = null
                        if (dir != null) {
                            view.performHapticFeedback(HapticFeedbackConstants.KEYBOARD_TAP)
                            onArrow(dir)
                            repeatJob = scope.launch {
                                delay(260L)
                                while (isActive) {
                                    onArrow(dir)
                                    delay(85L)
                                }
                            }
                        }
                    }

                    try {
                        while (true) {
                            val event = awaitPointerEvent()
                            val change = event.changes.firstOrNull { it.id == down.id } ?: break
                            if (!change.pressed) break
                            val dx = change.position.x - start.x
                            val dy = change.position.y - start.y
                            val threshold = 18f
                            if (abs(dx) > threshold || abs(dy) > threshold) {
                                change.consume()
                                val dir = if (abs(dx) >= abs(dy)) {
                                    if (dx > 0f) "right" else "left"
                                } else {
                                    if (dy > 0f) "down" else "up"
                                }
                                setDir(dir)
                            }
                        }
                    } finally {
                        repeatJob?.cancel()
                        activeDir = null
                    }
                }
            },
        contentAlignment = Alignment.Center,
    ) {
        val label = when (activeDir) {
            "up" -> "↑"
            "down" -> "↓"
            "left" -> "←"
            "right" -> "→"
            else -> null
        }
        if (label != null) {
            Text(text = label, color = fg, fontSize = 15.sp, fontWeight = FontWeight.Bold)
        } else {
            RettyIcons.FourWayArrows(tint = fg, size = 15.5.dp)
        }
    }
}

@Composable
private fun AccessoryTextChip(
    label: String,
    theme: ThemePalette,
    active: Boolean = false,
    onClick: () -> Unit,
) {
    val bg = if (active) rgbColor(theme.accent) else rgbColor(theme.sidebarHover)
    val fg = if (active) Color.White else rgbColor(theme.text)
    val rim = if (theme.dark) Color.White.copy(alpha = 0.10f) else Color.Black.copy(alpha = 0.08f)
    Box(
        modifier = Modifier
            .height(34.dp)
            .widthIn(min = 36.dp)
            .clip(RoundedCornerShape(8.dp))
            .background(bg)
            .border(0.5.dp, rim, RoundedCornerShape(8.dp))
            .clickable(onClick = onClick)
            .padding(horizontal = 10.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            text = label,
            color = fg,
            fontSize = 13.5.sp,
            fontWeight = FontWeight.Medium,
        )
    }
}

@Composable
private fun AccessoryIconChip(
    theme: ThemePalette,
    active: Boolean = false,
    onClick: () -> Unit,
    icon: @Composable (tint: Color) -> Unit,
) {
    val bg = if (active) rgbColor(theme.accent) else rgbColor(theme.sidebarHover)
    val fg = if (active) Color.White else rgbColor(theme.text)
    val rim = if (theme.dark) Color.White.copy(alpha = 0.10f) else Color.Black.copy(alpha = 0.08f)
    Box(
        modifier = Modifier
            .height(34.dp)
            .width(38.dp)
            .clip(RoundedCornerShape(8.dp))
            .background(bg)
            .border(0.5.dp, rim, RoundedCornerShape(8.dp))
            .clickable(onClick = onClick),
        contentAlignment = Alignment.Center,
    ) {
        icon(fg)
    }
}
