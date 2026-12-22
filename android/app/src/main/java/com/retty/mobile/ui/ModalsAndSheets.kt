package com.retty.mobile.ui

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.graphics.Typeface
import android.net.Uri
import android.text.format.Formatter
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.gestures.detectTransformGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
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
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilterChip
import androidx.compose.material3.IconButton
import androidx.compose.material3.LinearProgressIndicator
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Slider
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.graphics.graphicsLayer
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontFamily
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.retty.mobile.BuildConfig
import com.retty.mobile.model.HostState
import com.retty.mobile.model.ThemePalette
import com.retty.mobile.model.rgbColor
import com.retty.mobile.nativebridge.RettyNativeBridge
import com.retty.mobile.update.ApkUpdater
import com.retty.mobile.update.UpdateStatus
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import org.json.JSONObject

private data class JumpHopRowDraft(
    val id: Int,
    val host: String,
    val password: String,
    val hasSavedPassword: Boolean = false,
)

@Composable
fun HostConfigDialog(
    editing: HostState?,
    state: UiState,
    viewModel: RettyViewModel,
    onDismiss: () -> Unit,
) {
    val lang = state.appLanguage
    val theme = state.theme
    var label by remember(editing) { mutableStateOf(editing?.label ?: "") }
    var url by remember(editing) { mutableStateOf(editing?.url ?: "ssh://") }
    var backupUrl by remember(editing) { mutableStateOf(editing?.backupUrl ?: "") }
    var backend by remember(editing) { mutableStateOf(editing?.backend ?: "rex") }
    var nextHopId by remember(editing) { mutableStateOf(100) }
    var jumpHops by remember(editing) {
        val initial = when {
            editing != null && editing.jumpHops.isNotEmpty() -> editing.jumpHops.mapIndexed { i, h ->
                JumpHopRowDraft(id = i + 1, host = h.host, password = "", hasSavedPassword = h.hasPassword)
            }
            editing != null && !editing.jumpHost.isNullOrBlank() -> editing.jumpHost
                .split(",")
                .map { it.trim() }
                .filter { it.isNotEmpty() }
                .mapIndexed { i, h -> JumpHopRowDraft(id = i + 1, host = h, password = "", hasSavedPassword = false) }
            else -> emptyList()
        }
        mutableStateOf(initial)
    }
    var sshPassword by remember(editing) { mutableStateOf("") }
    var sshPrivateKey by remember(editing) {
        mutableStateOf(editing?.let { viewModel.getSavedKeyPem(it.id) } ?: "")
    }
    var sshKeyPassphrase by remember(editing) {
        mutableStateOf(editing?.let { viewModel.getSavedKeyPassphrase(it.id) } ?: "")
    }
    var derivedPubKey by remember(editing) {
        mutableStateOf(
            sshPrivateKey.takeIf { it.isNotBlank() }?.let { viewModel.deriveSshPublicKey(it, sshKeyPassphrase) }
        )
    }
    var copyKeyToHostOnSave by remember(editing) { mutableStateOf(false) }
    var isCopyingKey by remember(editing) { mutableStateOf(false) }
    var copyKeyFeedback by remember(editing) { mutableStateOf<String?>(null) }
    var copyKeySucceeded by remember(editing) { mutableStateOf(false) }
    var copiedPubBadge by remember(editing) { mutableStateOf(false) }
    var duplicateHostName by remember(editing) { mutableStateOf<String?>(null) }
    val ctx = LocalContext.current

    AlertDialog(
        onDismissRequest = onDismiss,
        title = {
            Text(L10n.tr(if (editing == null) "hosts.add_host" else "hosts.edit_host", lang))
        },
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
                    label = { Text(L10n.tr("host_form.name_optional", lang)) },
                    placeholder = { Text("Mac Studio") },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth(),
                )

                OutlinedTextField(
                    value = url,
                    onValueChange = { url = it },
                    label = { Text(L10n.tr("host_form.host", lang)) },
                    placeholder = { Text(L10n.tr("host_form.url_placeholder", lang)) },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth(),
                )

                OutlinedTextField(
                    value = backupUrl,
                    onValueChange = { backupUrl = it },
                    label = { Text(L10n.tr("host_form.backup_url_placeholder", lang)) },
                    placeholder = { Text("https://host.ts.net or ssh://user@backup") },
                    supportingText = {
                        Text(
                            text = L10n.tr("host_form.backup_url_hint", lang),
                            color = rgbColor(theme.textFaint),
                            fontSize = 11.sp,
                        )
                    },
                    singleLine = true,
                    modifier = Modifier.fillMaxWidth(),
                )

                val primaryIsHttp = url.trim().startsWith("http://", ignoreCase = true) ||
                    url.trim().startsWith("https://", ignoreCase = true)
                val backupTrim = backupUrl.trim()
                val backupIsSsh = backupTrim.isNotEmpty() &&
                    !backupTrim.startsWith("http://", ignoreCase = true) &&
                    !backupTrim.startsWith("https://", ignoreCase = true) &&
                    !backupTrim.startsWith("ws://", ignoreCase = true) &&
                    !backupTrim.startsWith("wss://", ignoreCase = true)
                val isHttp = primaryIsHttp && !backupIsSsh
                if (!isHttp) {
                    // Multi-line SSH Jump Hops section (matching macOS Retty desktop)
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(10.dp))
                            .background(rgbColor(theme.sidebarHover).copy(alpha = 0.5f))
                            .border(0.75.dp, rgbColor(theme.borderSubtle), RoundedCornerShape(10.dp))
                            .padding(10.dp),
                        verticalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Text(
                                text = L10n.tr("host_form.jump_hops", lang),
                                color = rgbColor(theme.textDim),
                                fontSize = 12.sp,
                                fontWeight = FontWeight.Medium,
                                modifier = Modifier.weight(1f),
                            )
                            Row(
                                modifier = Modifier
                                    .clip(RoundedCornerShape(6.dp))
                                    .background(rgbColor(theme.paneBg))
                                    .border(0.75.dp, rgbColor(theme.border), RoundedCornerShape(6.dp))
                                    .clickable {
                                        val id = nextHopId++
                                        jumpHops = jumpHops + JumpHopRowDraft(id = id, host = "", password = "")
                                    }
                                    .padding(horizontal = 8.dp, vertical = 4.dp),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                RettyIcons.Plus(tint = rgbColor(theme.accent), size = 11.dp)
                                Spacer(Modifier.width(4.dp))
                                Text(
                                    text = L10n.tr("host_form.add_hop", lang),
                                    color = rgbColor(theme.accent),
                                    fontSize = 11.5.sp,
                                    fontWeight = FontWeight.Medium,
                                )
                            }
                        }

                        if (jumpHops.isEmpty()) {
                            Text(
                                text = L10n.tr("host_form.jump_hops_empty", lang),
                                color = rgbColor(theme.textFaint),
                                fontSize = 11.sp,
                            )
                        } else {
                            jumpHops.forEachIndexed { idx, hop ->
                                Column(
                                    modifier = Modifier.fillMaxWidth(),
                                    verticalArrangement = Arrangement.spacedBy(6.dp),
                                ) {
                                    Row(
                                        modifier = Modifier.fillMaxWidth(),
                                        verticalAlignment = Alignment.CenterVertically,
                                    ) {
                                        Box(
                                            modifier = Modifier
                                                .size(20.dp)
                                                .clip(CircleShape)
                                                .background(rgbColor(theme.accent).copy(alpha = 0.16f)),
                                            contentAlignment = Alignment.Center,
                                        ) {
                                            Text(
                                                text = "${idx + 1}",
                                                color = rgbColor(theme.accent),
                                                fontSize = 10.5.sp,
                                                fontWeight = FontWeight.SemiBold,
                                            )
                                        }
                                        Spacer(Modifier.width(6.dp))
                                        OutlinedTextField(
                                            value = hop.host,
                                            onValueChange = { next ->
                                                jumpHops = jumpHops.map {
                                                    if (it.id == hop.id) it.copy(host = next) else it
                                                }
                                            },
                                            placeholder = { Text(L10n.tr("host_form.jump_host_placeholder", lang), fontSize = 12.sp) },
                                            singleLine = true,
                                            modifier = Modifier.weight(1f),
                                        )
                                        Spacer(Modifier.width(4.dp))
                                        Box(
                                            modifier = Modifier
                                                .size(28.dp)
                                                .clip(CircleShape)
                                                .clickable {
                                                    jumpHops = jumpHops.filterNot { it.id == hop.id }
                                                },
                                            contentAlignment = Alignment.Center,
                                        ) {
                                            RettyIcons.Close(tint = rgbColor(theme.error), size = 13.dp)
                                        }
                                    }
                                    OutlinedTextField(
                                        value = hop.password,
                                        onValueChange = { next ->
                                            jumpHops = jumpHops.map {
                                                if (it.id == hop.id) it.copy(password = next) else it
                                            }
                                        },
                                        label = {
                                            Text(
                                                L10n.tr(
                                                    if (hop.hasSavedPassword) "host_form.jump_password_saved"
                                                    else "host_form.jump_password_optional",
                                                    lang,
                                                ),
                                                fontSize = 11.5.sp,
                                            )
                                        },
                                        singleLine = true,
                                        visualTransformation = PasswordVisualTransformation(),
                                        modifier = Modifier
                                            .fillMaxWidth()
                                            .padding(start = 26.dp),
                                    )
                                }
                            }
                        }
                    }

                    OutlinedTextField(
                        value = sshPassword,
                        onValueChange = { sshPassword = it },
                        label = {
                            Text(
                                L10n.tr(
                                    if (editing?.hasPassword == true) "host_form.ssh_password_saved"
                                    else "host_form.ssh_password_optional",
                                    lang,
                                )
                            )
                        },
                        singleLine = true,
                        visualTransformation = PasswordVisualTransformation(),
                        modifier = Modifier.fillMaxWidth(),
                    )
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Text(
                            text = L10n.tr("host_form.ssh_key_pem", lang),
                            color = rgbColor(theme.textDim),
                            fontSize = 11.5.sp,
                            modifier = Modifier.weight(1f),
                        )
                        Row(
                            modifier = Modifier
                                .clip(RoundedCornerShape(6.dp))
                                .background(rgbColor(theme.accent).copy(alpha = 0.16f))
                                .clickable {
                                    viewModel.generateSshKey(sshKeyPassphrase.takeIf { it.isNotEmpty() })?.let { gen ->
                                        sshPrivateKey = gen.privateKeyPem
                                        derivedPubKey = PublicKeyInfo(gen.publicKey, gen.fingerprint)
                                        copyKeyToHostOnSave = true
                                        copyKeyFeedback = null
                                        copyKeySucceeded = false
                                    }
                                }
                                .padding(horizontal = 8.dp, vertical = 4.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            RettyIcons.Plus(tint = rgbColor(theme.accent), size = 11.dp)
                            Spacer(Modifier.width(4.dp))
                            Text(
                                text = L10n.tr("host_form.generate_key", lang),
                                color = rgbColor(theme.accent),
                                fontSize = 11.5.sp,
                                fontWeight = FontWeight.SemiBold,
                            )
                        }
                    }

                    OutlinedTextField(
                        value = sshPrivateKey,
                        onValueChange = { next ->
                            sshPrivateKey = next
                            derivedPubKey = viewModel.deriveSshPublicKey(next, sshKeyPassphrase)
                        },
                        placeholder = { Text("-----BEGIN OPENSSH PRIVATE KEY-----", fontSize = 11.sp) },
                        maxLines = 4,
                        modifier = Modifier.fillMaxWidth(),
                    )
                    if (sshPrivateKey.isNotBlank()) {
                        OutlinedTextField(
                            value = sshKeyPassphrase,
                            onValueChange = { next ->
                                sshKeyPassphrase = next
                                derivedPubKey = viewModel.deriveSshPublicKey(sshPrivateKey, next)
                            },
                            label = { Text(L10n.tr("host_form.key_passphrase", lang)) },
                            singleLine = true,
                            visualTransformation = PasswordVisualTransformation(),
                            modifier = Modifier.fillMaxWidth(),
                        )

                        derivedPubKey?.let { info ->
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .clip(RoundedCornerShape(8.dp))
                                    .background(rgbColor(theme.sidebarHover).copy(alpha = 0.6f))
                                    .padding(horizontal = 9.dp, vertical = 6.dp),
                                verticalAlignment = Alignment.CenterVertically,
                            ) {
                                Text(
                                    text = info.fingerprint,
                                    color = rgbColor(theme.textDim),
                                    fontFamily = FontFamily.Monospace,
                                    fontSize = 10.5.sp,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                    modifier = Modifier.weight(1f),
                                )
                                Spacer(Modifier.width(6.dp))
                                Text(
                                    text = L10n.tr(
                                        if (copiedPubBadge) "host_form.public_key_copied" else "host_form.copy_public_key",
                                        lang,
                                    ),
                                    color = rgbColor(theme.accent),
                                    fontSize = 11.sp,
                                    fontWeight = FontWeight.SemiBold,
                                    modifier = Modifier
                                        .clip(RoundedCornerShape(5.dp))
                                        .clickable {
                                            val cm = ctx.getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager
                                            cm?.setPrimaryClip(ClipData.newPlainText("SSH Public Key", info.publicKey))
                                            copiedPubBadge = true
                                        }
                                        .padding(horizontal = 6.dp, vertical = 2.dp),
                                )
                            }
                        }

                        // Copy key to host & trust toggle on Save
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(8.dp))
                                .clickable { copyKeyToHostOnSave = !copyKeyToHostOnSave }
                                .padding(vertical = 4.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            Column(modifier = Modifier.weight(1f)) {
                                Text(
                                    text = L10n.tr("host_form.copy_key_to_host_toggle", lang),
                                    color = rgbColor(theme.text),
                                    fontSize = 13.sp,
                                    fontWeight = FontWeight.Medium,
                                )
                                Text(
                                    text = L10n.tr("host_form.copy_key_to_host_sub", lang),
                                    color = rgbColor(theme.textDim),
                                    fontSize = 11.sp,
                                )
                            }
                            Spacer(Modifier.width(8.dp))
                            Switch(checked = copyKeyToHostOnSave, onCheckedChange = { copyKeyToHostOnSave = it })
                        }

                        // Immediate "Copy Key to Host & Trust" button
                        OutlinedButton(
                            enabled = !isCopyingKey && url.trim().length > 4,
                            onClick = {
                                isCopyingKey = true
                                copyKeyFeedback = null
                                copyKeySucceeded = false
                                viewModel.copyKeyToHostAndTrust(
                                    hostId = editing?.id,
                                    url = url,
                                    jumpHops = jumpHops.map { JumpHopDraftInput(it.host, it.password) },
                                    sshPassword = sshPassword.takeIf { it.isNotEmpty() },
                                    sshPrivateKeyPem = sshPrivateKey,
                                    sshKeyPassphrase = sshKeyPassphrase,
                                ) { res ->
                                    isCopyingKey = false
                                    res.onSuccess { count ->
                                        copyKeySucceeded = true
                                        copyKeyFeedback = L10n.fmt("host_form.key_trusted", lang, count)
                                        copyKeyToHostOnSave = false
                                    }.onFailure { err ->
                                        copyKeySucceeded = false
                                        copyKeyFeedback = err.message ?: "Failed to copy key"
                                    }
                                }
                            },
                            modifier = Modifier.fillMaxWidth(),
                        ) {
                            if (isCopyingKey) {
                                CircularProgressIndicator(
                                    modifier = Modifier.size(14.dp),
                                    strokeWidth = 2.dp,
                                )
                                Spacer(Modifier.width(8.dp))
                                Text(L10n.tr("host_form.copying_key", lang), fontSize = 12.5.sp)
                            } else {
                                RettyIcons.Copy(tint = rgbColor(theme.accent), size = 14.dp)
                                Spacer(Modifier.width(6.dp))
                                Text(L10n.tr("host_form.copy_key_now", lang), fontSize = 12.5.sp)
                            }
                        }

                        copyKeyFeedback?.let { fb ->
                            Text(
                                text = fb,
                                color = if (copyKeySucceeded) rgbColor(theme.online) else rgbColor(theme.error),
                                fontSize = 11.5.sp,
                            )
                        }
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
                        Text(L10n.tr("hosts.remove_host", lang))
                    }
                }
            }
        },
        confirmButton = {
            Button(
                enabled = url.trim().length > 4,
                onClick = {
                    val hopInputs = jumpHops.map { JumpHopDraftInput(it.host, it.password) }
                    val dup = viewModel.findDuplicateHost(editing?.id, url, backend, hopInputs)
                    if (dup != null) {
                        duplicateHostName = dup.label
                    } else {
                        viewModel.saveHost(
                            editingId = editing?.id,
                            label = label,
                            url = url,
                            backupUrl = backupUrl,
                            backend = backend,
                            jumpHops = hopInputs,
                            sshPassword = sshPassword.takeIf { it.isNotEmpty() },
                            sshPrivateKeyPem = sshPrivateKey,
                            sshKeyPassphrase = sshKeyPassphrase,
                            copyKeyToHostAndTrustOnSave = copyKeyToHostOnSave,
                        )
                    }
                },
            ) {
                Text(L10n.tr("common.save", lang))
            }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) { Text(L10n.tr("common.cancel", lang)) }
        },
    )

    duplicateHostName?.let { dupLabel ->
        AlertDialog(
            onDismissRequest = { duplicateHostName = null },
            title = { Text(L10n.tr("host_form.duplicate_title", lang)) },
            text = { Text(L10n.fmt("host_form.duplicate_message", lang, dupLabel)) },
            confirmButton = {
                Button(
                    onClick = {
                        duplicateHostName = null
                        viewModel.saveHost(
                            editingId = editing?.id,
                            label = label,
                            url = url,
                            backupUrl = backupUrl,
                            backend = backend,
                            jumpHops = jumpHops.map { JumpHopDraftInput(it.host, it.password) },
                            sshPassword = sshPassword.takeIf { it.isNotEmpty() },
                            sshPrivateKeyPem = sshPrivateKey,
                            sshKeyPassphrase = sshKeyPassphrase,
                            copyKeyToHostAndTrustOnSave = copyKeyToHostOnSave,
                            allowDuplicate = true,
                        )
                    },
                ) {
                    Text(L10n.tr("host_form.add_anyway", lang))
                }
            },
            dismissButton = {
                TextButton(onClick = { duplicateHostName = null }) {
                    Text(L10n.tr("common.cancel", lang))
                }
            },
        )
    }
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
    val lang = state.appLanguage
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
                text = L10n.fmt("waiting.title_count", lang, state.workspace.waitingItems.size),
                color = rgbColor(theme.text),
                fontSize = 16.5.sp,
                fontWeight = FontWeight.SemiBold,
            )
            Spacer(Modifier.height(10.dp))
            if (state.workspace.waitingItems.isEmpty()) {
                Text(
                    text = L10n.tr("waiting.empty", lang),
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
                                .clip(RoundedCornerShape(12.dp))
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
                                ringColor = rgbColor(theme.sidebarHover),
                            )
                            Spacer(Modifier.width(10.dp))
                            Column(modifier = Modifier.weight(1f)) {
                                Text(
                                    text = item.statusTitle ?: item.title,
                                    color = rgbColor(theme.text),
                                    fontSize = 13.5.sp,
                                    fontWeight = FontWeight.Medium,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                )
                                Text(
                                    text = "${item.hostLabel} · ${item.sessionLabel}",
                                    color = rgbColor(theme.textDim),
                                    fontSize = 11.5.sp,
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
                                text = L10n.statusLabel(item.state, lang),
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
    val lang = state.appLanguage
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
                        fontSize = 16.5.sp,
                        fontWeight = FontWeight.SemiBold,
                    )
                    Text(
                        text = L10n.fmt("session_panes.summary", lang, host.label, session.windows.size, panes.size),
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
                    val headerLabel = win.label ?: winPanes.firstOrNull()?.windowTitle ?: win.windowId
                    item(key = "hdr_${win.windowId}") {
                        Text(
                            text = L10n.fmt("session_panes.tab_header", lang, wIdx + 1, headerLabel),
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
                                .clip(RoundedCornerShape(10.dp))
                                .background(if (isFocused) rgbColor(theme.sidebarActive) else rgbColor(theme.sidebarHover))
                                .clickable {
                                    viewModel.focusPane(p.hostId, p.sessionId, p.windowId, p.blockId, enterCompactPane = true)
                                    onDismiss()
                                }
                                .padding(horizontal = 10.dp, vertical = 9.dp),
                            verticalAlignment = Alignment.CenterVertically,
                        ) {
                            ProgramGlyphCard(
                                glyph = meta?.glyph ?: "terminal",
                                theme = theme,
                                size = 21.dp,
                                statusColor = badge,
                                ringColor = rgbColor(if (isFocused) theme.sidebarActive else theme.sidebarHover),
                            )
                            Spacer(Modifier.width(9.dp))
                            Column(modifier = Modifier.weight(1f)) {
                                Text(
                                    text = p.paneTitle,
                                    color = rgbColor(theme.text),
                                    fontSize = 13.5.sp,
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
                            Spacer(Modifier.width(6.dp))
                            Box(
                                modifier = Modifier
                                    .size(24.dp)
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

/**
 * Modern Grouped Settings Sheet matching iOS Retty 1:1:
 * 1. Connections (at the TOP!)
 * 2. Appearance (System/Light/Dark, Language, Visual Mini-Terminal Theme Cards, Corner Cutout, Working Glow)
 * 3. Terminal (Smooth Scrolling, Fit Width on Phone, Keyboard Shortcuts, Live JetBrains Mono Font Preview + Slider)
 * 4. About (Version 0.1.6, Engine libghostty-vt + russh)
 */
@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SettingsBottomSheet(
    state: UiState,
    viewModel: RettyViewModel,
    onDismiss: () -> Unit,
) {
    val theme = state.theme
    val lang = state.appLanguage
    val ws = state.workspace
    val ctx = LocalContext.current
    var fontSlider by remember(ws.fontSize) { mutableFloatStateOf(ws.fontSize) }
    var langMenuOpen by remember { mutableStateOf(false) }

    val jetbrainsFont = remember {
        runCatching {
            FontFamily(Typeface.createFromAsset(ctx.assets, "fonts/JetBrainsMono-Regular.ttf"))
        }.getOrDefault(FontFamily.Monospace)
    }

    val onlineHosts = ws.hosts.count { it.status == "online" }

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        containerColor = rgbColor(theme.sidebarBg),
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .verticalScroll(rememberScrollState())
                .padding(horizontal = 16.dp, vertical = 4.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp),
        ) {
            Text(
                text = L10n.tr("settings.title", lang),
                color = rgbColor(theme.text),
                fontSize = 19.sp,
                fontWeight = FontWeight.Bold,
            )

            // 1. CONNECTIONS (Top section matching iOS!)
            SettingsGroup(title = L10n.tr("settings.connections", lang), theme = theme) {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 14.dp, vertical = 11.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    RettyIcons.Globe(tint = rgbColor(theme.accent), size = 16.dp)
                    Spacer(Modifier.width(10.dp))
                    Text(
                        text = L10n.tr("settings.connected_hosts", lang),
                        color = rgbColor(theme.text),
                        fontSize = 14.sp,
                        modifier = Modifier.weight(1f),
                    )
                    Text(
                        text = L10n.fmt("settings.online_count", lang, onlineHosts, ws.hosts.size),
                        color = rgbColor(if (onlineHosts > 0) theme.online else theme.textDim),
                        fontSize = 12.5.sp,
                        fontWeight = FontWeight.Medium,
                    )
                }
                SettingsDivider(theme)
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable {
                            viewModel.reconnectAllOnForeground()
                            onDismiss()
                        }
                        .padding(horizontal = 14.dp, vertical = 11.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    RettyIcons.Refresh(tint = rgbColor(theme.accent), size = 15.dp)
                    Spacer(Modifier.width(10.dp))
                    Text(
                        text = L10n.tr("settings.reconnect_all", lang),
                        color = rgbColor(theme.text),
                        fontSize = 14.sp,
                    )
                }
                SettingsDivider(theme)
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable {
                            onDismiss()
                            viewModel.openAddHostDialog()
                        }
                        .padding(horizontal = 14.dp, vertical = 11.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    RettyIcons.Plus(tint = rgbColor(theme.accent), size = 15.dp)
                    Spacer(Modifier.width(10.dp))
                    Text(
                        text = L10n.tr("settings.add_new_host", lang),
                        color = rgbColor(theme.accent),
                        fontSize = 14.sp,
                        fontWeight = FontWeight.Medium,
                    )
                }
            }

            // 2. APPEARANCE
            SettingsGroup(title = L10n.tr("settings.appearance", lang), theme = theme) {
                // Segmented System / Light / Dark
                SegmentedOptionRow(
                    options = listOf(
                        "auto" to L10n.tr("settings.appearance_system", lang),
                        "light" to L10n.tr("settings.appearance_light", lang),
                        "dark" to L10n.tr("settings.appearance_dark", lang),
                    ),
                    selectedId = ws.appearance,
                    theme = theme,
                    onSelect = { id -> viewModel.setAppearance(id, ws.lightTheme, ws.darkTheme) },
                    modifier = Modifier.padding(12.dp),
                )
                SettingsDivider(theme)

                // Language Picker
                Box(modifier = Modifier.fillMaxWidth()) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clickable { langMenuOpen = true }
                            .padding(horizontal = 14.dp, vertical = 11.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Text(
                            text = L10n.tr("settings.language", lang),
                            color = rgbColor(theme.text),
                            fontSize = 14.sp,
                            modifier = Modifier.weight(1f),
                        )
                        Text(
                            text = lang.displayName(lang),
                            color = rgbColor(theme.textDim),
                            fontSize = 13.5.sp,
                        )
                        Spacer(Modifier.width(4.dp))
                        RettyIcons.ChevronRight(tint = rgbColor(theme.textFaint), size = 13.dp)
                    }
                    DropdownMenu(
                        expanded = langMenuOpen,
                        onDismissRequest = { langMenuOpen = false },
                    ) {
                        AppLanguage.entries.forEach { option ->
                            DropdownMenuItem(
                                text = {
                                    Text(
                                        text = option.displayName(lang),
                                        fontWeight = if (option == lang) FontWeight.SemiBold else FontWeight.Normal,
                                    )
                                },
                                onClick = {
                                    langMenuOpen = false
                                    viewModel.setAppLanguage(option)
                                },
                            )
                        }
                    }
                }
                SettingsDivider(theme)

                // Visual Mini-Terminal Theme Preview Grid
                Column(modifier = Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Text(
                        text = L10n.tr("settings.theme", lang),
                        color = rgbColor(theme.textDim),
                        fontSize = 12.sp,
                        fontWeight = FontWeight.Medium,
                    )
                    ws.themes.chunked(2).forEach { pair ->
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.spacedBy(8.dp),
                        ) {
                            pair.forEach { t ->
                                val selected = (t.dark && ws.darkTheme == t.id) || (!t.dark && ws.lightTheme == t.id)
                                ThemePreviewCard(
                                    palette = t,
                                    selected = selected,
                                    accent = rgbColor(theme.accent),
                                    onClick = {
                                        if (t.dark) {
                                            viewModel.setAppearance(ws.appearance, ws.lightTheme, t.id)
                                        } else {
                                            viewModel.setAppearance(ws.appearance, t.id, ws.darkTheme)
                                        }
                                    },
                                    modifier = Modifier.weight(1f),
                                )
                            }
                            if (pair.size == 1) {
                                Spacer(Modifier.weight(1f))
                            }
                        }
                    }
                }
                SettingsDivider(theme)

                // App Icon Picker (Classic / Dino Dark / Dino Light)
                Column(modifier = Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Column {
                        Text(
                            text = L10n.tr("settings.app_icon", lang),
                            color = rgbColor(theme.text),
                            fontSize = 14.sp,
                        )
                        Text(
                            text = L10n.tr("settings.app_icon_sub", lang),
                            color = rgbColor(theme.textDim),
                            fontSize = 11.5.sp,
                        )
                    }
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                    ) {
                        AppIconOption.entries.forEach { opt ->
                            AppIconPreviewCard(
                                option = opt,
                                selected = state.appIcon == opt,
                                theme = theme,
                                lang = lang,
                                onClick = { viewModel.setAppIcon(opt) },
                                modifier = Modifier.weight(1f),
                            )
                        }
                    }
                }
                SettingsDivider(theme)

                // Tab Layout Picker (Horizontal Tabs / Vertical Tabs in Sidebar)
                Column(modifier = Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Column {
                        Text(
                            text = L10n.tr("settings.tab_layout", lang),
                            color = rgbColor(theme.text),
                            fontSize = 14.sp,
                        )
                        Text(
                            text = L10n.tr("settings.tab_layout_sub", lang),
                            color = rgbColor(theme.textDim),
                            fontSize = 11.5.sp,
                        )
                    }
                    SegmentedOptionRow(
                        options = listOf(
                            "horizontal" to L10n.tr("settings.tab_layout_horizontal", lang),
                            "vertical" to L10n.tr("settings.tab_layout_vertical", lang),
                        ),
                        selectedId = if (state.verticalTabs) "vertical" else "horizontal",
                        theme = theme,
                        onSelect = { id -> viewModel.setVerticalTabs(id == "vertical") },
                    )
                }
                SettingsDivider(theme)

                // Pane Corner Icon Cutout Toggle
                SettingsToggleRow(
                    title = L10n.tr("settings.pane_cutout", lang),
                    subtitle = L10n.tr("settings.pane_cutout_sub", lang),
                    checked = state.paneIconCutout,
                    theme = theme,
                    onCheckedChange = { viewModel.setPaneIconCutout(it) },
                )
                SettingsDivider(theme)

                // Working Icon Glow Picker (Comet / Breathing / Off)
                Column(modifier = Modifier.padding(12.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Column {
                        Text(
                            text = L10n.tr("settings.working_glow", lang),
                            color = rgbColor(theme.text),
                            fontSize = 14.sp,
                        )
                        Text(
                            text = L10n.tr("settings.working_glow_sub", lang),
                            color = rgbColor(theme.textDim),
                            fontSize = 11.5.sp,
                        )
                    }
                    SegmentedOptionRow(
                        options = WorkingIconEffect.entries.map { it.id to it.label(lang) },
                        selectedId = state.workingIconEffect.id,
                        theme = theme,
                        onSelect = { id -> viewModel.setWorkingIconEffect(WorkingIconEffect.fromId(id)) },
                    )
                }
            }

            // 3. TERMINAL
            SettingsGroup(title = L10n.tr("settings.terminal", lang), theme = theme) {
                SettingsToggleRow(
                    title = L10n.tr("settings.smooth_scrolling", lang),
                    subtitle = L10n.tr("settings.smooth_scrolling_sub", lang),
                    checked = state.smoothScrolling,
                    theme = theme,
                    onCheckedChange = { viewModel.setSmoothScrolling(it) },
                )
                SettingsDivider(theme)
                SettingsToggleRow(
                    title = L10n.tr("settings.copy_on_select", lang),
                    subtitle = L10n.tr("settings.copy_on_select_sub", lang),
                    checked = state.copyOnSelect,
                    theme = theme,
                    onCheckedChange = { viewModel.setCopyOnSelect(it) },
                )
                SettingsDivider(theme)
                SettingsToggleRow(
                    title = L10n.tr("settings.auto_switch_agent_chat", lang),
                    subtitle = L10n.tr("settings.auto_switch_agent_chat_sub", lang),
                    checked = state.autoSwitchAgentChat,
                    theme = theme,
                    onCheckedChange = { viewModel.setAutoSwitchAgentChat(it) },
                )
                SettingsDivider(theme)
                SettingsToggleRow(
                    title = L10n.tr("settings.chat_follow_latest", lang),
                    subtitle = L10n.tr("settings.chat_follow_latest_sub", lang),
                    checked = state.chatFollowLatest,
                    theme = theme,
                    onCheckedChange = { viewModel.setChatFollowLatest(it) },
                )
                SettingsDivider(theme)
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 14.dp, vertical = 10.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                        Text(
                            text = L10n.tr("settings.host_metrics_style", lang),
                            color = rgbColor(theme.text),
                            fontSize = 14.sp,
                            fontWeight = FontWeight.Medium,
                        )
                        Text(
                            text = L10n.tr("settings.host_metrics_style_sub", lang),
                            color = rgbColor(theme.textDim),
                            fontSize = 11.5.sp,
                            lineHeight = 15.sp,
                        )
                    }
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(9.dp))
                            .background(rgbColor(theme.sidebarBg))
                            .border(0.6.dp, rgbColor(theme.borderSubtle), RoundedCornerShape(9.dp))
                            .padding(3.dp),
                        horizontalArrangement = Arrangement.spacedBy(3.dp),
                    ) {
                        listOf(
                            "off" to L10n.tr("settings.host_metrics_off", lang),
                            "ring" to L10n.tr("settings.host_metrics_ring", lang),
                            "bars" to L10n.tr("settings.host_metrics_bars", lang),
                        ).forEach { (key, label) ->
                            val selected = state.hostMetricsStyle == key
                            Box(
                                modifier = Modifier
                                    .weight(1f)
                                    .clip(RoundedCornerShape(7.dp))
                                    .background(if (selected) rgbColor(theme.paneBg) else Color.Transparent)
                                    .clickable { viewModel.setHostMetricsStyle(key) }
                                    .padding(vertical = 6.dp),
                                contentAlignment = Alignment.Center,
                            ) {
                                Text(
                                    text = label,
                                    color = if (selected) rgbColor(theme.accent) else rgbColor(theme.textDim),
                                    fontSize = 12.sp,
                                    fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal,
                                    maxLines = 1,
                                )
                            }
                        }
                    }
                }
                SettingsDivider(theme)
                SettingsToggleRow(
                    title = L10n.tr("settings.terminal_input_field", lang),
                    subtitle = L10n.tr("settings.terminal_input_field_sub", lang),
                    checked = state.terminalInputField,
                    theme = theme,
                    onCheckedChange = { viewModel.setTerminalInputField(it) },
                )
                SettingsDivider(theme)
                SettingsToggleRow(
                    title = L10n.tr("settings.agent_notifications", lang),
                    subtitle = L10n.tr("settings.agent_notifications_sub", lang),
                    checked = state.agentNotifications,
                    theme = theme,
                    onCheckedChange = { viewModel.setAgentNotifications(it) },
                )
                SettingsDivider(theme)
                SettingsToggleRow(
                    title = L10n.tr("settings.fit_width", lang),
                    subtitle = L10n.tr("settings.fit_width_sub", lang),
                    checked = state.fitWidthOnPhone,
                    theme = theme,
                    onCheckedChange = { viewModel.setFitWidthOnPhone(it) },
                )
                SettingsDivider(theme)
                // Keyboard Shortcuts row
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable {
                            onDismiss()
                            viewModel.openShortcutsSheet(true)
                        }
                        .padding(horizontal = 14.dp, vertical = 11.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    RettyIcons.Command(tint = rgbColor(theme.accent), size = 15.dp)
                    Spacer(Modifier.width(10.dp))
                    Column(modifier = Modifier.weight(1f)) {
                        Text(
                            text = L10n.tr("shortcuts.title", lang),
                            color = rgbColor(theme.text),
                            fontSize = 14.sp,
                        )
                        Text(
                            text = L10n.tr("shortcuts.settings_sub", lang),
                            color = rgbColor(theme.textDim),
                            fontSize = 11.5.sp,
                        )
                    }
                    RettyIcons.ChevronRight(tint = rgbColor(theme.textFaint), size = 13.dp)
                }
                SettingsDivider(theme)

                // Live JetBrains Mono Font Preview + Slider
                Column(modifier = Modifier.padding(14.dp), verticalArrangement = Arrangement.spacedBy(8.dp)) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Text(
                            text = L10n.tr("settings.font_size", lang),
                            color = rgbColor(theme.text),
                            fontSize = 14.sp,
                            modifier = Modifier.weight(1f),
                        )
                        Text(
                            text = "${fontSlider.toInt()} sp",
                            color = rgbColor(theme.accent),
                            fontSize = 13.sp,
                            fontWeight = FontWeight.SemiBold,
                        )
                    }
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(10.dp))
                            .background(rgbColor(theme.paneBg))
                            .border(0.75.dp, rgbColor(theme.border), RoundedCornerShape(10.dp))
                            .padding(horizontal = 12.dp, vertical = 10.dp),
                    ) {
                        Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                            Text(
                                text = "zfu@mac ~/retty $ git status",
                                color = rgbColor(theme.termFg),
                                fontFamily = jetbrainsFont,
                                fontSize = fontSlider.sp,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                            Text(
                                text = "On branch main · libghostty-vt",
                                color = rgbColor(theme.online),
                                fontFamily = jetbrainsFont,
                                fontSize = fontSlider.sp,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                        }
                    }
                    Slider(
                        value = fontSlider,
                        onValueChange = { fontSlider = it },
                        onValueChangeFinished = { viewModel.setFontSize(fontSlider) },
                        valueRange = 9f..24f,
                    )
                    Text(
                        text = L10n.tr("settings.font_size_footer", lang),
                        color = rgbColor(theme.textFaint),
                        fontSize = 11.5.sp,
                    )
                }
            }

            // 4. ABOUT & UPDATES
            var showUpdateConfig by remember { mutableStateOf(false) }
            var repoDraft by remember(state.updateRepo) { mutableStateOf(state.updateRepo) }
            var tokenDraft by remember { mutableStateOf("") }
            SettingsGroup(title = L10n.tr("settings.about", lang), theme = theme) {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 14.dp, vertical = 11.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(
                        text = L10n.tr("settings.version", lang),
                        color = rgbColor(theme.text),
                        fontSize = 14.sp,
                        modifier = Modifier.weight(1f),
                    )
                    Text("v${state.appVersion}", color = rgbColor(theme.textDim), fontSize = 13.5.sp)
                }
                SettingsDivider(theme)

                if (BuildConfig.ENABLE_SELF_UPDATE) {
                // Check / Download / Install Update Row
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 14.dp, vertical = 10.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Column(modifier = Modifier.weight(1f)) {
                            Text(
                                text = L10n.tr("update.title", lang),
                                color = rgbColor(theme.text),
                                fontSize = 14.sp,
                            )
                            val statusText = when (val st = state.updateStatus) {
                                is UpdateStatus.Idle -> state.updateRepo
                                is UpdateStatus.Checking -> L10n.tr("update.checking", lang)
                                is UpdateStatus.UpToDate -> L10n.fmt("update.up_to_date_ver", lang, st.latest)
                                is UpdateStatus.Available -> L10n.fmt("update.available_short", lang, st.update.version)
                                is UpdateStatus.Downloading -> {
                                    val dl = Formatter.formatShortFileSize(ctx, st.downloadedBytes)
                                    val tot = if (st.totalBytes > 0) Formatter.formatShortFileSize(ctx, st.totalBytes) else "?"
                                    "${L10n.tr("update.downloading", lang)} $dl / $tot"
                                }
                                is UpdateStatus.Verifying -> L10n.tr("update.verifying", lang)
                                is UpdateStatus.ReadyToInstall -> L10n.fmt("update.ready_to_install", lang, st.update.version)
                                is UpdateStatus.NeedsInstallPermission -> L10n.tr("update.grant_permission_hint", lang)
                                is UpdateStatus.Error -> st.message
                            }
                            val statusColor = when (state.updateStatus) {
                                is UpdateStatus.Available, is UpdateStatus.ReadyToInstall -> rgbColor(theme.accent)
                                is UpdateStatus.Error -> rgbColor(theme.error)
                                else -> rgbColor(theme.textDim)
                            }
                            Text(
                                text = statusText,
                                color = statusColor,
                                fontSize = 11.5.sp,
                                maxLines = 2,
                                overflow = TextOverflow.Ellipsis,
                            )
                        }
                        Spacer(Modifier.width(10.dp))
                        when (val st = state.updateStatus) {
                            is UpdateStatus.Checking, is UpdateStatus.Verifying -> {
                                CircularProgressIndicator(
                                    modifier = Modifier.size(20.dp),
                                    strokeWidth = 2.dp,
                                    color = rgbColor(theme.accent),
                                )
                            }
                            is UpdateStatus.Downloading -> {
                                TextButton(onClick = { viewModel.cancelUpdateDownload() }) {
                                    Text(L10n.tr("common.cancel", lang), fontSize = 12.5.sp)
                                }
                            }
                            is UpdateStatus.Available -> {
                                Button(onClick = { viewModel.downloadAndInstallUpdate(st.update) }) {
                                    Text(L10n.tr("update.install_now", lang), fontSize = 12.5.sp)
                                }
                            }
                            is UpdateStatus.ReadyToInstall -> {
                                Button(onClick = { viewModel.installDownloadedApk(st.update, st.apkFile) }) {
                                    Text(L10n.tr("update.install_now", lang), fontSize = 12.5.sp)
                                }
                            }
                            is UpdateStatus.NeedsInstallPermission -> {
                                Button(onClick = { viewModel.installDownloadedApk(st.update, st.apkFile) }) {
                                    Text(L10n.tr("update.grant_permission", lang), fontSize = 12.5.sp)
                                }
                            }
                            else -> {
                                OutlinedButton(onClick = { viewModel.checkForUpdates(manual = true) }) {
                                    Text(L10n.tr("update.check_now", lang), fontSize = 12.5.sp)
                                }
                            }
                        }
                    }

                    val dlState = state.updateStatus as? UpdateStatus.Downloading
                    if (dlState != null) {
                        if (dlState.totalBytes > 0L) {
                            LinearProgressIndicator(
                                progress = { (dlState.downloadedBytes.toFloat() / dlState.totalBytes.toFloat()).coerceIn(0f, 1f) },
                                modifier = Modifier.fillMaxWidth().height(4.dp).clip(CircleShape),
                            )
                        } else {
                            LinearProgressIndicator(
                                modifier = Modifier.fillMaxWidth().height(4.dp).clip(CircleShape),
                            )
                        }
                    }
                }
                SettingsDivider(theme)

                SettingsToggleRow(
                    title = L10n.tr("update.auto_check", lang),
                    subtitle = L10n.tr("update.auto_check_sub", lang),
                    checked = state.autoCheckUpdates,
                    theme = theme,
                    onCheckedChange = { viewModel.setAutoCheckUpdates(it) },
                )
                SettingsDivider(theme)

                // Expandable GitHub Releases repo & optional token (supports private repos)
                Column(modifier = Modifier.fillMaxWidth()) {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clickable { showUpdateConfig = !showUpdateConfig }
                            .padding(horizontal = 14.dp, vertical = 10.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Column(modifier = Modifier.weight(1f)) {
                            Text(
                                text = L10n.tr("update.source_settings", lang),
                                color = rgbColor(theme.text),
                                fontSize = 13.5.sp,
                            )
                            Text(
                                text = if (state.hasUpdateToken) {
                                    "${state.updateRepo} · ${L10n.tr("update.token_saved_badge", lang)}"
                                } else {
                                    state.updateRepo
                                },
                                color = rgbColor(theme.textDim),
                                fontSize = 11.5.sp,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                        }
                        RettyIcons.ChevronRight(tint = rgbColor(theme.textFaint), size = 14.dp)
                    }
                    if (showUpdateConfig) {
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(start = 14.dp, end = 14.dp, bottom = 12.dp),
                            verticalArrangement = Arrangement.spacedBy(8.dp),
                        ) {
                            OutlinedTextField(
                                value = repoDraft,
                                onValueChange = { repoDraft = it },
                                label = { Text(L10n.tr("update.repo_label", lang), fontSize = 12.sp) },
                                placeholder = { Text("qiudaomao/retty-mobile") },
                                singleLine = true,
                                modifier = Modifier.fillMaxWidth(),
                            )
                            OutlinedTextField(
                                value = tokenDraft,
                                onValueChange = { tokenDraft = it },
                                label = {
                                    Text(
                                        if (state.hasUpdateToken) {
                                            L10n.tr("update.token_saved_placeholder", lang)
                                        } else {
                                            L10n.tr("update.token_optional", lang)
                                        },
                                        fontSize = 12.sp,
                                    )
                                },
                                visualTransformation = PasswordVisualTransformation(),
                                singleLine = true,
                                modifier = Modifier.fillMaxWidth(),
                            )
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                horizontalArrangement = Arrangement.spacedBy(8.dp, Alignment.End),
                            ) {
                                if (state.hasUpdateToken) {
                                    TextButton(onClick = {
                                        viewModel.saveUpdateConfig(repoDraft, null, clearToken = true)
                                        tokenDraft = ""
                                    }) {
                                        Text(L10n.tr("shortcuts.clear", lang), color = rgbColor(theme.error))
                                    }
                                }
                                Button(onClick = {
                                    viewModel.saveUpdateConfig(repoDraft, tokenDraft.takeIf { it.isNotBlank() })
                                    tokenDraft = ""
                                    showUpdateConfig = false
                                }) {
                                    Text(L10n.tr("common.save", lang))
                                }
                            }
                        }
                    }
                }
                SettingsDivider(theme)
                }

                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clickable { viewModel.openRecentUpdates() }
                        .padding(horizontal = 14.dp, vertical = 11.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Column(modifier = Modifier.weight(1f)) {
                        Text(
                            text = L10n.tr("update.recent_updates", lang),
                            color = rgbColor(theme.text),
                            fontSize = 14.sp,
                        )
                        Text(
                            text = L10n.tr("update.recent_updates_sub", lang),
                            color = rgbColor(theme.textDim),
                            fontSize = 11.5.sp,
                        )
                    }
                    RettyIcons.ChevronRight(tint = rgbColor(theme.textFaint), size = 14.dp)
                }
                SettingsDivider(theme)

                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(horizontal = 14.dp, vertical = 11.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(
                        text = L10n.tr("settings.terminal_engine", lang),
                        color = rgbColor(theme.text),
                        fontSize = 14.sp,
                        modifier = Modifier.weight(1f),
                    )
                    Text("libghostty-vt + russh", color = rgbColor(theme.textDim), fontSize = 13.sp)
                }
            }

            Spacer(Modifier.height(22.dp))
        }
    }
}

