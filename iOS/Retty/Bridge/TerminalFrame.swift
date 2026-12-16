import Foundation

/// Exact `RettyCell.flags` bitmask matching `native/retty_vt.c` and Android `TerminalFrameDecoder.kt`.
enum CellFlags {
    static let bold: UInt16 = 1 << 0
    static let italic: UInt16 = 1 << 1
    static let underline: UInt16 = 1 << 2
    static let strikethrough: UInt16 = 1 << 3
    static let inverse: UInt16 = 1 << 4
    static let dim: UInt16 = 1 << 5
    static let invisible: UInt16 = 1 << 6
    static let wide: UInt16 = 1 << 7
    static let spacerTail: UInt16 = 1 << 8
    static let fgCustom: UInt16 = 1 << 9
    static let bgCustom: UInt16 = 1 << 10
}

struct SearchMatchRange {
    let startCol: Int
    let startRow: Int
    let endCol: Int
    let endRow: Int
    let isSelected: Bool
}

struct KittyPlacement {
    let imageId: UInt32
    let generation: UInt64
    let layer: Int
    let z: Int
    let viewportCol: Int
    let viewportRow: Int
    let cellOffsetX: Int
    let cellOffsetY: Int
    let pixelWidth: Int
    let pixelHeight: Int
    let srcX: Int
    let srcY: Int
    let srcW: Int
    let srcH: Int
}

/// Decoded flat binary `RTV1` frame matching `retty-mobile-ffi/src/frame_pack.rs` byte-for-byte.
final class TerminalFrame {
    let frameGen: UInt64
    let cols: Int
    let rows: Int
    let cursorX: Int
    let cursorY: Int
    let statusCode: Int
    let cursorVisible: Bool
    let cursorStyle: Int
    let viewportActive: Bool
    let isAltScreen: Bool
    let mouseTracking: Bool
    let hasSelection: Bool
    let scrollbackRows: Int
    let viewportOffset: Int
    let defaultFg: UInt32
    let defaultBg: UInt32
    let cursorRgb: UInt32
    let selStartCol: Int
    let selStartRow: Int
    let selEndCol: Int
    let selEndRow: Int
    let searchTotal: Int
    let searchSelected: Int

    let cellOffsets: [Int]
    let cellLens: [Int]
    let cellFlags: [UInt16]
    let cellFg: [UInt32]
    let cellBg: [UInt32]
    let utf8: Data
    let searchMatches: [SearchMatchRange]
    let images: [KittyPlacement]

    init(
        frameGen: UInt64,
        cols: Int,
        rows: Int,
        cursorX: Int,
        cursorY: Int,
        statusCode: Int,
        cursorVisible: Bool,
        cursorStyle: Int,
        viewportActive: Bool,
        isAltScreen: Bool,
        mouseTracking: Bool,
        hasSelection: Bool,
        scrollbackRows: Int,
        viewportOffset: Int,
        defaultFg: UInt32,
        defaultBg: UInt32,
        cursorRgb: UInt32,
        selStartCol: Int,
        selStartRow: Int,
        selEndCol: Int,
        selEndRow: Int,
        searchTotal: Int,
        searchSelected: Int,
        cellOffsets: [Int],
        cellLens: [Int],
        cellFlags: [UInt16],
        cellFg: [UInt32],
        cellBg: [UInt32],
        utf8: Data,
        searchMatches: [SearchMatchRange],
        images: [KittyPlacement]
    ) {
        self.frameGen = frameGen
        self.cols = cols
        self.rows = rows
        self.cursorX = cursorX
        self.cursorY = cursorY
        self.statusCode = statusCode
        self.cursorVisible = cursorVisible
        self.cursorStyle = cursorStyle
        self.viewportActive = viewportActive
        self.isAltScreen = isAltScreen
        self.mouseTracking = mouseTracking
        self.hasSelection = hasSelection
        self.scrollbackRows = scrollbackRows
        self.viewportOffset = viewportOffset
        self.defaultFg = defaultFg
        self.defaultBg = defaultBg
        self.cursorRgb = cursorRgb
        self.selStartCol = selStartCol
        self.selStartRow = selStartRow
        self.selEndCol = selEndCol
        self.selEndRow = selEndRow
        self.searchTotal = searchTotal
        self.searchSelected = searchSelected
        self.cellOffsets = cellOffsets
        self.cellLens = cellLens
        self.cellFlags = cellFlags
        self.cellFg = cellFg
        self.cellBg = cellBg
        self.utf8 = utf8
        self.searchMatches = searchMatches
        self.images = images
    }

