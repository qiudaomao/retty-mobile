import Combine
import CoreGraphics
import CoreText
import SwiftUI
import UIKit

/// Hardware-backed native iOS terminal surface rendering `libghostty-vt` frames from `retty-core`.
/// Supports full CJK IME (`UITextInput`), hardware keyboard Kitty encoding, pixel-snapped coalesced
/// cell backgrounds (zero seams on dark TUIs), Kitty Graphics, scrollback inertia, selection, and pinch zoom.
final class RettyTerminalUIView: UIView, UITextInput, UIGestureRecognizerDelegate {
    var hostId: String = ""
    var sessionId: String = ""
    var blockId: String = ""
    var isActivePane: Bool = true {
        didSet {
            if oldValue != isActivePane {
                setNeedsDisplay()
            }
        }
    }
    /// True on iPad split workspaces where sibling panes are simultaneously visible and must
    /// resize their own PTYs whenever split dividers or the keyboard change their bounds.
    var resizeEvenWhenInactive: Bool = false
    var fitWidth: Bool = true {
        didSet {
            if oldValue != fitWidth {
                panX = 0
                scheduleResize(immediate: true)
                setNeedsDisplay()
            }
        }
    }
    var smoothScrolling: Bool = true {
        didSet {
            if !smoothScrolling {
                stopFling()
                visualScrollOffsetY = 0
                setNeedsDisplay()
            }
        }
    }
    var ctrlArmed: Bool = false { didSet { updateAccessoryModButtons() } }
    var altArmed: Bool = false { didSet { updateAccessoryModButtons() } }

    var onConsumeStickyMods: (() -> Void)?
    var onSelectionModeChanged: ((Bool) -> Void)?
    var onFontSizeChanged: ((Float) -> Void)?
    var onOpenUrl: ((URL) -> Void)?
    var onOpenTerminalLink: ((DetectedTerminalLink) -> Void)?
    var onOpenKittyImage: ((UIImage, String) -> Void)?
    var onFocusRequested: (() -> Void)?
    var onToggleCtrl: (() -> Void)?
    var onToggleAlt: (() -> Void)?
    var onClearTerminal: (() -> Void)?

    private var frameData: TerminalFrame?
    private var lastFrameGen: UInt64 = 0
    private var fontSizePt: CGFloat = 13
    private var cellWidth: CGFloat = 8
    private var cellHeight: CGFloat = 17
    private var ascentPt: CGFloat = 13
    private var baselineOffset: CGFloat = 13
    private var panX: CGFloat = 0
    private var selecting: Bool = false
    private var lastSentCols: UInt16 = 0
    private var lastSentRows: UInt16 = 0
    private var padH: CGFloat = 8
    private var padV: CGFloat = 6

    private var fontRegular: CTFont!
    private var fontBold: CTFont!
    private var fontItalic: CTFont!
    private var fontBoldItalic: CTFont!

    private var resizeWorkItem: DispatchWorkItem?
    private var scrollAccumPt: CGFloat = 0
    private var visualScrollOffsetY: CGFloat = 0
    private var lastScrollCol: UInt16 = 0
    private var lastScrollRow: UInt16 = 0
    private var flingVelocityPtPerSec: CGFloat = 0
    private var displayLink: CADisplayLink?
    private var lastLinkTimestamp: CFTimeInterval = 0

    private let kittyCache = NSCache<NSString, CGImage>()
    private var dirtyCancellable: AnyCancellable?
    private var fallbackTimer: Timer?
    private var panGesture: UIPanGestureRecognizer?

    /// Tracks whichever terminal view currently owns the software keyboard so swiping panes
    /// seamlessly transfers keyboard input to the newly visible pane.
    private static weak var activeKeyboardOwner: RettyTerminalUIView?

    // Accessory bar modifier buttons
    private weak var ctrlButton: UIButton?
    private weak var altButton: UIButton?

    // MARK: - UITextInput backing state for CJK IME + Hold-Spacebar Trackpad cursor
    var markedTextStyle: [NSAttributedString.Key: Any]?
    weak var inputDelegate: UITextInputDelegate?
    lazy var tokenizer: UITextInputTokenizer = UITextInputStringTokenizer(textInput: self)
    private var markedTextBuffer: String = ""
    private var floatingCursorActive: Bool = false
    private var floatingCursorLastPt: CGPoint = .zero
    private var floatingCursorAccumX: CGFloat = 0
    private var floatingCursorAccumY: CGFloat = 0
    private let trackpadHaptics = UISelectionFeedbackGenerator()

    private final class SimplePosition: UITextPosition {
        let offset: Int
        init(_ offset: Int) { self.offset = offset }
    }

    private final class SimpleRange: UITextRange {
        let s: SimplePosition
        let e: SimplePosition
        init(_ start: Int, _ end: Int) {
            self.s = SimplePosition(start)
            self.e = SimplePosition(end)
        }
        override var start: UITextPosition { s }
        override var end: UITextPosition { e }
        override var isEmpty: Bool { s.offset == e.offset }
    }

    private var docLength: Int {
        markedTextBuffer.isEmpty ? 2 : markedTextBuffer.count
    }

    var selectedTextRange: UITextRange? {
        get {
            let pos = markedTextBuffer.isEmpty ? 1 : markedTextBuffer.count
            return SimpleRange(pos, pos)
        }
        set {}
    }

    var markedTextRange: UITextRange? {
        markedTextBuffer.isEmpty ? nil : SimpleRange(0, markedTextBuffer.count)
    }

    var beginningOfDocument: UITextPosition { SimplePosition(0) }
    var endOfDocument: UITextPosition { SimplePosition(docLength) }

    // Disable autocorrect / smart punctuation for terminal input
    var autocapitalizationType: UITextAutocapitalizationType = .none
    var autocorrectionType: UITextAutocorrectionType = .no
    var spellCheckingType: UITextSpellCheckingType = .no
    var smartQuotesType: UITextSmartQuotesType = .no
    var smartDashesType: UITextSmartDashesType = .no
    var smartInsertDeleteType: UITextSmartInsertDeleteType = .no
    var keyboardType: UIKeyboardType = .default

    override var canBecomeFirstResponder: Bool { true }

    @discardableResult
    override func becomeFirstResponder() -> Bool {
        let ok = super.becomeFirstResponder()
        if ok {
            Self.activeKeyboardOwner = self
        }
        return ok
    }

    @discardableResult
    override func resignFirstResponder() -> Bool {
        let ok = super.resignFirstResponder()
        if ok && Self.activeKeyboardOwner === self {
            Self.activeKeyboardOwner = nil
        }
        return ok
    }

    private lazy var customAccessoryView: UIView = buildAccessoryBar()
    override var inputAccessoryView: UIView? { customAccessoryView }

    override init(frame: CGRect) {
        super.init(frame: frame)
        commonInit()
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        commonInit()
    }

    deinit {
        displayLink?.invalidate()
        fallbackTimer?.invalidate()
        dirtyCancellable?.cancel()
    }