@Composable
private fun SettingsGroup(
    title: String,
    theme: ThemePalette,
    content: @Composable ColumnScope.() -> Unit,
) {
    val cardBg = if (theme.dark) rgbColor(theme.sidebarHover).copy(alpha = 0.72f) else Color.White.copy(alpha = 0.90f)
    val rim = if (theme.dark) Color.White.copy(alpha = 0.08f) else Color.Black.copy(alpha = 0.06f)
    Column(verticalArrangement = Arrangement.spacedBy(5.dp)) {
        Text(
            text = title.uppercase(),
            color = rgbColor(theme.textFaint),
            fontSize = 11.sp,
            fontWeight = FontWeight.SemiBold,
            modifier = Modifier.padding(start = 6.dp),
        )
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(14.dp))
                .background(cardBg)
                .border(0.75.dp, rim, RoundedCornerShape(14.dp)),
            content = content,
        )
    }
}

@Composable
private fun SettingsDivider(theme: ThemePalette) {
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .padding(start = 14.dp)
            .height(0.5.dp)
            .background(if (theme.dark) Color.White.copy(alpha = 0.07f) else Color.Black.copy(alpha = 0.07f)),
    )
}

@Composable
private fun SettingsToggleRow(
    title: String,
    subtitle: String,
    checked: Boolean,
    theme: ThemePalette,
    onCheckedChange: (Boolean) -> Unit,
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clickable { onCheckedChange(!checked) }
            .padding(horizontal = 14.dp, vertical = 9.dp),
        verticalAlignment = Alignment.CenterVertically,
    ) {
        Column(modifier = Modifier.weight(1f)) {
            Text(text = title, color = rgbColor(theme.text), fontSize = 14.sp)
            Text(text = subtitle, color = rgbColor(theme.textDim), fontSize = 11.5.sp)
        }
        Spacer(Modifier.width(10.dp))
        Switch(checked = checked, onCheckedChange = onCheckedChange)
    }
}

