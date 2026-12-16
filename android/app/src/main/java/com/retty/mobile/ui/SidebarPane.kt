package com.retty.mobile.ui

import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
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
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.retty.mobile.model.HostState
import com.retty.mobile.model.SessionState
import com.retty.mobile.model.ThemePalette
import com.retty.mobile.model.rgbColor

/**
 * Shared Sidebar matching macOS Retty (`src/ui/workspace/sidebar.rs`):
 * - Level 1 (full-screen) on compact/phone screens (< 700dp)
 * - Left collapsible sidebar on wide/tablet screens (>= 700dp)
 * Eye (Waiting) and Settings icons live ONLY here in the sidebar (matching macOS Retty).
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun SidebarPane(
    state: UiState,
    viewModel: RettyViewModel,
    isCompact: Boolean,
    modifier: Modifier = Modifier,
) {
    val theme = state.theme
    val query = state.sidebarFilter.trim().lowercase()
    val waitingCount = state.workspace.waitingItems.count { it.state == "blocked" || it.state == "error" }

    Column(
        modifier = modifier
            .fillMaxSize()
            .background(rgbColor(theme.sidebarBg))
            .then(if (isCompact) Modifier.statusBarsPadding() else Modifier),
    ) {
        // Top bar matching macOS Retty: [Sidebar toggle (tablet)] Retty          [Eye]
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .height(44.dp)
                .padding(horizontal = 10.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            if (!isCompact) {
                Box(
                    modifier = Modifier
                        .size(28.dp)
                        .clip(RoundedCornerShape(7.dp))
                        .clickable { viewModel.toggleTabletSidebar() },
                    contentAlignment = Alignment.Center,
                ) {
                    RettyIcons.Sidebar(tint = rgbColor(theme.textDim), size = 15.dp)
                }
                Spacer(Modifier.width(6.dp))
            }

            Text(
                text = "Retty",
                color = rgbColor(theme.text),
                fontSize = 15.sp,
                fontWeight = FontWeight.SemiBold,
                modifier = Modifier.weight(1f),
            )

            // Eye (Waiting & Activity) — lives in sidebar only (matching macOS Retty top bar)
            Box(
                modifier = Modifier
                    .size(28.dp)
                    .clip(RoundedCornerShape(7.dp))
                    .clickable { viewModel.openWaitingSheet(true) },
                contentAlignment = Alignment.Center,
            ) {
                RettyIcons.Eye(
                    tint = if (waitingCount > 0) rgbColor(theme.blocked) else rgbColor(theme.textDim),
                    size = 15.dp,
                )
                if (waitingCount > 0) {
                    Box(
                        modifier = Modifier
                            .align(Alignment.TopEnd)
                            .padding(3.dp)
                            .size(6.dp)
                            .clip(CircleShape)
                            .background(rgbColor(theme.blocked)),
                    )
                }
            }
        }

        if (state.workspace.hosts.isEmpty()) {
            Box(
                modifier = Modifier
                    .weight(1f)
                    .fillMaxWidth()
                    .padding(24.dp),
                contentAlignment = Alignment.Center,
            ) {
                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                    Text(
                        text = "No Hosts Connected",
                        color = rgbColor(theme.text),
                        fontSize = 15.sp,
                        fontWeight = FontWeight.Medium,
                    )
                    Spacer(Modifier.height(6.dp))
                    Text(
                        text = "Add a Rex or herdr-core host over SSH, HTTPS, or Tailscale.",
                        color = rgbColor(theme.textDim),
                        fontSize = 12.5.sp,
                    )
                    Spacer(Modifier.height(16.dp))
                    Button(
                        onClick = { viewModel.openAddHostDialog() },
                        colors = ButtonDefaults.buttonColors(containerColor = rgbColor(theme.accent)),
                        shape = RoundedCornerShape(10.dp),
                    ) {
                        RettyIcons.Plus(tint = Color.White, size = 14.dp)
                        Spacer(Modifier.width(6.dp))
                        Text("Add Host")
                    }
                }
            }
        } else {
            // Hosts -> Sessions list
            LazyColumn(
                modifier = Modifier
                    .weight(1f)
                    .fillMaxWidth()
                    .padding(horizontal = 8.dp),
                verticalArrangement = Arrangement.spacedBy(2.dp),
            ) {
                state.workspace.hosts.forEach { host ->
                    val collapsed = host.id in state.collapsedHosts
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
                            theme = theme,
                            onToggle = { viewModel.toggleHostCollapsed(host.id) },
                            onNewSession = { viewModel.newSession(host.id) },
                            onReconnect = { viewModel.reconnectHost(host.id) },
                            onEdit = { viewModel.openEditHostDialog(host) },
                        )
                    }

                    if (!collapsed) {
                        if (host.status != "online" && host.error != null) {
                            item(key = "host_err_${host.id}") {
                                Text(
                                    text = host.error,
                                    color = rgbColor(theme.error),
                                    fontSize = 11.sp,
                                    maxLines = 4,
                                    overflow = TextOverflow.Ellipsis,
                                    modifier = Modifier.padding(start = 26.dp, end = 10.dp, bottom = 6.dp),
                                )
                            }
                        }
                        items(
                            items = filteredSessions,
                            key = { s -> "sess_${host.id}_${s.sessionId}" },
                        ) { session ->
                            val isSelected = state.selectedHostId == host.id && state.selectedSessionId == session.sessionId
                            SessionRow(
                                host = host,
                                session = session,
                                focusedBlockId = state.focusedBlockId,
                                selected = isSelected,
                                theme = theme,
                                onClick = { viewModel.openSession(host.id, session.sessionId, enterCompactPane = isCompact) },
                                onRename = {
                                    viewModel.setRenameTarget(
                                        RenameTarget.Session(host.id, session.sessionId, session.label)
                                    )
                                },
                                onClose = { viewModel.closeSession(host.id, session.sessionId) },
                            )
                        }
                    }

                    item(key = "host_spacer_${host.id}") {
                        Spacer(Modifier.height(6.dp))
                    }
                }
            }
        }

        // Bottom footer bar matching macOS Retty: [Filter input]   [+ Add Host] [Settings Gear]
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .height(1.dp)
                .background(rgbColor(theme.borderSubtle)),
        )
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 8.dp, vertical = 6.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Row(
                modifier = Modifier
                    .weight(1f)
                    .clip(RoundedCornerShape(8.dp))
                    .background(rgbColor(theme.sidebarHover))
                    .border(0.5.dp, rgbColor(theme.borderSubtle), RoundedCornerShape(8.dp))
                    .padding(horizontal = 8.dp, vertical = 5.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                RettyIcons.Search(tint = rgbColor(theme.textFaint), size = 13.dp)
                Spacer(Modifier.width(6.dp))
                Box(modifier = Modifier.weight(1f)) {
                    if (state.sidebarFilter.isEmpty()) {
                        Text(
                            text = "Filter...",
                            color = rgbColor(theme.textFaint),
                            fontSize = 12.sp,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                    BasicTextField(
                        value = state.sidebarFilter,
                        onValueChange = { viewModel.setSidebarFilter(it) },
                        singleLine = true,
                        textStyle = TextStyle(color = rgbColor(theme.text), fontSize = 12.sp),
                        cursorBrush = SolidColor(rgbColor(theme.accent)),
                        modifier = Modifier.fillMaxWidth(),
                    )
                }
                if (state.sidebarFilter.isNotEmpty()) {
                    Box(
                        modifier = Modifier
                            .size(16.dp)
                            .clip(CircleShape)
                            .clickable { viewModel.setSidebarFilter("") },
                        contentAlignment = Alignment.Center,
                    ) {
                        RettyIcons.Close(tint = rgbColor(theme.textDim), size = 9.5.dp)
                    }
                }
            }

            Spacer(Modifier.width(6.dp))

            // Add Host (Globe/Plus) — matching macOS Retty footer
            Box(
                modifier = Modifier
                    .size(28.dp)
                    .clip(RoundedCornerShape(7.dp))
                    .clickable { viewModel.openAddHostDialog() },
                contentAlignment = Alignment.Center,
            ) {
                RettyIcons.Plus(tint = rgbColor(theme.textDim), size = 14.5.dp)
            }

            Spacer(Modifier.width(2.dp))

            // Settings (Gear) — lives in sidebar footer only (matching macOS Retty)
            Box(
                modifier = Modifier
                    .size(28.dp)
                    .clip(RoundedCornerShape(7.dp))
                    .clickable { viewModel.openSettingsSheet(true) },
                contentAlignment = Alignment.Center,
            ) {
                RettyIcons.Settings(tint = rgbColor(theme.textDim), size = 15.dp)
            }
        }
    }
}

@Composable
private fun HostHeaderRow(
    host: HostState,
    collapsed: Boolean,
    theme: ThemePalette,
    onToggle: () -> Unit,
    onNewSession: () -> Unit,
    onReconnect: () -> Unit,
    onEdit: () -> Unit,
) {
    val dotColor = when (host.status) {
        "online" -> rgbColor(theme.online)
        "connecting" -> rgbColor(theme.blocked)
        else -> rgbColor(theme.textFaint)
    }

    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(7.dp))
            .clickable { onToggle() }
            .padding(horizontal = 6.dp, vertical = 6.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        // Host icon matching macOS Retty (Globe with small status dot)
        Box(
            modifier = Modifier.size(20.dp),
            contentAlignment = Alignment.Center,
        ) {
            RettyIcons.Globe(
                tint = if (host.status == "online") rgbColor(theme.textDim) else rgbColor(theme.textFaint),
                size = 13.5.dp,
            )
            Box(
                modifier = Modifier
                    .align(Alignment.BottomEnd)
                    .size(6.dp)
                    .clip(CircleShape)
                    .background(dotColor),
            )
        }
        Spacer(Modifier.width(7.dp))
        Text(
            text = host.label,
            color = rgbColor(theme.textDim),
            fontSize = 12.sp,
            fontWeight = FontWeight.SemiBold,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f),
        )
        if (collapsed && host.sessions.isNotEmpty()) {
            Text(
                text = "${host.sessions.size}",
                color = rgbColor(theme.textFaint),
                fontSize = 10.sp,
                modifier = Modifier
                    .clip(CircleShape)
                    .background(rgbColor(theme.sidebarHover))
                    .padding(horizontal = 5.dp, vertical = 1.dp),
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
                .size(24.dp)
                .clip(RoundedCornerShape(6.dp))
                .clickable { onEdit() },
            contentAlignment = Alignment.Center,
        ) {
            RettyIcons.Edit(tint = rgbColor(theme.textFaint), size = 12.5.dp)
        }
        Spacer(Modifier.width(2.dp))
        Box(
            modifier = Modifier
                .size(24.dp)
                .clip(RoundedCornerShape(6.dp))
                .clickable {
                    if (host.status == "online") onNewSession() else onReconnect()
                },
            contentAlignment = Alignment.Center,
        ) {
            if (host.status == "online") {
                RettyIcons.Plus(tint = rgbColor(theme.textDim), size = 13.dp)
            } else {
                RettyIcons.Refresh(tint = rgbColor(theme.textDim), size = 12.5.dp)
            }
        }
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun SessionRow(
    host: HostState,
    session: SessionState,
    focusedBlockId: String?,
    selected: Boolean,
    theme: ThemePalette,
    onClick: () -> Unit,
    onRename: () -> Unit,
    onClose: () -> Unit,
) {
    var menuOpen by remember { mutableStateOf(false) }
    val rowBg = if (selected) rgbColor(theme.sidebarActive) else rgbColor(theme.sidebarBg)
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

    Box {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(8.dp))
                .background(rowBg)
                .combinedClickable(
                    onClick = onClick,
                    onLongClick = { menuOpen = true },
                )
                .padding(horizontal = 8.dp, vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            StackedSessionGlyphs(
                entries = stackEntries,
                theme = theme,
                statusColor = badgeColor,
            )
            Spacer(Modifier.width(8.dp))
            Column(modifier = Modifier.weight(1f)) {
                Text(
                    text = session.label,
                    color = rgbColor(theme.text),
                    fontSize = 13.5.sp,
                    fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
                val subtitle = session.topStatusTitle
                    ?: session.orderedPanes.firstOrNull()?.pwd
                    ?: "$tabCount tabs · $paneCount panes"
                Text(
                    text = subtitle,
                    color = rgbColor(theme.textDim),
                    fontSize = 11.sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
            Spacer(Modifier.width(6.dp))
            Text(
                text = "$paneCount",
                color = rgbColor(theme.textFaint),
                fontSize = 11.sp,
                modifier = Modifier
                    .clip(RoundedCornerShape(5.dp))
                    .background(rgbColor(theme.sidebarHover))
                    .padding(horizontal = 6.dp, vertical = 2.dp),
            )
        }

        DropdownMenu(
            expanded = menuOpen,
            onDismissRequest = { menuOpen = false },
        ) {
            DropdownMenuItem(
                text = { Text("Rename Session") },
                onClick = {
                    menuOpen = false
                    onRename()
                },
            )
            DropdownMenuItem(
                text = { Text("Close Session") },
                onClick = {
                    menuOpen = false
                    onClose()
                },
            )
        }
    }
}
