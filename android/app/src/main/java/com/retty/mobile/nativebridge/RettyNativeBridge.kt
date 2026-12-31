package com.retty.mobile.nativebridge

import android.graphics.Bitmap
import android.graphics.BitmapFactory
import android.util.Base64
import com.retty.mobile.model.AgentConversationSnapshot
import com.retty.mobile.model.AgentSessionCandidate
import com.retty.mobile.model.AgentUsageSummary
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.channels.BufferOverflow
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.asSharedFlow
import kotlinx.coroutines.withContext
import org.json.JSONObject

data class TerminalDirtyEvent(
    val hostId: String,
    val blockId: String,
)

enum class DetectedLinkKind(val raw: String) {
    URL("url"),
    IMAGE_URL("image_url"),
    IMAGE_PATH("image_path");

    companion object {
        fun fromRaw(raw: String?): DetectedLinkKind? = entries.firstOrNull { it.raw == raw }
    }
}

data class DetectedTerminalLink(
    val kind: DetectedLinkKind,
    val target: String,
    val startCol: Int,
    val endCol: Int,
)

data class RemoteImageResult(
    val bytes: ByteArray,
    val resolvedPath: String,
    val filename: String,
)

object RettyNativeBridge {
    init {
        System.loadLibrary("retty_mobile_ffi")
    }

    private val _workspaceChanges = MutableSharedFlow<Unit>(
        replay = 0,
        extraBufferCapacity = 4,
        onBufferOverflow = BufferOverflow.DROP_OLDEST,
    )
    val workspaceChanges: SharedFlow<Unit> = _workspaceChanges.asSharedFlow()

    private val _terminalDirty = MutableSharedFlow<TerminalDirtyEvent>(
        replay = 0,
        extraBufferCapacity = 64,
        onBufferOverflow = BufferOverflow.DROP_OLDEST,
    )
    val terminalDirty: SharedFlow<TerminalDirtyEvent> = _terminalDirty.asSharedFlow()

    @JvmStatic
    fun onWorkspaceChanged() {
        _workspaceChanges.tryEmit(Unit)
    }

    @JvmStatic
    fun onTerminalDirty(hostId: String, blockId: String) {
        _terminalDirty.tryEmit(TerminalDirtyEvent(hostId, blockId))
    }

    external fun nativeSetDeviceLabel(label: String)
    external fun nativeInit(dataDir: String, systemDark: Boolean)
    external fun nativeGetWorkspaceJson(): String
    external fun nativeDispatch(cmdJson: String): String
    external fun nativeSetHostPrivateKey(hostId: String, privateKeyPem: String?, passphrase: String?)

    external fun nativeEnsureTerminal(hostId: String, sessionId: String, blockId: String)
    external fun nativeDropTerminal(hostId: String, blockId: String)
    external fun nativeReadTerminalFrame(hostId: String, blockId: String, lastGen: Long): ByteArray?
    external fun nativeGetKittyImage(hostId: String, blockId: String, imageId: Int, generation: Long): ByteArray?

    external fun nativeSendText(hostId: String, sessionId: String, blockId: String, text: String)
    external fun nativeSendKey(
        hostId: String,
        sessionId: String,
        blockId: String,
        keyName: String,
        mods: Int,
        utf8: String,
    )
    external fun nativeSendPaste(hostId: String, sessionId: String, blockId: String, text: String)
    external fun nativeAttachFile(hostId: String, sessionId: String, blockId: String, name: String, data: ByteArray)
    external fun nativeAttachFileSync(hostId: String, sessionId: String, blockId: String, name: String, data: ByteArray): String
    external fun nativeResizeTerminal(
        hostId: String,
        sessionId: String,
        blockId: String,
        cols: Int,
        rows: Int,
        cellW: Int,
        cellH: Int,
        takeOver: Boolean,
    )
    external fun nativeScrollTerminal(
        hostId: String,
        sessionId: String,
        blockId: String,
        col: Int,
        row: Int,
        deltaLines: Int,
    )
    external fun nativeScrollBottom(hostId: String, blockId: String)