    private func commonInit() {
        isOpaque = true
        contentMode = .redraw
        clipsToBounds = true
        kittyCache.countLimit = 16
        updateFontMetrics()
        setupGestures()

        dirtyCancellable = RettyBridge.shared.terminalDirty
            .receive(on: DispatchQueue.main)
            .sink { [weak self] ev in
                guard let self, ev.hostId == self.hostId, ev.blockId == self.blockId else { return }
                self.refreshFrame(force: false)
            }

        fallbackTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            self?.refreshFrame(force: false)
        }
    }

    private func setupGestures() {
        let doubleTap = UITapGestureRecognizer(target: self, action: #selector(handleDoubleTap(_:)))
        doubleTap.numberOfTapsRequired = 2
        addGestureRecognizer(doubleTap)

        let tap = UITapGestureRecognizer(target: self, action: #selector(handleTap(_:)))
        tap.require(toFail: doubleTap)
        addGestureRecognizer(tap)

        let pan = UIPanGestureRecognizer(target: self, action: #selector(handlePan(_:)))
        pan.delegate = self
        panGesture = pan
        addGestureRecognizer(pan)

        let longPress = UILongPressGestureRecognizer(target: self, action: #selector(handleLongPress(_:)))
        longPress.minimumPressDuration = 0.4
        addGestureRecognizer(longPress)

        let pinch = UIPinchGestureRecognizer(target: self, action: #selector(handlePinch(_:)))
        addGestureRecognizer(pinch)
    }

    // Strictly claim only vertical scroll (or horizontal pan when not at edge in PAN mode)
    // so horizontal swipes ALWAYS pass straight through to the outer TabView pane/tab pager.
    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        if gestureRecognizer === panGesture, let pan = panGesture {
            if selecting { return true }
            // Never steal left-edge swipes from UINavigationController's interactive pop gesture
            if pan.location(in: self).x < 28 { return false }
            let v = pan.velocity(in: self)
            if fitWidth {
                return abs(v.y) > abs(v.x) * 1.25 && abs(v.y) > 5
            } else {
                if abs(v.y) > abs(v.x) * 1.25 { return true }
                if abs(v.x) > abs(v.y) * 1.25, let f = frameData {
                    let maxPan = max(0, CGFloat(f.cols) * cellWidth - bounds.width + padH * 2)
                    if maxPan <= 1 { return false }
                    if v.x > 0 && panX <= 1 { return false }
                    if v.x < 0 && panX >= maxPan - 1 { return false }
                    return true
                }
                return false
            }
        }
        return true
    }

    func bind(hostId: String, sessionId: String, blockId: String, active: Bool) {
        let changed = self.hostId != hostId || self.blockId != blockId
        let becameActive = !self.isActivePane && active
        self.hostId = hostId
        self.sessionId = sessionId
        self.blockId = blockId
        self.isActivePane = active

        if changed {
            lastFrameGen = 0
            lastSentCols = 0
            lastSentRows = 0
            panX = 0
            selecting = false
            stopFling()
            RettyBridge.shared.ensureTerminal(hostId: hostId, sessionId: sessionId, blockId: blockId)
            refreshFrame(force: true)
            if active { scheduleResize(immediate: false) }
        } else if becameActive {
            scheduleResize(immediate: false)
            refreshFrame(force: true)
        }

        // If keyboard is already open on another pane, transfer focus seamlessly to the newly active pane
        if (becameActive || (changed && active)),
           let owner = Self.activeKeyboardOwner,
           owner !== self {
            DispatchQueue.main.async { [weak self] in
                guard let self, self.isActivePane, self.window != nil else { return }
                _ = self.becomeFirstResponder()
            }
        }
    }

    func setFontSizePt(_ pt: CGFloat) {
        let clamped = min(max(pt, 9), 28)
        guard abs(clamped - fontSizePt) >= 0.05 else { return }
        fontSizePt = clamped
        updateFontMetrics()
        scheduleResize(immediate: false)
        setNeedsDisplay()
    }

    private func updateFontMetrics() {
        let reg = UIFont(name: "JetBrainsMono-Regular", size: fontSizePt)
            ?? UIFont.monospacedSystemFont(ofSize: fontSizePt, weight: .regular)
        let bold = UIFont(name: "JetBrainsMono-Bold", size: fontSizePt)
            ?? UIFont.monospacedSystemFont(ofSize: fontSizePt, weight: .bold)
        let italic = UIFont(name: "JetBrainsMono-Italic", size: fontSizePt) ?? reg
        let boldItalic = UIFont(name: "JetBrainsMono-BoldItalic", size: fontSizePt) ?? bold

        fontRegular = reg as CTFont
        fontBold = bold as CTFont
        fontItalic = italic as CTFont
        fontBoldItalic = boldItalic as CTFont

        let scale = max(window?.screen.scale ?? UIScreen.main.scale, 1.0)
        let asc = CTFontGetAscent(fontRegular)
        let desc = CTFontGetDescent(fontRegular)
        let lead = CTFontGetLeading(fontRegular)

        // Measure "0" advance for exact monospace grid width
        var glyph: CGGlyph = 0
        var ch: UniChar = 0x30
        CTFontGetGlyphsForCharacters(fontRegular, &ch, &glyph, 1)
        var adv = CGSize.zero
        CTFontGetAdvancesForGlyphs(fontRegular, .horizontal, &glyph, &adv, 1)

        cellWidth = max(5, adv.width)
        // Snap cellHeight to exact physical pixels so consecutive background rows have zero 1px seams
        let rawH = max(asc + desc + lead, fontSizePt * 1.24)
        cellHeight = max(12, ceil(rawH * scale) / scale)
        ascentPt = asc
        baselineOffset = asc + (cellHeight - (asc + desc)) * 0.5
    }

    private var lastBoundsSize: CGSize = .zero

    override func layoutSubviews() {
        super.layoutSubviews()
        if bounds.width > 0 && bounds.height > 0 {
            if abs(bounds.width - lastBoundsSize.width) > 0.5 || abs(bounds.height - lastBoundsSize.height) > 0.5 {
                lastBoundsSize = bounds.size
                stopFling()
                visualScrollOffsetY = 0
                setNeedsDisplay()
            }
            scheduleResize(immediate: false)
        }
    }

    func refreshFrame(force: Bool = false) {
        guard !hostId.isEmpty, !blockId.isEmpty else { return }
        guard let data = RettyBridge.shared.readTerminalFrame(
            hostId: hostId,
            blockId: blockId,
            lastGen: force ? 0 : lastFrameGen
        ) else { return }
        guard let decoded = TerminalFrame.decode(data) else { return }
        frameData = decoded
        lastFrameGen = decoded.frameGen
        setNeedsDisplay()
    }

    private func scheduleResize(immediate: Bool) {
        resizeWorkItem?.cancel()
        let item = DispatchWorkItem { [weak self] in
            self?.performResizeIfNeeded()
        }
        resizeWorkItem = item
        if immediate {
            DispatchQueue.main.async(execute: item)
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08, execute: item)
        }
    }

    private func performResizeIfNeeded() {
        guard (isActivePane || resizeEvenWhenInactive), fitWidth, bounds.width > 0, bounds.height > 0 else { return }
        guard !hostId.isEmpty, !sessionId.isEmpty, !blockId.isEmpty else { return }
        let usableW = max(bounds.width - padH * 2, 1)
        let usableH = max(bounds.height - padV * 2, 1)
        let cols = UInt16(min(max(Int(floor(usableW / cellWidth)), 24), 400))
        let rows = UInt16(min(max(Int(floor(usableH / cellHeight)), 5), 200))
        let frameMatches = frameData.map { $0.cols == Int(cols) && $0.rows == Int(rows) } ?? false
        if cols == lastSentCols && rows == lastSentRows && frameMatches { return }
        lastSentCols = cols
        lastSentRows = rows
        let scale = max(window?.screen.scale ?? UIScreen.main.scale, 1.0)
        RettyBridge.shared.resizeTerminal(
            hostId: hostId,
            sessionId: sessionId,
            blockId: blockId,
            cols: cols,
            rows: rows,
            cellW: UInt32(max((cellWidth * scale).rounded(), 4)),
            cellH: UInt32(max((cellHeight * scale).rounded(), 8)),
            takeOver: true
        )
    }

    private func effectiveVerticalOriginY(frame f: TerminalFrame) -> CGFloat {
        // Keep the active cursor / bottom prompt visible if the remote PTY is temporarily taller
        // than our view bounds (e.g. mid-split-drag or while a remote resize is in flight).
        let baseY = padV + visualScrollOffsetY
        let visibleBottom = bounds.height - padV
        guard visibleBottom > padV, f.viewportActive, f.rows > 0 else { return baseY }
        let contentH = CGFloat(f.rows) * cellHeight
        guard padV + contentH > visibleBottom + 1 else { return baseY }
        let targetRow = max(0, min(f.rows - 1, f.cursorY))
        let cursorBottom = padV + CGFloat(targetRow + 1) * cellHeight
        if cursorBottom > visibleBottom {
            return baseY - (cursorBottom - visibleBottom)
        }
        return baseY
    }

    private func pointToCell(_ pt: CGPoint) -> (UInt16, UInt16) {
        guard let f = frameData, f.cols > 0, f.rows > 0 else { return (0, 0) }
        let oy = effectiveVerticalOriginY(frame: f)
        let c = min(max(Int(floor((pt.x - padH + panX) / cellWidth)), 0), f.cols - 1)
        let r = min(max(Int(floor((pt.y - oy) / cellHeight)), 0), f.rows - 1)
        return (UInt16(c), UInt16(r))
    }

    // MARK: - Gestures
    @objc private func handleDoubleTap(_ gr: UITapGestureRecognizer) {
        stopFling()
        onFocusRequested?()
        if selecting {
            clearSelection()
        }
        var mods: UInt16 = 0
        if ctrlArmed { mods |= 2 }
        if altArmed { mods |= 4 }
        sendNamedKey("tab", mods: mods)
        if ctrlArmed || altArmed {
            onConsumeStickyMods?()
        }
        trackpadHaptics.selectionChanged()
    }

    @objc private func handleTap(_ gr: UITapGestureRecognizer) {
        stopFling()
        onFocusRequested?()
        if selecting {
            clearSelection()
            return
        }
        let pt = gr.location(in: self)

        // 1. Check if tap landed on an inline Kitty Graphics image
        if let hit = hitTestKittyImage(at: pt) {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            onOpenKittyImage?(hit.image, hit.title)
            return
        }

        // 2. Check OSC 8 hyperlink, plain-text URL, image URL, or remote/local image path
        let (col, row) = pointToCell(pt)
        if let detected = RettyBridge.shared.detectLinkAt(hostId: hostId, blockId: blockId, col: col, row: row) {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            if let onOpenTerminalLink {
                onOpenTerminalLink(detected)
            } else if detected.kind != .imagePath, let url = URL(string: detected.target) {
                onOpenUrl?(url)
            }
            return
        }

        if !isFirstResponder {
            becomeFirstResponder()
        }
    }

    private func hitTestKittyImage(at pt: CGPoint) -> (image: UIImage, title: String)? {
        guard let f = frameData, !f.images.isEmpty else { return nil }
        let ox = padH - panX
        let oy = effectiveVerticalOriginY(frame: f)
        // Check front-most layers first (layer 2 above text, then 1, then 0)
        for layer in [2, 1, 0] {
            for p in f.images.reversed() where p.layer == layer {
                guard var cg = loadKittyImage(imageId: p.imageId, generation: p.generation) else { continue }
                if p.srcW > 0 && p.srcH > 0,
                   let cropped = cg.cropping(to: CGRect(x: p.srcX, y: p.srcY, width: p.srcW, height: p.srcH)) {
                    cg = cropped
                }
                let left = ox + CGFloat(p.viewportCol) * cellWidth + CGFloat(p.cellOffsetX)
                let top = oy + CGFloat(p.viewportRow) * cellHeight + CGFloat(p.cellOffsetY)
                let w = p.pixelWidth > 0 ? CGFloat(p.pixelWidth) : CGFloat(cg.width)
                let h = p.pixelHeight > 0 ? CGFloat(p.pixelHeight) : CGFloat(cg.height)
                let rect = CGRect(x: left, y: top, width: w, height: h)
                if rect.contains(pt) {
                    return (UIImage(cgImage: cg), "image-\(p.imageId).png")
                }
            }
        }
        return nil
    }

    @objc private func handleLongPress(_ gr: UILongPressGestureRecognizer) {
        let pt = gr.location(in: self)
        let (col, row) = pointToCell(pt)
        switch gr.state {
        case .began:
            stopFling()
            selecting = true
            onSelectionModeChanged?(true)
            RettyBridge.shared.selectionBegin(hostId: hostId, blockId: blockId, col: col, row: row, granularity: 1)
            refreshFrame(force: true)
        case .changed:
            RettyBridge.shared.selectionUpdate(hostId: hostId, blockId: blockId, col: col, row: row)
            refreshFrame(force: true)
        default:
            break
        }
    }

    @objc private func handlePan(_ gr: UIPanGestureRecognizer) {
        let pt = gr.location(in: self)
        let trans = gr.translation(in: self)
        gr.setTranslation(.zero, in: self)

        if selecting {
            let (col, row) = pointToCell(pt)
            RettyBridge.shared.selectionUpdate(hostId: hostId, blockId: blockId, col: col, row: row)
            refreshFrame(force: true)
            return
        }

        if gr.state == .began {
            stopFling()
            scrollAccumPt = 0
            visualScrollOffsetY = 0
        }

        // Desktop-Width horizontal pan
        if !fitWidth, abs(trans.x) > abs(trans.y) * 1.15, let f = frameData {
            let contentW = CGFloat(f.cols) * cellWidth
            let maxPan = max(0, contentW - bounds.width + padH * 2)
            panX = min(max(panX - trans.x, 0), maxPan)
            setNeedsDisplay()
            return
        }

        // Vertical scroll (natural touch direction: dragging finger down -> negative delta -> scroll up into history)
        let (col, row) = pointToCell(pt)
        lastScrollCol = col
        lastScrollRow = row
        applyVerticalScrollDelta(-trans.y, col: col, row: row)

        if gr.state == .ended || gr.state == .cancelled {
            let velY = gr.velocity(in: self).y
            if smoothScrolling && abs(velY) > 140 {
                startFling(velocityY: -velY)
            } else {
                settleVisualScrollOffset()
            }
        }
    }

    private func applyVerticalScrollDelta(_ deltaPt: CGFloat, col: UInt16, row: UInt16) {
        let isNormalScrollback = frameData.map { !$0.mouseTracking && !$0.isAltScreen && $0.scrollbackRows > 0 } ?? false
        let stepH = (smoothScrolling && !isNormalScrollback) ? max(cellHeight * 0.8, 10) : cellHeight

        scrollAccumPt += deltaPt
        let lines = Int32(scrollAccumPt / stepH)
        if lines != 0 {
            scrollAccumPt -= CGFloat(lines) * stepH
            RettyBridge.shared.scrollTerminal(
                hostId: hostId,
                sessionId: sessionId,
                blockId: blockId,
                col: col,
                row: row,
                deltaLines: lines
            )
            refreshFrame(force: true)
        }

        if smoothScrolling && isNormalScrollback, let f = frameData {
            // Clamp sub-line offset cleanly at top/bottom bounds of scrollback
            let atBottom = f.viewportActive && scrollAccumPt > 0
            let atTop = f.viewportOffset >= f.scrollbackRows && scrollAccumPt < 0
            if atBottom || atTop {
                scrollAccumPt = 0
                visualScrollOffsetY = 0
            } else {
                visualScrollOffsetY = min(max(-scrollAccumPt, -cellHeight * 0.95), cellHeight * 0.95)
            }
            setNeedsDisplay()
        } else if visualScrollOffsetY != 0 {
            visualScrollOffsetY = 0
            setNeedsDisplay()
        }
    }

    private func settleVisualScrollOffset() {
        scrollAccumPt = 0
        if visualScrollOffsetY != 0 {
            visualScrollOffsetY = 0
            setNeedsDisplay()
        }
    }

    @objc private func handlePinch(_ gr: UIPinchGestureRecognizer) {
        if gr.state == .changed {
            let next = min(max(fontSizePt * gr.scale, 9), 26)
            gr.scale = 1.0
            if abs(next - fontSizePt) >= 0.25 {
                setFontSizePt(next)
                onFontSizeChanged?(Float(next))
            }
        }
    }

    private func startFling(velocityY: CGFloat) {
        stopFling()
        flingVelocityPtPerSec = velocityY
        lastLinkTimestamp = CACurrentMediaTime()
        let link = CADisplayLink(target: self, selector: #selector(stepFling(_:)))
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    private func stopFling() {
        displayLink?.invalidate()
        displayLink = nil
        flingVelocityPtPerSec = 0
    }

    @objc private func stepFling(_ link: CADisplayLink) {
        let dt = min(max(link.timestamp - lastLinkTimestamp, 0.001), 0.05)
        lastLinkTimestamp = link.timestamp
        let dy = flingVelocityPtPerSec * CGFloat(dt)
        flingVelocityPtPerSec *= pow(0.08, CGFloat(dt)) // smooth iOS-like inertial deceleration
        applyVerticalScrollDelta(dy, col: lastScrollCol, row: lastScrollRow)
        if abs(flingVelocityPtPerSec) < 30 {
            stopFling()
            settleVisualScrollOffset()
        }
    }

    func clearSelection() {
        if selecting {
            selecting = false
            onSelectionModeChanged?(false)
        }
        RettyBridge.shared.selectionClear(hostId: hostId, blockId: blockId)
        refreshFrame(force: true)
    }

    // MARK: - Keyboard & IME Input
    var hasText: Bool { true }

    func insertText(_ text: String) {
        markedTextBuffer = ""
        sendTextWithStickyMods(text)
    }

    func deleteBackward() {
        if !markedTextBuffer.isEmpty {
            markedTextBuffer.removeLast()
            return
        }
        RettyBridge.shared.sendKey(hostId: hostId, sessionId: sessionId, blockId: blockId, keyName: "backspace", mods: 0)
    }

    private func sendTextWithStickyMods(_ raw: String) {
        guard !raw.isEmpty, !hostId.isEmpty, !blockId.isEmpty else { return }
        let normalized = raw.replacingOccurrences(of: "\r\n", with: "\r").replacingOccurrences(of: "\n", with: "\r")
        if (ctrlArmed || altArmed) && normalized.count == 1 {
            var mods: UInt16 = 0
            if ctrlArmed { mods |= 2 }
            if altArmed { mods |= 4 }
            RettyBridge.shared.sendKey(
                hostId: hostId,
                sessionId: sessionId,
                blockId: blockId,
                keyName: normalized.lowercased(),
                mods: mods,
                utf8: normalized
            )
            onConsumeStickyMods?()
            return
        }
        RettyBridge.shared.sendText(hostId: hostId, sessionId: sessionId, blockId: blockId, text: normalized)
    }

    // Hardware keyboard support (iPad Magic Keyboard / Bluetooth keyboards)
    override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
        var handled = false
        for press in presses {
            guard let key = press.key else { continue }
            // Let system/app Cmd shortcuts and any user-bound Ctrl/Alt app shortcuts pass through to `.commands`
            if key.modifierFlags.contains(.command) || ActiveShortcutRegistry.shared.contains(key) { continue }
            var mods: UInt16 = 0
            if key.modifierFlags.contains(.shift) { mods |= 1 }
            if key.modifierFlags.contains(.control) || ctrlArmed { mods |= 2 }
            if key.modifierFlags.contains(.alternate) || altArmed { mods |= 4 }

            if let named = mapUIKeyCodeToGhostty(key.keyCode) {
                let utf8 = (mods & (2 | 4)) == 0 ? key.characters : ""
                RettyBridge.shared.sendKey(
                    hostId: hostId,
                    sessionId: sessionId,
                    blockId: blockId,
                    keyName: named,
                    mods: mods,
                    utf8: utf8
                )
                if ctrlArmed || altArmed { onConsumeStickyMods?() }
                handled = true
            } else if (mods & (2 | 4)) != 0, !key.charactersIgnoringModifiers.isEmpty {
                let base = key.charactersIgnoringModifiers.lowercased()
                RettyBridge.shared.sendKey(
                    hostId: hostId,
                    sessionId: sessionId,
                    blockId: blockId,
                    keyName: base,
                    mods: mods,
                    utf8: key.characters
                )
                if ctrlArmed || altArmed { onConsumeStickyMods?() }
                handled = true
            }
        }
        if !handled {
            super.pressesBegan(presses, with: event)
        }
    }

    // MARK: - UITextInput conformance (CJK IME + iOS Hold-Spacebar Trackpad)
    func text(in range: UITextRange) -> String? {
        if !markedTextBuffer.isEmpty { return markedTextBuffer }
        let a = max(0, min(docLength, (range.start as? SimplePosition)?.offset ?? 0))
        let b = max(a, min(docLength, (range.end as? SimplePosition)?.offset ?? docLength))
        return String(repeating: " ", count: b - a)
    }
    func replace(_ range: UITextRange, withText text: String) { insertText(text) }
    func setMarkedText(_ markedText: String?, selectedRange: NSRange) {
        markedTextBuffer = markedText ?? ""
    }
    func unmarkText() {
        if !markedTextBuffer.isEmpty {
            let committed = markedTextBuffer
            markedTextBuffer = ""
            sendTextWithStickyMods(committed)
        }
    }
    func textRange(from fromPosition: UITextPosition, to toPosition: UITextPosition) -> UITextRange? {
        let a = (fromPosition as? SimplePosition)?.offset ?? 0
        let b = (toPosition as? SimplePosition)?.offset ?? 0
        return SimpleRange(min(a, b), max(a, b))
    }
    func position(from position: UITextPosition, offset: Int) -> UITextPosition? {
        let base = (position as? SimplePosition)?.offset ?? 0
        let next = base + offset
        guard next >= 0 && next <= docLength else { return nil }
        return SimplePosition(next)
    }
    func position(from position: UITextPosition, in direction: UITextLayoutDirection, offset: Int) -> UITextPosition? {
        self.position(from: position, offset: (direction == .left || direction == .up) ? -offset : offset)
    }
    func compare(_ position: UITextPosition, to other: UITextPosition) -> ComparisonResult {
        let a = (position as? SimplePosition)?.offset ?? 0
        let b = (other as? SimplePosition)?.offset ?? 0
        if a < b { return .orderedAscending }
        if a > b { return .orderedDescending }
        return .orderedSame
    }
    func offset(from: UITextPosition, to toPosition: UITextPosition) -> Int {
        ((toPosition as? SimplePosition)?.offset ?? 0) - ((from as? SimplePosition)?.offset ?? 0)
    }
    func position(within range: UITextRange, farthestIn direction: UITextLayoutDirection) -> UITextPosition? {
        direction == .left ? range.start : range.end
    }
    func characterRange(byExtending position: UITextPosition, in direction: UITextLayoutDirection) -> UITextRange? {
        SimpleRange(0, docLength)
    }
    func baseWritingDirection(for position: UITextPosition, in direction: UITextStorageDirection) -> NSWritingDirection { .leftToRight }
    func setBaseWritingDirection(_ writingDirection: NSWritingDirection, for range: UITextRange) {}
    func firstRect(for range: UITextRange) -> CGRect { caretRect(for: range.start) }
    func caretRect(for position: UITextPosition) -> CGRect {
        guard let f = frameData else { return CGRect(x: padH, y: padV, width: 2, height: cellHeight) }
        return CGRect(
            x: padH - panX + CGFloat(f.cursorX) * cellWidth,
            y: padV + CGFloat(f.cursorY) * cellHeight,
            width: 2,
            height: cellHeight
        )
    }
    func selectionRects(for range: UITextRange) -> [UITextSelectionRect] { [] }
    func closestPosition(to point: CGPoint) -> UITextPosition? { SimplePosition(1) }
    func closestPosition(to point: CGPoint, within range: UITextRange) -> UITextPosition? { SimplePosition(1) }
    func characterRange(at point: CGPoint) -> UITextRange? { nil }

    // iOS Hold-Spacebar Trackpad Mode -> translates finger drag directly into terminal arrow keys!
    func beginFloatingCursor(at point: CGPoint) {
        floatingCursorActive = true
        floatingCursorLastPt = point
        floatingCursorAccumX = 0
        floatingCursorAccumY = 0
        trackpadHaptics.prepare()
    }

    func updateFloatingCursor(at point: CGPoint) {
        guard floatingCursorActive else { return }
        let dx = point.x - floatingCursorLastPt.x
        let dy = point.y - floatingCursorLastPt.y
        floatingCursorLastPt = point

        floatingCursorAccumX += dx
        floatingCursorAccumY += dy

        let stepX = max(cellWidth * 1.35, 13)
        let stepY = max(cellHeight * 1.15, 20)

        while floatingCursorAccumX >= stepX {
            floatingCursorAccumX -= stepX
            sendNamedKey("right", mods: 0)
            trackpadHaptics.selectionChanged()
        }
        while floatingCursorAccumX <= -stepX {
            floatingCursorAccumX += stepX
            sendNamedKey("left", mods: 0)
            trackpadHaptics.selectionChanged()
        }
        while floatingCursorAccumY >= stepY {
            floatingCursorAccumY -= stepY
            sendNamedKey("down", mods: 0)
            trackpadHaptics.selectionChanged()
        }
        while floatingCursorAccumY <= -stepY {
            floatingCursorAccumY += stepY
            sendNamedKey("up", mods: 0)
            trackpadHaptics.selectionChanged()
        }
    }

    func endFloatingCursor() {
        floatingCursorActive = false
        floatingCursorAccumX = 0
        floatingCursorAccumY = 0
    }

    // MARK: - Keyboard Accessory Bar
    private func buildAccessoryBar() -> UIView {
        let bar = UIInputView(
            frame: CGRect(x: 0, y: 0, width: UIScreen.main.bounds.width, height: 46),
            inputViewStyle: .keyboard
        )
        bar.allowsSelfSizing = false
        bar.autoresizingMask = [.flexibleWidth]

        let scroll = AccessoryScrollView()
        scroll.showsHorizontalScrollIndicator = false
        scroll.alwaysBounceHorizontal = true
        scroll.canCancelContentTouches = true
        scroll.delaysContentTouches = false
        scroll.translatesAutoresizingMaskIntoConstraints = false
        bar.addSubview(scroll)

        let stack = UIStackView()
        stack.axis = .horizontal
        stack.spacing = 6
        stack.alignment = .center
        stack.translatesAutoresizingMaskIntoConstraints = false
        scroll.addSubview(stack)

        // Subtle vertical divider before pinned Hide Keyboard button
        let divider = UIView()
        divider.backgroundColor = UIColor.separator.withAlphaComponent(0.5)
        divider.translatesAutoresizingMaskIntoConstraints = false
        bar.addSubview(divider)

        // Pinned right-side Hide Keyboard button
        let dismissBtn = makeSymbolButton(
            systemName: "keyboard.chevron.compact.down",
            pointSize: 15,
            minWidth: 40
        ) { [weak self] in
            self?.resignFirstResponder()
        }
        dismissBtn.translatesAutoresizingMaskIntoConstraints = false
        bar.addSubview(dismissBtn)

        NSLayoutConstraint.activate([
            dismissBtn.trailingAnchor.constraint(equalTo: bar.safeAreaLayoutGuide.trailingAnchor, constant: -8),
            dismissBtn.centerYAnchor.constraint(equalTo: bar.centerYAnchor),
            dismissBtn.heightAnchor.constraint(equalToConstant: 34),
            dismissBtn.widthAnchor.constraint(equalToConstant: 42),

            divider.trailingAnchor.constraint(equalTo: dismissBtn.leadingAnchor, constant: -6),
            divider.centerYAnchor.constraint(equalTo: bar.centerYAnchor),
            divider.widthAnchor.constraint(equalToConstant: 0.5),
            divider.heightAnchor.constraint(equalToConstant: 22),

            scroll.leadingAnchor.constraint(equalTo: bar.safeAreaLayoutGuide.leadingAnchor, constant: 8),
            scroll.trailingAnchor.constraint(equalTo: divider.leadingAnchor, constant: -6),
            scroll.topAnchor.constraint(equalTo: bar.topAnchor, constant: 4),
            scroll.bottomAnchor.constraint(equalTo: bar.bottomAnchor, constant: -4),

            stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            stack.heightAnchor.constraint(equalTo: scroll.frameLayoutGuide.heightAnchor),
        ])

        func addSymbol(_ systemName: String, pointSize: CGFloat = 14.5, minWidth: CGFloat = 36, action: @escaping () -> Void) -> UIButton {
            let btn = makeSymbolButton(systemName: systemName, pointSize: pointSize, minWidth: minWidth, action: action)
            stack.addArrangedSubview(btn)
            return btn
        }

        func addTextChip(_ title: String, minWidth: CGFloat = 32, action: @escaping () -> Void) -> UIButton {
            let btn = UIButton(type: .system)
            btn.setTitle(title, for: .normal)
            btn.titleLabel?.font = .monospacedSystemFont(ofSize: 13.5, weight: .semibold)
            btn.layer.cornerRadius = 8
            btn.layer.cornerCurve = .continuous
            btn.backgroundColor = UIColor.secondarySystemFill
            btn.setTitleColor(.label, for: .normal)
            btn.translatesAutoresizingMaskIntoConstraints = false
            NSLayoutConstraint.activate([
                btn.heightAnchor.constraint(equalToConstant: 34),
                btn.widthAnchor.constraint(greaterThanOrEqualToConstant: minWidth),
            ])
            btn.contentEdgeInsets = UIEdgeInsets(top: 0, left: 9, bottom: 0, right: 9)
            btn.addAction(UIAction { _ in action() }, for: .touchUpInside)
            stack.addArrangedSubview(btn)
            return btn
        }

        // Core modifier & navigation symbols
        _ = addSymbol("escape") { [weak self] in self?.sendNamedKey("escape", mods: 0) }
        _ = addSymbol("arrow.right.to.line") { [weak self] in self?.sendNamedKey("tab", mods: 0) }
        ctrlButton = addSymbol("control") { [weak self] in self?.onToggleCtrl?() }
        altButton = addSymbol("option") { [weak self] in self?.onToggleAlt?() }

        // Merged 4-way Arrow Joystick (touch & drag up/down/left/right, hold to continue repeating)
        let arrowPad = ArrowJoystickControl(parentScrollView: scroll) { [weak self] direction in
            guard let self else { return }
            var mods: UInt16 = 0
            if self.ctrlArmed { mods |= 2 }
            if self.altArmed { mods |= 4 }
            self.sendNamedKey(direction, mods: mods)
            if self.ctrlArmed || self.altArmed {
                self.onConsumeStickyMods?()
            }
        }
        arrowPad.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            arrowPad.heightAnchor.constraint(equalToConstant: 34),
            arrowPad.widthAnchor.constraint(equalToConstant: 46),
        ])
        stack.addArrangedSubview(arrowPad)

        // Paste, Interrupt, EOF, Clear, & quick shell symbols
        _ = addSymbol("doc.on.clipboard", pointSize: 14) { [weak self] in
            guard let self, let str = UIPasteboard.general.string, !str.isEmpty else { return }
            RettyBridge.shared.sendPaste(hostId: self.hostId, sessionId: self.sessionId, blockId: self.blockId, text: str)
        }
        _ = addTextChip("^C", minWidth: 36) { [weak self] in self?.sendNamedKey("c", mods: 2) }
        _ = addTextChip("^D", minWidth: 36) { [weak self] in self?.sendNamedKey("d", mods: 2) }
        _ = addSymbol("eraser", pointSize: 14) { [weak self] in self?.onClearTerminal?() }
        _ = addTextChip("/") { [weak self] in self?.sendRaw("/") }
        _ = addTextChip("-") { [weak self] in self?.sendRaw("-") }
        _ = addTextChip("|") { [weak self] in self?.sendRaw("|") }

        updateAccessoryModButtons()
        return bar
    }

    private func makeSymbolButton(
        systemName: String,
        pointSize: CGFloat,
        minWidth: CGFloat,
        action: @escaping () -> Void
    ) -> UIButton {
        let btn = UIButton(type: .system)
        let cfg = UIImage.SymbolConfiguration(pointSize: pointSize, weight: .medium)
        btn.setImage(UIImage(systemName: systemName, withConfiguration: cfg), for: .normal)
        btn.tintColor = .label
        btn.layer.cornerRadius = 8
        btn.layer.cornerCurve = .continuous
        btn.backgroundColor = UIColor.secondarySystemFill
        btn.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            btn.heightAnchor.constraint(equalToConstant: 34),
            btn.widthAnchor.constraint(greaterThanOrEqualToConstant: minWidth),
        ])
        btn.addAction(UIAction { _ in action() }, for: .touchUpInside)
        return btn
    }

    private func updateAccessoryModButtons() {
        ctrlButton?.backgroundColor = ctrlArmed ? UIColor.systemBlue : UIColor.secondarySystemFill
        ctrlButton?.tintColor = ctrlArmed ? .white : .label
        altButton?.backgroundColor = altArmed ? UIColor.systemBlue : UIColor.secondarySystemFill
        altButton?.tintColor = altArmed ? .white : .label
    }

    private func sendNamedKey(_ name: String, mods: UInt16) {
        RettyBridge.shared.sendKey(hostId: hostId, sessionId: sessionId, blockId: blockId, keyName: name, mods: mods)
    }

    private func sendRaw(_ text: String) {
        RettyBridge.shared.sendText(hostId: hostId, sessionId: sessionId, blockId: blockId, text: text)
    }

    // MARK: - Kitty Graphics Image Cache
    private func loadKittyImage(imageId: UInt32, generation: UInt64) -> CGImage? {
        let key = "\(imageId):\(generation)" as NSString
        if let cached = kittyCache.object(forKey: key) { return cached }
        guard let bytes = RettyBridge.shared.getKittyImage(
            hostId: hostId,
            blockId: blockId,
            imageId: imageId,
            generation: generation
        ), bytes.count >= 8 else { return nil }

        let w = Int(bytes.withUnsafeBytes { UInt32(littleEndian: $0.loadUnaligned(fromByteOffset: 0, as: UInt32.self)) })
        let h = Int(bytes.withUnsafeBytes { UInt32(littleEndian: $0.loadUnaligned(fromByteOffset: 4, as: UInt32.self)) })
        guard w > 0, h > 0, bytes.count >= 8 + w * h * 4 else { return nil }

        let pixelData = bytes.subdata(in: 8..<(8 + w * h * 4)) as CFData
        guard let provider = CGDataProvider(data: pixelData),
              let cg = CGImage(
                  width: w,
                  height: h,
                  bitsPerComponent: 8,
                  bitsPerPixel: 32,
                  bytesPerRow: w * 4,
                  space: CGColorSpaceCreateDeviceRGB(),
                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                  provider: provider,
                  decode: nil,
                  shouldInterpolate: true,
                  intent: .defaultIntent
              )
        else { return nil }
        kittyCache.setObject(cg, forKey: key)
        return cg
    }

    private func drawKittyLayer(_ ctx: CGContext, frame f: TerminalFrame, targetLayer: Int, ox: CGFloat, oy: CGFloat) {
        guard !f.images.isEmpty else { return }
        for p in f.images where p.layer == targetLayer {
            guard var img = loadKittyImage(imageId: p.imageId, generation: p.generation) else { continue }
            if p.srcW > 0 && p.srcH > 0,
               let cropped = img.cropping(to: CGRect(x: p.srcX, y: p.srcY, width: p.srcW, height: p.srcH)) {
                img = cropped
            }
            let left = ox + CGFloat(p.viewportCol) * cellWidth + CGFloat(p.cellOffsetX)
            let top = oy + CGFloat(p.viewportRow) * cellHeight + CGFloat(p.cellOffsetY)
            let w = p.pixelWidth > 0 ? CGFloat(p.pixelWidth) : CGFloat(img.width)
            let h = p.pixelHeight > 0 ? CGFloat(p.pixelHeight) : CGFloat(img.height)
            ctx.saveGState()
            ctx.translateBy(x: left, y: top + h)
            ctx.scaleBy(x: 1, y: -1)
            ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
            ctx.restoreGState()
        }
    }

    // MARK: - CoreGraphics / CoreText Terminal Rendering
    override func draw(_ rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        guard let f = frameData else {
            ctx.setFillColor(UIColor(rgb: 0x17181B).cgColor)
            ctx.fill(bounds)
            return
        }

        let scale = max(window?.screen.scale ?? UIScreen.main.scale, 1.0)
        ctx.setShouldAntialias(false)
        ctx.setFillColor(UIColor(rgb: f.defaultBg).cgColor)
        ctx.fill(bounds)

        let ox = padH - panX
        let oy = effectiveVerticalOriginY(frame: f)

        // Layer 0: Kitty images below backgrounds
        drawKittyLayer(ctx, frame: f, targetLayer: 0, ox: ox, oy: oy)

        let cols = f.cols
        let rows = f.rows
        let totalCells = f.cellOffsets.count

        // Pass 1: Coalesced & pixel-snapped cell backgrounds (zero 1px seams on dark TUIs)
        ctx.setShouldAntialias(false)
        for r in 0..<rows {
            let rowTop = oy + CGFloat(r) * cellHeight
            let rowBottom = oy + CGFloat(r + 1) * cellHeight
            if rowBottom < rect.minY || rowTop > rect.maxY { continue }
            let rowStart = r * cols
            var c = 0
            while c < cols {
                let idx = rowStart + c
                if idx >= totalCells { break }
                let flags = f.cellFlags[idx]
                let inv = (flags & CellFlags.inverse) != 0
                let customBg = (flags & CellFlags.bgCustom) != 0
                if inv || customBg {
                    let bgRgb: UInt32 = inv
                        ? (((flags & CellFlags.fgCustom) != 0) ? f.cellFg[idx] : f.defaultFg)
                        : f.cellBg[idx]
                    if bgRgb != f.defaultBg || inv {
                        let startC = c
                        var endC = c + (((flags & CellFlags.wide) != 0) ? 2 : 1)
                        while endC < cols {
                            let nIdx = rowStart + endC
                            if nIdx >= totalCells { break }
                            let nFlags = f.cellFlags[nIdx]
                            let nInv = (nFlags & CellFlags.inverse) != 0
                            let nCustom = (nFlags & CellFlags.bgCustom) != 0
                            if !nInv && !nCustom { break }
                            let nBg: UInt32 = nInv
                                ? (((nFlags & CellFlags.fgCustom) != 0) ? f.cellFg[nIdx] : f.defaultFg)
                                : f.cellBg[nIdx]
                            if nBg != bgRgb { break }
                            endC += ((nFlags & CellFlags.wide) != 0) ? 2 : 1
                        }
                        let x0 = floor((ox + CGFloat(startC) * cellWidth) * scale) / scale
                        let x1 = ceil((ox + CGFloat(endC) * cellWidth) * scale) / scale
                        ctx.setFillColor(UIColor(rgb: bgRgb).cgColor)
                        ctx.fill(CGRect(x: x0, y: rowTop, width: x1 - x0, height: rowBottom - rowTop))
                        c = endC
                        continue
                    }
                }
                c += 1
            }
        }

        // Layer 1: Kitty images below text
        drawKittyLayer(ctx, frame: f, targetLayer: 1, ox: ox, oy: oy)

        // Pass 2: Search highlights
        for m in f.searchMatches {
            ctx.setFillColor(
                m.isSelected
                    ? UIColor(rgb: 0xFE8019, alpha: 0.66).cgColor
                    : UIColor(rgb: 0xE0AF68, alpha: 0.35).cgColor
            )
            for r in m.startRow...m.endRow {
                let sc = (r == m.startRow) ? m.startCol : 0
                let ec = (r == m.endRow) ? m.endCol : (cols - 1)
                ctx.fill(CGRect(
                    x: ox + CGFloat(sc) * cellWidth,
                    y: oy + CGFloat(r) * cellHeight,
                    width: CGFloat(ec - sc + 1) * cellWidth,
                    height: cellHeight
                ))
            }
        }

        // Pass 3: Selection highlight
        if f.hasSelection {
            ctx.setFillColor(UIColor(rgb: 0x5B9BF8, alpha: 0.34).cgColor)
            for r in 0..<rows {
                var c = 0
                while c < cols {
                    if f.isCellSelected(col: c, row: r) {
                        let startC = c
                        while c < cols && f.isCellSelected(col: c, row: r) { c += 1 }
                        ctx.fill(CGRect(
                            x: ox + CGFloat(startC) * cellWidth,
                            y: oy + CGFloat(r) * cellHeight,
                            width: CGFloat(c - startC) * cellWidth,
                            height: cellHeight
                        ))
                    } else {
                        c += 1
                    }
                }
            }
        }

        // Pass 4: Crisp CoreText glyphs (batched ASCII runs + exact-grid CJK/emoji/box-drawing)
        ctx.setShouldAntialias(true)
        ctx.setAllowsAntialiasing(true)
        ctx.setShouldSmoothFonts(true)

        for r in 0..<rows {
            let rowTop = oy + CGFloat(r) * cellHeight
            let rowBottom = rowTop + cellHeight
            if rowBottom < rect.minY || rowTop > rect.maxY { continue }
            let baselineY = rowTop + baselineOffset
            let rowStart = r * cols
            var c = 0
            while c < cols {
                let idx = rowStart + c
                if idx >= totalCells { break }
                let flags = f.cellFlags[idx]
                if (flags & (CellFlags.spacerTail | CellFlags.invisible)) != 0 {
                    c += 1
                    continue
                }
                let wide = (flags & CellFlags.wide) != 0
                let spanCols = wide ? 2 : 1
                let len = f.cellLens[idx]
                if len == 0 {
                    c += spanCols
                    continue
                }
                if let b = f.cellAsciiByte(idx), b == 0x20 {
                    c += spanCols
                    continue
                }

                let fgColor = resolveCellFgColor(frame: f, idx: idx, flags: flags)
                let ctFont = resolveFont(flags: flags)
                let styleMask = CellFlags.bold | CellFlags.italic | CellFlags.underline | CellFlags.strikethrough

                if !wide, let firstByte = f.cellAsciiByte(idx), firstByte >= 0x21 && firstByte <= 0x7E {
                    let runStart = c
                    var asciiBytes: [UInt8] = [firstByte]
                    var nextC = c + 1
                    while nextC < cols {
                        let nIdx = rowStart + nextC
                        if nIdx >= totalCells { break }
                        let nFlags = f.cellFlags[nIdx]
                        if (nFlags & (CellFlags.spacerTail | CellFlags.invisible | CellFlags.wide)) != 0 { break }
                        guard let nb = f.cellAsciiByte(nIdx) else { break }
                        if nb == 0x20 {
                            if (nFlags & (CellFlags.underline | CellFlags.strikethrough)) != (flags & (CellFlags.underline | CellFlags.strikethrough)) {
                                break
                            }
                            asciiBytes.append(0x20)
                            nextC += 1
                            continue
                        }
                        if nb < 0x21 || nb > 0x7E { break }
                        if (nFlags & styleMask) != (flags & styleMask) { break }
                        if resolveCellFgKey(frame: f, idx: nIdx, flags: nFlags) != resolveCellFgKey(frame: f, idx: idx, flags: flags) {
                            break
                        }
                        asciiBytes.append(nb)
                        nextC += 1
                    }
                    let text = String(decoding: asciiBytes, as: UTF8.self)
                    let xStart = ox + CGFloat(runStart) * cellWidth
                    drawTextRun(ctx, text: text, font: ctFont, color: fgColor, x: xStart, baselineY: baselineY)
                    drawDecorations(
                        ctx,
                        flags: flags,
                        color: fgColor,
                        xStart: xStart,
                        xEnd: ox + CGFloat(nextC) * cellWidth,
                        rowTop: rowTop,
                        baselineY: baselineY
                    )
                    c = nextC
                } else {
                    let text = f.cellText(idx)
                    if !text.isEmpty && text != " " {
                        let xStart = ox + CGFloat(c) * cellWidth
                        drawTextRun(ctx, text: text, font: ctFont, color: fgColor, x: xStart, baselineY: baselineY)
                        drawDecorations(
                            ctx,
                            flags: flags,
                            color: fgColor,
                            xStart: xStart,
                            xEnd: ox + CGFloat(c + spanCols) * cellWidth,
                            rowTop: rowTop,
                            baselineY: baselineY
                        )
                    }
                    c += spanCols
                }
            }
        }

        // Layer 2: Kitty images above text
        drawKittyLayer(ctx, frame: f, targetLayer: 2, ox: ox, oy: oy)

        // Pass 5: Cursor (solid style when focused, crisp hollow/empty block when unfocused)
        if f.cursorVisible && f.viewportActive && f.cursorY >= 0 && f.cursorY < rows && f.cursorX >= 0 && f.cursorX < cols {
            let cx = ox + CGFloat(f.cursorX) * cellWidth
            let cy = oy + CGFloat(f.cursorY) * cellHeight
            ctx.setShouldAntialias(false)
            if !isActivePane {
                let strokeW: CGFloat = max(1.0, ceil(scale) / scale)
                let box = CGRect(x: cx, y: cy, width: cellWidth, height: cellHeight)
                    .insetBy(dx: strokeW * 0.5, dy: strokeW * 0.5)
                ctx.setStrokeColor(UIColor(rgb: f.cursorRgb, alpha: 0.78).cgColor)
                ctx.setLineWidth(strokeW)
                ctx.stroke(box)
            } else {
                switch f.cursorStyle {
                case 2: // bar
                    ctx.setFillColor(UIColor(rgb: f.cursorRgb).cgColor)
                    ctx.fill(CGRect(x: cx, y: cy, width: max(2, cellWidth * 0.14), height: cellHeight))
                case 3: // underline
                    ctx.setFillColor(UIColor(rgb: f.cursorRgb).cgColor)
                    let h = max(2, cellHeight * 0.12)
                    ctx.fill(CGRect(x: cx, y: cy + cellHeight - h, width: cellWidth, height: h))
                default: // block
                    ctx.setFillColor(UIColor(rgb: f.cursorRgb, alpha: 0.68).cgColor)
                    ctx.fill(CGRect(x: cx, y: cy, width: cellWidth, height: cellHeight))
                }
            }
        }

        // Subtle connecting hint before live stream arrives
        if f.statusCode != 1 && f.utf8.isEmpty {
            let msg: String = {
                switch f.statusCode {
                case 0: return L10n.tr("stream.connecting")
                case 2: return L10n.tr("stream.reconnecting")
                default: return L10n.tr("stream.offline")
                }
            }()
            drawTextRun(
                ctx,
                text: msg,
                font: fontRegular,
                color: UIColor(rgb: f.defaultFg, alpha: 0.55).cgColor,
                x: padH,
                baselineY: padV + cellHeight * 2
            )
        }
    }

    private func drawTextRun(_ ctx: CGContext, text: String, font: CTFont, color: CGColor, x: CGFloat, baselineY: CGFloat) {
        let attrs: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(rawValue: kCTFontAttributeName as String): font,
            NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String): color,
        ]
        let attrStr = NSAttributedString(string: text, attributes: attrs)
        let line = CTLineCreateWithAttributedString(attrStr)
        ctx.saveGState()
        ctx.textMatrix = CGAffineTransform(scaleX: 1.0, y: -1.0)
        ctx.textPosition = CGPoint(x: x, y: baselineY)
        CTLineDraw(line, ctx)
        ctx.restoreGState()
    }

    private func drawDecorations(
        _ ctx: CGContext,
        flags: UInt16,
        color: CGColor,
        xStart: CGFloat,
        xEnd: CGFloat,
        rowTop: CGFloat,
        baselineY: CGFloat
    ) {
        if (flags & CellFlags.underline) != 0 {
            ctx.setStrokeColor(color)
            ctx.setLineWidth(max(1.0, fontSizePt * 0.075))
            let uy = baselineY + cellHeight * 0.12
            ctx.move(to: CGPoint(x: xStart, y: uy))
            ctx.addLine(to: CGPoint(x: xEnd, y: uy))
            ctx.strokePath()
        }
        if (flags & CellFlags.strikethrough) != 0 {
            ctx.setStrokeColor(color)
            ctx.setLineWidth(max(1.0, fontSizePt * 0.075))
            let sy = rowTop + cellHeight * 0.52
            ctx.move(to: CGPoint(x: xStart, y: sy))
            ctx.addLine(to: CGPoint(x: xEnd, y: sy))
            ctx.strokePath()
        }
    }

    private func resolveFont(flags: UInt16) -> CTFont {
        let bold = (flags & CellFlags.bold) != 0
        let italic = (flags & CellFlags.italic) != 0
        if bold && italic { return fontBoldItalic }
        if bold { return fontBold }
        if italic { return fontItalic }
        return fontRegular
    }

    private func resolveCellFgKey(frame f: TerminalFrame, idx: Int, flags: UInt16) -> UInt64 {
        let inv = (flags & CellFlags.inverse) != 0
        let rgb: UInt32 = inv
            ? (((flags & CellFlags.bgCustom) != 0) ? f.cellBg[idx] : f.defaultBg)
            : (((flags & CellFlags.fgCustom) != 0) ? f.cellFg[idx] : f.defaultFg)
        let dim: UInt64 = (flags & CellFlags.dim) != 0 ? 1 : 0
        return (UInt64(rgb) << 1) | dim
    }

    private func resolveCellFgColor(frame f: TerminalFrame, idx: Int, flags: UInt16) -> CGColor {
        let inv = (flags & CellFlags.inverse) != 0
        let rgb: UInt32 = inv
            ? (((flags & CellFlags.bgCustom) != 0) ? f.cellBg[idx] : f.defaultBg)
            : (((flags & CellFlags.fgCustom) != 0) ? f.cellFg[idx] : f.defaultFg)
        let alpha: CGFloat = (flags & CellFlags.dim) != 0 ? 0.6 : 1.0
        return UIColor(rgb: rgb, alpha: alpha).cgColor
    }
}

