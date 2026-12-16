package com.retty.mobile.nativebridge

import kotlinx.coroutines.channels.BufferOverflow
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.SharedFlow
import kotlinx.coroutines.flow.asSharedFlow

data class TerminalDirtyEvent(
    val hostId: String,
    val blockId: String,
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
}