@Composable
private fun SegmentedOptionRow(
    options: List<Pair<String, String>>,
    selectedId: String,
    theme: ThemePalette,
    onSelect: (String) -> Unit,
    modifier: Modifier = Modifier,
) {
    val trackBg = if (theme.dark) rgbColor(theme.paneBg).copy(alpha = 0.7f) else rgbColor(theme.sidebarBg)
    val pillBg = if (theme.dark) rgbColor(theme.sidebarActive) else Color.White
    Row(
        modifier = modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(10.dp))
            .background(trackBg)
            .padding(3.dp),
        horizontalArrangement = Arrangement.spacedBy(3.dp),
    ) {
        options.forEach { (id, label) ->
            val selected = id == selectedId
            Box(
                modifier = Modifier
                    .weight(1f)
                    .clip(RoundedCornerShape(8.dp))
                    .background(if (selected) pillBg else Color.Transparent)
                    .clickable { onSelect(id) }
                    .padding(vertical = 7.dp),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    text = label,
                    color = if (selected) rgbColor(theme.text) else rgbColor(theme.textDim),
                    fontSize = 12.5.sp,
                    fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Normal,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        }
    }
}

@Composable
private fun ThemePreviewCard(
    palette: ThemePalette,
    selected: Boolean,
    accent: Color,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    Column(
        modifier = modifier
            .clip(RoundedCornerShape(10.dp))
            .background(rgbColor(palette.paneBg))
            .border(
                width = if (selected) 1.75.dp else 0.75.dp,
                color = if (selected) accent else rgbColor(palette.border),
                shape = RoundedCornerShape(10.dp),
            )
            .clickable(onClick = onClick)
            .padding(9.dp),
        verticalArrangement = Arrangement.spacedBy(5.dp),
    ) {
        Row(
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.spacedBy(4.dp),
        ) {
            Box(Modifier.size(6.dp).clip(CircleShape).background(rgbColor(palette.error)))
            Box(Modifier.size(6.dp).clip(CircleShape).background(rgbColor(palette.blocked)))
            Box(Modifier.size(6.dp).clip(CircleShape).background(rgbColor(palette.online)))
            Spacer(Modifier.weight(1f))
            if (selected) {
                Box(Modifier.size(7.dp).clip(CircleShape).background(accent))
            }
        }
        // Mini terminal preview lines
        Row(horizontalArrangement = Arrangement.spacedBy(4.dp), verticalAlignment = Alignment.CenterVertically) {
            Box(Modifier.width(12.dp).height(3.dp).clip(CircleShape).background(rgbColor(palette.accent)))
            Box(Modifier.width(34.dp).height(3.dp).clip(CircleShape).background(rgbColor(palette.termFg).copy(alpha = 0.75f)))
        }
        Box(Modifier.width(44.dp).height(3.dp).clip(CircleShape).background(rgbColor(palette.textDim).copy(alpha = 0.55f)))
        Spacer(Modifier.height(1.dp))
        Text(
            text = palette.name,
            color = rgbColor(palette.text),
            fontSize = 11.5.sp,
            fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
    }
}

private object AppIconPreviewCache {
    private val cache = java.util.concurrent.ConcurrentHashMap<String, androidx.compose.ui.graphics.ImageBitmap>()

    fun get(context: Context, assetPath: String): androidx.compose.ui.graphics.ImageBitmap? {
        cache[assetPath]?.let { return it }
        val loaded = runCatching {
            context.assets.open(assetPath).use { android.graphics.BitmapFactory.decodeStream(it) }?.asImageBitmap()
        }.getOrNull()
        if (loaded != null) {
            cache[assetPath] = loaded
        }
        return loaded
    }
}

@Composable
private fun AppIconPreviewCard(
    option: AppIconOption,
    selected: Boolean,
    theme: ThemePalette,
    lang: AppLanguage,
    onClick: () -> Unit,
    modifier: Modifier = Modifier,
) {
    val context = LocalContext.current
    val bmp = remember(option.previewAssetPath) {
        AppIconPreviewCache.get(context, option.previewAssetPath)
    }
    val accent = rgbColor(theme.accent)
    Column(
        modifier = modifier
            .clip(RoundedCornerShape(10.dp))
            .background(rgbColor(theme.paneBg))
            .border(
                width = if (selected) 1.75.dp else 0.75.dp,
                color = if (selected) accent else rgbColor(theme.border),
                shape = RoundedCornerShape(10.dp),
            )
            .clickable(onClick = onClick)
            .padding(vertical = 10.dp, horizontal = 6.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(7.dp),
    ) {
        Box(contentAlignment = Alignment.TopEnd) {
            if (bmp != null) {
                Image(
                    bitmap = bmp,
                    contentDescription = option.label(lang),
                    contentScale = ContentScale.Crop,
                    modifier = Modifier
                        .size(52.dp)
                        .clip(RoundedCornerShape(12.dp))
                        .border(0.5.dp, rgbColor(theme.border), RoundedCornerShape(12.dp)),
                )
            } else {
                Box(
                    modifier = Modifier
                        .size(52.dp)
                        .clip(RoundedCornerShape(12.dp))
                        .background(rgbColor(theme.sidebarHover)),
                )
            }
            if (selected) {
                Box(
                    modifier = Modifier
                        .padding(2.dp)
                        .size(10.dp)
                        .clip(CircleShape)
                        .background(accent)
                        .border(1.5.dp, rgbColor(theme.paneBg), CircleShape),
                )
            }
        }
        Text(
            text = option.label(lang),
            color = rgbColor(theme.text),
            fontSize = 11.5.sp,
            fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
        )
    }
}

@Composable
fun RenameDialog(
    target: RenameTarget,
    lang: AppLanguage,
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
        is RenameTarget.Session -> L10n.tr("session.rename", lang)
        is RenameTarget.Window -> L10n.tr("rename.tab", lang)
        is RenameTarget.Block -> L10n.tr("rename.pane", lang)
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
            Button(onClick = { onSubmit(text) }) { Text(L10n.tr("common.save", lang)) }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) { Text(L10n.tr("common.cancel", lang)) }
        },
    )
}

