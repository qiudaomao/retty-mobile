package com.retty.mobile.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.interaction.MutableInteractionSource
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.input.key.Key
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.key
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.retty.mobile.model.ThemePalette
import com.retty.mobile.model.rgbColor

enum class RettyActionCategory(val titleKey: String) {
    TABS_PANES("action.cat.tabs_panes"),
    SESSIONS_HOSTS("action.cat.sessions_hosts"),
    VIEW_APP("action.cat.view_app");

    fun title(lang: AppLanguage): String = L10n.tr(titleKey, lang)
}

enum class RettyAction(
    val id: String,
    val titleKey: String,
    val category: RettyActionCategory,
    val defaultShortcuts: List<ShortcutBinding>,
) {
    // Tabs & Panes
    NEW_TAB(
        "new_tab", "action.new_tab", RettyActionCategory.TABS_PANES,
        listOf(ShortcutBinding("t", meta = true), ShortcutBinding("t", ctrl = true, shift = true)),
    ),
    NEW_FLOATING_PANE(
        "new_floating_pane", "action.new_floating_pane", RettyActionCategory.TABS_PANES,
        listOf(ShortcutBinding("p", meta = true, shift = false)),
    ),
    TOGGLE_FLOAT_PANE(
        "toggle_float_pane", "action.toggle_float_pane", RettyActionCategory.TABS_PANES,
        listOf(ShortcutBinding("f", meta = true, alt = true)),
    ),
    SPLIT_RIGHT(
        "split_right", "action.split_right", RettyActionCategory.TABS_PANES,
        listOf(ShortcutBinding("d", meta = true), ShortcutBinding("d", ctrl = true, shift = true)),
    ),
    SPLIT_DOWN(
        "split_down", "action.split_down", RettyActionCategory.TABS_PANES,
        listOf(ShortcutBinding("d", meta = true, shift = true)),
    ),
    ZOOM_PANE(
        "zoom_pane", "action.zoom_pane", RettyActionCategory.TABS_PANES,
        listOf(ShortcutBinding("enter", meta = true, shift = true)),
    ),
    FIND_IN_TERMINAL(
        "find_in_terminal", "action.find_in_terminal", RettyActionCategory.TABS_PANES,
        listOf(ShortcutBinding("f", meta = true), ShortcutBinding("f", ctrl = true, shift = true)),
    ),
    COPY_CURRENT_PATH(
        "copy_current_path", "action.copy_current_path", RettyActionCategory.TABS_PANES,
        listOf(ShortcutBinding("c", meta = true, shift = true)),
    ),
    CLEAR_TERMINAL(
        "clear_terminal", "action.clear_terminal", RettyActionCategory.TABS_PANES,
        listOf(ShortcutBinding("k", meta = true)),
    ),
    CLOSE_PANE(
        "close_pane", "action.close_pane", RettyActionCategory.TABS_PANES,
        listOf(ShortcutBinding("w", meta = true), ShortcutBinding("w", ctrl = true, shift = true)),
    ),
    CLOSE_TAB(
        "close_tab", "action.close_tab", RettyActionCategory.TABS_PANES,
        listOf(ShortcutBinding("w", meta = true, shift = true)),
    ),
    NEXT_PANE(
        "next_pane", "action.next_pane", RettyActionCategory.TABS_PANES,
        listOf(ShortcutBinding("]", meta = true)),
    ),
    PREV_PANE(
        "prev_pane", "action.prev_pane", RettyActionCategory.TABS_PANES,
        listOf(ShortcutBinding("[", meta = true)),
    ),
    NEXT_TAB(
        "next_tab", "action.next_tab", RettyActionCategory.TABS_PANES,
        listOf(ShortcutBinding("]", meta = true, shift = true), ShortcutBinding("tab", ctrl = true)),
    ),
    PREV_TAB(
        "prev_tab", "action.prev_tab", RettyActionCategory.TABS_PANES,
        listOf(ShortcutBinding("[", meta = true, shift = true), ShortcutBinding("tab", ctrl = true, shift = true)),
    ),

    // Sessions & Hosts
    NEW_SESSION(
        "new_session", "action.new_session", RettyActionCategory.SESSIONS_HOSTS,
        listOf(ShortcutBinding("n", meta = true)),
    ),
    RENAME_SESSION(
        "rename_session", "action.rename_session", RettyActionCategory.SESSIONS_HOSTS,
        emptyList(),
    ),
    RENAME_TAB(
        "rename_tab", "action.rename_tab", RettyActionCategory.SESSIONS_HOSTS,
        emptyList(),
    ),
    RENAME_PANE(
        "rename_pane", "action.rename_pane", RettyActionCategory.SESSIONS_HOSTS,
        emptyList(),
    ),
    ADD_HOST(
        "add_host", "action.add_host", RettyActionCategory.SESSIONS_HOSTS,
        listOf(ShortcutBinding("n", meta = true, shift = true)),
    ),
    RECONNECT_ALL(
        "reconnect_all", "action.reconnect_all", RettyActionCategory.SESSIONS_HOSTS,
        listOf(ShortcutBinding("r", meta = true, shift = true)),
    ),

    // View & App
    OPEN_ACTION_MENU(
        "open_action_menu", "action.open_action_menu", RettyActionCategory.VIEW_APP,
        listOf(ShortcutBinding("p", meta = true, shift = true), ShortcutBinding("p", ctrl = true, shift = true)),
    ),
    SHOW_WAITING(
        "show_waiting", "action.show_waiting", RettyActionCategory.VIEW_APP,
        listOf(ShortcutBinding("e", meta = true, shift = true)),
    ),
    TOGGLE_SIDEBAR(
        "toggle_sidebar", "action.toggle_sidebar", RettyActionCategory.VIEW_APP,
        listOf(ShortcutBinding("b", meta = true), ShortcutBinding("s", meta = true, ctrl = true)),
    ),
    FONT_INCREASE(
        "font_increase", "action.font_increase", RettyActionCategory.VIEW_APP,
        listOf(ShortcutBinding("=", meta = true)),
    ),
    FONT_DECREASE(
        "font_decrease", "action.font_decrease", RettyActionCategory.VIEW_APP,
        listOf(ShortcutBinding("-", meta = true)),
    ),
    FONT_RESET(
        "font_reset", "action.font_reset", RettyActionCategory.VIEW_APP,
        listOf(ShortcutBinding("0", meta = true)),
    ),
    OPEN_SETTINGS(
        "open_settings", "action.open_settings", RettyActionCategory.VIEW_APP,
        listOf(ShortcutBinding(",", meta = true)),
    );

    fun title(lang: AppLanguage): String = L10n.tr(titleKey, lang)
}