private func mapUIKeyCodeToGhostty(_ code: UIKeyboardHIDUsage) -> String? {
    switch code {
    case .keyboardReturnOrEnter, .keypadEnter: return "enter"
    case .keyboardTab: return "tab"
    case .keyboardDeleteOrBackspace: return "backspace"
    case .keyboardDeleteForward: return "delete"
    case .keyboardEscape: return "escape"
    case .keyboardUpArrow: return "up"
    case .keyboardDownArrow: return "down"
    case .keyboardLeftArrow: return "left"
    case .keyboardRightArrow: return "right"
    case .keyboardHome: return "home"
    case .keyboardEnd: return "end"
    case .keyboardPageUp: return "page_up"
    case .keyboardPageDown: return "page_down"
    case .keyboardInsert: return "insert"
    case .keyboardF1: return "f1"
    case .keyboardF2: return "f2"
    case .keyboardF3: return "f3"
    case .keyboardF4: return "f4"
    case .keyboardF5: return "f5"
    case .keyboardF6: return "f6"
    case .keyboardF7: return "f7"
    case .keyboardF8: return "f8"
    case .keyboardF9: return "f9"
    case .keyboardF10: return "f10"
    case .keyboardF11: return "f11"
    case .keyboardF12: return "f12"
    default: return nil
    }
}