@Composable
fun ImagePreviewDialog(
    preview: ImagePreviewState,
    lang: AppLanguage,
    viewModel: RettyViewModel,
) {
    val context = LocalContext.current
    var scale by remember(preview.requestId) { mutableFloatStateOf(1f) }
    var offset by remember(preview.requestId) { mutableStateOf(Offset.Zero) }
    var showChrome by remember(preview.requestId) { mutableStateOf(true) }
    var copied by remember(preview.requestId) { mutableStateOf(false) }

    LaunchedEffect(copied) {
        if (copied) {
            delay(1500)
            copied = false
        }
    }

    Dialog(
        onDismissRequest = { viewModel.closeImagePreview() },
        properties = DialogProperties(
            usePlatformDefaultWidth = false,
            decorFitsSystemWindows = false,
        ),
    ) {
        Box(
            modifier = Modifier
                .fillMaxSize()
                .background(Color.Black.copy(alpha = 0.94f)),
        ) {
            // Main stage: loading / zoomable image / error
            Box(
                modifier = Modifier
                    .fillMaxSize()
                    .pointerInput(preview.requestId, preview.bitmap != null) {
                        if (preview.bitmap != null) {
                            detectTapGestures(
                                onTap = { showChrome = !showChrome },
                                onDoubleTap = {
                                    if (scale > 1.05f) {
                                        scale = 1f
                                        offset = Offset.Zero
                                    } else {
                                        scale = 2.5f
                                    }
                                },
                            )
                        }
                    }
                    .pointerInput(preview.requestId, preview.bitmap != null) {
                        if (preview.bitmap != null) {
                            detectTransformGestures { _, pan, zoom, _ ->
                                val nextScale = (scale * zoom).coerceIn(1f, 8f)
                                scale = nextScale
                                offset = if (nextScale <= 1.02f) {
                                    Offset.Zero
                                } else {
                                    offset + pan
                                }
                            }
                        }
                    },
                contentAlignment = Alignment.Center,
            ) {
                when {
                    preview.isLoading -> {
                        Column(
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.spacedBy(12.dp),
                            modifier = Modifier.padding(horizontal = 28.dp),
                        ) {
                            CircularProgressIndicator(
                                color = Color.White,
                                strokeWidth = 2.5.dp,
                                modifier = Modifier.size(34.dp),
                            )
                            Text(
                                text = L10n.tr("preview.loading", lang),
                                color = Color.White.copy(alpha = 0.88f),
                                fontSize = 14.sp,
                                fontWeight = FontWeight.Medium,
                            )
                            if (preview.subtitle.isNotBlank()) {
                                Text(
                                    text = preview.subtitle,
                                    color = Color.White.copy(alpha = 0.52f),
                                    fontSize = 11.5.sp,
                                    fontFamily = FontFamily.Monospace,
                                    maxLines = 2,
                                    overflow = TextOverflow.Ellipsis,
                                    textAlign = TextAlign.Center,
                                )
                            }
                        }
                    }

                    preview.bitmap != null -> {
                        val imageBitmap = remember(preview.bitmap) { preview.bitmap.asImageBitmap() }
                        Image(
                            bitmap = imageBitmap,
                            contentDescription = preview.title,
                            contentScale = ContentScale.Fit,
                            modifier = Modifier
                                .fillMaxSize()
                                .graphicsLayer(
                                    scaleX = scale,
                                    scaleY = scale,
                                    translationX = offset.x,
                                    translationY = offset.y,
                                ),
                        )
                    }

                    else -> {
                        Column(
                            horizontalAlignment = Alignment.CenterHorizontally,
                            verticalArrangement = Arrangement.spacedBy(10.dp),
                            modifier = Modifier.padding(horizontal = 32.dp),
                        ) {
                            Text(
                                text = L10n.tr("preview.failed", lang),
                                color = Color.White,
                                fontSize = 16.sp,
                                fontWeight = FontWeight.SemiBold,
                            )
                            if (!preview.errorMessage.isNullOrBlank()) {
                                Text(
                                    text = preview.errorMessage,
                                    color = Color.White.copy(alpha = 0.72f),
                                    fontSize = 13.sp,
                                    textAlign = TextAlign.Center,
                                )
                            }
                            if (preview.subtitle.isNotBlank()) {
                                Text(
                                    text = preview.subtitle,
                                    color = Color.White.copy(alpha = 0.45f),
                                    fontSize = 11.sp,
                                    fontFamily = FontFamily.Monospace,
                                    maxLines = 3,
                                    overflow = TextOverflow.Ellipsis,
                                    textAlign = TextAlign.Center,
                                )
                            }
                            Spacer(Modifier.height(4.dp))
                            Box(
                                modifier = Modifier
                                    .clip(CircleShape)
                                    .background(Color.White.copy(alpha = 0.18f))
                                    .clickable { viewModel.retryImagePreview() }
                                    .padding(horizontal = 20.dp, vertical = 10.dp),
                            ) {
                                Text(
                                    text = L10n.tr("preview.retry", lang),
                                    color = Color.White,
                                    fontSize = 14.sp,
                                    fontWeight = FontWeight.SemiBold,
                                )
                            }
                        }
                    }
                }
            }

            // Top & bottom translucent chrome overlays
            if (showChrome) {
                // Top bar
                Row(
                    modifier = Modifier
                        .align(Alignment.TopCenter)
                        .fillMaxWidth()
                        .background(
                            Brush.verticalGradient(
                                listOf(Color.Black.copy(alpha = 0.78f), Color.Transparent)
                            )
                        )
                        .statusBarsPadding()
                        .padding(horizontal = 16.dp, vertical = 12.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Column(modifier = Modifier.weight(1f)) {
                        Text(
                            text = preview.title,
                            color = Color.White,
                            fontSize = 15.sp,
                            fontWeight = FontWeight.SemiBold,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                        )
                        val meta = buildString {
                            preview.bitmap?.let { b ->
                                append("${b.width} × ${b.height}")
                            }
                            preview.rawBytes?.size?.takeIf { it > 0 }?.let { sz ->
                                if (isNotEmpty()) append(" · ")
                                append(Formatter.formatShortFileSize(context, sz.toLong()))
                            }
                            if (preview.subtitle.isNotBlank() && preview.subtitle != preview.title) {
                                if (isNotEmpty()) append(" · ")
                                append(preview.subtitle)
                            }
                        }
                        if (meta.isNotBlank()) {
                            Text(
                                text = meta,
                                color = Color.White.copy(alpha = 0.7f),
                                fontSize = 11.5.sp,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                        }
                    }
                    Spacer(Modifier.width(10.dp))
                    Box(
                        modifier = Modifier
                            .size(34.dp)
                            .clip(CircleShape)
                            .background(Color.White.copy(alpha = 0.16f))
                            .clickable { viewModel.closeImagePreview() },
                        contentAlignment = Alignment.Center,
                    ) {
                        RettyIcons.Close(tint = Color.White, size = 14.dp)
                    }
                }

                // Bottom action bar
                Row(
                    modifier = Modifier
                        .align(Alignment.BottomCenter)
                        .fillMaxWidth()
                        .background(
                            Brush.verticalGradient(
                                listOf(Color.Transparent, Color.Black.copy(alpha = 0.8f))
                            )
                        )
                        .navigationBarsPadding()
                        .padding(horizontal = 16.dp, vertical = 14.dp),
                    horizontalArrangement = Arrangement.spacedBy(12.dp, Alignment.CenterHorizontally),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    if (preview.bitmap != null) {
                        PreviewActionPill(
                            label = L10n.tr("preview.save", lang),
                            onClick = { viewModel.savePreviewImageToGallery() },
                        )
                    }
                    val target = preview.copyableTarget
                    if (!target.isNullOrBlank()) {
                        PreviewActionPill(
                            label = if (copied) L10n.tr("preview.copied", lang) else L10n.tr("preview.copy_path", lang),
                            onClick = {
                                val cm = context.getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager
                                cm?.setPrimaryClip(ClipData.newPlainText("Image", target))
                                copied = true
                            },
                        )
                    }
                    val extUrl = preview.externalUrl
                    if (!extUrl.isNullOrBlank()) {
                        PreviewActionPill(
                            label = L10n.tr("preview.open_browser", lang),
                            onClick = {
                                runCatching {
                                    context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(extUrl)))
                                }
                            },
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun PreviewActionPill(
    label: String,
    onClick: () -> Unit,
) {
    Box(
        modifier = Modifier
            .clip(CircleShape)
            .background(Color.White.copy(alpha = 0.17f))
            .clickable(onClick = onClick)
            .padding(horizontal = 16.dp, vertical = 9.dp),
        contentAlignment = Alignment.Center,
    ) {
        Text(
            text = label,
            color = Color.White,
            fontSize = 13.5.sp,
            fontWeight = FontWeight.Medium,
        )
    }
}

@Composable
fun UpdateAvailableDialog(
    state: UiState,
    viewModel: RettyViewModel,
    onDismiss: () -> Unit,
) {
    val lang = state.appLanguage
    val theme = state.theme
    val context = LocalContext.current

    val update = when (val st = state.updateStatus) {
        is UpdateStatus.Available -> st.update
        is UpdateStatus.Downloading -> st.update
        is UpdateStatus.Verifying -> st.update
        is UpdateStatus.ReadyToInstall -> st.update
        is UpdateStatus.NeedsInstallPermission -> st.update
        else -> null
    } ?: return

    AlertDialog(
        onDismissRequest = {
            if (state.updateStatus !is UpdateStatus.Downloading && state.updateStatus !is UpdateStatus.Verifying) {
                onDismiss()
            }
        },
        title = {
            Column(verticalArrangement = Arrangement.spacedBy(2.dp)) {
                Text(L10n.tr("update.new_version_title", lang), fontWeight = FontWeight.SemiBold)
                val sizeStr = if (update.assetSize > 0L) {
                    " · ${Formatter.formatShortFileSize(context, update.assetSize)}"
                } else {
                    ""
                }
                Text(
                    text = "v${state.appVersion} → v${update.version}$sizeStr",
                    color = rgbColor(theme.accent),
                    fontSize = 13.sp,
                    fontWeight = FontWeight.Medium,
                )
            }
        },
        text = {
            Column(
                modifier = Modifier.fillMaxWidth(),
                verticalArrangement = Arrangement.spacedBy(10.dp),
            ) {
                val localizedNotes = remember(update.notes, lang.resolvedCode) {
                    ApkUpdater.selectLocalizedReleaseNotes(
                        update.notes,
                        isZh = lang.resolvedCode == "zh-Hans",
                    )
                }
                if (localizedNotes.isNotBlank()) {
                    Box(
                        modifier = Modifier
                            .fillMaxWidth()
                            .heightIn(max = 220.dp)
                            .clip(RoundedCornerShape(10.dp))
                            .background(rgbColor(theme.paneBg))
                            .verticalScroll(rememberScrollState())
                            .padding(10.dp),
                    ) {
                        AgentMarkdownView(
                            markdown = localizedNotes,
                            theme = theme,
                            lang = lang,
                            compact = true,
                            onCopy = { clip ->
                                val cm = context.getSystemService(android.content.Context.CLIPBOARD_SERVICE) as? android.content.ClipboardManager
                                cm?.setPrimaryClip(android.content.ClipData.newPlainText("Retty", clip))
                            },
                        )
                    }
                }

                when (val st = state.updateStatus) {
                    is UpdateStatus.Downloading -> {
                        val dl = Formatter.formatShortFileSize(context, st.downloadedBytes)
                        val tot = if (st.totalBytes > 0) Formatter.formatShortFileSize(context, st.totalBytes) else "?"
                        Text(
                            text = "${L10n.tr("update.downloading", lang)} $dl / $tot",
                            color = rgbColor(theme.textDim),
                            fontSize = 12.5.sp,
                        )
                        if (st.totalBytes > 0L) {
                            LinearProgressIndicator(
                                progress = { (st.downloadedBytes.toFloat() / st.totalBytes.toFloat()).coerceIn(0f, 1f) },
                                modifier = Modifier.fillMaxWidth().height(5.dp).clip(CircleShape),
                            )
                        } else {
                            LinearProgressIndicator(
                                modifier = Modifier.fillMaxWidth().height(5.dp).clip(CircleShape),
                            )
                        }
                    }
                    is UpdateStatus.Verifying -> {
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(8.dp),
                        ) {
                            CircularProgressIndicator(modifier = Modifier.size(16.dp), strokeWidth = 2.dp)
                            Text(
                                text = L10n.tr("update.verifying", lang),
                                color = rgbColor(theme.textDim),
                                fontSize = 12.5.sp,
                            )
                        }
                    }
                    is UpdateStatus.NeedsInstallPermission -> {
                        Text(
                            text = L10n.tr("update.grant_permission_hint", lang),
                            color = rgbColor(theme.accent),
                            fontSize = 12.5.sp,
                        )
                    }
                    else -> Unit
                }
            }
        },
        confirmButton = {
            when (val st = state.updateStatus) {
                is UpdateStatus.Downloading, is UpdateStatus.Verifying -> {
                    TextButton(onClick = { viewModel.cancelUpdateDownload() }) {
                        Text(L10n.tr("common.cancel", lang))
                    }
                }
                is UpdateStatus.ReadyToInstall -> {
                    Button(onClick = { viewModel.installDownloadedApk(st.update, st.apkFile) }) {
                        Text(L10n.tr("update.install_now", lang))
                    }
                }
                is UpdateStatus.NeedsInstallPermission -> {
                    Button(onClick = { viewModel.installDownloadedApk(st.update, st.apkFile) }) {
                        Text(L10n.tr("update.grant_permission", lang))
                    }
                }
                else -> {
                    Button(onClick = { viewModel.downloadAndInstallUpdate(update) }) {
                        Text(L10n.tr("update.download_install", lang))
                    }
                }
            }
        },
        dismissButton = {
            if (state.updateStatus !is UpdateStatus.Downloading && state.updateStatus !is UpdateStatus.Verifying) {
                Row(horizontalArrangement = Arrangement.spacedBy(4.dp)) {
                    TextButton(onClick = { viewModel.skipUpdateVersion(update.version) }) {
                        Text(L10n.tr("update.skip_version", lang), color = rgbColor(theme.textDim))
                    }
                    TextButton(onClick = onDismiss) {
                        Text(L10n.tr("update.later", lang))
                    }
                }
            }
        },
    )
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun RecentUpdatesSheet(
    state: UiState,
    viewModel: RettyViewModel,
    onDismiss: () -> Unit,
) {
    val theme = state.theme
    val lang = state.appLanguage
    val isZh = lang.resolvedCode == "zh-Hans"
    val context = LocalContext.current

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        containerColor = rgbColor(theme.sidebarBg),
        contentColor = rgbColor(theme.text),
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .heightIn(max = 580.dp)
                .padding(horizontal = 16.dp)
                .padding(bottom = 22.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp),
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.SpaceBetween,
            ) {
                Row(
                    verticalAlignment = Alignment.CenterVertically,
                    horizontalArrangement = Arrangement.spacedBy(8.dp),
                ) {
                    Text(
                        text = L10n.tr("update.recent_updates", lang),
                        color = rgbColor(theme.text),
                        fontSize = 17.sp,
                        fontWeight = FontWeight.SemiBold,
                    )
                    Text(
                        text = "v${state.appVersion}",
                        color = rgbColor(theme.textDim),
                        fontSize = 11.5.sp,
                        modifier = Modifier
                            .clip(CircleShape)
                            .background(rgbColor(theme.sidebarHover))
                            .padding(horizontal = 8.dp, vertical = 2.dp),
                    )
                }
                TextButton(
                    onClick = { viewModel.refreshRecentUpdates() },
                    enabled = !state.recentUpdatesLoading,
                ) {
                    Text(
                        text = if (state.recentUpdatesLoading) "…" else L10n.tr("common.refresh", lang),
                        fontSize = 13.sp,
                    )
                }
            }

            if (state.recentUpdatesLoading && state.recentUpdates.isEmpty()) {
                Box(
                    modifier = Modifier.fillMaxWidth().padding(vertical = 32.dp),
                    contentAlignment = Alignment.Center,
                ) {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(10.dp),
                    ) {
                        CircularProgressIndicator(modifier = Modifier.size(18.dp), strokeWidth = 2.dp)
                        Text(
                            text = L10n.tr("update.loading_releases", lang),
                            color = rgbColor(theme.textDim),
                            fontSize = 13.sp,
                        )
                    }
                }
            } else if (state.recentUpdatesError != null && state.recentUpdates.isEmpty()) {
                Text(
                    text = state.recentUpdatesError,
                    color = rgbColor(theme.error),
                    fontSize = 13.sp,
                    modifier = Modifier.padding(vertical = 12.dp),
                )
            } else {
                Column(
                    modifier = Modifier
                        .fillMaxWidth()
                        .verticalScroll(rememberScrollState()),
                    verticalArrangement = Arrangement.spacedBy(10.dp),
                ) {
                    state.recentUpdates.forEachIndexed { idx, entry ->
                        val isCurrent = entry.version == state.appVersion
                        val isNewer = ApkUpdater.isNewerVersion(state.appVersion, entry.version)
                        val localized = remember(entry.notes, isZh) {
                            ApkUpdater.selectLocalizedReleaseNotes(entry.notes, isZh = isZh)
                        }
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(12.dp))
                                .background(rgbColor(theme.paneBg))
                                .border(
                                    width = 1.dp,
                                    color = if (isCurrent) rgbColor(theme.accent) else rgbColor(theme.borderSubtle),
                                    shape = RoundedCornerShape(12.dp),
                                )
                                .padding(12.dp),
                            verticalArrangement = Arrangement.spacedBy(6.dp),
                        ) {
                            Row(
                                modifier = Modifier.fillMaxWidth(),
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.SpaceBetween,
                            ) {
                                Row(
                                    verticalAlignment = Alignment.CenterVertically,
                                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                                ) {
                                    Text(
                                        text = entry.tagName,
                                        color = rgbColor(theme.text),
                                        fontSize = 14.sp,
                                        fontWeight = FontWeight.SemiBold,
                                    )
                                    if (isCurrent) {
                                        Text(
                                            text = L10n.tr("update.badge_current", lang),
                                            color = rgbColor(theme.accent),
                                            fontSize = 10.5.sp,
                                            fontWeight = FontWeight.Medium,
                                            modifier = Modifier
                                                .clip(CircleShape)
                                                .background(rgbColor(theme.accent).copy(alpha = 0.16f))
                                                .padding(horizontal = 7.dp, vertical = 1.dp),
                                        )
                                    } else if (idx == 0 && isNewer) {
                                        Text(
                                            text = L10n.tr("update.badge_latest", lang),
                                            color = rgbColor(theme.online),
                                            fontSize = 10.5.sp,
                                            fontWeight = FontWeight.Medium,
                                            modifier = Modifier
                                                .clip(CircleShape)
                                                .background(rgbColor(theme.online).copy(alpha = 0.16f))
                                                .padding(horizontal = 7.dp, vertical = 1.dp),
                                        )
                                    }
                                    if (entry.publishedAt.isNotBlank()) {
                                        Text(
                                            text = entry.publishedAt,
                                            color = rgbColor(theme.textFaint),
                                            fontSize = 11.sp,
                                        )
                                    }
                                }
                                if (entry.htmlUrl.isNotBlank()) {
                                    Text(
                                        text = "GitHub ↗",
                                        color = rgbColor(theme.accent),
                                        fontSize = 11.5.sp,
                                        modifier = Modifier
                                            .clip(RoundedCornerShape(6.dp))
                                            .clickable {
                                                runCatching {
                                                    context.startActivity(
                                                        android.content.Intent(
                                                            android.content.Intent.ACTION_VIEW,
                                                            android.net.Uri.parse(entry.htmlUrl),
                                                        ),
                                                    )
                                                }
                                            }
                                            .padding(horizontal = 6.dp, vertical = 2.dp),
                                    )
                                }
                            }
                            if (localized.isNotBlank()) {
                                AgentMarkdownView(
                                    markdown = localized,
                                    theme = theme,
                                    lang = lang,
                                    compact = true,
                                    onCopy = { clip ->
                                        val cm = context.getSystemService(android.content.Context.CLIPBOARD_SERVICE) as? android.content.ClipboardManager
                                        cm?.setPrimaryClip(android.content.ClipData.newPlainText("Retty", clip))
                                    },
                                )
                            }
                        }
                    }
                }
            }
        }
    }
}

private data class ServerInstallStatusDto(
    val taskId: Long,
    val hostId: String,
    val running: Boolean,
    val succeeded: Boolean?,
    val exitCode: Int?,
    val log: String,
) {
    companion object {
        fun fromJson(obj: JSONObject): ServerInstallStatusDto = ServerInstallStatusDto(
            taskId = obj.optLong("task_id", 0L),
            hostId = obj.optString("host_id", ""),
            running = obj.optBoolean("running", false),
            succeeded = if (obj.isNull("succeeded")) null else obj.optBoolean("succeeded"),
            exitCode = if (obj.isNull("exit_code")) null else obj.optInt("exit_code"),
            log = obj.optString("log", ""),
        )
    }
}

@Composable
fun ServerInstallGuideDialog(
    host: HostState,
    state: UiState,
    viewModel: RettyViewModel,
    onDismiss: () -> Unit,
) {
    val theme = state.theme
    val isZh = state.appLanguage.resolvedCode == "zh-Hans"
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val isHerdr = host.backend.lowercase().contains("herdr")
    val serverName = if (isHerdr) "herdr-core" else "Rex Server"
    val effectiveUrl = host.activeUrl ?: host.url
    val canSshInstall = effectiveUrl.lowercase().startsWith("ssh://")
    val hostNowOnline = state.workspace.hosts.firstOrNull { it.id == host.id }?.status == "online"
    val guideUrl = if (isHerdr) "https://herdr.dev/" else "https://www.superlogical.com/rex/docs/installation"
    val unixCmd = if (isHerdr) {
        "curl -fsSL https://releases.herdr.dev/core/install.sh | sh"
    } else {
        "curl -fsSL https://pkgs.superlogical.com/rex/install.sh | sh && rex server install"
    }
    val winCmd = if (isHerdr) {
        "irm https://releases.herdr.dev/core/install.ps1 | iex"
    } else {
        "winget source add --name rex --arg https://pkgs.superlogical.com/rex/winget --type Microsoft.Rest --explicit; winget install Superlogical.RexServer --source rex --installer-type msi; rex server install"
    }
    var copiedKey by remember { mutableStateOf<String?>(null) }
    var installTaskId by remember { mutableStateOf<Long?>(null) }
    var installStatus by remember { mutableStateOf<ServerInstallStatusDto?>(null) }
    var installStartError by remember { mutableStateOf<String?>(null) }

    val isRunning = installStatus?.running == true
    val isSucceeded = installStatus?.succeeded == true

    suspend fun pollInstallStatusOnce(taskId: Long): ServerInstallStatusDto? {
        return withContext(Dispatchers.IO) {
            runCatching {
                val payload = JSONObject()
                    .put("type", "get_server_install_status")
                    .put("task_id", taskId)
                    .toString()
                val outer = JSONObject(RettyNativeBridge.nativeDispatch(payload))
                if (!outer.optBoolean("ok", false)) return@runCatching null
                val innerStr = outer.optString("value", "")
                if (innerStr.isBlank()) return@runCatching null
                ServerInstallStatusDto.fromJson(JSONObject(innerStr))
            }.getOrNull()
        }
    }

    fun startSshInstall() {
        installStartError = null
        scope.launch {
            val started = withContext(Dispatchers.IO) {
                runCatching {
                    val payload = JSONObject()
                        .put("type", "start_server_install")
                        .put("host_id", host.id)
                        .toString()
                    val outer = JSONObject(RettyNativeBridge.nativeDispatch(payload))
                    if (!outer.optBoolean("ok", false)) {
                        error(outer.optString("error", "Failed to start SSH installer"))
                    }
                    outer.optString("value", "").toLongOrNull()
                        ?: error("Invalid install task id")
                }
            }
            started.onSuccess { tid ->
                installTaskId = tid
                pollInstallStatusOnce(tid)?.let { installStatus = it }
            }.onFailure { err ->
                installStartError = err.message ?: "Failed to start SSH installer"
            }
        }
    }

    fun cancelSshInstall() {
        val tid = installTaskId ?: return
        scope.launch {
            withContext(Dispatchers.IO) {
                runCatching {
                    val payload = JSONObject()
                        .put("type", "cancel_server_install")
                        .put("task_id", tid)
                        .toString()
                    RettyNativeBridge.nativeDispatch(payload)
                }
            }
            pollInstallStatusOnce(tid)?.let { installStatus = it }
        }
    }

    LaunchedEffect(installTaskId) {
        val tid = installTaskId ?: return@LaunchedEffect
        while (true) {
            val st = pollInstallStatusOnce(tid)
            if (st != null) {
                installStatus = st
                if (!st.running) break
            }
            delay(200L)
        }
    }

    DisposableEffect(Unit) {
        onDispose {
            val tid = installTaskId
            if (tid != null && installStatus?.running == true) {
                runCatching {
                    val payload = JSONObject()
                        .put("type", "cancel_server_install")
                        .put("task_id", tid)
                        .toString()
                    RettyNativeBridge.nativeDispatch(payload)
                }
            }
        }
    }

    Dialog(onDismissRequest = { if (!isRunning) onDismiss() }) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(16.dp))
                .background(rgbColor(theme.paneBg))
                .border(1.dp, rgbColor(theme.border), RoundedCornerShape(16.dp))
                .verticalScroll(rememberScrollState())
                .padding(18.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp),
        ) {
            Text(
                text = if (isHerdr) {
                    if (isZh) "目标主机未安装 herdr-core" else "herdr-core Is Not Installed"
                } else {
                    if (isZh) "目标主机未安装 Rex Server" else "Rex Server Is Not Installed"
                },
                color = rgbColor(theme.text),
                fontSize = 16.sp,
                fontWeight = FontWeight.SemiBold,
            )

            Text(
                text = effectiveUrl,
                color = rgbColor(theme.textDim),
                fontSize = 11.5.sp,
                fontFamily = FontFamily.Monospace,
            )

            Text(
                text = if (isZh) {
                    "已通过 SSH 连接至 ${host.label}，但未在该主机上找到 $serverName。你可以直接通过 SSH 一键安装，或参考官网指南手动安装后重新连接。"
                } else {
                    "SSH connected to ${host.label}, but $serverName was not found on this host. Install it directly over SSH below, or follow the official guide and reconnect."
                },
                color = rgbColor(theme.textDim),
                fontSize = 13.sp,
                lineHeight = 18.sp,
            )

            if (!installStartError.isNullOrBlank()) {
                Text(
                    text = installStartError!!,
                    color = rgbColor(theme.error),
                    fontSize = 12.sp,
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(8.dp))
                        .background(rgbColor(theme.error).copy(alpha = 0.12f))
                        .padding(10.dp),
                )
            }

            if (installStatus != null) {
                ServerInstallTerminalLogBox(
                    status = installStatus!!,
                    hostNowOnline = hostNowOnline,
                    copied = copiedKey == "log",
                    isZh = isZh,
                    theme = theme,
                    onCopy = {
                        val cm = context.getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager
                        cm?.setPrimaryClip(ClipData.newPlainText("Install Log", installStatus?.log.orEmpty()))
                        copiedKey = "log"
                    },
                )
            } else {
                ServerInstallCommandBox(
                    title = "Linux / macOS",
                    command = unixCmd,
                    copied = copiedKey == "unix",
                    isZh = isZh,
                    theme = theme,
                    onCopy = {
                        val cm = context.getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager
                        cm?.setPrimaryClip(ClipData.newPlainText("Install Command", unixCmd))
                        copiedKey = "unix"
                    },
                )

                ServerInstallCommandBox(
                    title = "Windows (PowerShell)",
                    command = winCmd,
                    copied = copiedKey == "win",
                    isZh = isZh,
                    theme = theme,
                    onCopy = {
                        val cm = context.getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager
                        cm?.setPrimaryClip(ClipData.newPlainText("Install Command", winCmd))
                        copiedKey = "win"
                    },
                )
            }

            if (canSshInstall) {
                if (isRunning) {
                    Button(
                        onClick = { cancelSshInstall() },
                        colors = ButtonDefaults.buttonColors(
                            containerColor = rgbColor(theme.error),
                            contentColor = Color.White,
                        ),
                        shape = RoundedCornerShape(10.dp),
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        Text(
                            text = if (isZh) "取消安装" else "Cancel Install",
                            fontSize = 13.5.sp,
                            fontWeight = FontWeight.SemiBold,
                        )
                    }
                } else if (isSucceeded) {
                    Button(
                        onClick = { onDismiss() },
                        colors = ButtonDefaults.buttonColors(
                            containerColor = rgbColor(theme.online),
                            contentColor = Color.White,
                        ),
                        shape = RoundedCornerShape(10.dp),
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        Text(
                            text = if (isZh) "完成" else "Done",
                            fontSize = 13.5.sp,
                            fontWeight = FontWeight.SemiBold,
                        )
                    }
                } else {
                    Button(
                        onClick = { startSshInstall() },
                        colors = ButtonDefaults.buttonColors(
                            containerColor = rgbColor(theme.accent),
                            contentColor = Color.White,
                        ),
                        shape = RoundedCornerShape(10.dp),
                        modifier = Modifier.fillMaxWidth(),
                    ) {
                        Text(
                            text = if (installStatus == null) {
                                if (isZh) "通过 SSH 一键安装" else "Install over SSH"
                            } else {
                                if (isZh) "重试 SSH 安装" else "Retry Install over SSH"
                            },
                            fontSize = 13.5.sp,
                            fontWeight = FontWeight.SemiBold,
                        )
                    }
                }
            }

            OutlinedButton(
                onClick = {
                    runCatching {
                        context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(guideUrl)))
                    }
                },
                shape = RoundedCornerShape(10.dp),
                modifier = Modifier.fillMaxWidth(),
            ) {
                Text(
                    text = if (isZh) "打开官网安装指南 ↗" else "Open Official Install Guide ↗",
                    color = rgbColor(theme.accent),
                    fontSize = 13.sp,
                    fontWeight = FontWeight.Medium,
                )
            }

            Row(
                modifier = Modifier.fillMaxWidth(),
                horizontalArrangement = Arrangement.spacedBy(8.dp),
            ) {
                OutlinedButton(
                    onClick = {
                        viewModel.reconnectHost(host.id)
                        onDismiss()
                    },
                    enabled = !isRunning,
                    shape = RoundedCornerShape(10.dp),
                    modifier = Modifier.weight(1f),
                ) {
                    Text(
                        text = if (isZh) "重新连接" else "Reconnect",
                        color = rgbColor(theme.text),
                        fontSize = 13.sp,
                    )
                }
                TextButton(
                    onClick = {
                        if (isRunning) cancelSshInstall()
                        onDismiss()
                    },
                    modifier = Modifier.weight(1f),
                ) {
                    Text(
                        text = if (isZh) "关闭" else "Close",
                        color = rgbColor(theme.textDim),
                        fontSize = 13.sp,
                    )
                }
            }
        }
    }
}