/**
 * Spotlight-style Action Menu overlay matching macOS & iPadOS Retty (`⌘⇧P` / `Ctrl+Shift+P` or `⌘` button).
 */
@Composable
fun ActionMenuOverlay(
    state: UiState,
    viewModel: RettyViewModel,
    onDismiss: () -> Unit,
) {
    val theme = state.theme
    val lang = state.appLanguage
    var query by remember { mutableStateOf("") }
    var selectedIdx by remember { mutableStateOf(0) }
    val focusRequester = remember { FocusRequester() }

    val filtered = remember(query, lang, state.customShortcuts) {
        val q = query.trim().lowercase()
        val all = RettyAction.entries.filter { it != RettyAction.OPEN_ACTION_MENU }
        if (q.isEmpty()) all
        else all.filter { action ->
            val local = action.title(lang).lowercase()
            val en = action.title(AppLanguage.EN).lowercase()
            val shortcuts = state.shortcutsFor(action).joinToString(" ") { it.searchTokens }
            val cat = action.category.title(lang).lowercase()
            local.contains(q) || en.contains(q) || shortcuts.contains(q) || cat.contains(q)
        }
    }

    LaunchedEffect(filtered.size) {
        if (selectedIdx >= filtered.size) selectedIdx = 0
    }
    LaunchedEffect(Unit) {
        runCatching { focusRequester.requestFocus() }
    }

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(Color.Black.copy(alpha = if (theme.dark) 0.50f else 0.28f))
            .clickable(
                interactionSource = remember { MutableInteractionSource() },
                indication = null,
                onClick = onDismiss,
            )
            .padding(horizontal = 20.dp, vertical = 56.dp),
        contentAlignment = Alignment.TopCenter,
    ) {
        val cardBg = if (theme.dark) {
            rgbColor(theme.sidebarBg).copy(alpha = 0.96f)
        } else {
            rgbColor(theme.sidebarBg).copy(alpha = 0.97f)
        }
        val borderColor = if (theme.dark) {
            Color.White.copy(alpha = 0.14f)
        } else {
            Color.Black.copy(alpha = 0.10f)
        }

        Column(
            modifier = Modifier
                .widthIn(max = 540.dp)
                .fillMaxWidth()
                .shadow(20.dp, RoundedCornerShape(16.dp))
                .clip(RoundedCornerShape(16.dp))
                .background(cardBg)
                .border(1.dp, borderColor, RoundedCornerShape(16.dp))
                .clickable(
                    interactionSource = remember { MutableInteractionSource() },
                    indication = null,
                    onClick = {},
                )
                .onPreviewKeyEvent { keyEv ->
                    if (keyEv.type == KeyEventType.KeyDown) {
                        when (keyEv.key) {
                            Key.Escape -> {
                                onDismiss()
                                return@onPreviewKeyEvent true
                            }
                            Key.DirectionDown -> {
                                if (filtered.isNotEmpty()) selectedIdx = (selectedIdx + 1) % filtered.size
                                return@onPreviewKeyEvent true
                            }
                            Key.DirectionUp -> {
                                if (filtered.isNotEmpty()) {
                                    selectedIdx = (selectedIdx - 1 + filtered.size) % filtered.size
                                }
                                return@onPreviewKeyEvent true
                            }
                            Key.Enter -> {
                                filtered.getOrNull(selectedIdx)?.let { act ->
                                    onDismiss()
                                    viewModel.runAction(act)
                                }
                                return@onPreviewKeyEvent true
                            }
                        }
                    }
                    false
                },
        ) {
            // Search bar
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .padding(horizontal = 14.dp, vertical = 12.dp),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                RettyIcons.Search(tint = rgbColor(theme.textDim), size = 15.dp)
                Spacer(Modifier.width(10.dp))
                Box(modifier = Modifier.weight(1f)) {
                    if (query.isEmpty()) {
                        Text(
                            text = L10n.tr("action.search_placeholder", lang),
                            color = rgbColor(theme.textFaint),
                            fontSize = 14.sp,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                    }
                    BasicTextField(
                        value = query,
                        onValueChange = {
                            query = it
                            selectedIdx = 0
                        },
                        singleLine = true,
                        textStyle = TextStyle(color = rgbColor(theme.text), fontSize = 14.sp),
                        cursorBrush = SolidColor(rgbColor(theme.accent)),
                        modifier = Modifier
                            .fillMaxWidth()
                            .focusRequester(focusRequester),
                    )
                }
                if (query.isNotEmpty()) {
                    Box(
                        modifier = Modifier
                            .size(22.dp)
                            .clip(RoundedCornerShape(11.dp))
                            .clickable { query = "" },
                        contentAlignment = Alignment.Center,
                    ) {
                        RettyIcons.Close(tint = rgbColor(theme.textDim), size = 11.dp)
                    }
                }
            }

            Box(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(0.75.dp)
                    .background(borderColor),
            )

            if (filtered.isEmpty()) {
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(vertical = 28.dp),
                    contentAlignment = Alignment.Center,
                ) {
                    Text(
                        text = L10n.tr("action.empty", lang),
                        color = rgbColor(theme.textFaint),
                        fontSize = 13.sp,
                    )
                }
            } else {
                LazyColumn(
                    modifier = Modifier
                        .fillMaxWidth()
                        .heightIn(max = 400.dp)
                        .padding(horizontal = 8.dp, vertical = 6.dp),
                    verticalArrangement = Arrangement.spacedBy(2.dp),
                ) {
                    if (query.trim().isEmpty()) {
                        var flatIndex = 0
                        RettyActionCategory.entries.forEach { cat ->
                            val group = filtered.filter { it.category == cat }
                            if (group.isNotEmpty()) {
                                item(key = "cat_${cat.name}") {
                                    Text(
                                        text = cat.title(lang).uppercase(),
                                        color = rgbColor(theme.textFaint),
                                        fontSize = 10.sp,
                                        fontWeight = FontWeight.SemiBold,
                                        modifier = Modifier.padding(start = 8.dp, top = 8.dp, bottom = 3.dp),
                                    )
                                }
                                group.forEach { action ->
                                    val idx = flatIndex++
                                    item(key = action.id) {
                                        ActionMenuRow(
                                            action = action,
                                            bindings = state.shortcutsFor(action),
                                            selected = idx == selectedIdx,
                                            theme = theme,
                                            lang = lang,
                                            onClick = {
                                                onDismiss()
                                                viewModel.runAction(action)
                                            },
                                        )
                                    }
                                }
                            }
                        }
                    } else {
                        items(filtered.size, key = { filtered[it].id }) { idx ->
                            val action = filtered[idx]
                            ActionMenuRow(
                                action = action,
                                bindings = state.shortcutsFor(action),
                                selected = idx == selectedIdx,
                                theme = theme,
                                lang = lang,
                                onClick = {
                                    onDismiss()
                                    viewModel.runAction(action)
                                },
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun ActionMenuRow(
    action: RettyAction,
    bindings: List<ShortcutBinding>,
    selected: Boolean,
    theme: ThemePalette,
    lang: AppLanguage,
    onClick: () -> Unit,
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(8.dp))
            .background(if (selected) rgbColor(theme.sidebarActive) else Color.Transparent)
            .clickable(onClick = onClick)
            .padding(horizontal = 10.dp, vertical = 9.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        ActionGlyph(action = action, tint = if (selected) rgbColor(theme.accent) else rgbColor(theme.textDim))
        Spacer(Modifier.width(10.dp))
        Text(
            text = action.title(lang),
            color = rgbColor(theme.text),
            fontSize = 13.5.sp,
            fontWeight = if (selected) FontWeight.Medium else FontWeight.Normal,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.weight(1f),
        )
        Spacer(Modifier.width(8.dp))
        ShortcutPillCluster(bindings = bindings, theme = theme)
    }
}

@Composable
private fun ActionGlyph(action: RettyAction, tint: Color) {
    when (action) {
        RettyAction.NEW_TAB, RettyAction.NEW_SESSION, RettyAction.ADD_HOST ->
            RettyIcons.Plus(tint = tint, size = 14.dp)
        RettyAction.NEW_FLOATING_PANE ->
            RettyIcons.NewFloat(tint = tint, size = 14.dp)
        RettyAction.TOGGLE_FLOAT_PANE ->
            RettyIcons.FloatToggle(isFloating = false, tint = tint, size = 14.dp)
        RettyAction.SPLIT_RIGHT ->
            RettyIcons.SplitRight(tint = tint, size = 14.dp)
        RettyAction.SPLIT_DOWN ->
            RettyIcons.SplitDown(tint = tint, size = 14.dp)
        RettyAction.ZOOM_PANE ->
            RettyIcons.Zoom(zoomed = false, tint = tint, size = 14.dp)
        RettyAction.FIND_IN_TERMINAL ->
            RettyIcons.Search(tint = tint, size = 14.dp)
        RettyAction.CLOSE_PANE, RettyAction.CLOSE_TAB ->
            RettyIcons.Close(tint = tint, size = 13.dp)
        RettyAction.SHOW_WAITING ->
            RettyIcons.Eye(tint = tint, size = 14.dp)
        RettyAction.TOGGLE_SIDEBAR ->
            RettyIcons.Sidebar(tint = tint, size = 14.dp)
        RettyAction.OPEN_SETTINGS ->
            RettyIcons.Settings(tint = tint, size = 14.dp)
        RettyAction.RECONNECT_ALL ->
            RettyIcons.Refresh(tint = tint, size = 14.dp)
        RettyAction.RENAME_SESSION, RettyAction.RENAME_TAB, RettyAction.RENAME_PANE ->
            RettyIcons.Edit(tint = tint, size = 14.dp)
        RettyAction.COPY_CURRENT_PATH ->
            RettyIcons.Copy(tint = tint, size = 14.dp)
        RettyAction.CLEAR_TERMINAL ->
            RettyIcons.Eraser(tint = tint, size = 14.dp)
        else ->
            RettyIcons.Command(tint = tint, size = 14.dp)
    }
}