/// SwiftUI wrapper around `RettyTerminalUIView`.
struct LiveTerminalView: UIViewRepresentable {
    let pane: OrderedPaneRef
    let isActive: Bool
    var resizeEvenWhenInactive: Bool = false
    let fitWidth: Bool
    let smoothScrolling: Bool
    let fontSizePt: Float
    let ctrlArmed: Bool
    let altArmed: Bool
    let onConsumeStickyMods: () -> Void
    let onSelectionModeChanged: (Bool) -> Void
    let onFontSizeChanged: (Float) -> Void
    let onFocusRequested: (() -> Void)?
    let onToggleCtrl: () -> Void
    let onToggleAlt: () -> Void
    let onClearTerminal: () -> Void
    var onOpenTerminalLink: ((DetectedTerminalLink) -> Void)? = nil
    var onOpenKittyImage: ((UIImage, String) -> Void)? = nil

    func makeUIView(context: Context) -> RettyTerminalUIView {
        let v = RettyTerminalUIView(frame: .zero)
        v.onOpenUrl = { url in
            UIApplication.shared.open(url)
        }
        return v
    }

    func updateUIView(_ v: RettyTerminalUIView, context: Context) {
        v.resizeEvenWhenInactive = resizeEvenWhenInactive
        v.fitWidth = fitWidth
        v.smoothScrolling = smoothScrolling
        v.ctrlArmed = ctrlArmed
        v.altArmed = altArmed
        v.onConsumeStickyMods = onConsumeStickyMods
        v.onSelectionModeChanged = onSelectionModeChanged
        v.onFontSizeChanged = onFontSizeChanged
        v.onFocusRequested = onFocusRequested
        v.onToggleCtrl = onToggleCtrl
        v.onToggleAlt = onToggleAlt
        v.onClearTerminal = onClearTerminal
        v.onOpenTerminalLink = onOpenTerminalLink
        v.onOpenKittyImage = onOpenKittyImage
        v.setFontSizePt(CGFloat(fontSizePt))
        v.bind(hostId: pane.hostId, sessionId: pane.sessionId, blockId: pane.blockId, active: isActive)
    }
}