@Composable
private fun ServerInstallTerminalLogBox(
    status: ServerInstallStatusDto,
    hostNowOnline: Boolean,
    copied: Boolean,
    isZh: Boolean,
    theme: ThemePalette,
    onCopy: () -> Unit,
) {
    val logScrollState = rememberScrollState()
    LaunchedEffect(status.log.length) {
        logScrollState.scrollTo(logScrollState.maxValue)
    }

    val statusColor = when {
        status.running -> rgbColor(theme.blocked)
        status.succeeded == true -> rgbColor(theme.online)
        else -> rgbColor(theme.error)
    }
    val statusLabel = when {
        status.running -> if (isZh) "正在通过 SSH 安装…" else "Installing over SSH…"
        status.succeeded == true -> if (hostNowOnline) {
            if (isZh) "安装成功并已连接 ✓" else "Installed & Connected ✓"
        } else {
            if (isZh) "安装完成 · 正在重连…" else "Installed · Reconnecting…"
        }
        status.exitCode != null -> if (isZh) {
            "安装失败（退出码 ${status.exitCode}）"
        } else {
            "Install failed (exit ${status.exitCode})"
        }
        else -> if (isZh) "安装已中止" else "Install stopped"
    }

    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(10.dp))
            .background(Color(0xFF0F1116))
            .border(1.dp, Color(0xFF2B303B), RoundedCornerShape(10.dp)),
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .background(Color(0xFF171A21))
                .padding(horizontal = 10.dp, vertical = 8.dp),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.SpaceBetween,
        ) {
            Row(
                verticalAlignment = Alignment.CenterVertically,
                horizontalArrangement = Arrangement.spacedBy(8.dp),
                modifier = Modifier.weight(1f),
            ) {
                Box(
                    modifier = Modifier
                        .size(8.dp)
                        .clip(CircleShape)
                        .background(statusColor),
                )
                Text(
                    text = statusLabel,
                    color = statusColor,
                    fontSize = 11.5.sp,
                    fontWeight = FontWeight.SemiBold,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
            }
            Text(
                text = if (copied) (if (isZh) "已复制 ✓" else "Copied ✓") else (if (isZh) "复制日志" else "Copy Log"),
                color = if (copied) rgbColor(theme.online) else Color(0xFFC8CDD6),
                fontSize = 11.sp,
                fontWeight = FontWeight.Medium,
                modifier = Modifier
                    .clip(RoundedCornerShape(6.dp))
                    .background(Color(0xFF252A34))
                    .clickable(onClick = onCopy)
                    .padding(horizontal = 8.dp, vertical = 3.dp),
            )
        }
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .height(200.dp)
                .verticalScroll(logScrollState)
                .padding(10.dp),
        ) {
            Text(
                text = status.log.ifEmpty { " " },
                color = Color(0xFFD7DCE4),
                fontSize = 11.sp,
                lineHeight = 16.sp,
                fontFamily = FontFamily.Monospace,
            )
        }
    }
}