    external fun nativeSelectionBegin(hostId: String, blockId: String, col: Int, row: Int, granularity: Int)
    external fun nativeSelectionUpdate(hostId: String, blockId: String, col: Int, row: Int)
    external fun nativeSelectionClear(hostId: String, blockId: String)
    external fun nativeSelectionText(hostId: String, blockId: String): String?

    external fun nativeSearchSet(hostId: String, blockId: String, query: String)
    external fun nativeSearchStep(hostId: String, blockId: String, next: Boolean)
    external fun nativeHyperlinkAt(hostId: String, blockId: String, col: Int, row: Int): String?

    fun setHostMetricsEnabled(enabled: Boolean) {
        runCatching {
            val payload = JSONObject()
                .put("type", "set_host_metrics_enabled")
                .put("enabled", enabled)
                .toString()
            nativeDispatch(payload)
        }
    }

    fun detectLinkAt(hostId: String, blockId: String, col: Int, row: Int): DetectedTerminalLink? {
        if (hostId.isBlank() || blockId.isBlank()) return null
        return runCatching {
            val payload = JSONObject()
                .put("type", "detect_link_at")
                .put("host_id", hostId)
                .put("block_id", blockId)
                .put("col", col)
                .put("row", row)
                .toString()
            val outer = JSONObject(nativeDispatch(payload))
            if (!outer.optBoolean("ok", false)) return null
            val valueStr = outer.optString("value", "")
            if (valueStr.isBlank()) return null
            val inner = JSONObject(valueStr)
            val kind = DetectedLinkKind.fromRaw(inner.optString("kind", "")) ?: return null
            val target = inner.optString("target", "")
            if (target.isBlank()) return null
            DetectedTerminalLink(
                kind = kind,
                target = target,
                startCol = inner.optInt("start_col", col),
                endCol = inner.optInt("end_col", col),
            )
        }.getOrNull()
    }

    fun fetchRemoteImage(hostId: String, blockId: String, rawPath: String): Result<RemoteImageResult> {
        return runCatching {
            val payload = JSONObject()
                .put("type", "fetch_remote_image")
                .put("host_id", hostId)
                .put("block_id", blockId)
                .put("raw_path", rawPath)
                .toString()
            val outer = JSONObject(nativeDispatch(payload))
            if (!outer.optBoolean("ok", false)) {
                error(outer.optString("error", "Failed to load remote image"))
            }
            val valueStr = outer.optString("value", "")
            if (valueStr.isBlank()) error("Empty image payload")
            val inner = JSONObject(valueStr)
            val b64 = inner.optString("base64", "")
            if (b64.isBlank()) error("Missing image data")
            val bytes = Base64.decode(b64, Base64.DEFAULT)
            val resolvedPath = inner.optString("resolved_path", rawPath)
            val filename = inner.optString("filename", "").ifBlank {
                resolvedPath.substringAfterLast('/').substringAfterLast('\\').ifBlank { "image.png" }
            }
            RemoteImageResult(bytes = bytes, resolvedPath = resolvedPath, filename = filename)
        }
    }

    private suspend fun dispatchIo(payload: JSONObject): String = withContext(Dispatchers.IO) {
        val raw = nativeDispatch(payload.toString())
        val outer = JSONObject(raw)
        if (!outer.optBoolean("ok", false)) {
            error(outer.optString("error", "Unknown error"))
        }
        outer.optString("value", "")
    }

    suspend fun listAgentSessions(
        hostId: String,
        blockId: String?,
        agentHint: String?,
    ): Result<List<AgentSessionCandidate>> = runCatching {
        val payload = JSONObject()
            .put("type", "agent_chat_list_sessions")
            .put("host_id", hostId)
        if (!blockId.isNullOrBlank()) payload.put("block_id", blockId)
        if (!agentHint.isNullOrBlank()) payload.put("agent_hint", agentHint)
        val valStr = dispatchIo(payload)
        if (valStr.isBlank()) return@runCatching emptyList()
        val arr = JSONObject(valStr).optJSONArray("sessions") ?: return@runCatching emptyList()
        (0 until arr.length()).mapNotNull { i ->
            arr.optJSONObject(i)?.let { AgentSessionCandidate.fromJson(it) }
        }
    }

