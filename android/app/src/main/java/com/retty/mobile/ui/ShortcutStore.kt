package com.retty.mobile.ui

import android.view.KeyEvent
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.focusable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.key.KeyEventType
import androidx.compose.ui.input.key.onPreviewKeyEvent
import androidx.compose.ui.input.key.type
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.retty.mobile.model.ThemePalette
import com.retty.mobile.model.rgbColor

/**
 * Serializable hardware keyboard shortcut supporting Ctrl, Meta/Cmd, Alt, Shift.
 * Multiple shortcuts per action are persisted as comma-separated tokens (e.g. "meta+shift+p,ctrl+shift+p").
 */
data class ShortcutBinding(
    val key: String, // single lowercased char or "tab", "enter", "escape", "up", "down", "left", "right"
    val meta: Boolean = false,
    val ctrl: Boolean = false,
    val alt: Boolean = false,
    val shift: Boolean = false,
) {
    val serialized: String
        get() = buildList {
            if (ctrl) add("ctrl")
            if (alt) add("alt")
            if (shift) add("shift")
            if (meta) add("meta")
            add(key.lowercase())
        }.joinToString("+")

    val displayString: String
        get() {
            val sb = StringBuilder()
            if (ctrl) sb.append("⌃")
            if (alt) sb.append("⌥")
            if (shift) sb.append("⇧")
            if (meta) sb.append("⌘")
            sb.append(
                when (key.lowercase()) {
                    "tab" -> "⇥"
                    "enter" -> "↩"
                    "escape" -> "⎋"
                    "up" -> "↑"
                    "down" -> "↓"
                    "left" -> "←"
                    "right" -> "→"
                    else -> key.uppercase()
                }
            )
            return sb.toString()
        }

    val searchTokens: String
        get() = buildList {
            if (ctrl) add("ctrl control")
            if (alt) add("alt opt option")
            if (shift) add("shift")
            if (meta) add("cmd command meta super")
            add(key.lowercase())
            add(displayString.lowercase())
        }.joinToString(" ")

    fun matches(event: KeyEvent): Boolean {
        val evKey = keyNameFromKeyEvent(event) ?: return false
        if (evKey != key.lowercase()) return false
        val evCtrl = event.isCtrlPressed
        val evAlt = event.isAltPressed
        val evShift = event.isShiftPressed
        val evMeta = event.isMetaPressed
        // On Android tablets, accept either Meta/Cmd OR Ctrl when a default binding uses Meta
        // (unless the other modifier is explicitly required), so both Mac-style Bluetooth keyboards
        // and Windows/Android keyboards work seamlessly!
        return evCtrl == ctrl && evAlt == alt && evShift == shift && evMeta == meta
    }

    companion object {
        fun parse(raw: String): ShortcutBinding? {
            val trimmed = raw.trim().lowercase()
            if (trimmed.isEmpty() || trimmed == "none") return null
            val parts = trimmed.split("+").filter { it.isNotEmpty() }
            if (parts.isEmpty()) return null
            var ctrl = false
            var alt = false
            var shift = false
            var meta = false
            var key: String? = null
            for (p in parts) {
                when (p) {
                    "ctrl", "control" -> ctrl = true
                    "alt", "opt", "option" -> alt = true
                    "shift" -> shift = true
                    "meta", "cmd", "command" -> meta = true
                    else -> key = p
                }
            }
            val k = key ?: return null
            return ShortcutBinding(key = k, meta = meta, ctrl = ctrl, alt = alt, shift = shift)
        }

        fun serializeList(list: List<ShortcutBinding>): String =
            if (list.isEmpty()) "none" else list.joinToString(",") { it.serialized }

        fun parseList(raw: String?): List<ShortcutBinding>? {
            if (raw == null) return null
            val trimmed = raw.trim()
            if (trimmed.isEmpty() || trimmed == "none") return emptyList()
            return trimmed.split(",").mapNotNull { parse(it) }.distinct()
        }

        fun fromKeyEvent(event: KeyEvent): ShortcutBinding? {
            if (isModifierOnlyKey(event.keyCode)) return null
            val hasPrimaryMod = event.isCtrlPressed || event.isAltPressed || event.isMetaPressed
            if (!hasPrimaryMod) return null
            val key = keyNameFromKeyEvent(event) ?: return null
            return ShortcutBinding(
                key = key,
                meta = event.isMetaPressed,
                ctrl = event.isCtrlPressed,
                alt = event.isAltPressed,
                shift = event.isShiftPressed,
            )
        }

        fun isModifierOnlyKey(keyCode: Int): Boolean = when (keyCode) {
            KeyEvent.KEYCODE_SHIFT_LEFT, KeyEvent.KEYCODE_SHIFT_RIGHT,
            KeyEvent.KEYCODE_CTRL_LEFT, KeyEvent.KEYCODE_CTRL_RIGHT,
            KeyEvent.KEYCODE_ALT_LEFT, KeyEvent.KEYCODE_ALT_RIGHT,
            KeyEvent.KEYCODE_META_LEFT, KeyEvent.KEYCODE_META_RIGHT,
            KeyEvent.KEYCODE_CAPS_LOCK, KeyEvent.KEYCODE_SYM, KeyEvent.KEYCODE_FUNCTION -> true
            else -> false
        }

        fun keyNameFromKeyEvent(event: KeyEvent): String? = when (event.keyCode) {
            KeyEvent.KEYCODE_TAB -> "tab"
            KeyEvent.KEYCODE_ENTER, KeyEvent.KEYCODE_NUMPAD_ENTER -> "enter"
            KeyEvent.KEYCODE_ESCAPE -> "escape"
            KeyEvent.KEYCODE_DPAD_UP -> "up"
            KeyEvent.KEYCODE_DPAD_DOWN -> "down"
            KeyEvent.KEYCODE_DPAD_LEFT -> "left"
            KeyEvent.KEYCODE_DPAD_RIGHT -> "right"
            KeyEvent.KEYCODE_LEFT_BRACKET -> "["
            KeyEvent.KEYCODE_RIGHT_BRACKET -> "]"
            KeyEvent.KEYCODE_EQUALS, KeyEvent.KEYCODE_PLUS -> "="
            KeyEvent.KEYCODE_MINUS -> "-"
            KeyEvent.KEYCODE_COMMA -> ","
            KeyEvent.KEYCODE_PERIOD -> "."
            KeyEvent.KEYCODE_SLASH -> "/"
            KeyEvent.KEYCODE_BACKSLASH -> "\\"
            else -> {
                val base = event.getUnicodeChar(0)
                if (base in 0x21..0x7E) base.toChar().lowercaseChar().toString() else null
            }
        }
    }
}