@Composable
private fun ServerInstallCommandBox(
    title: String,
    command: String,
    copied: Boolean,
    isZh: Boolean,
    theme: ThemePalette,
    onCopy: () -> Unit,
) {
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(10.dp))
            .background(rgbColor(theme.sidebarBg))
            .border(1.dp, rgbColor(theme.borderSubtle), RoundedCornerShape(10.dp))
            .padding(10.dp),
        verticalArrangement = Arrangement.spacedBy(6.dp),
    ) {
        Row(
            modifier = Modifier.fillMaxWidth(),
            verticalAlignment = Alignment.CenterVertically,
            horizontalArrangement = Arrangement.SpaceBetween,
        ) {
            Text(
                text = title,
                color = rgbColor(theme.textDim),
                fontSize = 11.5.sp,
                fontWeight = FontWeight.SemiBold,
            )
            Text(
                text = if (copied) (if (isZh) "已复制 ✓" else "Copied ✓") else (if (isZh) "复制" else "Copy"),
                color = rgbColor(if (copied) theme.online else theme.accent),
                fontSize = 11.5.sp,
                fontWeight = FontWeight.Medium,
                modifier = Modifier
                    .clip(RoundedCornerShape(6.dp))
                    .background(rgbColor(theme.sidebarHover))
                    .clickable(onClick = onCopy)
                    .padding(horizontal = 8.dp, vertical = 3.dp),
            )
        }
        Text(
            text = command,
            color = rgbColor(theme.text),
            fontSize = 11.5.sp,
            lineHeight = 16.sp,
            fontFamily = FontFamily.Monospace,
        )
    }
}
