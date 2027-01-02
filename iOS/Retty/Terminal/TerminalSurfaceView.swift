import Combine
import CoreGraphics
import CoreText
import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

extension Notification.Name {
    static let rettyKeyboardAccessoryFrameChanged = Notification.Name("RettyKeyboardAccessoryFrameChanged")
    static let rettyTerminalFocusDirectSurface = Notification.Name("RettyTerminalFocusDirectSurface")
    static let rettyTerminalFocusInputField = Notification.Name("RettyTerminalFocusInputField")
}

/// Custom `UIInputView` tracking its live screen-space top edge so views riding above the keyboard
/// (such as iPhone's `SessionLayoutIndicatorBar`) never overlap the 46pt accessory bar even when
/// iOS delivers a keyboard frame notification that omits `inputAccessoryView`.
final class RettyAccessoryInputView: UIInputView {
    static weak var active: RettyAccessoryInputView?
    private var lastReportedScreenMinY: CGFloat = -1

    override func didMoveToWindow() {
        super.didMoveToWindow()
        if window != nil {
            Self.active = self
            notifyFrameIfChanged()
        } else if Self.active === self {
            Self.active = nil
            lastReportedScreenMinY = -1
            NotificationCenter.default.post(name: .rettyKeyboardAccessoryFrameChanged, object: self)
        }
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if window != nil {
            Self.active = self
            notifyFrameIfChanged()
        }
    }

    private func notifyFrameIfChanged() {
        guard window != nil, !isHidden, bounds.height > 1 else { return }
        let minY = convert(bounds, to: nil).minY
        if abs(minY - lastReportedScreenMinY) > 0.5 {
            lastReportedScreenMinY = minY
            NotificationCenter.default.post(name: .rettyKeyboardAccessoryFrameChanged, object: self)
        }
    }
}

/// Hardware-backed native iOS terminal surface rendering `libghostty-vt` frames from `retty-core`.
/// Supports full CJK IME (`UITextInput`), hardware keyboard Kitty encoding, pixel-snapped coalesced
/// cell backgrounds (zero seams on dark TUIs), Kitty Graphics, scrollback inertia, selection, and pinch zoom.
final class RettyTerminalUIView: UIView, UITextInput, UIGestureRecognizerDelegate, PHPickerViewControllerDelegate {
    /// Returns the highest (smallest Y) docked keyboard/accessory edge in `keyWindow` coordinates.
    static func effectiveKeyboardTopInWindow(_ keyWindow: UIWindow, fallbackMinY: CGFloat) -> CGFloat {
        guard let owner = Self.activeKeyboardOwner,
              owner.isFirstResponder,
              owner.isActivePane,
              let bar = RettyAccessoryInputView.active,
              bar === owner.customAccessoryView,
              bar.window != nil,
              !bar.isHidden,
              bar.bounds.height > 1
        else { return fallbackMinY }
        let rectInScreen = bar.convert(bar.bounds, to: nil)
        let rectInWin = keyWindow.convert(rectInScreen, from: nil)
        if rectInWin.minY > 40 && rectInWin.minY < keyWindow.bounds.height - 1 {
            return min(fallbackMinY, rectInWin.minY)
        }
        return fallbackMinY
    }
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
    /// Human-readable label of another peer client currently owning this pane's PTY size (`nil` when owned by us or unset).
    var peerOwner: String? = nil {
        didSet {
            if oldValue != peerOwner {
                if peerOwner != nil {
                    lastSentCols = 0
                    lastSentRows = 0
                } else {
                    scheduleResize(immediate: false)
                }
                reportSizeMismatchIfNeeded()
            }
        }
    }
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
    var copyOnSelect: Bool = true
    var keyboardVisible: Bool = false {
        didSet {
            if oldValue != keyboardVisible {
                if !keyboardVisible && keyboardPanOffsetY != 0 {
                    keyboardPanOffsetY = 0
                    setNeedsDisplay()
                }
                scheduleResize(immediate: false)
            }
        }
    }
    var ctrlArmed: Bool = false { didSet { updateAccessoryModButtons() } }
    var altArmed: Bool = false { didSet { updateAccessoryModButtons() } }
    var inputFieldEnabled: Bool = false { didSet { updateAccessoryModButtons() } }

    var onConsumeStickyMods: (() -> Void)?
    var onSelectionModeChanged: ((Bool) -> Void)?
    var onTextCopied: ((String) -> Void)?
    var onToastMessage: ((String) -> Void)?
    var onFontSizeChanged: ((Float) -> Void)?
    var onOpenUrl: ((URL) -> Void)?
    var onOpenTerminalLink: ((DetectedTerminalLink) -> Void)?
    var onOpenKittyImage: ((UIImage, String) -> Void)?
    var onFocusRequested: (() -> Void)?
    var onInterceptImeRequest: (() -> Void)?
    var onToggleCtrl: (() -> Void)?
    var onToggleAlt: (() -> Void)?
    var onToggleInputField: (() -> Void)?
    var onSizeMismatchChanged: ((Bool, Int, Int) -> Void)?

    private var lastTakeoverAt: Date?
    private var pendingAutoTakeover: Bool = false
    private var lastReportedMismatch: (Bool, Int, Int) = (false, 0, 0)
    var onClearTerminal: (() -> Void)?

    private var frameData: TerminalFrame?
    private var lastFrameGen: UInt64 = 0
    private var fontSizePt: CGFloat = 13
    private var cellWidth: CGFloat = 8
    private var cellHeight: CGFloat = 17
    private var ascentPt: CGFloat = 13
    private var baselineOffset: CGFloat = 13
    private enum SelectionHandle { case start, end }
    private var panX: CGFloat = 0
    private var selecting: Bool = false
    private var isDraggingSelection: Bool = false
    private var draggingHandle: SelectionHandle? = nil
    private var lastSelectionDragPt: CGPoint = .zero
    private var selectionAutoScrollTimer: Timer?
    private var selectionAutoScrollDelta: Int32 = 0
    private var pendingResizeAfterSelection: Bool = false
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
    private var keyboardPanOffsetY: CGFloat = 0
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
    private static weak var pendingKeyboardTransferTarget: RettyTerminalUIView?

    static var hasActiveKeyboardOwner: Bool {
        guard let owner = activeKeyboardOwner else { return false }
        return owner.isFirstResponder && owner.window != nil
    }