/**
 * Thread-safe active shortcut lookup shared between MainActivity.dispatchKeyEvent and TerminalSurfaceView.
 */
object ActiveShortcutRegistry {
    @Volatile
    private var actionMap: Map<RettyAction, List<ShortcutBinding>> = defaultMap()

    private fun defaultMap(): Map<RettyAction, List<ShortcutBinding>> =
        RettyAction.entries.associateWith { it.defaultShortcuts }

    fun update(customOverrides: Map<RettyAction, List<ShortcutBinding>>) {
        actionMap = RettyAction.entries.associateWith { action ->
            customOverrides[action] ?: action.defaultShortcuts
        }
    }

    fun matchAction(event: KeyEvent): RettyAction? {
        val current = actionMap
        for ((action, bindings) in current) {
            if (bindings.any { it.matches(event) }) {
                return action
            }
        }
        return null
    }

    fun isBound(event: KeyEvent): Boolean {
        if (matchAction(event) != null) return true
        // Also reserve Meta+1..9 and Alt+1..9 for direct tab jumping
        if ((event.isMetaPressed || (event.isCtrlPressed && event.isAltPressed)) &&
            !event.isShiftPressed &&
            event.keyCode in KeyEvent.KEYCODE_1..KeyEvent.KEYCODE_9
        ) {
            return true
        }
        return false
    }
}