    suspend fun listAgentFiles(
        hostId: String,
        blockId: String,
    ): Result<List<String>> = runCatching {
        val payload = JSONObject()
            .put("type", "agent_chat_list_files")
            .put("host_id", hostId)
            .put("block_id", blockId)
        val valStr = dispatchIo(payload)
        if (valStr.isBlank()) return@runCatching emptyList()
        val arr = JSONObject(valStr).optJSONArray("files") ?: return@runCatching emptyList()
        (0 until arr.length()).mapNotNull { i ->
            arr.optString(i).takeIf { it.isNotBlank() }
        }
    }

    suspend fun fetchAgentChatSnapshotIfChanged(
        hostId: String,
        blockId: String,
        sessionId: String? = null,
        sessionPath: String? = null,
        agentKind: String? = null,
        forceReload: Boolean = false,
        knownRev: Long? = null,
        loadEarlier: Boolean = false,
        userSelected: Boolean = false,
    ): Result<AgentConversationSnapshot?> = runCatching {
        val payload = JSONObject()
            .put("type", "agent_chat_snapshot")
            .put("host_id", hostId)
            .put("block_id", blockId)
            .put("force_reload", forceReload)
        if (!sessionId.isNullOrBlank()) payload.put("session_id", sessionId)
        if (!sessionPath.isNullOrBlank()) payload.put("session_path", sessionPath)
        if (!agentKind.isNullOrBlank()) payload.put("agent_kind", agentKind)
        if (loadEarlier) payload.put("load_earlier", true)
        if (userSelected) payload.put("user_selected", true)
        if (!forceReload && !loadEarlier && knownRev != null) payload.put("known_rev", knownRev)
        val valStr = dispatchIo(payload)
        if (valStr.isBlank()) error("Empty conversation response")
        if (valStr.startsWith("{\"unchanged\":true")) return@runCatching null
        AgentConversationSnapshot.fromJsonString(valStr)
    }

    suspend fun fetchAgentChatSnapshot(
        hostId: String,
        blockId: String,
        sessionId: String? = null,
        sessionPath: String? = null,
        agentKind: String? = null,
        forceReload: Boolean = false,
    ): Result<AgentConversationSnapshot> = fetchAgentChatSnapshotIfChanged(
        hostId = hostId,
        blockId = blockId,
        sessionId = sessionId,
        sessionPath = sessionPath,
        agentKind = agentKind,
        forceReload = forceReload,
        knownRev = null,
    ).mapCatching { it ?: error("Unexpected unchanged conversation response") }

    suspend fun attachFileAndWait(
        hostId: String,
        sessionId: String,
        blockId: String,
        name: String,
        data: ByteArray,
    ): Result<Unit> = runCatching {
        if (data.isEmpty()) return@runCatching
        val err = withContext(Dispatchers.IO) {
            nativeAttachFileSync(hostId, sessionId, blockId, name, data)
        }
        if (err.isNotBlank()) {
            error(err)
        }
    }

    suspend fun sendAgentChatPrompt(
        hostId: String,
        sessionId: String,
        blockId: String,
        text: String,
        submitKey: String? = null,
    ): Result<Unit> = runCatching {
        val payload = JSONObject()
            .put("type", "agent_chat_send_prompt")
            .put("host_id", hostId)
            .put("session_id", sessionId)
            .put("block_id", blockId)
            .put("text", text)
        if (!submitKey.isNullOrBlank()) {
            payload.put("submit_key", submitKey)
        }
        dispatchIo(payload)
        Unit
    }