    static func resignActiveKeyboardOwner() {
        pendingKeyboardTransferTarget = nil
        if let owner = activeKeyboardOwner {
            activeKeyboardOwner = nil
            if owner.isFirstResponder {
                _ = owner.resignFirstResponder()
            }
        }
    }

    static func clearPendingKeyboardTransfer() {
        pendingKeyboardTransferTarget = nil
    }

    // Accessory bar modifier buttons
    private weak var ctrlButton: UIButton?
    private weak var altButton: UIButton?
    private weak var inputFieldButton: UIButton?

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
            if Self.pendingKeyboardTransferTarget === self {
                Self.pendingKeyboardTransferTarget = nil
            }
            reclaimWidthIfNeeded()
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

    override func willMove(toWindow newWindow: UIWindow?) {
        if newWindow == nil {
            if Self.pendingKeyboardTransferTarget === self {
                Self.pendingKeyboardTransferTarget = nil
            }
            if isFirstResponder {
                _ = resignFirstResponder()
            } else if Self.activeKeyboardOwner === self {
                Self.activeKeyboardOwner = nil
            }
        }
        super.willMove(toWindow: newWindow)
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
        NotificationCenter.default.removeObserver(self)
        displayLink?.invalidate()
        fallbackTimer?.invalidate()
        selectionAutoScrollTimer?.invalidate()
        dirtyCancellable?.cancel()
    }