/// UIScrollView subclass for the keyboard accessory bar that cancels UIButton touches when
/// dragging horizontally (so dragging anywhere on Esc/Tab/Ctrl/Paste scrolls the bar smoothly),
/// while never cancelling touches on `ArrowJoystickControl` so its 4-way drag/hold works cleanly.
private final class AccessoryScrollView: UIScrollView {
    override func touchesShouldCancel(in view: UIView) -> Bool {
        if view is ArrowJoystickControl { return false }
        return true
    }
}

/// Tactile 4-way merged Arrow Joystick for the iOS keyboard accessory bar:
/// - Touch & drag up/down/left/right to trigger the corresponding arrow key.
/// - Hold while dragged in a direction to continuously repeat the arrow key.
/// - Quick tap on top/bottom/left/right quadrant fires a single arrow key.
private final class ArrowJoystickControl: UIView {
    private weak var parentScrollView: UIScrollView?
    private let onDirection: (String) -> Void
    private let iconView = UIImageView()
    private let haptics = UIImpactFeedbackGenerator(style: .light)

    private var touchOrigin: CGPoint = .zero
    private var activeDirection: String? = nil
    private var didDragFire: Bool = false
    private var delayWorkItem: DispatchWorkItem?
    private var repeatTimer: Timer?

    private let symbolCfg = UIImage.SymbolConfiguration(pointSize: 15, weight: .semibold)
    private let idleCfg = UIImage.SymbolConfiguration(pointSize: 14.5, weight: .medium)