@Composable
fun ShortcutPillCluster(
    bindings: List<ShortcutBinding>,
    theme: ThemePalette,
    emptyPlaceholder: String? = null,
    modifier: Modifier = Modifier,
) {
    if (bindings.isEmpty()) {
        if (emptyPlaceholder != null) {
            Text(
                text = emptyPlaceholder,
                color = rgbColor(theme.textFaint),
                fontSize = 11.5.sp,
                modifier = modifier,
            )
        }
        return
    }
    Row(
        modifier = modifier,
        horizontalArrangement = Arrangement.spacedBy(4.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        bindings.forEach { b ->
            Box(
                modifier = Modifier
                    .clip(RoundedCornerShape(5.dp))
                    .background(if (theme.dark) Color.White.copy(alpha = 0.08f) else Color.Black.copy(alpha = 0.06f))
                    .border(
                        0.5.dp,
                        if (theme.dark) Color.White.copy(alpha = 0.14f) else Color.Black.copy(alpha = 0.10f),
                        RoundedCornerShape(5.dp),
                    )
                    .padding(horizontal = 6.dp, vertical = 2.dp),
            ) {
                Text(
                    text = b.displayString,
                    color = rgbColor(theme.textDim),
                    fontSize = 11.sp,
                    fontFamily = FontFamily.Monospace,
                    fontWeight = FontWeight.Medium,
                )
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun KeyboardShortcutsSheet(
    state: UiState,
    viewModel: RettyViewModel,
    onDismiss: () -> Unit,
) {
    val theme = state.theme
    val lang = state.appLanguage
    var recordingAction by remember { mutableStateOf<RettyAction?>(null) }
    var recordingIndex by remember { mutableStateOf<Int?>(null) } // null = add new

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        containerColor = rgbColor(theme.sidebarBg),
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 16.dp, vertical = 6.dp),
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Text(
                    text = L10n.tr("shortcuts.title", lang),
                    color = rgbColor(theme.text),
                    fontSize = 17.sp,
                    fontWeight = FontWeight.SemiBold,
                    modifier = Modifier.weight(1f),
                )
                TextButton(onClick = { viewModel.resetAllShortcuts() }) {
                    Text(
                        text = L10n.tr("shortcuts.use_default", lang),
                        color = rgbColor(theme.accent),
                        fontSize = 12.5.sp,
                    )
                }
            }
            Spacer(Modifier.height(6.dp))

            LazyColumn(
                modifier = Modifier.heightIn(max = 500.dp),
                verticalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                RettyActionCategory.entries.forEach { cat ->
                    val actions = RettyAction.entries.filter { it.category == cat }
                    item(key = "cat_${cat.name}") {
                        Text(
                            text = cat.title(lang).uppercase(),
                            color = rgbColor(theme.textFaint),
                            fontSize = 10.5.sp,
                            fontWeight = FontWeight.SemiBold,
                            modifier = Modifier.padding(top = 8.dp, bottom = 2.dp, start = 4.dp),
                        )
                    }
                    items(actions, key = { it.id }) { action ->
                        val bindings = state.shortcutsFor(action)
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(10.dp))
                                .background(rgbColor(theme.sidebarHover))
                                .padding(horizontal = 10.dp, vertical = 8.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Text(
                                text = action.title(lang),
                                color = rgbColor(theme.text),
                                fontSize = 13.sp,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                                modifier = Modifier.weight(1f),
                            )
                            Spacer(Modifier.width(8.dp))
                            Row(
                                horizontalArrangement = Arrangement.spacedBy(4.dp),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                if (bindings.isEmpty()) {
                                    Text(
                                        text = L10n.tr("shortcuts.none", lang),
                                        color = rgbColor(theme.textFaint),
                                        fontSize = 11.5.sp,
                                        modifier = Modifier
                                            .clip(RoundedCornerShape(5.dp))
                                            .clickable {
                                                recordingAction = action
                                                recordingIndex = null
                                            }
                                            .padding(horizontal = 6.dp, vertical = 2.dp),
                                    )
                                } else {
                                    bindings.forEachIndexed { idx, b ->
                                        Box(
                                            modifier = Modifier
                                                .clip(RoundedCornerShape(5.dp))
                                                .background(
                                                    if (theme.dark) Color.White.copy(alpha = 0.08f)
                                                    else Color.Black.copy(alpha = 0.06f)
                                                )
                                                .border(
                                                    0.5.dp,
                                                    if (theme.dark) Color.White.copy(alpha = 0.14f)
                                                    else Color.Black.copy(alpha = 0.10f),
                                                    RoundedCornerShape(5.dp),
                                                )
                                                .clickable {
                                                    recordingAction = action
                                                    recordingIndex = idx
                                                }
                                                .padding(horizontal = 6.dp, vertical = 3.dp),
                                        ) {
                                            Text(
                                                text = b.displayString,
                                                color = rgbColor(theme.text),
                                                fontSize = 11.sp,
                                                fontFamily = FontFamily.Monospace,
                                                fontWeight = FontWeight.Medium,
                                            )
                                        }
                                    }
                                }
                                Box(
                                    modifier = Modifier
                                        .size(22.dp)
                                        .clip(CircleShape)
                                        .background(rgbColor(theme.accent).copy(alpha = 0.15f))
                                        .clickable {
                                            recordingAction = action
                                            recordingIndex = null
                                        },
                                    contentAlignment = Alignment.Center,
                                ) {
                                    RettyIcons.Plus(tint = rgbColor(theme.accent), size = 11.dp)
                                }
                            }
                        }
                    }
                }
                item(key = "reset_all_btn") {
                    Spacer(Modifier.height(8.dp))
                    OutlinedButton(
                        onClick = { viewModel.resetAllShortcuts() },
                        colors = ButtonDefaults.outlinedButtonColors(contentColor = rgbColor(theme.error)),
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        Text(L10n.tr("shortcuts.reset_all", lang))
                    }
                    Spacer(Modifier.height(20.dp))
                }
            }
        }
    }

    recordingAction?.let { action ->
        val currentBindings = state.shortcutsFor(action)
        val existing = recordingIndex?.let { currentBindings.getOrNull(it) }
        ShortcutRecorderDialog(
            action = action,
            existing = existing,
            isAdding = recordingIndex == null,
            theme = theme,
            lang = lang,
            onSave = { captured ->
                viewModel.setShortcut(action, captured, replaceIndex = recordingIndex)
                recordingAction = null
                recordingIndex = null
            },
            onRemove = {
                val idx = recordingIndex
                if (idx != null) {
                    viewModel.removeShortcut(action, idx)
                }
                recordingAction = null
                recordingIndex = null
            },
            onResetDefault = {
                viewModel.resetShortcuts(action)
                recordingAction = null
                recordingIndex = null
            },
            onDismiss = {
                recordingAction = null
                recordingIndex = null
            },
        )
    }
}