    private func commonInit() {
        isOpaque = true
        contentMode = .topLeft
        clipsToBounds = true
        kittyCache.countLimit = 16
        updateFontMetrics()
        setupGestures()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleWillEnterForeground),
            name: UIApplication.willEnterForegroundNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleWillEnterForeground),
            name: UIApplication.didBecomeActiveNotification,
            object: nil
        )
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleFocusDirectSurface(_:)),
            name: .rettyTerminalFocusDirectSurface,
            object: nil
        )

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
            if selecting && hitTestSelectionHandle(pan.location(in: self)) != nil {
                return true
            }
            // Never steal left-edge swipes from UINavigationController's interactive pop gesture
            if !selecting && pan.location(in: self).x < 28 { return false }
            let v = pan.velocity(in: self)
            if fitWidth {
                return abs(v.y) > abs(v.x) * 1.15 && abs(v.y) > 5
            } else {
                if abs(v.y) > abs(v.x) * 1.15 { return true }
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
        let wasActive = self.isActivePane
        let becameActive = !wasActive && active
        let becameInactive = wasActive && !active
        self.hostId = hostId
        self.sessionId = sessionId
        self.blockId = blockId
        self.isActivePane = active

        if changed {
            lastFrameGen = 0
            lastSentCols = 0
            lastSentRows = 0
            panX = 0
            keyboardPanOffsetY = 0
            selecting = false
            isDraggingSelection = false
            draggingHandle = nil
            pendingResizeAfterSelection = false
            stopSelectionAutoScroll()
            stopFling()
            RettyBridge.shared.ensureTerminal(hostId: hostId, sessionId: sessionId, blockId: blockId)
            refreshFrame(force: true)
            if active {
                triggerAutoTakeoverOnFocus()
            }
        } else if becameActive {
            triggerAutoTakeoverOnFocus()
            refreshFrame(force: true)
        }

        // If keyboard is already open on another pane, transfer focus seamlessly to the newly active pane.
        // If this terminal became inactive and no other terminal claims keyboard focus on the next runloop
        // (e.g., user swiped to a Chat pane or toggled Chat mode), resign first responder so the terminal
        // keyboard helper bar and hidden terminal input do not linger.
        if (becameActive || (changed && active)),
           let owner = Self.activeKeyboardOwner,
           owner !== self,
           owner.isFirstResponder {
            Self.pendingKeyboardTransferTarget = self
            DispatchQueue.main.async { [weak self] in
                guard let self else { return }
                if Self.pendingKeyboardTransferTarget === self {
                    Self.pendingKeyboardTransferTarget = nil
                }
                guard self.isActivePane, self.window != nil else { return }
                if !self.isFirstResponder {
                    _ = self.becomeFirstResponder()
                }
            }
        } else if becameInactive {
            if Self.pendingKeyboardTransferTarget === self {
                Self.pendingKeyboardTransferTarget = nil
            }
            if isFirstResponder || Self.activeKeyboardOwner === self {
                DispatchQueue.main.async { [weak self] in
                    guard let self, !self.isActivePane else { return }
                    if let target = Self.pendingKeyboardTransferTarget,
                       target !== self,
                       target.isActivePane,
                       target.window != nil {
                        _ = target.becomeFirstResponder()
                        if Self.pendingKeyboardTransferTarget === target {
                            Self.pendingKeyboardTransferTarget = nil
                        }
                        return
                    }
                    if self.isFirstResponder {
                        _ = self.resignFirstResponder()
                    } else if Self.activeKeyboardOwner === self {
                        Self.activeKeyboardOwner = nil
                    }
                }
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
            if pendingAutoTakeover && isActivePane && fitWidth && !selecting {
                pendingAutoTakeover = false
                takeOverSize()
            } else {
                scheduleResize(immediate: false)
            }
            reportSizeMismatchIfNeeded()
        }
    }

    @objc private func handleWillEnterForeground() {
        if isActivePane && fitWidth && !selecting && window != nil {
            triggerAutoTakeoverOnFocus()
        } else {
            reclaimWidthIfNeeded()
        }
    }

    /// Automatically claim PTY size ownership when a pane becomes active/focused or the app returns
    /// to foreground, deferring until `layoutSubviews` if bounds are not ready yet.
    private func triggerAutoTakeoverOnFocus() {
        guard fitWidth, !selecting, !hostId.isEmpty, !sessionId.isEmpty, !blockId.isEmpty else { return }
        if bounds.width > 0 && bounds.height > 0 {
            pendingAutoTakeover = false
            let recentlyTakenOver = lastTakeoverAt.map { Date().timeIntervalSince($0) < 0.2 } ?? false
            if !recentlyTakenOver {
                takeOverSize()
            }
        } else {
            pendingAutoTakeover = true
        }
    }

    private func desiredGridSize() -> (cols: UInt16, rows: UInt16)? {
        guard bounds.width > 0, bounds.height > 0 else { return nil }
        let usableW = max(bounds.width - padH * 2, 1)
        let usableH = max(bounds.height - padV * 2, 1)
        let cols = UInt16(min(max(Int(floor(usableW / cellWidth)), 24), 400))
        let rows = UInt16(min(max(Int(floor(usableH / cellHeight)), 5), 200))
        return (cols, rows)
    }

    /// Reclaims exact full viewport width whenever the remote PTY was resized without an active peer owner
    /// or attached at a stale width, triggered on reconnect/foreground. Respects active `peerOwner`.
    private func reclaimWidthIfNeeded() {
        guard peerOwner == nil else {
            reportSizeMismatchIfNeeded()
            return
        }
        guard (isActivePane || resizeEvenWhenInactive), fitWidth, !selecting else { return }
        guard let (cols, _) = desiredGridSize() else { return }
        if let f = frameData, f.cols != Int(cols) {
            scheduleResize(immediate: true)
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
        let prevStatus = frameData?.statusCode
        frameData = decoded
        lastFrameGen = decoded.frameGen
        // When a stream finishes attaching/reconnecting and delivers its initial snapshot,
        // ensure the remote PTY is resized to our exact viewport width unless owned by another peer.
        if prevStatus != 1 && decoded.statusCode == 1 {
            reclaimWidthIfNeeded()
        }
        reportSizeMismatchIfNeeded()
        setNeedsDisplay()
    }

    private func reportSizeMismatchIfNeeded() {
        guard let f = frameData,
              f.statusCode == 1,
              f.cols > 0,
              f.rows > 0,
              let (desiredCols, desiredRows) = desiredGridSize()
        else {
            if lastReportedMismatch.0 {
                lastReportedMismatch = (false, 0, 0)
                onSizeMismatchChanged?(false, 0, 0)
            }
            return
        }
        let colsDiff = f.cols != Int(desiredCols)
        let rowsDiff = f.rows != Int(desiredRows)
        let show = colsDiff || rowsDiff
        let next = (show, f.cols, f.rows)
        if next != lastReportedMismatch {
            lastReportedMismatch = next
            onSizeMismatchChanged?(next.0, next.1, next.2)
        }
    }

    /// Explicitly claim PTY ownership and fit this terminal to the device's viewport size.
    func takeOverSize() {
        guard !hostId.isEmpty, !sessionId.isEmpty, !blockId.isEmpty else { return }
        guard let (cols, rows) = desiredGridSize() else { return }
        lastSentCols = cols
        lastSentRows = rows
        lastTakeoverAt = Date()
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

    /// Take over PTY size ownership on user keyboard/paste input when another peer owns or sized the pane.
    private func ensureSizeOwnershipOnInput() {
        guard !hostId.isEmpty, !sessionId.isEmpty, !blockId.isEmpty else { return }
        let recentlyTakenOver = lastTakeoverAt.map { Date().timeIntervalSince($0) < 0.25 } ?? false
        if fitWidth, let (cols, rows) = desiredGridSize(), let f = frameData, f.statusCode == 1 {
            let dimsDiffer = f.cols != Int(cols) || f.rows != Int(rows)
            if dimsDiffer {
                if !(recentlyTakenOver && lastSentCols == cols && lastSentRows == rows) {
                    takeOverSize()
                }
                return
            }
        }
        if peerOwner != nil && !recentlyTakenOver {
            lastTakeoverAt = Date()
            RettyBridge.shared.ownBlock(hostId: hostId, sessionId: sessionId, blockId: blockId)
        }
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
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.10, execute: item)
        }
    }

    private func performResizeIfNeeded() {
        guard (isActivePane || resizeEvenWhenInactive), fitWidth, bounds.width > 0, bounds.height > 0 else { return }
        guard !hostId.isEmpty, !sessionId.isEmpty, !blockId.isEmpty else { return }
        // Respect another peer's active size ownership on passive view/layout; explicit tap on the
        // "Take over" pill or typing/pasting transfers ownership cleanly.
        if peerOwner != nil {
            lastSentCols = 0
            lastSentRows = 0
            reportSizeMismatchIfNeeded()
            return
        }
        // Never resize the remote PTY while the user is selecting text in scrollback,
        // because PTY reflow snaps the viewport back to the bottom.
        if selecting {
            pendingResizeAfterSelection = true
            return
        }
        guard let (cols, rows) = desiredGridSize() else { return }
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
            takeOver: false
        )
    }

    private func lastNonEmptyRow(frame f: TerminalFrame) -> Int {
        let cols = f.cols
        let rows = f.rows
        let totalCells = f.cellOffsets.count
        guard cols > 0, rows > 0, totalCells > 0 else { return -1 }
        for r in stride(from: rows - 1, through: 0, by: -1) {
            let rowStart = r * cols
            for c in 0..<cols {
                let idx = rowStart + c
                if idx >= totalCells { break }
                let flags = f.cellFlags[idx]
                if (flags & CellFlags.inverse) != 0 { return r }
                if (flags & CellFlags.bgCustom) != 0 && f.cellBg[idx] != f.defaultBg { return r }
                if (flags & CellFlags.invisible) == 0 && f.cellLens[idx] > 0 {
                    if let b = f.cellAsciiByte(idx), b == 0x20 { continue }
                    return r
                }
            }
        }
        return -1
    }

    private func maxKeyboardOverflowY(frame f: TerminalFrame) -> CGFloat {
        let visibleBottom = bounds.height - padV
        guard visibleBottom > padV, f.viewportActive, f.rows > 0 else { return 0 }
        let contentH = CGFloat(f.rows) * cellHeight
        guard padV + contentH > visibleBottom + 1 else { return 0 }
        let visibleRows = max(1, Int(floor((visibleBottom - padV) / cellHeight)))
        let lastContent = lastNonEmptyRow(frame: f)
        let cursorRow = min(max(f.cursorY, 0), f.rows - 1)
        let targetRow: Int
        if f.cursorVisible {
            let bottomRow = max(cursorRow, lastContent)
            if bottomRow - cursorRow < max(1, visibleRows - 1) {
                // Keep both the cursor AND the bottom-most content/footer row completely visible above the keyboard
                targetRow = bottomRow
            } else {
                // Cursor is high above the bottom (e.g. editing near top of vim); keep cursor in view
                targetRow = min(f.rows - 1, cursorRow + (f.isAltScreen ? 2 : 1))
            }
        } else {
            targetRow = lastContent >= 0 ? lastContent : cursorRow
        }
        let targetBottom = padV + CGFloat(targetRow + 1) * cellHeight
        return max(0, targetBottom - visibleBottom)
    }

    private func effectiveVerticalOriginY(frame f: TerminalFrame) -> CGFloat {
        // Keep the active cursor / bottom prompt visible if the remote PTY is taller than our
        // current view bounds (e.g. while the soft keyboard is up or mid-split-drag) without
        // sending a flashing remote SIGWINCH resize.
        let baseY = padV + visualScrollOffsetY
        let overflow = maxKeyboardOverflowY(frame: f)
        if overflow > 0 {
            let clampedPan = min(max(keyboardPanOffsetY, 0), overflow)
            return baseY - overflow + clampedPan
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

    @objc private func handleFocusDirectSurface(_ note: Notification) {
        guard let target = note.object as? String,
              target == "\(hostId):\(blockId)",
              isActivePane,
              window != nil
        else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self, self.isActivePane, self.window != nil else { return }
            _ = self.becomeFirstResponder()
        }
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

        if let intercept = onInterceptImeRequest {
            intercept()
        } else if !isFirstResponder {
            becomeFirstResponder()
        }
        if fitWidth {
            triggerAutoTakeoverOnFocus()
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

    private func normalizedSelectionBounds(frame f: TerminalFrame) -> (sc: Int, sr: Int, ec: Int, er: Int)? {
        guard f.hasSelection else { return nil }
        var sc = f.selStartCol
        var sr = f.selStartRow
        var ec = f.selEndCol
        var er = f.selEndRow
        if sr > er || (sr == er && sc > ec) {
            swap(&sr, &er)
            swap(&sc, &ec)
        }
        return (sc, sr, ec, er)
    }

    private func selectionHandlePoints(frame f: TerminalFrame) -> (start: CGPoint, end: CGPoint)? {
        guard let b = normalizedSelectionBounds(frame: f) else { return nil }
        let ox = padH - panX
        let oy = effectiveVerticalOriginY(frame: f)
        let startPt = CGPoint(
            x: ox + CGFloat(b.sc) * cellWidth,
            y: oy + CGFloat(b.sr) * cellHeight - 4
        )
        let endPt = CGPoint(
            x: ox + CGFloat(b.ec + 1) * cellWidth,
            y: oy + CGFloat(b.er + 1) * cellHeight + 4
        )
        return (startPt, endPt)
    }

    private func hitTestSelectionHandle(_ pt: CGPoint) -> SelectionHandle? {
        guard let f = frameData, let handles = selectionHandlePoints(frame: f) else { return nil }
        let dStart = hypot(pt.x - handles.start.x, pt.y - handles.start.y)
        let dEnd = hypot(pt.x - handles.end.x, pt.y - handles.end.y)
        let hitRadius: CGFloat = 30
        if dStart <= hitRadius || dEnd <= hitRadius {
            return dStart < dEnd ? .start : .end
        }
        return nil
    }

    private func copyCurrentSelectionIfEnabled() {
        guard copyOnSelect else { return }
        if let txt = RettyBridge.shared.selectionText(hostId: hostId, blockId: blockId), !txt.isEmpty {
            UIPasteboard.general.string = txt
            trackpadHaptics.selectionChanged()
            onTextCopied?(txt)
        }
    }

    private func updateSelectionAutoScroll(for pt: CGPoint) {
        let edgeZone: CGFloat = 44
        let delta: Int32
        if pt.y < edgeZone {
            delta = pt.y < 16 ? -2 : -1
        } else if pt.y > bounds.height - edgeZone {
            delta = pt.y > bounds.height - 16 ? 2 : 1
        } else {
            delta = 0
        }
        selectionAutoScrollDelta = delta
        if delta == 0 {
            stopSelectionAutoScroll()
            return
        }
        if selectionAutoScrollTimer == nil {
            selectionAutoScrollTimer = Timer.scheduledTimer(withTimeInterval: 0.075, repeats: true) { [weak self] _ in
                guard let self, self.isDraggingSelection, self.selectionAutoScrollDelta != 0 else {
                    self?.stopSelectionAutoScroll()
                    return
                }
                let (col, row) = self.pointToCell(self.lastSelectionDragPt)
                RettyBridge.shared.scrollTerminal(
                    hostId: self.hostId,
                    sessionId: self.sessionId,
                    blockId: self.blockId,
                    col: col,
                    row: row,
                    deltaLines: self.selectionAutoScrollDelta
                )
                let (uCol, uRow) = self.pointToCell(self.lastSelectionDragPt)
                RettyBridge.shared.selectionUpdate(hostId: self.hostId, blockId: self.blockId, col: uCol, row: uRow)
                self.refreshFrame(force: true)
            }
        }
    }

    private func stopSelectionAutoScroll() {
        selectionAutoScrollTimer?.invalidate()
        selectionAutoScrollTimer = nil
        selectionAutoScrollDelta = 0
    }

    @objc private func handleLongPress(_ gr: UILongPressGestureRecognizer) {
        let pt = gr.location(in: self)
        let (col, row) = pointToCell(pt)
        switch gr.state {
        case .began:
            stopFling()
            selecting = true
            isDraggingSelection = true
            draggingHandle = .end
            lastSelectionDragPt = pt
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            onSelectionModeChanged?(true)
            RettyBridge.shared.selectionBegin(hostId: hostId, blockId: blockId, col: col, row: row, granularity: 1)
            refreshFrame(force: true)
        case .changed:
            lastSelectionDragPt = pt
            RettyBridge.shared.selectionUpdate(hostId: hostId, blockId: blockId, col: col, row: row)
            refreshFrame(force: true)
            updateSelectionAutoScroll(for: pt)
        case .ended, .cancelled, .failed:
            stopSelectionAutoScroll()
            isDraggingSelection = false
            draggingHandle = nil
            if gr.state == .ended {
                copyCurrentSelectionIfEnabled()
            }
        default:
            break
        }
    }

    @objc private func handlePan(_ gr: UIPanGestureRecognizer) {
        let pt = gr.location(in: self)
        let trans = gr.translation(in: self)
        gr.setTranslation(.zero, in: self)

        if gr.state == .began {
            stopFling()
            if selecting, let handle = hitTestSelectionHandle(pt) {
                isDraggingSelection = true
                draggingHandle = handle
                lastSelectionDragPt = pt
                if handle == .start, let f = frameData, let b = normalizedSelectionBounds(frame: f) {
                    // Anchor at the opposite end so dragging the start handle extends from the start
                    RettyBridge.shared.selectionBegin(
                        hostId: hostId,
                        blockId: blockId,
                        col: UInt16(max(0, b.ec)),
                        row: UInt16(max(0, b.er)),
                        granularity: 0
                    )
                    let (col, row) = pointToCell(pt)
                    RettyBridge.shared.selectionUpdate(hostId: hostId, blockId: blockId, col: col, row: row)
                    refreshFrame(force: true)
                }
                return
            }
            scrollAccumPt = 0
            visualScrollOffsetY = 0
        }

        if isDraggingSelection {
            switch gr.state {
            case .changed:
                lastSelectionDragPt = pt
                let (col, row) = pointToCell(pt)
                RettyBridge.shared.selectionUpdate(hostId: hostId, blockId: blockId, col: col, row: row)
                refreshFrame(force: true)
                updateSelectionAutoScroll(for: pt)
            case .ended, .cancelled, .failed:
                stopSelectionAutoScroll()
                isDraggingSelection = false
                draggingHandle = nil
                if gr.state == .ended {
                    copyCurrentSelectionIfEnabled()
                }
            default:
                break
            }
            return
        }

        // Desktop-Width horizontal pan
        if !fitWidth, abs(trans.x) > abs(trans.y) * 1.15, let f = frameData {
            let contentW = CGFloat(f.cols) * cellWidth
            let maxPan = max(0, contentW - bounds.width + padH * 2)
            panX = min(max(panX - trans.x, 0), maxPan)
            setNeedsDisplay()
            return
        }

        // Vertical scroll (works seamlessly both normally AND while selection is active!)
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
        // If the active screen is vertically shifted above the keyboard, let local pan smoothly
        // reveal upper active rows (especially when scrollbackRows == 0) before scrolling scrollback.
        var remainingPt = deltaPt
        if let f = frameData, !f.mouseTracking, !f.isAltScreen {
            let overflow = maxKeyboardOverflowY(frame: f)
            if overflow > 0 {
                if remainingPt < 0 && f.viewportActive && keyboardPanOffsetY < overflow {
                    // Swiping down to see lines above: reveal hidden top rows of active screen first
                    let take = min(-remainingPt, overflow - keyboardPanOffsetY)
                    keyboardPanOffsetY += take
                    remainingPt += take
                    setNeedsDisplay()
                    if abs(remainingPt) < 0.01 { return }
                } else if remainingPt > 0 && f.viewportActive && keyboardPanOffsetY > 0 {
                    // Swiping up to return toward cursor: pan back down first
                    let take = min(remainingPt, keyboardPanOffsetY)
                    keyboardPanOffsetY -= take
                    remainingPt -= take
                    setNeedsDisplay()
                    if abs(remainingPt) < 0.01 { return }
                }
            }
        }

        let isNormalScrollback = frameData.map { !$0.mouseTracking && !$0.isAltScreen && $0.scrollbackRows > 0 } ?? false
        let stepH = (smoothScrolling && !isNormalScrollback) ? max(cellHeight * 0.8, 10) : cellHeight

        scrollAccumPt += remainingPt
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
            // (viewportOffset == 0 is top of scrollback, viewportActive is bottom)
            let atBottom = f.viewportActive && scrollAccumPt > 0
            let atTop = f.viewportOffset == 0 && scrollAccumPt < 0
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

    func syncSelectionActive(_ active: Bool) {
        if !active && selecting {
            selecting = false
            isDraggingSelection = false
            draggingHandle = nil
            stopSelectionAutoScroll()
            refreshFrame(force: true)
            if pendingResizeAfterSelection {
                pendingResizeAfterSelection = false
                scheduleResize(immediate: false)
            }
        }
    }

    func clearSelection() {
        stopSelectionAutoScroll()
        isDraggingSelection = false
        draggingHandle = nil
        if selecting {
            selecting = false
            onSelectionModeChanged?(false)
        }
        RettyBridge.shared.selectionClear(hostId: hostId, blockId: blockId)
        refreshFrame(force: true)
        if pendingResizeAfterSelection {
            pendingResizeAfterSelection = false
            scheduleResize(immediate: false)
            reportSizeMismatchIfNeeded()
        }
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
        if keyboardPanOffsetY != 0 {
            keyboardPanOffsetY = 0
            setNeedsDisplay()
        }
        ensureSizeOwnershipOnInput()
        RettyBridge.shared.sendKey(hostId: hostId, sessionId: sessionId, blockId: blockId, keyName: "backspace", mods: 0)
    }

    private func sendTextWithStickyMods(_ raw: String) {
        guard !raw.isEmpty, !hostId.isEmpty, !blockId.isEmpty else { return }
        ensureSizeOwnershipOnInput()
        if keyboardPanOffsetY != 0 {
            keyboardPanOffsetY = 0
            setNeedsDisplay()
        }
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
            // Hardware Cmd+V -> paste clipboard image or text directly into terminal
            if key.modifierFlags.contains(.command),
               !key.modifierFlags.contains(.control),
               !key.modifierFlags.contains(.alternate),
               key.charactersIgnoringModifiers.lowercased() == "v" {
                pasteFromClipboard()
                handled = true
                continue
            }
            // Let system/app Cmd shortcuts and any user-bound Ctrl/Alt app shortcuts pass through to `.commands`
            if key.modifierFlags.contains(.command) || ActiveShortcutRegistry.shared.contains(key) { continue }
            var mods: UInt16 = 0
            if key.modifierFlags.contains(.shift) { mods |= 1 }
            if key.modifierFlags.contains(.control) || ctrlArmed { mods |= 2 }
            if key.modifierFlags.contains(.alternate) || altArmed { mods |= 4 }

            if let named = mapUIKeyCodeToGhostty(key.keyCode) {
                let utf8 = (mods & (2 | 4)) == 0 ? key.characters : ""
                ensureSizeOwnershipOnInput()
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
                ensureSizeOwnershipOnInput()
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
            y: effectiveVerticalOriginY(frame: f) + CGFloat(f.cursorY) * cellHeight,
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
        let bar = RettyAccessoryInputView(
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

        // Pinned right-side Quick Toggle (Input Field) + Hide Keyboard button
        let inputBtn = makeSymbolButton(
            systemName: "square.and.pencil",
            pointSize: 15,
            minWidth: 38
        ) { [weak self] in
            self?.onToggleInputField?()
        }
        inputBtn.setImage(RettyIcons.editNoteUIImage(size: 18), for: .normal)
        inputBtn.translatesAutoresizingMaskIntoConstraints = false
        bar.addSubview(inputBtn)
        inputFieldButton = inputBtn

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

            inputBtn.trailingAnchor.constraint(equalTo: dismissBtn.leadingAnchor, constant: -5),
            inputBtn.centerYAnchor.constraint(equalTo: bar.centerYAnchor),
            inputBtn.heightAnchor.constraint(equalToConstant: 34),
            inputBtn.widthAnchor.constraint(equalToConstant: 38),

            divider.trailingAnchor.constraint(equalTo: inputBtn.leadingAnchor, constant: -6),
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

        // Paste (supports both clipboard images & text), Photo Picker, Interrupt, EOF, Clear, & quick shell symbols
        _ = addSymbol("doc.on.clipboard", pointSize: 14) { [weak self] in
            self?.pasteFromClipboard()
        }
        _ = addSymbol("photo", pointSize: 14) { [weak self] in
            self?.presentPhotoPicker()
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
        inputFieldButton?.backgroundColor = inputFieldEnabled ? UIColor.systemBlue : UIColor.secondarySystemFill
        inputFieldButton?.tintColor = inputFieldEnabled ? .white : .label
    }

    private func sendNamedKey(_ name: String, mods: UInt16) {
        if keyboardPanOffsetY != 0 {
            keyboardPanOffsetY = 0
            setNeedsDisplay()
        }
        ensureSizeOwnershipOnInput()
        RettyBridge.shared.sendKey(hostId: hostId, sessionId: sessionId, blockId: blockId, keyName: name, mods: mods)
    }

    private func sendRaw(_ text: String) {
        if keyboardPanOffsetY != 0 {
            keyboardPanOffsetY = 0
            setNeedsDisplay()
        }
        ensureSizeOwnershipOnInput()
        RettyBridge.shared.sendText(hostId: hostId, sessionId: sessionId, blockId: blockId, text: text)
    }

    // MARK: - Clipboard Paste (Images + Text) & Photo Library Upload
    override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
        if action == #selector(paste(_:)) {
            return UIPasteboard.general.hasImages || UIPasteboard.general.hasStrings
        }
        return super.canPerformAction(action, withSender: sender)
    }

    override func paste(_ sender: Any?) {
        pasteFromClipboard()
    }

    func pasteFromClipboard() {
        guard !hostId.isEmpty, !sessionId.isEmpty, !blockId.isEmpty else { return }
        if keyboardPanOffsetY != 0 {
            keyboardPanOffsetY = 0
            setNeedsDisplay()
        }

        let pb = UIPasteboard.general
        let textStr = pb.string
        let hasNonEmptyText = !(textStr?.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ?? true)

        // Prefer image upload when clipboard contains an image and no plain text (e.g. screenshots,
        // Photos "Copy Photo", Safari "Copy Image", or Universal Clipboard image from Mac).
        if pb.hasImages && !hasNonEmptyText {
            if let (name, data) = extractPasteboardImage(pb) {
                uploadImageAttachment(name: name, data: data)
                return
            }
        }

        if let str = textStr, !str.isEmpty {
            ensureSizeOwnershipOnInput()
            RettyBridge.shared.sendPaste(hostId: hostId, sessionId: sessionId, blockId: blockId, text: str)
            return
        }

        // Fallback: clipboard had an image alongside empty/whitespace string
        if let (name, data) = extractPasteboardImage(pb) {
            uploadImageAttachment(name: name, data: data)
        }
    }

    private func extractPasteboardImage(_ pb: UIPasteboard) -> (String, Data)? {
        let stamp = Int(Date().timeIntervalSince1970)
        // Prefer direct encoded bytes to avoid re-encoding loss or overhead when already compact
        let directTypes: [(String, String)] = [
            (UTType.png.identifier, "png"),
            (UTType.jpeg.identifier, "jpg"),
            (UTType.gif.identifier, "gif"),
            (UTType.webP.identifier, "webp"),
        ]
        for (uti, ext) in directTypes {
            if let raw = pb.data(forPasteboardType: uti), !raw.isEmpty, raw.count <= 10 * 1024 * 1024 {
                return ("clipboard-\(stamp).\(ext)", raw)
            }
        }
        if let img = pb.image {
            return encodeUIImageForUpload(img, baseName: "clipboard-\(stamp)")
        }
        return nil
    }

    private func encodeUIImageForUpload(_ image: UIImage, baseName: String) -> (String, Data)? {
        if let png = image.pngData(), !png.isEmpty, png.count <= 6 * 1024 * 1024 {
            return ("\(baseName).png", png)
        }
        if let jpg = image.jpegData(compressionQuality: 0.88), !jpg.isEmpty {
            return ("\(baseName).jpg", jpg)
        }
        if let png = image.pngData(), !png.isEmpty {
            return ("\(baseName).png", png)
        }
        return nil
    }

    private func uploadImageAttachment(name: String, data: Data) {
        ensureSizeOwnershipOnInput()
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        onToastMessage?(L10n.tr("pane.uploading_image"))
        RettyBridge.shared.attachFile(
            hostId: hostId,
            sessionId: sessionId,
            blockId: blockId,
            name: name,
            data: data
        )
    }

    private func topPresentingViewController() -> UIViewController? {
        var vc = window?.rootViewController
        while let presented = vc?.presentedViewController {
            vc = presented
        }
        return vc
    }

    private func presentPhotoPicker() {
        guard !hostId.isEmpty, !sessionId.isEmpty, !blockId.isEmpty else { return }
        guard let presenter = topPresentingViewController() else { return }
        var cfg = PHPickerConfiguration()
        cfg.filter = .images
        cfg.selectionLimit = 1
        let picker = PHPickerViewController(configuration: cfg)
        picker.delegate = self
        presenter.present(picker, animated: true)
    }

    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
        picker.dismiss(animated: true)
        guard let result = results.first else { return }
        let provider = result.itemProvider
        let stamp = Int(Date().timeIntervalSince1970)
        let hostId = self.hostId
        let sessionId = self.sessionId
        let blockId = self.blockId

        if provider.hasItemConformingToTypeIdentifier(UTType.image.identifier) {
            provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { [weak self] data, _ in
                if let data, !data.isEmpty {
                    let ext: String = {
                        if provider.hasItemConformingToTypeIdentifier(UTType.png.identifier) { return "png" }
                        if provider.hasItemConformingToTypeIdentifier(UTType.gif.identifier) { return "gif" }
                        if provider.hasItemConformingToTypeIdentifier(UTType.webP.identifier) { return "webp" }
                        return "jpg"
                    }()
                    // Convert HEIC/TIFF or huge files to standard JPEG/PNG so remote CLI tools & viewers read them cleanly
                    let isStandard = (ext == "png" || ext == "gif" || ext == "webp")
                        || provider.hasItemConformingToTypeIdentifier(UTType.jpeg.identifier)
                    let uploadPayload: (String, Data)?
                    if isStandard && data.count <= 8 * 1024 * 1024 {
                        uploadPayload = ("photo-\(stamp).\(ext)", data)
                    } else if let img = UIImage(data: data) {
                        uploadPayload = self?.encodeUIImageForUpload(img, baseName: "photo-\(stamp)")
                    } else {
                        uploadPayload = ("photo-\(stamp).\(ext)", data)
                    }
                    if let (name, payload) = uploadPayload {
                        DispatchQueue.main.async {
                            guard let self else { return }
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            self.onToastMessage?(L10n.tr("pane.uploading_image"))
                            RettyBridge.shared.attachFile(
                                hostId: hostId,
                                sessionId: sessionId,
                                blockId: blockId,
                                name: name,
                                data: payload
                            )
                        }
                        return
                    }
                }
                if provider.canLoadObject(ofClass: UIImage.self) {
                    provider.loadObject(ofClass: UIImage.self) { [weak self] obj, _ in
                        guard let img = obj as? UIImage else { return }
                        DispatchQueue.main.async {
                            guard let self, let (name, payload) = self.encodeUIImageForUpload(img, baseName: "photo-\(stamp)") else { return }
                            self.uploadImageAttachment(name: name, data: payload)
                        }
                    }
                }
            }
        }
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

        // Clip terminal grid cleanly above the bottom padV strip so no line can ever bleed
        // into the bottom margin or overlap the bottom tab layout indicator bar.
        ctx.saveGState()
        let contentClip = CGRect(
            x: 0,
            y: 0,
            width: bounds.width,
            height: max(0, bounds.height - padV)
        )
        ctx.clip(to: contentClip)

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

        // Pass 3: Selection highlight (handles drawn after restoring clip so knobs on last row stay crisp)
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

        // Restore contentClip before drawing selection handles so knobs on the bottom row remain unclipped
        ctx.restoreGState()

        if f.hasSelection, selecting, let b = normalizedSelectionBounds(frame: f), let handles = selectionHandlePoints(frame: f) {
            let accent = UIColor(rgb: 0x5B9BF8)
            let stemW: CGFloat = 2.0
            let dotR: CGFloat = 5.0
            ctx.saveGState()
            ctx.setShouldAntialias(true)
            ctx.setFillColor(accent.cgColor)
            ctx.fill(CGRect(
                x: handles.start.x - stemW * 0.5,
                y: oy + CGFloat(b.sr) * cellHeight,
                width: stemW,
                height: cellHeight
            ))
            let startDot = CGRect(x: handles.start.x - dotR, y: handles.start.y - dotR, width: dotR * 2, height: dotR * 2)
            ctx.fillEllipse(in: startDot)
            ctx.setStrokeColor(UIColor.white.withAlphaComponent(0.9).cgColor)
            ctx.setLineWidth(1.25)
            ctx.strokeEllipse(in: startDot.insetBy(dx: 0.6, dy: 0.6))

            ctx.setFillColor(accent.cgColor)
            ctx.fill(CGRect(
                x: handles.end.x - stemW * 0.5,
                y: oy + CGFloat(b.er) * cellHeight,
                width: stemW,
                height: cellHeight
            ))
            let endDot = CGRect(x: handles.end.x - dotR, y: handles.end.y - dotR, width: dotR * 2, height: dotR * 2)
            ctx.fillEllipse(in: endDot)
            ctx.setStrokeColor(UIColor.white.withAlphaComponent(0.9).cgColor)
            ctx.strokeEllipse(in: endDot.insetBy(dx: 0.6, dy: 0.6))
            ctx.restoreGState()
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

/// SwiftUI wrapper around `RettyTerminalUIView` with a Desktop-matching floating
/// `"由 xxx 接管大小 · W×H · 接管"` takeover pill whenever another peer owns/sized the pane.
struct LiveTerminalView: View {
    let pane: OrderedPaneRef
    let isActive: Bool
    var resizeEvenWhenInactive: Bool = false
    var peerOwner: String? = nil
    let theme: ThemePalette
    let lang: AppLanguage
    let fitWidth: Bool
    let smoothScrolling: Bool
    var copyOnSelect: Bool = true
    var selectionActive: Bool = false
    var keyboardVisible: Bool = false
    let fontSizePt: Float
    let ctrlArmed: Bool
    let altArmed: Bool
    var inputFieldEnabled: Bool = false
    let onConsumeStickyMods: () -> Void
    let onSelectionModeChanged: (Bool) -> Void
    var onTextCopied: ((String) -> Void)? = nil
    var onToastMessage: ((String) -> Void)? = nil
    let onFontSizeChanged: (Float) -> Void
    let onFocusRequested: (() -> Void)?
    var onInterceptImeRequest: (() -> Void)? = nil
    let onToggleCtrl: () -> Void
    let onToggleAlt: () -> Void
    var onToggleInputField: (() -> Void)? = nil
    let onClearTerminal: () -> Void
    var onOpenTerminalLink: ((DetectedTerminalLink) -> Void)? = nil
    var onOpenKittyImage: ((UIImage, String) -> Void)? = nil

    @State private var mismatchShown: Bool = false
    @State private var mismatchCols: Int = 0
    @State private var mismatchRows: Int = 0
    @State private var terminalViewBox = WeakTerminalViewBox()

    var body: some View {
        ZStack(alignment: .bottom) {
            LiveTerminalUIViewRepresentable(
                pane: pane,
                isActive: isActive,
                resizeEvenWhenInactive: resizeEvenWhenInactive,
                peerOwner: peerOwner,
                fitWidth: fitWidth,
                smoothScrolling: smoothScrolling,
                copyOnSelect: copyOnSelect,
                selectionActive: selectionActive,
                keyboardVisible: keyboardVisible,
                fontSizePt: fontSizePt,
                ctrlArmed: ctrlArmed,
                altArmed: altArmed,
                inputFieldEnabled: inputFieldEnabled,
                onConsumeStickyMods: onConsumeStickyMods,
                onSelectionModeChanged: onSelectionModeChanged,
                onTextCopied: onTextCopied,
                onToastMessage: onToastMessage,
                onFontSizeChanged: onFontSizeChanged,
                onFocusRequested: onFocusRequested,
                onInterceptImeRequest: onInterceptImeRequest,
                onToggleCtrl: onToggleCtrl,
                onToggleAlt: onToggleAlt,
                onToggleInputField: onToggleInputField,
                onClearTerminal: onClearTerminal,
                onOpenTerminalLink: onOpenTerminalLink,
                onOpenKittyImage: onOpenKittyImage,
                terminalViewBox: terminalViewBox,
                onSizeMismatchChanged: { shown, cols, rows in
                    if mismatchShown != shown || mismatchCols != cols || mismatchRows != rows {
                        mismatchShown = shown
                        mismatchCols = cols
                        mismatchRows = rows
                    }
                }
            )

            if mismatchShown {
                Button {
                    terminalViewBox.view?.takeOverSize()
                } label: {
                    HStack(spacing: 4) {
                        if let peer = peerOwner, !peer.isEmpty {
                            let prefix = L10n.tr("pane.sized_by_prefix", lang: lang)
                            let suffix = L10n.tr("pane.sized_by_suffix", lang: lang)
                            if !prefix.isEmpty {
                                Text(prefix)
                                    .foregroundStyle(Color(rgb: theme.textDim))
                            }
                            Text(peer)
                                .fontWeight(.medium)
                                .foregroundStyle(Color(rgb: theme.text))
                                .lineLimit(1)
                            if !suffix.isEmpty {
                                Text(suffix)
                                    .foregroundStyle(Color(rgb: theme.textDim))
                            }
                        } else {
                            Text(L10n.tr("pane.sized_by_other", lang: lang))
                                .foregroundStyle(Color(rgb: theme.textDim))
                        }

                        Text("·")
                            .foregroundStyle(Color(rgb: theme.textFaint))
                        Text("\(mismatchCols)×\(mismatchRows)")
                            .monospacedDigit()
                            .foregroundStyle(Color(rgb: theme.textDim))
                        Text("·")
                            .foregroundStyle(Color(rgb: theme.textFaint))
                        Text(L10n.tr("pane.take_over", lang: lang))
                            .fontWeight(.semibold)
                            .foregroundStyle(Color(rgb: theme.accent))
                    }
                    .font(.system(size: 11.5))
                    .lineLimit(1)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(
                        Capsule()
                            .fill(Color(rgb: theme.dark ? theme.sidebarActive : theme.sidebarHover, alpha: 0.94))
                            .overlay(
                                Capsule()
                                    .stroke(Color(rgb: theme.borderSubtle), lineWidth: 0.75)
                            )
                            .shadow(color: Color.black.opacity(theme.dark ? 0.32 : 0.12), radius: 6, y: 2)
                    )
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 12)
                .padding(.bottom, 10)
            }
        }
    }
}

private final class WeakTerminalViewBox {
    weak var view: RettyTerminalUIView?
}

private struct LiveTerminalUIViewRepresentable: UIViewRepresentable {
    let pane: OrderedPaneRef
    let isActive: Bool
    let resizeEvenWhenInactive: Bool
    let peerOwner: String?
    let fitWidth: Bool
    let smoothScrolling: Bool
    let copyOnSelect: Bool
    let selectionActive: Bool
    let keyboardVisible: Bool
    let fontSizePt: Float
    let ctrlArmed: Bool
    let altArmed: Bool
    let inputFieldEnabled: Bool
    let onConsumeStickyMods: () -> Void
    let onSelectionModeChanged: (Bool) -> Void
    let onTextCopied: ((String) -> Void)?
    let onToastMessage: ((String) -> Void)?
    let onFontSizeChanged: (Float) -> Void
    let onFocusRequested: (() -> Void)?
    let onInterceptImeRequest: (() -> Void)?
    let onToggleCtrl: () -> Void
    let onToggleAlt: () -> Void
    let onToggleInputField: (() -> Void)?
    let onClearTerminal: () -> Void
    let onOpenTerminalLink: ((DetectedTerminalLink) -> Void)?
    let onOpenKittyImage: ((UIImage, String) -> Void)?
    let terminalViewBox: WeakTerminalViewBox
    let onSizeMismatchChanged: (Bool, Int, Int) -> Void

    func makeUIView(context: Context) -> RettyTerminalUIView {
        let v = RettyTerminalUIView(frame: .zero)
        v.onOpenUrl = { url in
            UIApplication.shared.open(url)
        }
        terminalViewBox.view = v
        return v
    }

    func updateUIView(_ v: RettyTerminalUIView, context: Context) {
        terminalViewBox.view = v
        v.resizeEvenWhenInactive = resizeEvenWhenInactive
        v.peerOwner = peerOwner
        v.fitWidth = fitWidth
        v.smoothScrolling = smoothScrolling
        v.copyOnSelect = copyOnSelect
        v.keyboardVisible = keyboardVisible
        v.ctrlArmed = ctrlArmed
        v.altArmed = altArmed
        v.inputFieldEnabled = inputFieldEnabled
        v.onConsumeStickyMods = onConsumeStickyMods
        v.onSelectionModeChanged = onSelectionModeChanged
        v.onTextCopied = onTextCopied
        v.onToastMessage = onToastMessage
        v.onFontSizeChanged = onFontSizeChanged
        v.onFocusRequested = onFocusRequested
        v.onInterceptImeRequest = onInterceptImeRequest
        v.onToggleCtrl = onToggleCtrl
        v.onToggleAlt = onToggleAlt
        v.onToggleInputField = onToggleInputField
        v.onClearTerminal = onClearTerminal
        v.onOpenTerminalLink = onOpenTerminalLink
        v.onOpenKittyImage = onOpenKittyImage
        v.onSizeMismatchChanged = onSizeMismatchChanged
        v.syncSelectionActive(selectionActive)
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
