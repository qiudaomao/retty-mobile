package com.retty.mobile.ui

import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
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
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.itemsIndexed
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.IntOffset
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.retty.mobile.model.HostState
import com.retty.mobile.model.SessionState
import com.retty.mobile.model.ThemePalette
import com.retty.mobile.model.rgbColor
import kotlin.math.PI
import kotlin.math.abs
import kotlin.math.roundToInt
import kotlin.math.sin

/**
 * Shared Sidebar matching iOS & iPadOS Retty:
 * - Compact / Phone (< 700dp): Clean top "Dino Retty" header, grouped session cards with swipe-left
 *   Rename & Delete (no lingering selection highlight), floating frosted bottom bar (Eye, Search, Settings).
 * - Wide / Tablet (>= 700dp): Floating translucent top bar (Dino Retty, Eye, Action Menu, Sidebar),
 *   session rows with swipe-left Rename & Delete, floating frosted bottom bar (Filter, Settings).
 */
@Composable
fun SidebarPane(
    state: UiState,
    viewModel: RettyViewModel,
    isCompact: Boolean,
    modifier: Modifier = Modifier,
) {
    val theme = state.theme
    val lang = state.appLanguage
    val query = state.sidebarFilter.trim().lowercase()
    val waitingCount = state.workspace.waitingItems.count { it.state == "blocked" || it.state == "error" }
    val bgColor = rgbColor(theme.sidebarBg)

    Box(
        modifier = modifier
            .fillMaxSize()
            .background(bgColor)
            .then(
                if (isCompact) Modifier.statusBarsPadding().navigationBarsPadding().imePadding()
                else Modifier
            ),
    ) {
        // Scrollable content (with top & bottom padding to clear floating translucent bars)
        if (state.workspace.hosts.isEmpty()) {
            Box(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(horizontal = 28.dp),
                contentAlignment = Alignment.Center,
            ) {
                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                    RettyDinoIcon(size = 54.dp)
                    Spacer(Modifier.height(14.dp))
                    Text(
                        text = L10n.tr("hosts.empty_title", lang),
                        color = rgbColor(theme.text),
                        fontSize = 16.sp,
                        fontWeight = FontWeight.SemiBold,
                        textAlign = TextAlign.Center,
                    )
                    Spacer(Modifier.height(6.dp))
                    Text(
                        text = L10n.tr("hosts.empty_subtitle", lang),
                        color = rgbColor(theme.textDim),
                        fontSize = 13.sp,
                        textAlign = TextAlign.Center,
                    )
                    Spacer(Modifier.height(18.dp))
                    Button(
                        onClick = { viewModel.openAddHostDialog() },
                        colors = ButtonDefaults.buttonColors(containerColor = rgbColor(theme.accent)),
                        shape = RoundedCornerShape(12.dp),
                    ) {
                        RettyIcons.Plus(tint = Color.White, size = 14.dp)
                        Spacer(Modifier.width(6.dp))
                        Text(L10n.tr("hosts.add_host", lang), color = Color.White)
                    }
                }
            }
        } else {
            LazyColumn(
                modifier = Modifier.fillMaxSize(),
                contentPadding = PaddingValues(
                    start = if (isCompact) 14.dp else 8.dp,
                    end = if (isCompact) 14.dp else 8.dp,
                    top = if (isCompact) 58.dp else 54.dp,
                    bottom = if (isCompact) 86.dp else 68.dp,
                ),
                verticalArrangement = Arrangement.spacedBy(if (isCompact) 4.dp else 2.dp),
            ) {
                state.workspace.hosts.forEach { host ->
                    val collapsed = host.id in state.collapsedHosts
                    val timedOut = host.id in state.hostErrorTimedOut
                    val filteredSessions = if (query.isEmpty()) {
                        host.sessions
                    } else {
                        host.sessions.filter { s ->
                            host.label.lowercase().contains(query) ||
                                s.label.lowercase().contains(query) ||
                                s.orderedPanes.any {
                                    it.paneTitle.lowercase().contains(query) ||
                                        it.program.lowercase().contains(query) ||
                                        (it.pwd?.lowercase()?.contains(query) == true)
                                }
                        }
                    }

                    item(key = "host_${host.id}") {
                        HostHeaderRow(
                            host = host,
                            collapsed = collapsed,
                            errorTimedOut = timedOut,
                            theme = theme,
                            isCompact = isCompact,
                            onToggle = { viewModel.toggleHostCollapsed(host.id) },
                            onNewSession = { viewModel.newSession(host.id) },
                            onReconnect = { viewModel.reconnectHost(host.id) },
                            onEdit = { viewModel.openEditHostDialog(host) },
                        )
                    }

                    if (!collapsed) {
                        if (host.status != "online" && timedOut && !host.error.isNullOrBlank()) {
                            item(key = "host_err_${host.id}") {
                                Text(
                                    text = host.error,
                                    color = rgbColor(theme.error),
                                    fontSize = 11.5.sp,
                                    maxLines = 4,
                                    overflow = TextOverflow.Ellipsis,
                                    modifier = Modifier.padding(
                                        start = if (isCompact) 14.dp else 26.dp,
                                        end = 10.dp,
                                        bottom = 6.dp,
                                    ),
                                )
                            }
                        }

                        if (isCompact && filteredSessions.isNotEmpty()) {
                            // Grouped rounded card rows on phone (matching native iOS Mail/Retty list style)
                            itemsIndexed(
                                items = filteredSessions,
                                key = { _, s -> "sess_${host.id}_${s.sessionId}" },
                            ) { idx, session ->
                                val isFirst = idx == 0
                                val isLast = idx == filteredSessions.lastIndex
                                val shape = RoundedCornerShape(
                                    topStart = if (isFirst) 14.dp else 4.dp,
                                    topEnd = if (isFirst) 14.dp else 4.dp,
                                    bottomStart = if (isLast) 14.dp else 4.dp,
                                    bottomEnd = if (isLast) 14.dp else 4.dp,
                                )
                                SwipeableSessionRow(
                                    host = host,
                                    session = session,
                                    focusedBlockId = state.focusedBlockId,
                                    selected = false, // Never show sticky selection highlight on phone home
                                    isCompact = true,
                                    cardShape = shape,
                                    theme = theme,
                                    lang = lang,
                                    onClick = { viewModel.openSession(host.id, session.sessionId, enterCompactPane = true) },
                                    onRename = {
                                        viewModel.setRenameTarget(
                                            RenameTarget.Session(host.id, session.sessionId, session.label)
                                        )
                                    },
                                    onClose = { viewModel.closeSession(host.id, session.sessionId) },
                                )
                            }
                        } else {
                            itemsIndexed(
                                items = filteredSessions,
                                key = { _, s -> "sess_${host.id}_${s.sessionId}" },
                            ) { _, session ->
                                val isSelected = state.selectedHostId == host.id && state.selectedSessionId == session.sessionId
                                SwipeableSessionRow(
                                    host = host,
                                    session = session,
                                    focusedBlockId = state.focusedBlockId,
                                    selected = isSelected,
                                    isCompact = false,
                                    cardShape = RoundedCornerShape(9.dp),
                                    theme = theme,
                                    lang = lang,
                                    onClick = { viewModel.openSession(host.id, session.sessionId, enterCompactPane = false) },
                                    onRename = {
                                        viewModel.setRenameTarget(
                                            RenameTarget.Session(host.id, session.sessionId, session.label)
                                        )
                                    },
                                    onClose = { viewModel.closeSession(host.id, session.sessionId) },
                                )
                            }
                        }
                    }

                    item(key = "host_spacer_${host.id}") {
                        Spacer(Modifier.height(if (isCompact) 10.dp else 6.dp))
                    }
                }
            }
        }

        // Floating Translucent Top Header
        Row(
            modifier = Modifier
                .align(Alignment.TopCenter)
                .fillMaxWidth()
                .background(
                    Brush.verticalGradient(
                        colors = listOf(
                            bgColor.copy(alpha = 0.94f),
                            bgColor.copy(alpha = 0.78f),
                            bgColor.copy(alpha = 0.0f),
                        )
                    )
                )
                .padding(
                    start = if (isCompact) 18.dp else 12.dp,
                    end = if (isCompact) 14.dp else 10.dp,
                    top = if (isCompact) 12.dp else 8.dp,
                    bottom = 12.dp,
                ),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            // Standalone Triceratops head + "Retty" title (never wrapped in a button!)
            RettyDinoIcon(size = if (isCompact) 26.dp else 22.dp)
            Spacer(Modifier.width(8.dp))
            Text(
                text = "Retty",
                color = rgbColor(theme.text).copy(alpha = if (isCompact) 0.96f else 0.78f),
                fontSize = if (isCompact) 20.sp else 16.sp,
                fontWeight = FontWeight.Bold,
                modifier = Modifier.weight(1f),
            )

            if (!isCompact) {
                // Tablet Sidebar Top-Right Frosted Glass Buttons: [Eye] [⌘ Action Menu] [Show/Hide Sidebar]
                FrostedGlassCircleButton(
                    theme = theme,
                    size = 32.dp,
                    onClick = { viewModel.openWaitingSheet(true) },
                ) {
                    RettyIcons.Eye(
                        tint = if (waitingCount > 0) rgbColor(theme.blocked) else rgbColor(theme.textDim),
                        size = 14.5.dp,
                    )
                    if (waitingCount > 0) {
                        Box(
                            modifier = Modifier
                                .align(Alignment.TopEnd)
                                .padding(5.dp)
                                .size(6.dp)
                                .clip(CircleShape)
                                .background(rgbColor(theme.blocked)),
                        )
                    }
                }
                Spacer(Modifier.width(6.dp))
                FrostedGlassCircleButton(
                    theme = theme,
                    size = 32.dp,
                    onClick = { viewModel.setActionMenuOpen(true) },
                ) {
                    RettyIcons.Command(tint = rgbColor(theme.textDim), size = 14.dp)
                }
                Spacer(Modifier.width(6.dp))
                // Show/Hide Sidebar button placed to the right of Action button (matching iPad)
                FrostedGlassCircleButton(
                    theme = theme,
                    size = 32.dp,
                    onClick = { viewModel.toggleTabletSidebar() },
                ) {
                    RettyIcons.Sidebar(tint = rgbColor(theme.textDim), size = 14.5.dp)
                }
            }
        }

        // Floating Frosted Bottom Bar
        // Phone:  [ (Eye)    [ Search pill ]    (Settings) ]  (no + button!)
        // Tablet: [ [ Filter pill ]             (Settings) ]  (no + button!)
        Row(
            modifier = Modifier
                .align(Alignment.BottomCenter)
                .fillMaxWidth()
                .background(
                    Brush.verticalGradient(
                        colors = listOf(
                            bgColor.copy(alpha = 0.0f),
                            bgColor.copy(alpha = 0.80f),
                            bgColor.copy(alpha = 0.96f),
                        )
                    )
                )
                .padding(
                    start = if (isCompact) 14.dp else 10.dp,
                    end = if (isCompact) 14.dp else 10.dp,
                    top = 12.dp,
                    bottom = if (isCompact) 14.dp else 10.dp,
                ),
            horizontalArrangement = Arrangement.spacedBy(if (isCompact) 10.dp else 8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            if (isCompact) {
                FrostedGlassCircleButton(
                    theme = theme,
                    size = 42.dp,
                    onClick = { viewModel.openWaitingSheet(true) },
                ) {
                    RettyIcons.Eye(
                        tint = if (waitingCount > 0) rgbColor(theme.blocked) else rgbColor(theme.text),
                        size = 17.dp,
                    )
                    if (waitingCount > 0) {
                        Box(
                            modifier = Modifier
                                .align(Alignment.TopEnd)
                                .padding(7.dp)
                                .size(7.dp)
                                .clip(CircleShape)
                                .background(rgbColor(theme.blocked)),
                        )
                    }
                }
            }

            // Frosted Glass Capsule Search / Filter Pill
            val pillFill = if (theme.dark) {
                rgbColor(theme.sidebarHover).copy(alpha = 0.88f)
            } else {
                Color.White.copy(alpha = 0.90f)
            }
            val pillRim = if (theme.dark) {
                Color.White.copy(alpha = 0.14f)
            } else {
                Color.Black.copy(alpha = 0.08f)
            }
            Row(
                modifier = Modifier
                    .weight(1f)
                    .height(if (isCompact) 42.dp else 36.dp)
                    .shadow(if (theme.dark) 4.dp else 5.dp, CircleShape, clip = false)
                    .clip(CircleShape)
                    .background(pillFill)
                    .border(0.75.dp, pillRim, CircleShape)
                    .padding(horizontal = 13.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                RettyIcons.Search(tint = rgbColor(theme.textFaint), size = if (isCompact) 15.dp else 13.5.dp)
                Spacer(Modifier.width(8.dp))
                Box(modifier = Modifier.weight(1f)) {
                    if (state.sidebarFilter.isEmpty()) {
                        Text(
                            text = L10n.tr(if (isCompact) "common.search" else "common.filter", lang),
                            color = rgbColor(theme.textFaint),
                            fontSize = if (isCompact) 14.sp else 12.5.sp,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                    BasicTextField(
                        value = state.sidebarFilter,
                        onValueChange = { viewModel.setSidebarFilter(it) },
                        singleLine = true,
                        textStyle = TextStyle(
                            color = rgbColor(theme.text),
                            fontSize = if (isCompact) 14.sp else 12.5.sp,
                        ),
                        cursorBrush = SolidColor(rgbColor(theme.accent)),
                        modifier = Modifier.fillMaxWidth(),
                    )
                }
                if (state.sidebarFilter.isNotEmpty()) {
                    Box(
                        modifier = Modifier
                            .size(20.dp)
                            .clip(CircleShape)
                            .clickable { viewModel.setSidebarFilter("") },
                        contentAlignment = Alignment.Center,
                    ) {
                        RettyIcons.Close(tint = rgbColor(theme.textDim), size = 10.5.dp)
                    }
                }
            }

            // Frosted Glass Settings Button
            FrostedGlassCircleButton(
                theme = theme,
                size = if (isCompact) 42.dp else 36.dp,
                onClick = { viewModel.openSettingsSheet(true) },
            ) {
                RettyIcons.Settings(
                    tint = rgbColor(if (isCompact) theme.text else theme.textDim),
                    size = if (isCompact) 17.dp else 15.5.dp,
                )
            }
        }
    }
}

@Composable
private fun HostHeaderRow(
    host: HostState,
    collapsed: Boolean,
    errorTimedOut: Boolean,
    theme: ThemePalette,
    isCompact: Boolean,
    onToggle: () -> Unit,
    onNewSession: () -> Unit,
    onReconnect: () -> Unit,
    onEdit: () -> Unit,
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(8.dp))
            .clickable { onToggle() }
            .padding(horizontal = if (isCompact) 4.dp else 6.dp, vertical = if (isCompact) 7.dp else 6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(
            modifier = Modifier.size(22.dp),
            contentAlignment = Alignment.Center,
        ) {
            RettyIcons.Globe(
                tint = if (host.status == "online") rgbColor(theme.textDim) else rgbColor(theme.textFaint),
                size = 14.dp,
            )
            HostStatusDot(
                status = host.status,
                errorTimedOut = errorTimedOut,
                theme = theme,
                size = 6.5.dp,
                modifier = Modifier.align(Alignment.BottomEnd),
            )
        }
        Spacer(Modifier.width(7.dp))
        Text(
            text = host.label,
            color = rgbColor(theme.textDim),
            fontSize = if (isCompact) 13.sp else 12.sp,
            fontWeight = FontWeight.SemiBold,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f),
        )
        if (collapsed && host.sessions.isNotEmpty()) {
            Text(
                text = "${host.sessions.size}",
                color = rgbColor(theme.textFaint),
                fontSize = 10.5.sp,
                modifier = Modifier
                    .clip(CircleShape)
                    .background(rgbColor(theme.sidebarHover))
                    .padding(horizontal = 6.dp, vertical = 1.dp),
            )
            Spacer(Modifier.width(4.dp))
        }
        if (host.backend == "herdr-core") {
            Text(
                text = "HC",
                color = rgbColor(theme.textFaint),
                fontSize = 9.sp,
                fontWeight = FontWeight.Bold,
                modifier = Modifier
                    .clip(RoundedCornerShape(4.dp))
                    .background(rgbColor(theme.sidebarHover))
                    .padding(horizontal = 4.dp, vertical = 1.dp),
            )
            Spacer(Modifier.width(4.dp))
        }
        Box(
            modifier = Modifier
                .size(26.dp)
                .clip(RoundedCornerShape(7.dp))
                .clickable { onEdit() },
            contentAlignment = Alignment.Center,
        ) {
            RettyIcons.Edit(tint = rgbColor(theme.textFaint), size = 13.dp)
        }
        Spacer(Modifier.width(2.dp))
        Box(
            modifier = Modifier
                .size(26.dp)
                .clip(RoundedCornerShape(7.dp))
                .clickable {
                    if (host.status == "online") onNewSession() else onReconnect()
                },
            contentAlignment = Alignment.Center,
        ) {
            if (host.status == "online") {
                RettyIcons.Plus(tint = rgbColor(theme.textDim), size = 13.5.dp)
            } else {
                RettyIcons.Refresh(tint = rgbColor(theme.textDim), size = 13.dp)
            }
        }
    }
}

/**
 * Session Row with iOS-style swipe-left to reveal Rename & Delete buttons (plus long-press menu).
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun SwipeableSessionRow(
    host: HostState,
    session: SessionState,
    focusedBlockId: String?,
    selected: Boolean,
    isCompact: Boolean,
    cardShape: RoundedCornerShape,
    theme: ThemePalette,
    lang: AppLanguage,
    onClick: () -> Unit,
    onRename: () -> Unit,
    onClose: () -> Unit,
) {
    var menuOpen by remember { mutableStateOf(false) }
    val density = LocalDensity.current
    val revealWidthPx = with(density) { 128.dp.toPx() }
    var rawOffsetX by remember(session.sessionId) { mutableFloatStateOf(0f) }
    val animatedOffsetX by animateFloatAsState(targetValue = rawOffsetX, label = "swipeOffset")

    val rowBg = when {
        selected -> rgbColor(theme.sidebarActive)
        isCompact -> if (theme.dark) rgbColor(theme.sidebarHover).copy(alpha = 0.72f) else Color.White.copy(alpha = 0.85f)
        else -> rgbColor(theme.sidebarBg)
    }
    val badgeColor = statusBadgeColor(session.topStatusState, session.unseen, theme)
    val paneCount = session.orderedPanes.size
    val tabCount = session.windows.size
    val stackEntries = remember(session.orderedPanes, host.blocks, focusedBlockId) {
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
                    isActive = p.blockId == focusedBlockId,
                    lastActivityMs = meta?.lastActivityMs ?: 0L,
                )
            }
        } else {
            session.glyphs.ifEmpty { listOf("terminal") }.map { SessionStackEntry(glyph = it) }
        }
    }

    Box(
        modifier = Modifier
            .fillMaxWidth()
            .clip(cardShape),
    ) {
        // Revealed right-side swipe actions: Rename (blue) + Delete (red)
        if (animatedOffsetX < -2f) {
            Row(
                modifier = Modifier
                    .matchParentSize()
                    .background(rgbColor(theme.error)),
                horizontalArrangement = Arrangement.End,
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Box(
                    modifier = Modifier
                        .width(64.dp)
                        .fillMaxHeight()
                        .background(rgbColor(theme.accent))
                        .clickable {
                            rawOffsetX = 0f
                            onRename()
                        },
                    contentAlignment = Alignment.Center,
                ) {
                    Column(horizontalAlignment = Alignment.CenterHorizontally) {
                        RettyIcons.Edit(tint = Color.White, size = 14.dp)
                        Spacer(Modifier.height(2.dp))
                        Text(
                            text = L10n.tr("common.rename", lang),
                            color = Color.White,
                            fontSize = 10.sp,
                            fontWeight = FontWeight.Medium,
                            maxLines = 1,
                        )
                    }
                }
                Box(
                    modifier = Modifier
                        .width(64.dp)
                        .fillMaxHeight()
                        .background(rgbColor(theme.error))
                        .clickable {
                            rawOffsetX = 0f
                            onClose()
                        },
                    contentAlignment = Alignment.Center,
                ) {
                    Column(horizontalAlignment = Alignment.CenterHorizontally) {
                        RettyIcons.Trash(tint = Color.White, size = 14.dp)
                        Spacer(Modifier.height(2.dp))
                        Text(
                            text = L10n.tr("common.delete", lang),
                            color = Color.White,
                            fontSize = 10.sp,
                            fontWeight = FontWeight.Medium,
                            maxLines = 1,
                        )
                    }
                }
            }
        }

        // Foreground session row content
        Row(
            modifier = Modifier
                .offset { IntOffset(animatedOffsetX.roundToInt(), 0) }
                .fillMaxWidth()
                .clip(cardShape)
                .background(rowBg)
                .pointerInput(session.sessionId) {
                    detectHorizontalDragGestures(
                        onDragEnd = {
                            rawOffsetX = if (rawOffsetX < -revealWidthPx * 0.4f) -revealWidthPx else 0f
                        },
                        onDragCancel = { rawOffsetX = 0f },
                        onHorizontalDrag = { change, dragAmount ->
                            val next = (rawOffsetX + dragAmount).coerceIn(-revealWidthPx, 0f)
                            if (next != rawOffsetX) {
                                change.consume()
                                rawOffsetX = next
                            }
                        },
                    )
                }
                .combinedClickable(
                    onClick = {
                        if (rawOffsetX < -4f) {
                            rawOffsetX = 0f
                        } else {
                            onClick()
                        }
                    },
                    onLongClick = { menuOpen = true },
                )
                .padding(
                    horizontal = if (isCompact) 12.dp else 8.dp,
                    vertical = if (isCompact) 9.dp else 7.5.dp,
                ),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            StackedSessionGlyphs(
                entries = stackEntries,
                theme = theme,
                statusColor = badgeColor,
                slotWidth = if (isCompact) 30.dp else 28.dp,
            )
            Spacer(Modifier.width(9.dp))
            Column(modifier = Modifier.weight(1f)) {
                Text(
                    text = session.label,
                    color = rgbColor(theme.text),
                    fontSize = if (isCompact) 14.5.sp else 13.5.sp,
                    fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                val subtitle = session.topStatusTitle
                    ?: session.orderedPanes.firstOrNull()?.pwd
                    ?: L10n.fmt("common.tabs_panes_count", lang, tabCount, paneCount)
                Text(
                    text = subtitle,
                    color = rgbColor(theme.textDim),
                    fontSize = if (isCompact) 11.5.sp else 11.sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
            Spacer(Modifier.width(6.dp))
            val anyWorking = remember(session.topStatusState, session.orderedPanes, host.blocks) {
                session.topStatusState == "working" || session.orderedPanes.any { p ->
                    p.statusState == "working" || host.blocks[p.blockId]?.statusState == "working"
                }
            }
            if (anyWorking) {
                SessionWorkingDots(color = rgbColor(theme.working))
                Spacer(Modifier.width(4.dp))
            }
            Text(
                text = "$paneCount",
                color = rgbColor(theme.textFaint),
                fontSize = 11.sp,
                modifier = Modifier
                    .clip(RoundedCornerShape(6.dp))
                    .background(if (isCompact) rgbColor(theme.sidebarBg).copy(alpha = 0.6f) else rgbColor(theme.sidebarHover))
                    .padding(horizontal = 6.dp, vertical = 2.dp),
            )
        }

        DropdownMenu(
            expanded = menuOpen,
            onDismissRequest = { menuOpen = false },
        ) {
            DropdownMenuItem(
                text = { Text(L10n.tr("session.rename", lang)) },
                onClick = {
                    menuOpen = false
                    onRename()
                },
            )
            DropdownMenuItem(
                text = { Text(L10n.tr("session.close", lang), color = rgbColor(theme.error)) },
                onClick = {
                    menuOpen = false
                    onClose()
                },
            )
        }
    }
}

/**
 * Exact macOS Retty sidebar pulsing `"···"` indicator (`sidebar.rs:31-36 & 526-538`)
 * shown whenever any pane/tab in the session has an active working agent.
 */
@Composable
private fun SessionWorkingDots(color: Color) {
    val transition = rememberInfiniteTransition(label = "sessionWorkingDots")
    val phase by transition.animateFloat(
        initialValue = 0f,
        targetValue = 1f,
        animationSpec = infiniteRepeatable(
            animation = tween(durationMillis = 1200, easing = LinearEasing),
            repeatMode = RepeatMode.Restart,
        ),
        label = "sessionWorkingDotsPhase",
    )
    val alpha = 0.35f + 0.65f * abs(sin(phase * PI.toFloat() * 2f))
    Text(
        text = "···",
        color = color.copy(alpha = alpha),
        fontSize = 12.sp,
        fontWeight = FontWeight.Bold,
    )
}
