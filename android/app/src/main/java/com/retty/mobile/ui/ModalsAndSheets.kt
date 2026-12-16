package com.retty.mobile.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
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
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.IconButton
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Slider
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.retty.mobile.model.HostState
import com.retty.mobile.model.rgbColor

@Composable
fun HostConfigDialog(
    editing: HostState?,
    viewModel: RettyViewModel,
    onDismiss: () -> Unit,
) {
    var label by remember(editing) { mutableStateOf(editing?.label ?: "") }
    var url by remember(editing) { mutableStateOf(editing?.url ?: "ssh://") }
    var backend by remember(editing) { mutableStateOf(editing?.backend ?: "rex") }
    var jumpHost by remember(editing) { mutableStateOf(editing?.jumpHost ?: "") }
    var sshPassword by remember(editing) { mutableStateOf("") }
    var sshPrivateKey by remember(editing) {
        mutableStateOf(editing?.let { viewModel.getSavedKeyPem(it.id) } ?: "")
    }
    var sshKeyPassphrase by remember(editing) {
        mutableStateOf(editing?.let { viewModel.getSavedKeyPassphrase(it.id) } ?: "")
    }

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(if (editing == null) "Add Host" else "Edit Host") },
        text = {
            Column(
                modifier = Modifier
                    .fillMaxWidth()
                    .verticalScroll(rememberScrollState()),
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    FilterChip(
                        selected = backend == "rex",
                        onClick = { backend = "rex" },
                        label = { Text("Rex") },
                    )
                    FilterChip(
                        selected = backend == "herdr-core",
                        onClick = { backend = "herdr-core" },
                        label = { Text("herdr-core") },
                    )
                }

                OutlinedTextField(
                    value = label,
                    onValueChange = { label = it },
                    label = { Text("Name (optional)") },
                    placeholder = { Text("Mac Studio") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth(),
                )

                OutlinedTextField(
                    value = url,
                    onValueChange = { url = it },
                    label = { Text("Host URL") },
                    placeholder = { Text("ssh://user@host or https://host:7297") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth(),
                )

                val isHttp = url.trim().startsWith("http://", ignoreCase = true) ||
                    url.trim().startsWith("https://", ignoreCase = true)
                if (!isHttp) {
                    OutlinedTextField(
                        value = jumpHost,
                        onValueChange = { jumpHost = it },
                        label = { Text("ProxyJump (optional)") },
                        placeholder = { Text("user@bastion:22") },
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth(),
                    )
                    OutlinedTextField(
                        value = sshPassword,
                        onValueChange = { sshPassword = it },
                        label = {
                            Text(
                                if (editing?.hasPassword == true) "SSH Password (saved — leave blank to keep)"
                                else "SSH Password (optional)"
                            )
                        },
                        singleLine = true,
                        visualTransformation = PasswordVisualTransformation(),
                        modifier = Modifier.fillMaxWidth(),
                    )
                    OutlinedTextField(
                        value = sshPrivateKey,
                        onValueChange = { sshPrivateKey = it },
                        label = { Text("SSH Private Key PEM (Keystore-encrypted)") },
                        placeholder = { Text("-----BEGIN OPENSSH PRIVATE KEY-----") },
                        maxLines = 4,
                        modifier = Modifier.fillMaxWidth(),
                    )
                    if (sshPrivateKey.isNotBlank()) {
                        OutlinedTextField(
                            value = sshKeyPassphrase,
                            onValueChange = { sshKeyPassphrase = it },
                            label = { Text("Key Passphrase (optional)") },
                            singleLine = true,
                            visualTransformation = PasswordVisualTransformation(),
                            modifier = Modifier.fillMaxWidth(),
                        )
                    }
                }

                if (editing != null) {
                    OutlinedButton(
                        onClick = {
                            viewModel.removeHost(editing.id)
                            onDismiss()
                        },
                        colors = ButtonDefaults.outlinedButtonColors(contentColor = Color(0xFFE05D5D)),
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        RettyIcons.Trash(tint = Color(0xFFE05D5D), size = 15.dp)
                        Spacer(Modifier.width(6.dp))
                        Text("Remove Host")
                    }
                }
            }
        },
        confirmButton = {
            Button(
                enabled = url.trim().length > 4,
                onClick = {
                    viewModel.saveHost(
                        editingId = editing?.id,
                        label = label,
                        url = url,
                        backend = backend,
                        jumpHost = jumpHost,
                        sshPassword = sshPassword.takeIf { it.isNotEmpty() },
                        sshPrivateKeyPem = sshPrivateKey,
                        sshKeyPassphrase = sshKeyPassphrase,
                    )
                },
            ) {
                Text("Save")
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) { Text("Cancel") }
        },
    )
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun WaitingAgentsSheet(
    state: UiState,
    isCompact: Boolean,
    viewModel: RettyViewModel,
    onDismiss: () -> Unit,
) {
    val theme = state.theme
    ModalBottomSheet(
        onDismissRequest = onDismiss,
        containerColor = rgbColor(theme.sidebarBg),
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 16.dp, vertical = 8.dp),
        ) {
            Text(
                text = "Waiting & Active Agents (${state.workspace.waitingItems.size})",
                color = rgbColor(theme.text),
                fontSize = 16.sp,
                fontWeight = FontWeight.SemiBold,
            )
            Spacer(Modifier.height(10.dp))
            if (state.workspace.waitingItems.isEmpty()) {
                Text(
                    text = "No active or waiting agent panes right now.",
                    color = rgbColor(theme.textDim),
                    fontSize = 13.sp,
                    modifier = Modifier.padding(vertical = 24.dp),
                )
            } else {
                LazyColumn(
                    modifier = Modifier.heightIn(max = 420.dp),
                    verticalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    items(state.workspace.waitingItems, key = { "${it.hostId}:${it.blockId}" }) { item ->
                        val color = statusBadgeColor(item.state, false, theme) ?: rgbColor(theme.accent)
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(10.dp))
                                .background(rgbColor(theme.sidebarHover))
                                .clickable { viewModel.jumpToWaitingItem(item, isCompact) }
                                .padding(10.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            ProgramGlyphCard(
                                glyph = item.glyph,
                                theme = theme,
                                size = 24.dp,
                                statusColor = color,
                            )
                            Spacer(Modifier.width(10.dp))
                            Column(modifier = Modifier.weight(1f)) {
                                Text(
                                    text = item.statusTitle ?: item.title,
                                    color = rgbColor(theme.text),
                                    fontSize = 13.sp,
                                    fontWeight = FontWeight.Medium,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                )
                                Text(
                                    text = "${item.hostLabel} · ${item.sessionLabel}",
                                    color = rgbColor(theme.textDim),
                                    fontSize = 11.sp,
                                    maxLines = 1,
                                )
                                if (!item.statusMsg.isNullOrBlank()) {
                                    Text(
                                        text = item.statusMsg,
                                        color = rgbColor(theme.textFaint),
                                        fontSize = 11.sp,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis,
                                    )
                                }
                            }
                            Text(
                                text = item.state.uppercase(),
                                color = color,
                                fontSize = 10.sp,
                                fontWeight = FontWeight.Bold,
                            )
                        }
                    }
                }
            }
            Spacer(Modifier.height(20.dp))
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SessionPanesBottomSheet(
    state: UiState,
    viewModel: RettyViewModel,
    onDismiss: () -> Unit,
) {
    val theme = state.theme
    val host = state.activeHost ?: return
    val session = state.activeSession ?: return
    val panes = session.orderedPanes
    val focusedId = state.focusedBlockId

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        containerColor = rgbColor(theme.sidebarBg),
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 16.dp, vertical = 8.dp),
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
            ) {
                Column(modifier = Modifier.weight(1f)) {
                    Text(
                        text = session.label,
                        color = rgbColor(theme.text),
                        fontSize = 16.sp,
                        fontWeight = FontWeight.SemiBold,
                    )
                    Text(
                        text = "${host.label} · ${session.windows.size} tabs · ${panes.size} panes",
                        color = rgbColor(theme.textDim),
                        fontSize = 12.sp,
                    )
                }
                IconButton(onClick = {
                    viewModel.newTab(host.id, session.sessionId, focusedId)
                    onDismiss()
                }) {
                    RettyIcons.Plus(tint = rgbColor(theme.accent), size = 15.dp)
                }
                if (focusedId != null) {
                    IconButton(onClick = {
                        viewModel.splitPane(host.id, session.sessionId, focusedId, "horizontal")
                        onDismiss()
                    }) {
                        RettyIcons.SplitRight(tint = rgbColor(theme.textDim), size = 15.dp)
                    }
                    IconButton(onClick = {
                        viewModel.splitPane(host.id, session.sessionId, focusedId, "vertical")
                        onDismiss()
                    }) {
                        RettyIcons.SplitDown(tint = rgbColor(theme.textDim), size = 15.dp)
                    }
                }
            }

            Spacer(Modifier.height(10.dp))

            LazyColumn(
                modifier = Modifier.heightIn(max = 420.dp),
                verticalArrangement = Arrangement.spacedBy(6.dp),
            ) {
                val grouped = panes.groupBy { it.windowId }
                session.windows.forEachIndexed { wIdx, win ->
                    val winPanes = grouped[win.windowId].orEmpty()
                    item(key = "hdr_${win.windowId}") {
                        Text(
                            text = "Tab ${wIdx + 1}: ${win.label ?: winPanes.firstOrNull()?.windowTitle ?: win.windowId}",
                            color = rgbColor(theme.textDim),
                            fontSize = 11.sp,
                            fontWeight = FontWeight.SemiBold,
                            modifier = Modifier.padding(top = 6.dp, bottom = 2.dp),
                        )
                    }
                    items(winPanes, key = { it.blockId }) { p ->
                        val isFocused = p.blockId == focusedId
                        val meta = host.blocks[p.blockId]
                        val badge = statusBadgeColor(p.statusState, p.unseen, theme)
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(8.dp))
                                .background(if (isFocused) rgbColor(theme.sidebarActive) else rgbColor(theme.sidebarHover))
                                .clickable {
                                    viewModel.focusPane(p.hostId, p.sessionId, p.windowId, p.blockId, enterCompactPane = true)
                                    onDismiss()
                                }
                                .padding(horizontal = 10.dp, vertical = 8.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            ProgramGlyphCard(
                                glyph = meta?.glyph ?: "terminal",
                                theme = theme,
                                size = 20.dp,
                                statusColor = badge,
                            )
                            Spacer(Modifier.width(8.dp))
                            Column(modifier = Modifier.weight(1f)) {
                                Text(
                                    text = p.paneTitle,
                                    color = rgbColor(theme.text),
                                    fontSize = 13.sp,
                                    fontWeight = if (isFocused) FontWeight.SemiBold else FontWeight.Normal,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                )
                                if (!p.pwd.isNullOrBlank()) {
                                    Text(
                                        text = p.pwd,
                                        color = rgbColor(theme.textFaint),
                                        fontSize = 11.sp,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis,
                                    )
                                }
                            }
                            Text(
                                text = "${p.globalIndex + 1}/${p.totalPanes}",
                                color = rgbColor(theme.textFaint),
                                fontSize = 11.sp,
                            )
                            Spacer(Modifier.width(6.dp))
                            Box(
                                modifier = Modifier
                                    .size(22.dp)
                                    .clip(CircleShape)
                                    .clickable {
                                        viewModel.closePane(p.hostId, p.sessionId, p.blockId)
                                    },
                                contentAlignment = Alignment.Center,
                            ) {
                                RettyIcons.Close(tint = rgbColor(theme.textFaint), size = 12.dp)
                            }
                        }
                    }
                }
            }
            Spacer(Modifier.height(20.dp))
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SettingsBottomSheet(
    state: UiState,
    viewModel: RettyViewModel,
    onDismiss: () -> Unit,
) {
    val theme = state.theme
    val ws = state.workspace
    var fontSlider by remember(ws.fontSize) { mutableFloatStateOf(ws.fontSize) }

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        containerColor = rgbColor(theme.sidebarBg),
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 16.dp, vertical = 8.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Text(
                text = "Settings",
                color = rgbColor(theme.text),
                fontSize = 17.sp,
                fontWeight = FontWeight.SemiBold,
            )

            // Appearance mode
            Text("Appearance", color = rgbColor(theme.textDim), fontSize = 12.sp, fontWeight = FontWeight.Medium)
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                listOf("auto" to "System", "dark" to "Dark", "light" to "Light").forEach { (id, label) ->
                    FilterChip(
                        selected = ws.appearance == id,
                        onClick = { viewModel.setAppearance(id, ws.lightTheme, ws.darkTheme) },
                        label = { Text(label) },
                    )
                }
            }

            // Theme swatches
            Text("Theme Palette", color = rgbColor(theme.textDim), fontSize = 12.sp, fontWeight = FontWeight.Medium)
            ws.themes.chunked(2).forEach { pair ->
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    pair.forEach { t ->
                        val selected = (t.dark && ws.darkTheme == t.id) || (!t.dark && ws.lightTheme == t.id)
                        Row(
                            modifier = Modifier
                                .weight(1f)
                                .clip(RoundedCornerShape(8.dp))
                                .background(rgbColor(t.paneBg))
                                .border(
                                    width = if (selected) 1.5.dp else 0.75.dp,
                                    color = if (selected) rgbColor(theme.accent) else rgbColor(t.border),
                                    shape = RoundedCornerShape(8.dp),
                                )
                                .clickable {
                                    if (t.dark) {
                                        viewModel.setAppearance("dark", ws.lightTheme, t.id)
                                    } else {
                                        viewModel.setAppearance("light", t.id, ws.darkTheme)
                                    }
                                }
                                .padding(horizontal = 10.dp, vertical = 9.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Box(
                                modifier = Modifier
                                    .size(10.dp)
                                    .clip(CircleShape)
                                    .background(rgbColor(t.accent)),
                            )
                            Spacer(Modifier.width(7.dp))
                            Text(
                                text = t.name,
                                color = rgbColor(t.text),
                                fontSize = 12.sp,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                        }
                    }
                }
            }

            // Font size
            Text(
                text = "Terminal Font Size: ${fontSlider.toInt()} sp",
                color = rgbColor(theme.textDim),
                fontSize = 12.sp,
                fontWeight = FontWeight.Medium,
            )
            Slider(
                value = fontSlider,
                onValueChange = { fontSlider = it },
                onValueChangeFinished = { viewModel.setFontSize(fontSlider) },
                valueRange = 9f..24f,
            )

            // Connection actions
            OutlinedButton(
                onClick = {
                    viewModel.reconnectAllOnForeground()
                    onDismiss()
                },
                modifier = Modifier.fillMaxWidth(),
            ) {
                RettyIcons.Refresh(tint = rgbColor(theme.text), size = 14.5.dp)
                Spacer(Modifier.width(6.dp))
                Text("Reconnect All Hosts")
            }

            Spacer(Modifier.height(16.dp))
        }
    }
}

@Composable
fun RenameDialog(
    target: RenameTarget,
    onSubmit: (String) -> Unit,
    onDismiss: () -> Unit,
) {
    val initial = when (target) {
        is RenameTarget.Session -> target.current
        is RenameTarget.Window -> target.current
        is RenameTarget.Block -> target.current
    }
    var text by remember(target) { mutableStateOf(initial) }
    val title = when (target) {
        is RenameTarget.Session -> "Rename Session"
        is RenameTarget.Window -> "Rename Tab"
        is RenameTarget.Block -> "Rename Pane"
    }

    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(title) },
        text = {
            OutlinedTextField(
                value = text,
                onValueChange = { text = it },
                singleLine = true,
                modifier = Modifier.fillMaxWidth(),
            )
        },
        confirmButton = {
            Button(onClick = { onSubmit(text) }) { Text("Save") }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) { Text("Cancel") }
        },
    )
}
