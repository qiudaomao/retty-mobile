package com.retty.mobile.nativebridge

import java.nio.ByteBuffer
import java.nio.ByteOrder

object CellFlags {
    const val BOLD = 1 shl 0
    const val ITALIC = 1 shl 1
    const val UNDERLINE = 1 shl 2
    const val STRIKETHROUGH = 1 shl 3
    const val INVERSE = 1 shl 4
    const val DIM = 1 shl 5
    const val INVISIBLE = 1 shl 6
    const val WIDE = 1 shl 7
    const val SPACER_TAIL = 1 shl 8
    const val FG_CUSTOM = 1 shl 9
    const val BG_CUSTOM = 1 shl 10
}

data class SearchMatch(
    val startCol: Int,
    val startRow: Int,
    val endCol: Int,
    val endRow: Int,
    val isSelected: Boolean,
)

data class KittyPlacement(
    val imageId: Int,
    val generation: Long,
    val layer: Int,
    val z: Int,
    val viewportCol: Int,
    val viewportRow: Int,
    val cellOffsetX: Int,
    val cellOffsetY: Int,
    val pixelWidth: Int,
    val pixelHeight: Int,
    val srcX: Int,
    val srcY: Int,
    val srcW: Int,
    val srcH: Int,
)

class TerminalFrame(
    val frameGen: Long,
    val cols: Int,
    val rows: Int,
    val cursorX: Int,
    val cursorY: Int,
    val statusCode: Int,
    val cursorVisible: Boolean,
    val cursorStyle: Int,
    val viewportActive: Boolean,
    val isAltScreen: Boolean,
    val mouseTracking: Boolean,
    val hasSelection: Boolean,
    val scrollbackRows: Int,
    val viewportOffset: Int,
    val defaultFg: Int,
    val defaultBg: Int,
    val cursorRgb: Int,
    val selStartCol: Int,
    val selStartRow: Int,
    val selEndCol: Int,
    val selEndRow: Int,
    val searchTotal: Int,
    val searchSelected: Int,
    val cellOffsets: IntArray,
    val cellLens: IntArray,
    val cellFlags: IntArray,
    val cellFg: IntArray,
    val cellBg: IntArray,
    val utf8: ByteArray,
    val searchMatches: List<SearchMatch>,
    val images: List<KittyPlacement>,
) {
    fun cellText(idx: Int): String {
        val len = cellLens[idx]
        if (len <= 0) return ""
        val off = cellOffsets[idx]
        if (off < 0 || off + len > utf8.size) return ""
        return String(utf8, off, len, Charsets.UTF_8)
    }

    fun isCellSelected(col: Int, row: Int): Boolean {
        if (!hasSelection) return false
        var sr = selStartRow
        var sc = selStartCol
        var er = selEndRow
        var ec = selEndCol
        if (sr > er || (sr == er && sc > ec)) {
            val tr = sr; sr = er; er = tr
            val tc = sc; sc = ec; ec = tc
        }
        if (row < sr || row > er) return false
        if (row == sr && col < sc) return false
        if (row == er && col > ec) return false
        return true
    }

    companion object {
        private const val MAGIC = 0x5254_5631 // "RTV1"

        fun decode(bytes: ByteArray): TerminalFrame? {
            if (bytes.size < 76) return null
            val buf = ByteBuffer.wrap(bytes).order(ByteOrder.LITTLE_ENDIAN)
            if (buf.int != MAGIC) return null

            val frameGen = buf.long
            val cols = buf.short.toInt() and 0xFFFF
            val rows = buf.short.toInt() and 0xFFFF
            val cursorX = buf.short.toInt() and 0xFFFF
            val cursorY = buf.short.toInt() and 0xFFFF

            val statusCode = buf.get().toInt() and 0xFF
            val cursorVisible = (buf.get().toInt() and 0xFF) != 0
            val cursorStyle = buf.get().toInt() and 0xFF
            val flagsByte = buf.get().toInt() and 0xFF
            val viewportActive = (flagsByte and (1 shl 0)) != 0
            val isAltScreen = (flagsByte and (1 shl 1)) != 0
            val mouseTracking = (flagsByte and (1 shl 2)) != 0
            val hasSelection = (flagsByte and (1 shl 3)) != 0

            val scrollbackRows = buf.int
            val viewportOffset = buf.int
            val defaultFg = buf.int
            val defaultBg = buf.int
            val cursorRgb = buf.int

            val selSc = buf.short.toInt() and 0xFFFF
            val selSr = buf.short.toInt() and 0xFFFF
            val selEc = buf.short.toInt() and 0xFFFF
            val selEr = buf.short.toInt() and 0xFFFF

            val searchTotal = buf.int
            val searchSelected = buf.int

            val cellCount = buf.int
            val utf8Len = buf.int
            val matchCount = buf.int
            val imageCount = buf.int

            val cellOffsets = IntArray(cellCount)
            val cellLens = IntArray(cellCount)
            val cellFlags = IntArray(cellCount)
            val cellFg = IntArray(cellCount)
            val cellBg = IntArray(cellCount)

            for (i in 0 until cellCount) {
                cellOffsets[i] = buf.int
                cellLens[i] = buf.short.toInt() and 0xFFFF
                cellFlags[i] = buf.short.toInt() and 0xFFFF
                cellFg[i] = buf.int
                cellBg[i] = buf.int
            }

            val utf8 = ByteArray(utf8Len)
            if (utf8Len > 0) {
                buf.get(utf8)
            }

            val matches = if (matchCount > 0) ArrayList<SearchMatch>(matchCount) else emptyList()
            if (matches is ArrayList) {
                for (i in 0 until matchCount) {
                    val sc = buf.short.toInt() and 0xFFFF
                    val sr = buf.short.toInt() and 0xFFFF
                    val ec = buf.short.toInt() and 0xFFFF
                    val er = buf.short.toInt() and 0xFFFF
                    val sel = (buf.short.toInt() and 0xFFFF) != 0
                    matches.add(SearchMatch(sc, sr, ec, er, sel))
                }
            }

            val images = if (imageCount > 0) ArrayList<KittyPlacement>(imageCount) else emptyList()
            if (images is ArrayList) {
                for (i in 0 until imageCount) {
                    images.add(
                        KittyPlacement(
                            imageId = buf.int,
                            generation = buf.long,
                            layer = buf.int,
                            z = buf.int,
                            viewportCol = buf.int,
                            viewportRow = buf.int,
                            cellOffsetX = buf.int,
                            cellOffsetY = buf.int,
                            pixelWidth = buf.int,
                            pixelHeight = buf.int,
                            srcX = buf.int,
                            srcY = buf.int,
                            srcW = buf.int,
                            srcH = buf.int,
                        )
                    )
                }
            }

            return TerminalFrame(
                frameGen = frameGen,
                cols = cols,
                rows = rows,
                cursorX = cursorX,
                cursorY = cursorY,
                statusCode = statusCode,
                cursorVisible = cursorVisible,
                cursorStyle = cursorStyle,
                viewportActive = viewportActive,
                isAltScreen = isAltScreen,
                mouseTracking = mouseTracking,
                hasSelection = hasSelection,
                scrollbackRows = scrollbackRows,
                viewportOffset = viewportOffset,
                defaultFg = defaultFg,
                defaultBg = defaultBg,
                cursorRgb = cursorRgb,
                selStartCol = selSc,
                selStartRow = selSr,
                selEndCol = selEc,
                selEndRow = selEr,
                searchTotal = searchTotal,
                searchSelected = searchSelected,
                cellOffsets = cellOffsets,
                cellLens = cellLens,
                cellFlags = cellFlags,
                cellFg = cellFg,
                cellBg = cellBg,
                utf8 = utf8,
                searchMatches = matches,
                images = images,
            )
        }
    }
}