    init(parentScrollView: UIScrollView?, onDirection: @escaping (String) -> Void) {
        self.parentScrollView = parentScrollView
        self.onDirection = onDirection
        super.init(frame: .zero)

        isExclusiveTouch = true
        isUserInteractionEnabled = true
        layer.cornerRadius = 8
        layer.cornerCurve = .continuous
        backgroundColor = UIColor.secondarySystemFill

        iconView.contentMode = .center
        iconView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(iconView)
        NSLayoutConstraint.activate([
            iconView.centerXAnchor.constraint(equalTo: centerXAnchor),
            iconView.centerYAnchor.constraint(equalTo: centerYAnchor),
        ])
        updateVisual(direction: nil, pressed: false)
    }

    required init?(coder: NSCoder) { fatalError() }

    deinit {
        stopRepeat()
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        parentScrollView?.isScrollEnabled = false
        touchOrigin = touch.location(in: self)
        activeDirection = nil
        didDragFire = false
        haptics.prepare()
        updateVisual(direction: nil, pressed: true)
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let touch = touches.first else { return }
        let pt = touch.location(in: self)
        let dx = pt.x - touchOrigin.x
        let dy = pt.y - touchOrigin.y
        let dist = hypot(dx, dy)

        if dist < 8 {
            if activeDirection != nil {
                activeDirection = nil
                stopRepeat()
                updateVisual(direction: nil, pressed: true)
            }
            return
        }

        let dir: String = if abs(dx) >= abs(dy) {
            dx > 0 ? "right" : "left"
        } else {
            dy > 0 ? "down" : "up"
        }

        if dir != activeDirection {
            activeDirection = dir
            didDragFire = true
            fire(dir)
            updateVisual(direction: dir, pressed: true)
            scheduleRepeat(for: dir)
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        if !didDragFire, let touch = touches.first {
            // Quick tap without drag -> infer direction from tapped quadrant
            let pt = touch.location(in: self)
            let dx = pt.x - bounds.midX
            let dy = pt.y - bounds.midY
            let dir: String = if abs(dx) >= abs(dy) {
                dx >= 0 ? "right" : "left"
            } else {
                dy >= 0 ? "down" : "up"
            }
            fire(dir)
        }
        resetState()
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        resetState()
    }

    private func fire(_ dir: String) {
        haptics.impactOccurred(intensity: 0.65)
        onDirection(dir)
    }

    private func scheduleRepeat(for dir: String) {
        stopRepeat()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.activeDirection == dir else { return }
            self.repeatTimer = Timer.scheduledTimer(withTimeInterval: 0.075, repeats: true) { [weak self] _ in
                guard let self, self.activeDirection == dir else { return }
                self.onDirection(dir)
            }
        }
        delayWorkItem = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.30, execute: work)
    }

    private func stopRepeat() {
        delayWorkItem?.cancel()
        delayWorkItem = nil
        repeatTimer?.invalidate()
        repeatTimer = nil
    }

    private func resetState() {
        stopRepeat()
        activeDirection = nil
        didDragFire = false
        parentScrollView?.isScrollEnabled = true
        updateVisual(direction: nil, pressed: false)
    }

    private func updateVisual(direction: String?, pressed: Bool) {
        if let dir = direction {
            let name: String = switch dir {
            case "up": "arrow.up"
            case "down": "arrow.down"
            case "left": "arrow.left"
            default: "arrow.right"
            }
            iconView.image = UIImage(systemName: name, withConfiguration: symbolCfg)
            iconView.tintColor = .white
            backgroundColor = UIColor.systemBlue
        } else {
            iconView.image = UIImage(systemName: "arrow.up.and.down.and.arrow.left.and.right", withConfiguration: idleCfg)
            iconView.tintColor = .label
            backgroundColor = pressed ? UIColor.tertiarySystemFill : UIColor.secondarySystemFill
        }
    }
}