    func cellText(_ idx: Int) -> String {
        let len = cellLens[idx]
        if len <= 0 { return "" }
        let off = cellOffsets[idx]
        if off < 0 || off + len > utf8.count { return "" }
        return String(decoding: utf8[off..<(off + len)], as: UTF8.self)
    }

    func cellAsciiByte(_ idx: Int) -> UInt8? {
        if cellLens[idx] != 1 { return nil }
        let off = cellOffsets[idx]
        if off < 0 || off >= utf8.count { return nil }
        return utf8[off]
    }

    func isCellSelected(col: Int, row: Int) -> Bool {
        guard hasSelection else { return false }
        var sr = selStartRow
        var sc = selStartCol
        var er = selEndRow
        var ec = selEndCol
        if sr > er || (sr == er && sc > ec) {
            swap(&sr, &er)
            swap(&sc, &ec)
        }
        if row < sr || row > er { return false }
        if row == sr && col < sc { return false }
        if row == er && col > ec { return false }
        return true
    }

    static func decode(_ data: Data) -> TerminalFrame? {
        guard data.count >= 76 else { return nil }
        return data.withUnsafeBytes { raw -> TerminalFrame? in
            guard let base = raw.baseAddress else { return nil }
            let total = raw.count
            var pos = 0

            func readU8() -> UInt8? {
                guard pos + 1 <= total else { return nil }
                let v = base.loadUnaligned(fromByteOffset: pos, as: UInt8.self)
                pos += 1
                return v
            }
            func readU16() -> UInt16? {
                guard pos + 2 <= total else { return nil }
                let v = UInt16(littleEndian: base.loadUnaligned(fromByteOffset: pos, as: UInt16.self))
                pos += 2
                return v
            }
            func readU32() -> UInt32? {
                guard pos + 4 <= total else { return nil }
                let v = UInt32(littleEndian: base.loadUnaligned(fromByteOffset: pos, as: UInt32.self))
                pos += 4
                return v
            }
            func readI32() -> Int32? {
                guard pos + 4 <= total else { return nil }
                let v = Int32(littleEndian: base.loadUnaligned(fromByteOffset: pos, as: Int32.self))
                pos += 4
                return v
            }
            func readU64() -> UInt64? {
                guard pos + 8 <= total else { return nil }
                let v = UInt64(littleEndian: base.loadUnaligned(fromByteOffset: pos, as: UInt64.self))
                pos += 8
                return v
            }

            // Header (76 bytes) matching frame_pack.rs
            guard let magic = readU32(), magic == 0x5254_5631 else { return nil }
            guard let frameGen = readU64(),
                  let cols = readU16(),
                  let rows = readU16(),
                  let cursorX = readU16(),
                  let cursorY = readU16(),
                  let statusCode = readU8(),
                  let cursorVisible = readU8(),
                  let cursorStyle = readU8(),
                  let flagsByte = readU8(),
                  let scrollbackRows = readU32(),
                  let viewportOffset = readU32(),
                  let defaultFg = readU32(),
                  let defaultBg = readU32(),
                  let cursorRgb = readU32(),
                  let selStartCol = readU16(),
                  let selStartRow = readU16(),
                  let selEndCol = readU16(),
                  let selEndRow = readU16(),
                  let searchTotal = readU32(),
                  let searchSelected = readI32(),
                  let cellCountU32 = readU32(),
                  let utf8LenU32 = readU32(),
                  let matchCountU32 = readU32(),
                  let imageCountU32 = readU32()
            else { return nil }

            let cellCount = Int(cellCountU32)
            let utf8Len = Int(utf8LenU32)
            let matchCount = Int(matchCountU32)
            let imageCount = Int(imageCountU32)

            // Cells (16 bytes each)
            var offsets = [Int](repeating: 0, count: cellCount)
            var lens = [Int](repeating: 0, count: cellCount)
            var flags = [UInt16](repeating: 0, count: cellCount)
            var fg = [UInt32](repeating: 0, count: cellCount)
            var bg = [UInt32](repeating: 0, count: cellCount)

            for i in 0..<cellCount {
                guard let o = readU32(),
                      let l = readU16(),
                      let fl = readU16(),
                      let fgc = readU32(),
                      let bgc = readU32()
                else { return nil }
                offsets[i] = Int(o)
                lens[i] = Int(l)
                flags[i] = fl
                fg[i] = fgc
                bg[i] = bgc
            }

            // UTF-8 pool
            guard pos + utf8Len <= total else { return nil }
            let utf8Data = Data(bytes: base.advanced(by: pos), count: utf8Len)
            pos += utf8Len

            // Search matches (10 bytes each)
            var matches: [SearchMatchRange] = []
            matches.reserveCapacity(matchCount)
            for _ in 0..<matchCount {
                guard let sc = readU16(),
                      let sr = readU16(),
                      let ec = readU16(),
                      let er = readU16(),
                      let sel = readU16()
                else { return nil }
                matches.append(
                    SearchMatchRange(
                        startCol: Int(sc),
                        startRow: Int(sr),
                        endCol: Int(ec),
                        endRow: Int(er),
                        isSelected: sel != 0
                    )
                )
            }

            // Kitty placements (60 bytes each)
            var images: [KittyPlacement] = []
            images.reserveCapacity(imageCount)
            for _ in 0..<imageCount {
                guard let imageId = readU32(),
                      let generation = readU64(),
                      let layer = readU32(),
                      let z = readI32(),
                      let vpCol = readI32(),
                      let vpRow = readI32(),
                      let offX = readU32(),
                      let offY = readU32(),
                      let pw = readU32(),
                      let ph = readU32(),
                      let srcX = readU32(),
                      let srcY = readU32(),
                      let srcW = readU32(),
                      let srcH = readU32()
                else { return nil }
                images.append(
                    KittyPlacement(
                        imageId: imageId,
                        generation: generation,
                        layer: Int(layer),
                        z: Int(z),
                        viewportCol: Int(vpCol),
                        viewportRow: Int(vpRow),
                        cellOffsetX: Int(offX),
                        cellOffsetY: Int(offY),
                        pixelWidth: Int(pw),
                        pixelHeight: Int(ph),
                        srcX: Int(srcX),
                        srcY: Int(srcY),
                        srcW: Int(srcW),
                        srcH: Int(srcH)
                    )
                )
            }

            return TerminalFrame(
                frameGen: frameGen,
                cols: Int(cols),
                rows: Int(rows),
                cursorX: Int(cursorX),
                cursorY: Int(cursorY),
                statusCode: Int(statusCode),
                cursorVisible: cursorVisible != 0,
                cursorStyle: Int(cursorStyle),
                viewportActive: (flagsByte & (1 << 0)) != 0,
                isAltScreen: (flagsByte & (1 << 1)) != 0,
                mouseTracking: (flagsByte & (1 << 2)) != 0,
                hasSelection: (flagsByte & (1 << 3)) != 0,
                scrollbackRows: Int(scrollbackRows),
                viewportOffset: Int(viewportOffset),
                defaultFg: defaultFg,
                defaultBg: defaultBg,
                cursorRgb: cursorRgb,
                selStartCol: Int(selStartCol),
                selStartRow: Int(selStartRow),
                selEndCol: Int(selEndCol),
                selEndRow: Int(selEndRow),
                searchTotal: Int(searchTotal),
                searchSelected: Int(searchSelected),
                cellOffsets: offsets,
                cellLens: lens,
                cellFlags: flags,
                cellFg: fg,
                cellBg: bg,
                utf8: utf8Data,
                searchMatches: matches,
                images: images
            )
        }
    }
}
