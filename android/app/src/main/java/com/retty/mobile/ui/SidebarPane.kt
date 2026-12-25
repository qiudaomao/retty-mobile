package com.retty.mobile.ui

import androidx.compose.animation.core.LinearEasing
import androidx.compose.animation.core.RepeatMode
import androidx.compose.animation.core.animateFloat
import androidx.compose.animation.core.animateFloatAsState
import androidx.compose.animation.core.infiniteRepeatable
import androidx.compose.animation.core.rememberInfiniteTransition
import androidx.compose.animation.core.tween
import androidx.compose.foundation.Canvas
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.gestures.detectHorizontalDragGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.IntrinsicSize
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
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.StrokeCap
import androidx.compose.ui.graphics.drawscope.Stroke
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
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
    var collapsedSessions by remember { mutableStateOf(setOf<String>()) }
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
                            metricsStyle = state.hostMetricsStyle,
                            effectiveMetrics = if (state.hostMetricsStyle == "off") null else (host.metrics ?: state.cachedHostMetrics[host.id]),
                            theme = theme,
                            lang = state.appLanguage,
                            isCompact = isCompact,
                            onToggle = { viewModel.toggleHostCollapsed(host.id) },
                            onTapMetrics = { m ->
                                val isZh = state.appLanguage.resolvedCode == "zh-Hans"
                                viewModel.showToast("${host.label} · ${m.formattedDetail(isZh)}")
                            },
                            onNewSession = { viewModel.newSession(host.id) },
                            onReconnect = { viewModel.reconnectHost(host.id) },
                            onEdit = { viewModel.openEditHostDialog(host) },
                        )
                    }

                    if (!collapsed) {
                        if (host.status != "online" && timedOut && !host.error.isNullOrBlank()) {
                            item(key = "host_err_${host.id}") {
                                Column(
                                    modifier = Modifier.padding(
                                        start = if (isCompact) 14.dp else 26.dp,
                                        end = 10.dp,
                                        bottom = 6.dp,
                                    ),
                                    verticalArrangement = Arrangement.spacedBy(4.dp),
                                ) {
                                    Text(
                                        text = host.error,
                                        color = rgbColor(theme.error),
                                        fontSize = 11.5.sp,
                                        maxLines = 4,
                                        overflow = TextOverflow.Ellipsis,
                                    )
                                    if (host.missingServer) {
                                        Text(
                                            text = if (lang.resolvedCode == "zh-Hans") "安装指南 ↗" else "Install Guide ↗",
                                            color = rgbColor(theme.accent),
                                            fontSize = 11.5.sp,
                                            fontWeight = FontWeight.SemiBold,
                                            modifier = Modifier
                                                .clip(RoundedCornerShape(6.dp))
                                                .background(rgbColor(theme.accent).copy(alpha = 0.14f))
                                                .clickable { viewModel.openInstallGuide(host) }
                                                .padding(horizontal = 8.dp, vertical = 3.dp),
                                        )
                                    }
                                }
                            }
                        }

                        if (state.verticalTabs && filteredSessions.isNotEmpty()) {
                            // Official Rex-style flat vertical tabs (both Phone & Tablet):
                            // Text session header (+ / v) -> grouped rounded card of flat tabs (zero staircase indent)
                            filteredSessions.forEach { session ->
                                val sessKey = "${host.id}::${session.sessionId}"
                                val isSessCollapsed = sessKey in collapsedSessions && query.isEmpty()
                                val isSelected = !isCompact && state.selectedHostId == host.id && state.selectedSessionId == session.sessionId

                                item(key = "vsess_hdr_${host.id}_${session.sessionId}") {
                                    FlatSessionSectionHeader(
                                        host = host,
                                        session = session,
                                        collapsed = isSessCollapsed,
                                        isCompact = isCompact,
                                        theme = theme,
                                        lang = lang,
                                        onToggleCollapse = {
                                            collapsedSessions = if (sessKey in collapsedSessions) {
                                                collapsedSessions - sessKey
                                            } else {
                                                collapsedSessions + sessKey
                                            }
                                        },
                                        onNewTab = {
                                            viewModel.newTab(
                                                host.id,
                                                session.sessionId,
                                                if (isSelected) state.focusedBlockId else null,
                                            )
                                        },
                                        onNewFloat = if (isSelected) {
                                            {
                                                viewModel.newFloatingPane(
                                                    host.id,
                                                    session.sessionId,
                                                    state.activeWindow?.windowId,
                                                    state.focusedBlockId,
                                                )
                                            }
                                        } else null,
                                        onRename = {
                                            viewModel.setRenameTarget(
                                                RenameTarget.Session(host.id, session.sessionId, session.label)
                                            )
                                        },
                                        onClose = { viewModel.closeSession(host.id, session.sessionId) },
                                    )
                                }

                                if (!isSessCollapsed && session.windows.isNotEmpty()) {
                                    item(key = "vtabs_${host.id}_${session.sessionId}") {
                                        SidebarVerticalTabsList(
                                            host = host,
                                            session = session,
                                            isSessionSelected = isSelected,
                                            state = state,
                                            viewModel = viewModel,
                                            enterCompactPane = isCompact,
                                            isCompact = isCompact,
                                            modifier = Modifier.padding(bottom = if (isCompact) 8.dp else 6.dp),
                                        )
                                    }
                                }
                            }
                        } else if (filteredSessions.isNotEmpty()) {
                            // Grouped rounded card rows (Horizontal Tabs mode) — consistent on both Phone & Tablet
                            val outerR = if (isCompact) 16.dp else 12.dp
                            val dividerColor = if (theme.dark) Color.White.copy(alpha = 0.08f) else rgbColor(theme.borderSubtle).copy(alpha = 0.7f)
                            filteredSessions.forEachIndexed { idx, session ->
                                val isFirst = idx == 0
                                val isLast = idx == filteredSessions.lastIndex
                                val isSelected = !isCompact && state.selectedHostId == host.id && state.selectedSessionId == session.sessionId
                                val shape = RoundedCornerShape(
                                    topStart = if (isFirst) outerR else 0.dp,
                                    topEnd = if (isFirst) outerR else 0.dp,
                                    bottomStart = if (isLast) outerR else 0.dp,
                                    bottomEnd = if (isLast) outerR else 0.dp,
                                )
                                item(key = "sess_${host.id}_${session.sessionId}") {
                                    Column(modifier = Modifier.fillMaxWidth()) {
                                        SwipeableSessionRow(
                                            host = host,
                                            session = session,
                                            focusedBlockId = state.focusedBlockId,
                                            selected = isSelected,
                                            hasExpandedVerticalTabs = false,
                                            showVerticalActions = false,
                                            isCompact = isCompact,
                                            groupedCard = true,
                                            cardShape = shape,
                                            theme = theme,
                                            lang = lang,
                                            onClick = { viewModel.openSession(host.id, session.sessionId, enterCompactPane = isCompact) },
                                            onNewTab = { viewModel.newTab(host.id, session.sessionId, if (isSelected) state.focusedBlockId else null) },
                                            onNewFloat = {
                                                viewModel.newFloatingPane(
                                                    host.id,
                                                    session.sessionId,
                                                    state.activeWindow?.windowId,
                                                    state.focusedBlockId,
                                                )
                                            },
                                            onRename = {
                                                viewModel.setRenameTarget(
                                                    RenameTarget.Session(host.id, session.sessionId, session.label)
                                                )
                                            },
                                            onClose = { viewModel.closeSession(host.id, session.sessionId) },
                                        )
                                        if (!isLast) {
                                            val rowBg = if (theme.dark) {
                                                if (isCompact) rgbColor(theme.sidebarHover).copy(alpha = 0.65f) else Color.White.copy(alpha = 0.055f)
                                            } else {
                                                if (isCompact) Color.White.copy(alpha = 0.90f) else Color.Black.copy(alpha = 0.038f)
                                            }
                                            Box(
                                                modifier = Modifier
                                                    .fillMaxWidth()
                                                    .background(rowBg)
                                                    .padding(start = if (isCompact) 56.dp else 46.dp)
                                                    .height(0.5.dp)
                                                    .background(dividerColor),
                                            )
                                        }
                                    }
                                }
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
                maxLines = 1,
                softWrap = false,
                overflow = TextOverflow.Ellipsis,
                modifier = Modifier.weight(1f),
            )

            if (!isCompact) {
                // Tablet Sidebar Top-Right Frosted Glass Buttons: [Eye] [⌘ Action Menu] ([Phone Mode]) [Show/Hide Sidebar]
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
                if (state.verticalTabs) {
                    Spacer(Modifier.width(6.dp))
                    FrostedGlassCircleButton(
                        theme = theme,
                        size = 32.dp,
                        onClick = { viewModel.setTabletPhoneMode(true) },
                    ) {
                        RettyIcons.PhoneMode(tint = rgbColor(theme.textDim), size = 14.5.dp)
                    }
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
            } else if (state.isWideScreen && state.tabletPhoneMode) {
                FrostedGlassCircleButton(
                    theme = theme,
                    size = 36.dp,
                    onClick = { viewModel.setTabletPhoneMode(false) },
                ) {
                    RettyIcons.TabletMode(tint = rgbColor(theme.accent), size = 16.dp)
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
internal fun HostMetricsBadge(
    metrics: com.retty.mobile.model.HostMetricsState,
    style: String,
    theme: ThemePalette,
    compact: Boolean,
    onTap: () -> Unit,
) {
    fun heatColor(pct: Int): Color = when {
        pct >= 85 -> rgbColor(theme.error)
        pct >= 60 -> rgbColor(theme.blocked)
        else -> rgbColor(theme.online)
    }

    val cpu = metrics.cpuPercent.coerceIn(0, 100)
    val mem = metrics.memPercent.coerceIn(0, 100)
    val track = if (theme.dark) Color.White.copy(alpha = 0.14f) else Color.Black.copy(alpha = 0.11f)
    val cpuColor = heatColor(cpu)
    val memColor = heatColor(mem)

    if (style == "ring") {
        val sz = if (compact) 16.dp else 15.dp
        val strokeDp = if (compact) 2.dp else 1.8.dp
        Row(
            modifier = Modifier
                .clip(RoundedCornerShape(6.dp))
                .clickable { onTap() }
                .padding(horizontal = 3.dp, vertical = 2.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            listOf(Triple(cpu, cpuColor, "C"), Triple(mem, memColor, "M")).forEach { (pct, col, lbl) ->
                Box(modifier = Modifier.size(sz), contentAlignment = Alignment.Center) {
                    Canvas(modifier = Modifier.fillMaxSize()) {
                        val sw = strokeDp.toPx()
                        val inset = sw / 2f
                        val arcSize = Size(size.width - sw, size.height - sw)
                        drawArc(
                            color = track,
                            startAngle = 0f,
                            sweepAngle = 360f,
                            useCenter = false,
                            topLeft = Offset(inset, inset),
                            size = arcSize,
                            style = Stroke(width = sw),
                        )
                        drawArc(
                            color = col,
                            startAngle = -90f,
                            sweepAngle = (pct.coerceAtLeast(3) / 100f) * 360f,
                            useCenter = false,
                            topLeft = Offset(inset, inset),
                            size = arcSize,
                            style = Stroke(width = sw, cap = StrokeCap.Round),
                        )
                    }
                    Text(
                        text = lbl,
                        color = rgbColor(theme.textDim),
                        fontSize = if (compact) 7.sp else 6.5.sp,
                        fontWeight = FontWeight.SemiBold,
                        lineHeight = if (compact) 7.sp else 6.5.sp,
                    )
                }
            }
        }
    } else {
        val barW = if (compact) 4.5.dp else 4.dp
        val barH = if (compact) 15.5.dp else 14.5.dp
        Row(
            modifier = Modifier
                .clip(RoundedCornerShape(6.dp))
                .clickable { onTap() }
                .padding(horizontal = 4.dp, vertical = 2.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(3.dp),
        ) {
            listOf(cpu to cpuColor, mem to memColor).forEach { (pct, col) ->
                val frac = (pct / 100f).coerceIn(0.14f, 1f)
                Box(
                    modifier = Modifier
                        .width(barW)
                        .height(barH)
                        .clip(CircleShape)
                        .background(track),
                    contentAlignment = Alignment.BottomCenter,
                ) {
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .fillMaxHeight(frac)
                            .clip(CircleShape)
                            .background(col),
                    )
                }
            }
        }
    }
}

@Composable
private fun HostHeaderRow(
    host: HostState,
    collapsed: Boolean,
    errorTimedOut: Boolean,
    metricsStyle: String,
    effectiveMetrics: com.retty.mobile.model.HostMetricsState?,
    theme: ThemePalette,
    lang: AppLanguage,
    isCompact: Boolean,
    onToggle: () -> Unit,
    onTapMetrics: (com.retty.mobile.model.HostMetricsState) -> Unit,
    onNewSession: () -> Unit,
    onReconnect: () -> Unit,
    onEdit: () -> Unit,
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(8.dp))
            .clickable { onToggle() }
            .padding(
                start = if (isCompact) 14.dp else 10.dp,
                end = if (isCompact) 8.dp else 6.dp,
                top = if (isCompact) 7.dp else 6.dp,
                bottom = if (isCompact) 7.dp else 6.dp,
            ),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Box(
            modifier = Modifier.width(if (isCompact) 32.dp else 28.dp).height(22.dp),
            contentAlignment = Alignment.Center,
        ) {
            Box(
                modifier = Modifier.size(20.dp),
                contentAlignment = Alignment.Center,
            ) {
                RettyIcons.Globe(
                    tint = if (host.status == "online") rgbColor(theme.textDim) else rgbColor(theme.textFaint),
                    size = if (isCompact) 15.dp else 14.dp,
                )
                HostStatusDot(
                    status = host.status,
                    errorTimedOut = errorTimedOut,
                    theme = theme,
                    size = 6.5.dp,
                    modifier = Modifier.align(Alignment.BottomEnd),
                )
            }
        }
        Spacer(Modifier.width(if (isCompact) 12.dp else 9.dp))
        Text(
            text = host.label,
            color = rgbColor(theme.textDim),
            fontSize = if (isCompact) 13.sp else 12.sp,
            fontWeight = FontWeight.SemiBold,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f),
        )
        if (host.usingBackup && host.status == "online") {
            Text(
                text = L10n.tr("host.backup_badge", lang),
                color = rgbColor(theme.accent),
                fontSize = 9.5.sp,
                fontWeight = FontWeight.SemiBold,
                modifier = Modifier
                    .clip(RoundedCornerShape(4.dp))
                    .background(rgbColor(theme.accent).copy(alpha = 0.14f))
                    .padding(horizontal = 5.dp, vertical = 1.dp),
            )
            Spacer(Modifier.width(4.dp))
        }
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
        if ((host.status == "online" || !errorTimedOut) && metricsStyle != "off" && effectiveMetrics != null) {
            Box(modifier = Modifier.graphicsLayer { alpha = if (host.status == "online") 1f else 0.55f }) {
                HostMetricsBadge(
                    metrics = effectiveMetrics,
                    style = metricsStyle,
                    theme = theme,
                    compact = isCompact,
                    onTap = { onTapMetrics(effectiveMetrics) },
                )
            }
            Spacer(Modifier.width(2.dp))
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
    hasExpandedVerticalTabs: Boolean = false,
    showVerticalActions: Boolean = false,
    isCompact: Boolean,
    groupedCard: Boolean = false,
    cardShape: RoundedCornerShape,
    theme: ThemePalette,
    lang: AppLanguage,
    onClick: () -> Unit,
    onNewTab: () -> Unit = {},
    onNewFloat: () -> Unit = {},
    onRename: () -> Unit,
    onClose: () -> Unit,
) {
    var menuOpen by remember { mutableStateOf(false) }
    val density = LocalDensity.current
    val revealWidthPx = with(density) { 128.dp.toPx() }
    var rawOffsetX by remember(session.sessionId) { mutableFloatStateOf(0f) }
    val animatedOffsetX by animateFloatAsState(targetValue = rawOffsetX, label = "swipeOffset")

    val rowBg = when {
        selected && !hasExpandedVerticalTabs -> rgbColor(theme.sidebarActive)
        selected && hasExpandedVerticalTabs -> if (theme.dark) Color.White.copy(alpha = 0.06f) else Color.Black.copy(alpha = 0.05f)
        groupedCard && isCompact -> if (theme.dark) rgbColor(theme.sidebarHover).copy(alpha = 0.65f) else Color.White.copy(alpha = 0.90f)
        groupedCard -> if (theme.dark) Color.White.copy(alpha = 0.055f) else Color.Black.copy(alpha = 0.038f)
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
                    horizontal = if (isCompact) 14.dp else 10.dp,
                    vertical = if (isCompact) 9.dp else 7.5.dp,
                ),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            StackedSessionGlyphs(
                entries = stackEntries,
                theme = theme,
                statusColor = badgeColor,
                slotWidth = if (isCompact) 32.dp else 28.dp,
            )
            Spacer(Modifier.width(if (isCompact) 12.dp else 9.dp))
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
            if (showVerticalActions) {
                if (!isCompact) {
                    Box(
                        modifier = Modifier
                            .size(24.dp)
                            .clip(RoundedCornerShape(6.dp))
                            .clickable { onNewFloat() },
                        contentAlignment = Alignment.Center,
                    ) {
                        RettyIcons.NewFloat(tint = rgbColor(theme.textDim), size = 12.5.dp)
                    }
                    Spacer(Modifier.width(2.dp))
                }
                Box(
                    modifier = Modifier
                        .size(if (isCompact) 28.dp else 24.dp)
                        .clip(if (isCompact) CircleShape else RoundedCornerShape(6.dp))
                        .then(if (isCompact) Modifier.background(rgbColor(theme.sidebarBg).copy(alpha = 0.6f)) else Modifier)
                        .clickable { onNewTab() },
                    contentAlignment = Alignment.Center,
                ) {
                    RettyIcons.Plus(tint = rgbColor(theme.textDim), size = if (isCompact) 14.dp else 13.dp)
                }
            } else {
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
 * Official Rex-style flat text session section header used when Vertical Tabs is enabled:
 * `session-name                           (+)  v`
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun FlatSessionSectionHeader(
    host: HostState,
    session: SessionState,
    collapsed: Boolean,
    isCompact: Boolean,
    theme: ThemePalette,
    lang: AppLanguage,
    onToggleCollapse: () -> Unit,
    onNewTab: () -> Unit,
    onNewFloat: (() -> Unit)? = null,
    onRename: () -> Unit,
    onClose: () -> Unit,
) {
    var menuOpen by remember(session.sessionId) { mutableStateOf(false) }

    Box(modifier = Modifier.fillMaxWidth()) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .combinedClickable(
                    onClick = onToggleCollapse,
                    onLongClick = { menuOpen = true },
                )
                .padding(
                    start = if (isCompact) 14.dp else 10.dp,
                    end = if (isCompact) 14.dp else 10.dp,
                    top = if (isCompact) 8.dp else 6.dp,
                    bottom = if (isCompact) 6.dp else 4.dp,
                ),
            verticalAlignment = Alignment.CenterVertically,
        ) {
            Text(
                text = session.label,
                color = rgbColor(theme.textDim),
                fontSize = if (isCompact) 14.5.sp else 12.sp,
                fontWeight = FontWeight.Medium,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
            val hasWorking = session.topStatusState == "working" || session.orderedPanes.any { p ->
                p.statusState == "working" || host.blocks[p.blockId]?.statusState == "working"
            }
            if (hasWorking) {
                Spacer(Modifier.width(6.dp))
                SessionWorkingDots(color = rgbColor(theme.working))
            }
            Spacer(Modifier.weight(1f))
            if (onNewFloat != null && !isCompact) {
                Box(
                    modifier = Modifier
                        .size(24.dp)
                        .clip(CircleShape)
                        .clickable(onClick = onNewFloat),
                    contentAlignment = Alignment.Center,
                ) {
                    RettyIcons.NewFloat(tint = rgbColor(theme.textDim), size = 13.dp)
                }
                Spacer(Modifier.width(2.dp))
            }
            Box(
                modifier = Modifier
                    .size(if (isCompact) 26.dp else 22.dp)
                    .clip(CircleShape)
                    .border(
                        width = 1.dp,
                        color = rgbColor(theme.textDim).copy(alpha = 0.55f),
                        shape = CircleShape,
                    )
                    .clickable(onClick = onNewTab),
                contentAlignment = Alignment.Center,
            ) {
                RettyIcons.Plus(tint = rgbColor(theme.textDim), size = if (isCompact) 13.dp else 11.dp)
            }
            Spacer(Modifier.width(6.dp))
            Box(
                modifier = Modifier
                    .size(if (isCompact) 26.dp else 22.dp)
                    .clip(CircleShape)
                    .clickable(onClick = onToggleCollapse),
                contentAlignment = Alignment.Center,
            ) {
                if (collapsed) {
                    RettyIcons.ChevronRight(tint = rgbColor(theme.textDim), size = if (isCompact) 14.dp else 12.dp)
                } else {
                    RettyIcons.ChevronDown(tint = rgbColor(theme.textDim), size = if (isCompact) 14.dp else 12.dp)
                }
            }
        }

        DropdownMenu(
            expanded = menuOpen,
            onDismissRequest = { menuOpen = false },
        ) {
            DropdownMenuItem(
                text = { Text(L10n.tr("cmd.new_tab", lang)) },
                onClick = {
                    menuOpen = false
                    onNewTab()
                },
            )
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
 * Flat grouped-card vertical tab list shown beneath a session text header when Vertical Tabs is enabled,
 * matching official Rex (zero staircase indent, clean grouped rounded card with inset dividers).
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
internal fun SidebarVerticalTabsList(
    host: HostState,
    session: SessionState,
    isSessionSelected: Boolean,
    state: UiState,
    viewModel: RettyViewModel,
    modifier: Modifier = Modifier,
    enterCompactPane: Boolean = false,
    isCompact: Boolean = false,
    onSelectTab: (() -> Unit)? = null,
) {
    val theme = state.theme
    val lang = state.appLanguage
    val cardShape = RoundedCornerShape(16.dp)
    val cardBg = if (theme.dark) {
        rgbColor(theme.sidebarHover).copy(alpha = 0.65f)
    } else {
        Color.White.copy(alpha = 0.90f)
    }
    val cardBorder = if (theme.dark) Color.White.copy(alpha = 0.08f) else rgbColor(theme.borderSubtle).copy(alpha = 0.8f)
    val dividerColor = if (theme.dark) Color.White.copy(alpha = 0.08f) else rgbColor(theme.borderSubtle).copy(alpha = 0.7f)
    val activePillBg = if (theme.dark) rgbColor(theme.sidebarActive) else Color.White
    val activePillBorder = if (theme.dark) Color.White.copy(alpha = 0.11f) else rgbColor(theme.borderSubtle).copy(alpha = 0.9f)
    val activeWinId = if (isSessionSelected) (state.activeWindow?.windowId ?: session.activeWindowId) else null

    // Phone (isCompact): inset-grouped card; Tablet (!isCompact): ungrouped flat pills matching Desktop
    Column(
        modifier = if (isCompact) {
            modifier
                .fillMaxWidth()
                .clip(cardShape)
                .background(cardBg)
                .border(0.6.dp, cardBorder, cardShape)
        } else {
            modifier.fillMaxWidth()
        },
        verticalArrangement = if (isCompact) Arrangement.Top else Arrangement.spacedBy(3.dp),
    ) {
        session.windows.forEachIndexed { idx, win ->
            val isTabSel = isSessionSelected && (win.windowId == activeWinId || (activeWinId == null && idx == 0))
            val panesInWin = session.orderedPanes.filter { it.windowId == win.windowId }
            val activeBlockIdForWin = state.lastFocusedBlockByWindow[win.windowId]
                ?: if (isTabSel) state.focusedBlockId else win.focusedBlockId
            val repPane = panesInWin.firstOrNull { it.blockId == activeBlockIdForWin }
                ?: panesInWin.firstOrNull { it.blockId == win.focusedBlockId }
                ?: panesInWin.firstOrNull()
            val customWinLabel = win.label?.trim()
                ?.takeIf { it.isNotEmpty() && !it.startsWith("Window ", ignoreCase = true) }
            val repMeta = repPane?.let { host.blocks[it.blockId] }
            val tabTitle = customWinLabel
                ?: repMeta?.statusTitle?.takeIf { it.isNotBlank() }
                ?: repMeta?.title?.takeIf { it.isNotBlank() }
                ?: repPane?.paneTitle?.takeIf { it.isNotBlank() }
                ?: L10n.fmt("common.tab_index", lang, idx + 1)
            val tabSub = run {
                val pwd = repPane?.pwd?.takeIf { it.isNotBlank() && !tabTitle.contains(it) }
                val br = repMeta?.gitBranch?.takeIf { it.isNotBlank() }
                when {
                    br != null && pwd != null -> "$br · $pwd"
                    br != null -> br
                    else -> pwd
                }
            }

            val tabStackEntries = remember(panesInWin, host.blocks, repPane?.blockId, state.focusedBlockId) {
                val activeBid = repPane?.blockId ?: state.focusedBlockId
                if (panesInWin.isNotEmpty()) {
                    panesInWin.map { p ->
                        val meta = host.blocks[p.blockId]
                        val prio = when (meta?.statusState) {
                            "blocked" -> 5
                            "error" -> 4
                            "working" -> 3
                            else -> when {
                                meta?.unseen == true -> 2
                                meta?.statusState == "done" -> 1
                                else -> 0
                            }
                        }
                        SessionStackEntry(
                            glyph = meta?.glyph ?: "terminal",
                            statusPriority = prio,
                            isActive = p.blockId == activeBid,
                            lastActivityMs = meta?.lastActivityMs ?: 0L,
                        )
                    }
                } else {
                    listOf(SessionStackEntry("terminal", 0, false, 0L))
                }
            }

            val badge = panesInWin
                .mapNotNull { statusBadgeColor(it.statusState, it.unseen, theme) }
                .firstOrNull()
            val tabWorking = panesInWin.any {
                it.statusState == "working" || host.blocks[it.blockId]?.statusState == "working"
            }
            var tabMenuOpen by remember(win.windowId) { mutableStateOf(false) }

            Box(modifier = Modifier.fillMaxWidth()) {
                val rowModifier = if (isCompact) {
                    Modifier
                        .fillMaxWidth()
                        .height(48.dp)
                        .background(if (isTabSel) activePillBg else Color.Transparent)
                } else {
                    Modifier
                        .fillMaxWidth()
                        .height(34.dp)
                        .clip(CircleShape)
                        .background(if (isTabSel) activePillBg else Color.Transparent)
                        .then(
                            if (isTabSel) Modifier.border(0.7.dp, activePillBorder, CircleShape)
                            else Modifier
                        )
                }
                Row(
                    modifier = rowModifier
                        .combinedClickable(
                            onClick = {
                                if (!enterCompactPane && !isSessionSelected) {
                                    viewModel.openSession(host.id, session.sessionId, enterCompactPane = false)
                                }
                                viewModel.selectWindow(
                                    host.id,
                                    session.sessionId,
                                    win.windowId,
                                    enterCompactPane = enterCompactPane,
                                )
                                onSelectTab?.invoke()
                            },
                            onLongClick = { tabMenuOpen = true },
                        )
                        .padding(horizontal = if (isCompact) 14.dp else 10.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    StackedSessionGlyphs(
                        entries = tabStackEntries,
                        theme = theme,
                        statusColor = badge,
                        slotWidth = if (isCompact) 32.dp else 28.dp,
                    )
                    Spacer(Modifier.width(if (isCompact) 12.dp else 8.dp))
                    Row(
                        modifier = Modifier.weight(1f),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Text(
                            text = tabTitle,
                            color = if (isTabSel || isCompact) rgbColor(theme.text) else rgbColor(theme.textDim),
                            fontSize = if (isCompact) 15.5.sp else 12.5.sp,
                            fontWeight = if (isTabSel) FontWeight.SemiBold else FontWeight.Normal,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                        if (tabSub != null) {
                            Spacer(Modifier.width(5.dp))
                            Text(
                                text = tabSub,
                                color = if (isCompact) rgbColor(theme.textDim) else rgbColor(theme.textFaint),
                                fontSize = if (isCompact) 13.5.sp else 11.sp,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                                modifier = Modifier.weight(1f, fill = false),
                            )
                        }
                    }
                    if (tabWorking) {
                        Spacer(Modifier.width(4.dp))
                        SessionWorkingDots(color = rgbColor(theme.working))
                    }
                    if (isCompact) {
                        Spacer(Modifier.width(6.dp))
                        RettyIcons.ChevronRight(tint = rgbColor(theme.textFaint), size = 13.dp)
                    } else if (isTabSel) {
                        Spacer(Modifier.width(6.dp))
                        Box(
                            modifier = Modifier
                                .size(20.dp)
                                .clip(CircleShape)
                                .clickable { viewModel.closeWindow(host.id, session.sessionId, win.windowId) },
                            contentAlignment = Alignment.Center,
                        ) {
                            RettyIcons.Close(tint = rgbColor(theme.textFaint), size = 10.dp)
                        }
                    }
                }

                DropdownMenu(
                    expanded = tabMenuOpen,
                    onDismissRequest = { tabMenuOpen = false },
                ) {
                    DropdownMenuItem(
                        text = { Text(L10n.tr("rename.tab", lang)) },
                        onClick = {
                            tabMenuOpen = false
                            viewModel.setRenameTarget(
                                RenameTarget.Window(
                                    hostId = host.id,
                                    sessionId = session.sessionId,
                                    windowId = win.windowId,
                                    current = customWinLabel.orEmpty(),
                                )
                            )
                        },
                    )
                    DropdownMenuItem(
                        text = { Text(L10n.tr("tab.close", lang), color = rgbColor(theme.error)) },
                        onClick = {
                            tabMenuOpen = false
                            viewModel.closeWindow(host.id, session.sessionId, win.windowId)
                        },
                    )
                }
            }

            if (isCompact && idx < session.windows.lastIndex) {
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(start = 58.dp)
                        .height(0.5.dp)
                        .background(dividerColor),
                )
            }
        }
    }
}

/**
 * Exact macOS Retty sidebar pulsing `"···"` indicator (`sidebar.rs:31-36 & 526-538`)
 * shown whenever any pane/tab in the session has an active working agent.
 */
@Composable
internal fun SessionWorkingDots(color: Color) {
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