    suspend fun interruptAgentChat(
        hostId: String,
        sessionId: String,
        blockId: String,
    ): Result<Unit> = runCatching {
        dispatchIo(
            JSONObject()
                .put("type", "agent_chat_interrupt")
                .put("host_id", hostId)
                .put("session_id", sessionId)
                .put("block_id", blockId),
        )
        Unit
    }

    suspend fun sendAgentQuickInput(
        hostId: String,
        sessionId: String,
        blockId: String,
        sequence: String,
    ): Result<Unit> = runCatching {
        dispatchIo(
            JSONObject()
                .put("type", "agent_chat_quick_input")
                .put("host_id", hostId)
                .put("session_id", sessionId)
                .put("block_id", blockId)
                .put("sequence", sequence),
        )
        Unit
    }

    suspend fun probeAgentChatUsage(
        hostId: String,
        sessionId: String,
        blockId: String,
        agentKind: String? = null,
        activeModel: String? = null,
        manual: Boolean = true,
    ): Result<AgentUsageSummary?> = runCatching {
        val payload = JSONObject()
            .put("type", "agent_chat_probe_usage")
            .put("host_id", hostId)
            .put("session_id", sessionId)
            .put("block_id", blockId)
            .put("manual", manual)
        if (!agentKind.isNullOrBlank()) payload.put("agent_kind", agentKind)
        if (!activeModel.isNullOrBlank()) payload.put("active_model", activeModel)
        val valStr = dispatchIo(payload).trim()
        if (valStr.isBlank() || valStr == "null") return@runCatching null
        AgentUsageSummary.fromJson(JSONObject(valStr))
    }

    suspend fun fetchAgentModels(
        hostId: String,
        sessionId: String,
        blockId: String,
        agentKind: String? = null,
        forceRefresh: Boolean = false,
    ): Result<com.retty.mobile.model.AgentModelCatalog> = runCatching {
        val payload = JSONObject()
            .put("type", "agent_chat_list_models")
            .put("host_id", hostId)
            .put("session_id", sessionId)
            .put("block_id", blockId)
            .put("force_refresh", forceRefresh)
        if (!agentKind.isNullOrBlank()) payload.put("agent_kind", agentKind)
        val valStr = dispatchIo(payload).trim()
        if (valStr.isBlank()) error("Empty model catalog response")
        com.retty.mobile.model.AgentModelCatalog.fromJsonString(valStr)
    }

    suspend fun switchAgentModel(
        hostId: String,
        sessionId: String,
        blockId: String,
        agentKind: String? = null,
        modelId: String? = null,
        modelLabel: String? = null,
        effort: String? = null,
    ): Result<Unit> = runCatching {
        val payload = JSONObject()
            .put("type", "agent_chat_switch_model")
            .put("host_id", hostId)
            .put("session_id", sessionId)
            .put("block_id", blockId)
        if (!agentKind.isNullOrBlank()) payload.put("agent_kind", agentKind)
        if (!modelId.isNullOrBlank()) payload.put("model_id", modelId)
        if (!modelLabel.isNullOrBlank()) payload.put("model_label", modelLabel)
        if (!effort.isNullOrBlank()) payload.put("effort", effort)
        dispatchIo(payload)
        Unit
    }

    suspend fun fetchAgentThumbnail(
        hostId: String,
        blockId: String,
        rawPath: String,
        maxDim: Int = 260,
    ): Bitmap? = withContext(Dispatchers.IO) {
        runCatching {
            val payload = JSONObject()
                .put("type", "agent_chat_fetch_thumb")
                .put("host_id", hostId)
                .put("block_id", blockId)
                .put("raw_path", rawPath)
                .put("max_dim", maxDim)
            val valStr = dispatchIo(payload)
            if (valStr.isBlank()) return@runCatching null
            val b64 = JSONObject(valStr).optString("base64", "")
            if (b64.isBlank()) return@runCatching null
            val bytes = Base64.decode(b64, Base64.DEFAULT)
            BitmapFactory.decodeByteArray(bytes, 0, bytes.size)
        }.getOrNull()
    }
}