@Composable
private fun ShortcutRecorderDialog(
    action: RettyAction,
    existing: ShortcutBinding?,
    isAdding: Boolean,
    theme: ThemePalette,
    lang: AppLanguage,
    onSave: (ShortcutBinding) -> Unit,
    onRemove: () -> Unit,
    onResetDefault: () -> Unit,
    onDismiss: () -> Unit,
) {
    var captured by remember(action, existing) { mutableStateOf(existing) }
    val focusRequester = remember { FocusRequester() }

    LaunchedEffect(Unit) {
        runCatching { focusRequester.requestFocus() }
    }

    AlertDialog(
        onDismissRequest = onDismiss,
        title = {
            Column {
                Text(
                    text = L10n.tr(if (isAdding) "shortcuts.add_title" else "shortcuts.record_title", lang),
                    fontSize = 16.sp,
                    fontWeight = FontWeight.SemiBold,
                )
                Text(
                    text = action.title(lang),
                    color = rgbColor(theme.textDim),
                    fontSize = 12.5.sp,
                )
            }
        },
        text = {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .focusRequester(focusRequester)
                    .focusable()
                    .onPreviewKeyEvent { keyEv ->
                        if (keyEv.type == KeyEventType.KeyDown) {
                            val binding = ShortcutBinding.fromKeyEvent(keyEv.nativeKeyEvent)
                            if (binding != null) {
                                captured = binding
                                return@onPreviewKeyEvent true
                            }
                        }
                        false
                    },
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                Text(
                    text = L10n.tr("shortcuts.press_keys_hint", lang),
                    color = rgbColor(theme.textDim),
                    fontSize = 12.5.sp,
                    textAlign = TextAlign.Center,
                )
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .height(54.dp)
                        .clip(RoundedCornerShape(10.dp))
                        .background(rgbColor(theme.paneBg))
                        .border(1.dp, rgbColor(theme.accent).copy(alpha = 0.6f), RoundedCornerShape(10.dp)),
                    contentAlignment = Alignment.Center,
                ) {
                    Text(
                        text = captured?.displayString ?: L10n.tr("shortcuts.waiting_input", lang),
                        color = if (captured != null) rgbColor(theme.text) else rgbColor(theme.textFaint),
                        fontSize = if (captured != null) 18.sp else 13.sp,
                        fontFamily = if (captured != null) FontFamily.Monospace else FontFamily.Default,
                        fontWeight = FontWeight.SemiBold,
                    )
                }
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                ) {
                    TextButton(onClick = onResetDefault) {
                        Text(L10n.tr("shortcuts.use_default", lang), fontSize = 12.sp)
                    }
                    if (!isAdding) {
                        TextButton(onClick = onRemove) {
                            Text(
                                L10n.tr("shortcuts.remove", lang),
                                color = rgbColor(theme.error),
                                fontSize = 12.sp,
                            )
                        }
                    }
                }
            }
        },
        confirmButton = {
            Button(
                enabled = captured != null,
                onClick = { captured?.let(onSave) },
            ) {
                Text(L10n.tr("common.save", lang))
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) {
                Text(L10n.tr("common.cancel", lang))
            }
        },
    )
}
