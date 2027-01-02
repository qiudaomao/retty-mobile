import Combine
import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

// MARK: - Native UIKit Chat Composer (Reliable IME Flush & Clear)

/// Imperative controller attached to the backing `UITextView` of the Agent Chat composer.
/// Prevents the classic SwiftUI `TextField(..., axis: .vertical)` iOS bug where clearing
/// `$draftText` while CJK IME (`markedTextRange`), autocorrect, or voice dictation is active
/// leaves stale text stuck in the composer after a message is sent.
private final class ChatComposerController: ObservableObject {
    weak var textView: ComposerUITextView?
    var isProgrammaticChange: Bool = false
    var hasUserTypedSinceClear: Bool = true
    private var clearSequence: UInt64 = 0

    /// Finalize any uncommitted IME/dictation composition and return the exact visible text.
    func flushAndReadText() -> String? {
        guard let tv = textView else { return nil }
        if tv.markedTextRange != nil {
            tv.unmarkText()
        }
        return tv.text
    }

    /// Synchronously wipe both UIKit text storage and iOS keyboard IME/autocorrect state,
    /// then guard against any deferred RunLoop IME echo without dropping new user keystrokes.
    func forceClear(onEchoCleared: @escaping () -> Void) {
        clearSequence &+= 1
        let seq = clearSequence
        hasUserTypedSinceClear = false
        applyClearNow()

        let verifyAndReClear: () -> Void = { [weak self] in
            guard let self, self.clearSequence == seq, !self.hasUserTypedSinceClear else { return }
            guard let tv = self.textView else { return }
            if tv.markedTextRange != nil || !(tv.text ?? "").isEmpty {
                self.applyClearNow()
                onEchoCleared()
            }
        }
        DispatchQueue.main.async(execute: verifyAndReClear)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08, execute: verifyAndReClear)
    }

    func resignFocus() {
        if let tv = textView, tv.isFirstResponder {
            tv.resignFirstResponder()
        }
    }

    private func applyClearNow() {
        guard let tv = textView else { return }
        isProgrammaticChange = true
        if tv.markedTextRange != nil {
            tv.unmarkText()
        }
        tv.inputDelegate?.textWillChange(tv)
        tv.text = ""
        tv.selectedRange = NSRange(location: 0, length: 0)
        tv.contentOffset = .zero
        tv.inputDelegate?.textDidChange(tv)
        tv.updatePlaceholderVisibility()
        tv.invalidateIntrinsicContentSize()
        isProgrammaticChange = false
    }
}

private final class ComposerUITextView: UITextView {
    let placeholderLabel = UILabel()

    override init(frame: CGRect, textContainer: NSTextContainer?) {
        super.init(frame: frame, textContainer: textContainer)
        backgroundColor = .clear
        font = .systemFont(ofSize: 15.5)
        textContainerInset = UIEdgeInsets(top: 7, left: 0, bottom: 7, right: 0)
        self.textContainer.lineFragmentPadding = 0
        isScrollEnabled = false
        alwaysBounceHorizontal = false
        showsHorizontalScrollIndicator = false
        adjustsFontForContentSizeCategory = false

        placeholderLabel.font = font
        placeholderLabel.numberOfLines = 1
        placeholderLabel.lineBreakMode = .byTruncatingTail
        placeholderLabel.isUserInteractionEnabled = false
        addSubview(placeholderLabel)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func updatePlaceholderVisibility() {
        let hasText = !(text ?? "").isEmpty || markedTextRange != nil
        placeholderLabel.isHidden = hasText
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let x = textContainerInset.left + textContainer.lineFragmentPadding
        let y = textContainerInset.top
        let w = max(0, bounds.width - x - textContainerInset.right - textContainer.lineFragmentPadding)
        let h = ceil((font ?? .systemFont(ofSize: 15.5)).lineHeight)
        placeholderLabel.frame = CGRect(x: x, y: y, width: w, height: h)
    }
}

private struct ChatComposerTextView: UIViewRepresentable {
    @Binding var text: String
    @Binding var isFocused: Bool
    let controller: ChatComposerController
    let placeholder: String
    let textColor: UIColor
    let placeholderColor: UIColor
    let tintColor: UIColor
    let keyboardAppearance: UIKeyboardAppearance
    var maxLines: Int = 6

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> ComposerUITextView {
        let tv = ComposerUITextView()
        tv.delegate = context.coordinator
        tv.text = text
        tv.textColor = textColor
        tv.tintColor = tintColor
        tv.keyboardAppearance = keyboardAppearance
        tv.placeholderLabel.text = placeholder
        tv.placeholderLabel.textColor = placeholderColor
        tv.updatePlaceholderVisibility()
        controller.textView = tv
        return tv
    }

    func updateUIView(_ uiView: ComposerUITextView, context: Context) {
        context.coordinator.parent = self
        controller.textView = uiView

        if uiView.textColor != textColor {
            uiView.textColor = textColor
        }
        if uiView.tintColor != tintColor {
            uiView.tintColor = tintColor
        }
        if uiView.keyboardAppearance != keyboardAppearance {
            uiView.keyboardAppearance = keyboardAppearance
            if uiView.isFirstResponder {
                uiView.reloadInputViews()
            }
        }
        if uiView.placeholderLabel.text != placeholder {
            uiView.placeholderLabel.text = placeholder
        }
        if uiView.placeholderLabel.textColor != placeholderColor {
            uiView.placeholderLabel.textColor = placeholderColor
        }

        if uiView.text != text {
            if text.isEmpty {
                // Always honor explicit model clears even if an IME marked range was dangling.
                context.coordinator.applyProgrammaticText("", to: uiView)
            } else if uiView.markedTextRange == nil {
                context.coordinator.applyProgrammaticText(text, to: uiView)
            }
        }
        uiView.updatePlaceholderVisibility()

        if isFocused && !uiView.isFirstResponder && uiView.window != nil {
            DispatchQueue.main.async {
                if self.isFocused && !uiView.isFirstResponder && uiView.window != nil {
                    uiView.becomeFirstResponder()
                }
            }
        } else if !isFocused && uiView.isFirstResponder {
            DispatchQueue.main.async {
                if !self.isFocused && uiView.isFirstResponder {
                    uiView.resignFirstResponder()
                }
            }
        }
    }

    @available(iOS 16.0, *)
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: ComposerUITextView, context: Context) -> CGSize? {
        let width = max(1, proposal.width ?? uiView.bounds.width)
        let fitting = uiView.sizeThatFits(CGSize(width: width, height: .greatestFiniteMagnitude))
        let lineHeight = (uiView.font ?? .systemFont(ofSize: 15.5)).lineHeight
        let insets = uiView.textContainerInset
        let minHeight: CGFloat = 34
        let maxHeight = ceil(lineHeight * CGFloat(maxLines) + insets.top + insets.bottom)
        let targetHeight = min(max(ceil(fitting.height), minHeight), maxHeight)
        let shouldScroll = fitting.height > maxHeight + 1.0
        if uiView.isScrollEnabled != shouldScroll {
            uiView.isScrollEnabled = shouldScroll
        }
        return CGSize(width: width, height: targetHeight)
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: ChatComposerTextView

        init(parent: ChatComposerTextView) {
            self.parent = parent
        }

        func applyProgrammaticText(_ newText: String, to tv: ComposerUITextView) {
            parent.controller.isProgrammaticChange = true
            if tv.markedTextRange != nil {
                tv.unmarkText()
            }
            tv.inputDelegate?.textWillChange(tv)
            tv.text = newText
            let endLoc = (newText as NSString).length
            tv.selectedRange = NSRange(location: endLoc, length: 0)
            if newText.isEmpty {
                tv.contentOffset = .zero
            }
            tv.inputDelegate?.textDidChange(tv)
            tv.updatePlaceholderVisibility()
            tv.invalidateIntrinsicContentSize()
            parent.controller.isProgrammaticChange = false
        }

        func textView(
            _ textView: UITextView,
            shouldChangeTextIn range: NSRange,
            replacementText text: String
        ) -> Bool {
            if !parent.controller.isProgrammaticChange {
                parent.controller.hasUserTypedSinceClear = true
            }
            return true
        }

        func textViewDidChange(_ textView: UITextView) {
            guard !parent.controller.isProgrammaticChange else { return }
            if let tv = textView as? ComposerUITextView {
                tv.updatePlaceholderVisibility()
            }
            let current = textView.text ?? ""
            if parent.text != current {
                parent.text = current
            }
        }

        func textViewDidBeginEditing(_ textView: UITextView) {
            if !parent.isFocused {
                DispatchQueue.main.async {
                    self.parent.isFocused = true
                }
            }
        }

        func textViewDidEndEditing(_ textView: UITextView) {
            if parent.isFocused {
                DispatchQueue.main.async {
                    self.parent.isFocused = false
                }
            }
        }
    }
}

// MARK: - Per-Pane Agent Chat State Controller

/// Imperative controller bridged to the enclosing SwiftUI `UIScrollView` so we can:
/// 1) Preserve exact bottom content offset on keyboard resize,
/// 2) Anchor the exact scroll pixel with zero flicker when earlier turns are prepended at the top,
/// 3) Automatically trigger lazy loading when the user scrolls near the top edge.
private final class ChatScrollController: ObservableObject {
    weak var scrollView: UIScrollView?
    var pendingPrependAnchor: (oldContentHeight: CGFloat, oldOffsetY: CGFloat, armedAt: CFTimeInterval)? = nil
    var isInitialScrollReady: Bool = false
    var isKeyboardAnimating: Bool = false
    var lastOffsetY: CGFloat = 0
    var lastAutoTriggerTime: CFTimeInterval = 0

    func capturePrependAnchor() {
        guard let sv = scrollView else { return }
        pendingPrependAnchor = (sv.contentSize.height, sv.contentOffset.y, CACurrentMediaTime())
    }
}

/// Finds the enclosing SwiftUI `UIScrollView` and coordinates keyboard height preservation,
/// zero-flicker prepend scroll anchoring, active upward-scroll auto-follow pause, and scroll-near-top lazy loading triggers.
private struct ScrollViewBottomDeltaPreserver: UIViewRepresentable {
    let controller: ChatScrollController
    let onUserScrollUp: () -> Void
    let onReachTop: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(controller: controller, onUserScrollUp: onUserScrollUp, onReachTop: onReachTop)
    }

    func makeUIView(context: Context) -> UIView {
        let v = UIView(frame: .zero)
        v.isUserInteractionEnabled = false
        v.backgroundColor = .clear
        return v
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.controller = controller
        context.coordinator.onUserScrollUp = onUserScrollUp
        context.coordinator.onReachTop = onReachTop
        DispatchQueue.main.async {
            context.coordinator.attachIfNeeded(from: uiView)
        }
    }

    final class Coordinator: NSObject {
        var controller: ChatScrollController
        var onUserScrollUp: () -> Void
        var onReachTop: () -> Void
        private weak var scrollView: UIScrollView?
        private var boundsObs: NSKeyValueObservation?
        private var contentSizeObs: NSKeyValueObservation?
        private var contentOffsetObs: NSKeyValueObservation?
        private var lastHeight: CGFloat = 0
        private var adjustingBoundsOffset = false

        init(
            controller: ChatScrollController,
            onUserScrollUp: @escaping () -> Void,
            onReachTop: @escaping () -> Void
        ) {
            self.controller = controller
            self.onUserScrollUp = onUserScrollUp
            self.onReachTop = onReachTop
        }

        func attachIfNeeded(from view: UIView) {
            guard scrollView == nil else {
                controller.scrollView = scrollView
                return
            }
            var cur: UIView? = view.superview
            while let c = cur {
                if let sv = c as? UIScrollView {
                    scrollView = sv
                    controller.scrollView = sv
                    lastHeight = sv.bounds.height
                    controller.lastOffsetY = sv.contentOffset.y

                    boundsObs = sv.observe(\.bounds, options: [.old, .new]) { [weak self] sv, change in
                        guard let self else { return }
                        let oldH = change.oldValue?.height ?? self.lastHeight
                        let newH = change.newValue?.height ?? sv.bounds.height
                        self.lastHeight = newH
                        let delta = oldH - newH
                        guard oldH > 40, newH > 40, abs(delta) > 1.0, !self.adjustingBoundsOffset else { return }
                        DispatchQueue.main.async { [weak self, weak sv] in
                            guard let self, let sv else { return }
                            let curH = sv.bounds.height
                            guard curH > 40 else { return }
                            let insets = sv.adjustedContentInset
                            let minY = -insets.top
                            let maxY = max(minY, sv.contentSize.height + insets.bottom - curH)
                            let targetY: CGFloat
                            if delta > 0 {
                                // Viewport shrank (e.g. keyboard or bottom card expanded): shift down only when scrollable.
                                guard sv.contentSize.height > curH - insets.top - insets.bottom else { return }
                                targetY = min(maxY, max(minY, sv.contentOffset.y + delta))
                            } else {
                                // Viewport grew (e.g. keyboard dismissed): clamp cleanly into valid range so no blank void remains.
                                targetY = min(maxY, max(minY, sv.contentOffset.y))
                            }
                            if abs(targetY - sv.contentOffset.y) > 0.5 {
                                self.adjustingBoundsOffset = true
                                sv.setContentOffset(CGPoint(x: sv.contentOffset.x, y: targetY), animated: false)
                                self.adjustingBoundsOffset = false
                            }
                        }
                    }

                    contentSizeObs = sv.observe(\.contentSize, options: [.new]) { [weak self] sv, _ in
                        guard let self else { return }
                        guard let anchor = self.controller.pendingPrependAnchor else { return }
                        let now = CACurrentMediaTime()
                        if now - anchor.armedAt > 1.2 {
                            self.controller.pendingPrependAnchor = nil
                            return
                        }
                        let newH = sv.contentSize.height
                        let delta = newH - anchor.oldContentHeight
                        guard delta > 8.0 else { return }
                        let insets = sv.adjustedContentInset
                        let minY = -insets.top
                        let maxY = max(minY, newH + insets.bottom - sv.bounds.height)
                        let targetY = min(maxY, max(minY, anchor.oldOffsetY + delta))
                        self.controller.pendingPrependAnchor = nil
                        self.controller.lastOffsetY = targetY
                        if abs(targetY - sv.contentOffset.y) > 0.5 {
                            sv.setContentOffset(CGPoint(x: sv.contentOffset.x, y: targetY), animated: false)
                        }
                    }

                    contentOffsetObs = sv.observe(\.contentOffset, options: [.new]) { [weak self] sv, _ in
                        guard let self else { return }
                        let curY = sv.contentOffset.y
                        let prevY = self.controller.lastOffsetY
                        self.controller.lastOffsetY = curY

                        // Immediately pause auto-follow whenever the user actively drags upward
                        if sv.isDragging,
                           !self.controller.isKeyboardAnimating,
                           self.controller.pendingPrependAnchor == nil,
                           sv.contentSize.height > sv.bounds.height + 20,
                           curY < prevY - 1.5
                        {
                            DispatchQueue.main.async { [weak self] in
                                self?.onUserScrollUp()
                            }
                        }

                        guard self.controller.isInitialScrollReady,
                              self.controller.pendingPrependAnchor == nil,
                              !self.controller.isKeyboardAnimating,
                              (sv.isDragging || sv.isDecelerating),
                              sv.contentSize.height > sv.bounds.height + 60
                        else { return }

                        let distFromTop = curY + sv.adjustedContentInset.top
                        guard distFromTop <= 240,
                              (curY < prevY - 0.5 || distFromTop <= 32)
                        else { return }

                        let now = CACurrentMediaTime()
                        guard now - self.controller.lastAutoTriggerTime >= 0.45 else { return }
                        self.controller.lastAutoTriggerTime = now
                        DispatchQueue.main.async { [weak self] in
                            self?.onReachTop()
                        }
                    }
                    break
                }
                cur = c.superview
            }
        }

        deinit {
            boundsObs?.invalidate()
            contentSizeObs?.invalidate()
            contentOffsetObs?.invalidate()
        }
    }
}

private struct ChatBottomMaxYKey: PreferenceKey {
    static var defaultValue: CGFloat = .greatestFiniteMagnitude
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

struct PendingChatAttachment: Identifiable {
    let id: UUID
    let name: String
    let data: Data
    let thumbnail: UIImage?
    let isImage: Bool
}

struct QueuedUserMessage: Identifiable {
    let id: UUID
    let text: String
    let attachments: [PendingChatAttachment]
}

struct PendingUserPrompt: Identifiable, Equatable {
    let id: UUID
    let text: String
    let attachmentNames: [String]
    let attachmentThumbs: [UIImage?]
    let turnCountBefore: Int
    let sentAt: Date

    static func == (lhs: PendingUserPrompt, rhs: PendingUserPrompt) -> Bool {
        lhs.id == rhs.id
            && lhs.text == rhs.text
            && lhs.attachmentNames == rhs.attachmentNames
            && lhs.turnCountBefore == rhs.turnCountBefore
            && lhs.sentAt == rhs.sentAt
    }
}

@MainActor
final class AgentChatMemoryCache {
    static let shared = AgentChatMemoryCache()

    struct PaneEntry {
        var snapshot: AgentConversationSnapshot
        var availableSessions: [AgentSessionCandidate]
        var selectedSessionId: String?
        var selectedSessionPath: String?
        var selectedAgentKind: String?
        var didManuallySelectSession: Bool
        var lastSnapshotRev: UInt64?
    }

    private let maxPaneEntries = 24
    private var paneEntries: [String: PaneEntry] = [:]
    private var paneOrder: [String] = []
    private let thumbCache: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.countLimit = 80
        c.totalCostLimit = 32 * 1024 * 1024
        return c
    }()

    private func paneKey(hostId: String, blockId: String) -> String {
        "\(hostId):\(blockId)"
    }

    private func thumbKey(hostId: String, path: String) -> NSString {
        "\(hostId):\(path)" as NSString
    }

    func paneEntry(hostId: String, blockId: String) -> PaneEntry? {
        let key = paneKey(hostId: hostId, blockId: blockId)
        guard let entry = paneEntries[key] else { return nil }
        if let idx = paneOrder.firstIndex(of: key) {
            paneOrder.remove(at: idx)
            paneOrder.append(key)
        }
        return entry
    }

    func savePaneEntry(_ entry: PaneEntry, hostId: String, blockId: String) {
        let key = paneKey(hostId: hostId, blockId: blockId)
        paneEntries[key] = entry
        if let idx = paneOrder.firstIndex(of: key) {
            paneOrder.remove(at: idx)
        }
        paneOrder.append(key)
        while paneOrder.count > maxPaneEntries {
            let evicted = paneOrder.removeFirst()
            paneEntries.removeValue(forKey: evicted)
        }
    }

    func clearPane(hostId: String, blockId: String) {
        let key = paneKey(hostId: hostId, blockId: blockId)
        paneEntries.removeValue(forKey: key)
        paneOrder.removeAll { $0 == key }
    }

    func thumbnail(hostId: String, path: String) -> UIImage? {
        thumbCache.object(forKey: thumbKey(hostId: hostId, path: path))
    }

    func saveThumbnail(_ image: UIImage, hostId: String, path: String) {
        let cost = Int(image.size.width * image.size.height * image.scale * image.scale * 4)
        thumbCache.setObject(image, forKey: thumbKey(hostId: hostId, path: path), cost: max(cost, 1))
    }

    func cachedThumbnails(for snapshot: AgentConversationSnapshot, hostId: String) -> [String: UIImage] {
        var result: [String: UIImage] = [:]
        func collect(_ path: String) {
            if result[path] == nil, let img = thumbnail(hostId: hostId, path: path) {
                result[path] = img
            }
        }
        for turn in snapshot.turns {
            for img in turn.userImages {
                collect(img.path)
            }
            for blk in turn.timeline {
                if case .stepGroup(let g) = blk {
                    for img in g.images {
                        collect(img.path)
                    }
                }
            }
            if let reply = turn.finalResponse, !reply.isEmpty {
                for img in extractMarkdownImageRefs(reply) {
                    collect(img.path)
                }
            }
        }
        return result
    }
}

@MainActor
final class AgentChatStore: ObservableObject {
    @Published var snapshot: AgentConversationSnapshot? = nil
    @Published var availableSessions: [AgentSessionCandidate] = []
    @Published var selectedSessionId: String? = nil
    @Published var selectedSessionPath: String? = nil
    @Published var selectedAgentKind: String? = nil
    var didManuallySelectSession: Bool = false
    @Published var isLoading: Bool = false
    @Published var isRefreshing: Bool = false
    @Published var isLoadingEarlier: Bool = false
    @Published var loadEarlierError: Bool = false
    @Published var isProbingUsage: Bool = false
    @Published var errorMessage: String? = nil
    @Published var draftText: String = ""
    @Published var isSending: Bool = false
    @Published var pendingPrompts: [PendingUserPrompt] = []
    @Published var expandedTurnIds: Set<String> = []
    @Published var inspectedStepGroup: AgentStepGroupData? = nil
    @Published var thumbImages: [String: UIImage] = [:]

    static func restoring(hostId: String, blockId: String) -> AgentChatStore {
        let store = AgentChatStore()
        if let cached = AgentChatMemoryCache.shared.paneEntry(hostId: hostId, blockId: blockId) {
            store.snapshot = cached.snapshot
            store.availableSessions = cached.availableSessions
            store.selectedSessionId = cached.selectedSessionId
            store.selectedSessionPath = cached.selectedSessionPath
            store.selectedAgentKind = cached.selectedAgentKind
            store.didManuallySelectSession = cached.didManuallySelectSession
            store.lastSnapshotRev = cached.lastSnapshotRev
            store.thumbImages = AgentChatMemoryCache.shared.cachedThumbnails(
                for: cached.snapshot,
                hostId: hostId
            )
            if let lastTurn = cached.snapshot.turns.last {
                store.didAutoExpandLastTurnId = lastTurn.id
                if lastTurn.workSummary != nil {
                    store.expandedTurnIds.insert(lastTurn.id)
                }
            }
        }
        return store
    }

    private func persistToMemoryCache(hostId: String, blockId: String) {
        guard let snap = snapshot else { return }
        AgentChatMemoryCache.shared.savePaneEntry(
            AgentChatMemoryCache.PaneEntry(
                snapshot: snap,
                availableSessions: availableSessions,
                selectedSessionId: selectedSessionId,
                selectedSessionPath: selectedSessionPath,
                selectedAgentKind: selectedAgentKind,
                didManuallySelectSession: didManuallySelectSession,
                lastSnapshotRev: lastSnapshotRev
            ),
            hostId: hostId,
            blockId: blockId
        )
    }

    private var inFlightThumbs: Set<String> = []
    private var pollTask: Task<Void, Never>? = nil
    private var dirtyCancellable: AnyCancellable? = nil
    private var dirtyDebounceTask: Task<Void, Never>? = nil
    private var postTurnUsageTask: Task<Void, Never>? = nil
    var sentPromptThisTurn: Bool = false
    private var didAutoExpandLastTurnId: String? = nil
    private var burstUntil: Date = .distantPast
    private var lastSnapshotRev: UInt64? = nil
    private var refreshInFlight: Bool = false

    deinit {
        pollTask?.cancel()
        dirtyCancellable?.cancel()
        dirtyDebounceTask?.cancel()
        postTurnUsageTask?.cancel()
    }

    func cancelPostTurnUsageProbe() {
        postTurnUsageTask?.cancel()
        postTurnUsageTask = nil
    }

    func schedulePostTurnUsageProbe(
        hostId: String,
        sessionId: String,
        blockId: String,
        agentKey: String,
        agentHint: String?,
        hasQueuedMessages: @escaping () -> Bool,
        isBusy: @escaping () -> Bool
    ) {
        guard agentKey == "agy", !hasQueuedMessages(), pendingPrompts.isEmpty, !isSending else {
            return
        }
        let initiatedHere = sentPromptThisTurn
        sentPromptThisTurn = false
        // Only auto-probe from the exact Retty client that initiated this turn in Chat Mode.
        guard initiatedHere else { return }
        cancelPostTurnUsageProbe()
        let delayNs: UInt64 = 1_200_000_000
        postTurnUsageTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: delayNs)
            guard let self, !Task.isCancelled else { return }
            self.postTurnUsageTask = nil
            guard !hasQueuedMessages(),
                  self.pendingPrompts.isEmpty,
                  !self.isSending,
                  !isBusy()
            else { return }
            await self.probeUsageViaSlash(
                hostId: hostId,
                sessionId: sessionId,
                blockId: blockId,
                agentKey: agentKey,
                agentHint: agentHint,
                manual: false
            )
        }
    }

    func probeUsageViaSlash(
        hostId: String,
        sessionId: String,
        blockId: String,
        agentKey: String,
        agentHint: String?,
        manual: Bool
    ) async {
        guard !isProbingUsage else { return }
        // Never inject `/usage` when no foreground agent is running in this pane.
        guard agentHint != nil else { return }
        isProbingUsage = true
        defer { isProbingUsage = false }
        let activeModel = snapshot?.usage?.model ?? snapshot?.model
        if let fresh = await RettyBridge.shared.probeAgentChatUsage(
            hostId: hostId,
            sessionId: sessionId,
            blockId: blockId,
            agentKind: agentKey.isEmpty ? agentHint : agentKey,
            activeModel: activeModel,
            manual: manual
        ) {
            if var snap = snapshot {
                let merged = snap.usage?.mergingQuota(from: fresh) ?? fresh
                snap.usage = merged
                snapshot = snap
                persistToMemoryCache(hostId: hostId, blockId: blockId)
                if !merged.isEmpty {
                    TerminalAgentUsageCache.shared.set(merged, hostId: hostId, blockId: blockId)
                }
            } else if !fresh.isEmpty {
                let merged = TerminalAgentUsageCache.shared.get(hostId: hostId, blockId: blockId)?
                    .mergingQuota(from: fresh) ?? fresh
                TerminalAgentUsageCache.shared.set(merged, hostId: hostId, blockId: blockId)
            }
        }
        await refresh(
            hostId: hostId,
            blockId: blockId,
            agentHint: agentHint,
            forceReload: true,
            initial: false
        )
    }

    func enqueueOptimisticPrompt(_ text: String, attachments: [PendingChatAttachment] = []) {
        let countBefore = snapshot?.turns.count ?? 0
        pendingPrompts.append(
            PendingUserPrompt(
                id: UUID(),
                text: text,
                attachmentNames: attachments.map { $0.name },
                attachmentThumbs: attachments.map { $0.thumbnail },
                turnCountBefore: countBefore,
                sentAt: Date()
            )
        )
        burstUntil = Date().addingTimeInterval(18)
    }

    func triggerBurstPolling(seconds: TimeInterval = 14) {
        burstUntil = Date().addingTimeInterval(seconds)
    }

    func startPolling(
        hostId: String,
        blockId: String,
        agentHint: String?,
        isActiveRun: @escaping () -> Bool
    ) {
        stopPolling()

        // Event-driven push stream: subscribe to live PTY dirty events for this pane
        // and coalesce bursts into ~180ms incremental transcript/VT refreshes.
        dirtyCancellable = RettyBridge.shared.terminalDirty
            .filter { $0.hostId == hostId && $0.blockId == blockId }
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self else { return }
                if self.dirtyDebounceTask != nil { return }
                self.dirtyDebounceTask = Task { [weak self] in
                    try? await Task.sleep(nanoseconds: 180_000_000)
                    guard let self, !Task.isCancelled else { return }
                    self.dirtyDebounceTask = nil
                    await self.refresh(
                        hostId: hostId,
                        blockId: blockId,
                        agentHint: agentHint,
                        forceReload: false,
                        initial: false
                    )
                }
            }

        // Initial fetch + gentle safety heartbeat (15s when idle, 1.5s–2.5s when active/burst)
        pollTask = Task { [weak self] in
            guard let self else { return }
            await self.refresh(
                hostId: hostId,
                blockId: blockId,
                agentHint: agentHint,
                forceReload: false,
                initial: self.snapshot == nil
            )
            while !Task.isCancelled {
                let inBurst = Date() < self.burstUntil || !self.pendingPrompts.isEmpty
                let delayNs: UInt64 = inBurst
                    ? 1_500_000_000
                    : (isActiveRun() ? 2_500_000_000 : 15_000_000_000)
                try? await Task.sleep(nanoseconds: delayNs)
                if Task.isCancelled { break }
                await self.refresh(
                    hostId: hostId,
                    blockId: blockId,
                    agentHint: agentHint,
                    forceReload: false,
                    initial: false
                )
            }
        }
    }

    func stopPolling() {
        pollTask?.cancel()
        pollTask = nil
        dirtyCancellable?.cancel()
        dirtyCancellable = nil
        dirtyDebounceTask?.cancel()
        dirtyDebounceTask = nil
    }

    func refresh(
        hostId: String,
        blockId: String,
        agentHint: String?,
        forceReload: Bool,
        initial: Bool
    ) async {
        if refreshInFlight && !forceReload {
            return
        }
        refreshInFlight = true
        // If the live pane's detected agent disagrees with an auto-discovered session
        // (e.g., initial poll ran before BlockMeta settled), drop the mismatched binding and re-discover.
        var effForceReload = forceReload
        if !didManuallySelectSession,
           let hint = agentHint, !hint.isEmpty,
           let selKind = selectedAgentKind, !selKind.isEmpty,
           selKind != hint
        {
            selectedSessionId = nil
            selectedSessionPath = nil
            selectedAgentKind = nil
            lastSnapshotRev = nil
            snapshot = nil
            AgentChatMemoryCache.shared.clearPane(hostId: hostId, blockId: blockId)
            TerminalAgentUsageCache.shared.clearSession(hostId: hostId, blockId: blockId)
            effForceReload = true
        }
        if effForceReload {
            lastSnapshotRev = nil
        }
        if initial {
            isLoading = true
        } else if effForceReload {
            isRefreshing = true
        }
        defer {
            refreshInFlight = false
            if isLoading { isLoading = false }
            if isRefreshing { isRefreshing = false }
        }

        do {
            let effectiveAgentKind = didManuallySelectSession ? (selectedAgentKind ?? agentHint) : (agentHint ?? selectedAgentKind)
            guard let snap = try await RettyBridge.shared.fetchAgentChatSnapshotIfChanged(
                hostId: hostId,
                blockId: blockId,
                sessionId: selectedSessionId,
                sessionPath: selectedSessionPath,
                agentKind: effectiveAgentKind,
                forceReload: effForceReload,
                knownRev: effForceReload ? nil : lastSnapshotRev,
                userSelected: didManuallySelectSession
            ) else {
                // Snapshot unchanged on Rust side — zero JSON decoding & zero SwiftUI re-render.
                return
            }
            lastSnapshotRev = snap.snapshotRev
            errorMessage = nil
            if !snap.availableSessions.isEmpty {
                availableSessions = snap.availableSessions
            } else if availableSessions.isEmpty {
                Task {
                    if let list = try? await RettyBridge.shared.listAgentSessions(
                        hostId: hostId,
                        blockId: blockId,
                        agentHint: agentHint
                    ), !list.isEmpty {
                        self.availableSessions = list
                    }
                }
            }
            if !didManuallySelectSession {
                if snap.sessionPath.isEmpty {
                    selectedSessionId = nil
                    selectedSessionPath = nil
                    TerminalAgentUsageCache.shared.clearSession(hostId: hostId, blockId: blockId)
                } else if selectedSessionPath != snap.sessionPath
                    && (agentHint == nil || snap.agent == agentHint)
                {
                    selectedSessionId = snap.sessionId
                    selectedSessionPath = snap.sessionPath
                    selectedAgentKind = snap.agent
                }
            }
            if !snap.sessionPath.isEmpty {
                TerminalAgentUsageCache.shared.setSession(
                    sessionId: snap.sessionId,
                    sessionPath: snap.sessionPath,
                    agentKind: snap.agent,
                    hostId: hostId,
                    blockId: blockId
                )
            }
            if let rev = snap.snapshotRev {
                TerminalAgentUsageCache.shared.setRev(rev, hostId: hostId, blockId: blockId)
            }
            if snapshot != snap {
                snapshot = snap
            }
            persistToMemoryCache(hostId: hostId, blockId: blockId)
            if let u = snap.usage, !u.isEmpty {
                TerminalAgentUsageCache.shared.set(u, hostId: hostId, blockId: blockId)
            }
            // Reconcile optimistic sent prompts once the real turn appears in the transcript
            if !pendingPrompts.isEmpty {
                let now = Date()
                let recentTexts = Set(
                    snap.turns.suffix(4).map { $0.userText.trimmingCharacters(in: .whitespacesAndNewlines) }
                )
                pendingPrompts.removeAll { p in
                    snap.turns.count > p.turnCountBefore
                        || (!p.text.isEmpty && recentTexts.contains(p.text))
                        || now.timeIntervalSince(p.sentAt) > 35
                }
            }
            // Auto-expand the newest turn's timeline once so users immediately see live progress
            if let lastTurn = snap.turns.last, didAutoExpandLastTurnId != lastTurn.id {
                didAutoExpandLastTurnId = lastTurn.id
                if lastTurn.workSummary != nil {
                    expandedTurnIds.insert(lastTurn.id)
                }
            }
        } catch {
            if snapshot == nil {
                errorMessage = error.localizedDescription
            }
        }
    }

    func loadEarlierHistory(
        hostId: String,
        blockId: String,
        agentHint: String?,
        beforeApply: (@MainActor () -> Void)? = nil
    ) async -> Int {
        guard !isLoadingEarlier else { return 0 }
        isLoadingEarlier = true
        loadEarlierError = false
        defer { isLoadingEarlier = false }
        let prevCount = snapshot?.turns.count ?? 0
        do {
            if let snap = try await RettyBridge.shared.fetchAgentChatSnapshotIfChanged(
                hostId: hostId,
                blockId: blockId,
                sessionId: selectedSessionId,
                sessionPath: selectedSessionPath,
                agentKind: selectedAgentKind ?? agentHint,
                forceReload: false,
                knownRev: nil,
                loadEarlier: true,
                userSelected: didManuallySelectSession
            ) {
                lastSnapshotRev = snap.snapshotRev
                if let rev = snap.snapshotRev {
                    TerminalAgentUsageCache.shared.setRev(rev, hostId: hostId, blockId: blockId)
                }
                let added = max(0, snap.turns.count - prevCount)
                if snapshot != snap {
                    if added > 0 {
                        beforeApply?()
                    }
                    snapshot = snap
                    persistToMemoryCache(hostId: hostId, blockId: blockId)
                }
                return added
            }
        } catch {
            loadEarlierError = true
        }
        return 0
    }

    func selectSession(
        _ cand: AgentSessionCandidate,
        hostId: String,
        blockId: String
    ) {
        selectedSessionId = cand.id
        selectedSessionPath = cand.path
        selectedAgentKind = cand.agent
        didManuallySelectSession = true
        didAutoExpandLastTurnId = nil
        lastSnapshotRev = nil
        expandedTurnIds.removeAll()
        snapshot = nil
        errorMessage = nil
        AgentChatMemoryCache.shared.clearPane(hostId: hostId, blockId: blockId)
        Task {
            await refresh(
                hostId: hostId,
                blockId: blockId,
                agentHint: cand.agent,
                forceReload: true,
                initial: true
            )
        }
    }

    func refreshSessionList(hostId: String, blockId: String, agentHint: String?) {
        Task {
            if let list = try? await RettyBridge.shared.listAgentSessions(
                hostId: hostId,
                blockId: blockId,
                agentHint: agentHint
            ) {
                self.availableSessions = list
            }
        }
    }

    func toggleTurnExpanded(_ turnId: String) {
        if expandedTurnIds.contains(turnId) {
            expandedTurnIds.remove(turnId)
        } else {
            expandedTurnIds.insert(turnId)
        }
    }

    func loadThumbnailIfNeeded(hostId: String, blockId: String, image: AgentImageRef) {
        if thumbImages[image.path] != nil { return }
        if let cached = AgentChatMemoryCache.shared.thumbnail(hostId: hostId, path: image.path) {
            thumbImages[image.path] = cached
            return
        }
        guard !inFlightThumbs.contains(image.path) else { return }
        inFlightThumbs.insert(image.path)
        if let httpUrl = RettyViewModel.extractHttpUrl(from: image.path) {
            let parsedUrl = URL(string: httpUrl)
                ?? httpUrl.addingPercentEncoding(withAllowedCharacters: .urlFragmentAllowed).flatMap(URL.init(string:))
            Task { [weak self] in
                var loaded: UIImage? = nil
                if let url = parsedUrl {
                    var req = URLRequest(url: url)
                    req.timeoutInterval = 20
                    if let (data, resp) = try? await URLSession.shared.data(for: req),
                       (resp as? HTTPURLResponse).map({ (200...299).contains($0.statusCode) }) ?? true,
                       data.count <= 25 * 1024 * 1024 {
                        loaded = UIImage(data: data)
                    }
                }
                guard let self else { return }
                self.inFlightThumbs.remove(image.path)
                if let loaded {
                    AgentChatMemoryCache.shared.saveThumbnail(loaded, hostId: hostId, path: image.path)
                    self.thumbImages[image.path] = loaded
                }
            }
            return
        }
        let low = image.path.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if low.hasPrefix("http://") || low.hasPrefix("https://") {
            inFlightThumbs.remove(image.path)
            return
        }
        Task { [weak self] in
            let img = await RettyBridge.shared.fetchAgentThumbnail(
                hostId: hostId,
                blockId: blockId,
                rawPath: image.path,
                maxDim: 640
            )
            guard let self else { return }
            self.inFlightThumbs.remove(image.path)
            if let img {
                AgentChatMemoryCache.shared.saveThumbnail(img, hostId: hostId, path: image.path)
                self.thumbImages[image.path] = img
            }
        }
    }
}

// MARK: - Native Agent Chat View

struct AgentChatView: View {
    @ObservedObject var vm: RettyViewModel
    let pane: OrderedPaneRef
    let blockMeta: BlockMetaState?
    let theme: ThemePalette
    let lang: AppLanguage
    let isActive: Bool
    var showUsageFooter: Bool = true
    let onSwitchToTerminal: () -> Void
    let onOpenImagePath: (String) -> Void
    let onToast: (String) -> Void

    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @StateObject private var store: AgentChatStore
    @StateObject private var scrollController = ChatScrollController()

    init(
        vm: RettyViewModel,
        pane: OrderedPaneRef,
        blockMeta: BlockMetaState?,
        theme: ThemePalette,
        lang: AppLanguage,
        isActive: Bool,
        showUsageFooter: Bool = true,
        onSwitchToTerminal: @escaping () -> Void,
        onOpenImagePath: @escaping (String) -> Void,
        onToast: @escaping (String) -> Void
    ) {
        self.vm = vm
        self.pane = pane
        self.blockMeta = blockMeta
        self.theme = theme
        self.lang = lang
        self.isActive = isActive
        self.showUsageFooter = showUsageFooter
        self.onSwitchToTerminal = onSwitchToTerminal
        self.onOpenImagePath = onOpenImagePath
        self.onToast = onToast
        _store = StateObject(
            wrappedValue: AgentChatStore.restoring(hostId: pane.hostId, blockId: pane.blockId)
        )
    }
    @State private var composerFocused: Bool = false
    @StateObject private var composerController = ChatComposerController()
    @State private var photoPickerItem: PhotosPickerItem? = nil
    @State private var showPhotoPicker: Bool = false
    @State private var showFileImporter: Bool = false
    @State private var showScrollToBottom: Bool = false
    @State private var isPinnedToBottom: Bool = true
    @State private var followLatest: Bool = {
        if UserDefaults.standard.object(forKey: "retty.chatFollowLatest") == nil { return true }
        return UserDefaults.standard.bool(forKey: "retty.chatFollowLatest")
    }()
    @State private var userDisabledFollow: Bool = false
    @State private var visibleTurnLimit: Int = 16
    @State private var isKeyboardAnimating: Bool = false
    @State private var lastScrollViewportHeight: CGFloat = 0
    @State private var tasksExpandedOverride: Bool? = nil
    @State private var inlineVtOpen: Bool = false
    @State private var liveActivityExpanded: Bool = false
    @State private var inlineVtCmdLabel: String? = nil
    @State private var pendingAttachments: [PendingChatAttachment] = []
    @State private var loadingPhotoCount: Int = 0
    @State private var uploadStatusText: String? = nil
    @State private var hasClipboardImage: Bool = false
    @State private var usedPasteboardChangeCount: Int? = nil
    @State private var workspaceFiles: [String] = []
    @State private var workspaceFilesCwd: String? = nil
    @State private var workspaceFilesLoading: Bool = false
    @State private var showModelPicker: Bool = false
    @State private var modelCatalog: AgentModelCatalog? = nil
    @State private var modelCatalogLoading: Bool = false
    @State private var modelCatalogError: String? = nil

    private var paneQueueKey: String {
        vm.agentChatKey(hostId: pane.hostId, blockId: pane.blockId)
    }

    private var queuedMessages: [QueuedUserMessage] {
        vm.queuedChatMessages(hostId: pane.hostId, blockId: pane.blockId)
    }

    private var isAnySending: Bool {
        store.isSending || vm.isChatQueueSending(hostId: pane.hostId, blockId: pane.blockId)
    }

    private var effectiveStatusState: String? {
        blockMeta != nil ? blockMeta?.statusState : pane.statusState
    }

    private var isWorking: Bool {
        effectiveStatusState == "working"
    }

    private var isBlocked: Bool {
        effectiveStatusState == "blocked"
    }

    private var isAgentBusy: Bool {
        isWorking || isBlocked
    }

    private var agentKindHint: String? {
        blockMeta?.agentChatKind
    }

    private var activeAgentName: String {
        if let snap = store.snapshot {
            return snap.agentDisplayName
        }
        switch agentKindHint {
        case "claude": return "Claude Code"
        case "codex": return "Codex"
        case "agy": return "Antigravity"
        case "opencode": return "OpenCode"
        case "hermes": return "Hermes"
        case "omp": return "Oh My Pi"
        case "pi": return "Pi"
        default: return L10n.tr("chat.agent_fallback", lang: lang)
        }
    }

    private var activeAgentGlyph: String {
        if let snap = store.snapshot {
            return snap.agentGlyph
        }
        return blockMeta?.glyph ?? "terminal"
    }

    private var composerPlaceholder: String {
        L10n.fmt("chat.message_agent_placeholder", lang: lang, activeAgentName)
    }

    var body: some View {
        VStack(spacing: 0) {
            if isBlocked {
                blockedAlertBanner
                    .frame(maxWidth: 720)
                    .frame(maxWidth: .infinity)
            }

            ZStack(alignment: .bottomTrailing) {
                chatBodyContent

                if showScrollToBottom {
                    HStack(spacing: 8) {
                        Spacer(minLength: 0)
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            followLatest.toggle()
                            userDisabledFollow = !followLatest
                            if followLatest {
                                isPinnedToBottom = true
                                withAnimation(.easeOut(duration: 0.22)) {
                                    showScrollToBottom = false
                                }
                                NotificationCenter.default.post(
                                    name: .rettyAgentChatScrollBottom,
                                    object: pane.id
                                )
                            }
                        } label: {
                            Image(systemName: "arrow.down.to.line")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(followLatest ? Color(rgb: theme.accent) : Color(rgb: theme.textDim))
                                .frame(width: 36, height: 36)
                                .background(
                                    Circle()
                                        .fill(
                                            followLatest
                                                ? Color(rgb: theme.accent).opacity(theme.dark ? 0.22 : 0.14)
                                                : Color(rgb: theme.paneHeaderBg).opacity(0.92)
                                        )
                                        .overlay(
                                            Circle().stroke(
                                                followLatest ? Color(rgb: theme.accent).opacity(0.55) : Color(rgb: theme.border),
                                                lineWidth: 0.8
                                            )
                                        )
                                        .shadow(color: .black.opacity(theme.dark ? 0.35 : 0.12), radius: 8, y: 3)
                                )
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(L10n.tr("settings.chat_follow_latest", lang: lang))

                        Button {
                            if vm.chatFollowLatest && !userDisabledFollow {
                                followLatest = true
                            }
                            withAnimation(.easeOut(duration: 0.22)) {
                                showScrollToBottom = false
                            }
                            NotificationCenter.default.post(
                                name: .rettyAgentChatScrollBottom,
                                object: pane.id
                            )
                        } label: {
                            Image(systemName: "arrow.down")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(Color(rgb: theme.text))
                                .frame(width: 36, height: 36)
                                .background(
                                    Circle()
                                        .fill(Color(rgb: theme.paneHeaderBg))
                                        .overlay(Circle().stroke(Color(rgb: theme.border), lineWidth: 0.8))
                                        .shadow(color: .black.opacity(theme.dark ? 0.35 : 0.12), radius: 8, y: 3)
                                )
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.trailing, 14)
                    .padding(.bottom, 12)
                    .frame(maxWidth: 780)
                    .frame(maxWidth: .infinity)
                    .transition(.opacity.combined(with: .scale(scale: 0.85)))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            VStack(spacing: 0) {
                if inlineVtOpen {
                    inlineVtCard
                }

                if let tasks = store.snapshot?.tasks, !tasks.isEmpty {
                    let allDone = tasks.allSatisfy { $0.status == "done" || $0.status == "skipped" }
                    if !(allDone && !store.pendingPrompts.isEmpty) {
                        tasksChecklistCard(tasks)
                    }
                }

                if !queuedMessages.isEmpty {
                    queuedMessagesCard
                }

                if !filteredAtMentions.isEmpty || (activeAtMentionSpan != nil && workspaceFilesLoading) {
                    atMentionStrip
                }

                if !filteredSlashCommands.isEmpty {
                    slashCommandStrip
                }

                if let uploadMsg = uploadStatusText ?? vm.chatQueueUploadStatus[paneQueueKey] {
                    uploadStatusBanner(uploadMsg)
                }

                if hasClipboardImage
                    && usedPasteboardChangeCount != UIPasteboard.general.changeCount
                    && pendingAttachments.isEmpty
                    && !isAnySending {
                    clipboardImageQuickBar
                }

                chatComposerBar

                if showUsageFooter {
                    usageFooterStrip(store.snapshot?.usage)
                }
            }
            .frame(maxWidth: 720)
            .frame(maxWidth: .infinity)
        }
        .background(Color(rgb: theme.paneBg))
        .onAppear {
            hasClipboardImage = UIPasteboard.general.hasImages
            RettyBridge.shared.ensureTerminal(
                hostId: pane.hostId,
                sessionId: pane.sessionId,
                blockId: pane.blockId
            )
            if isActive {
                store.startPolling(
                    hostId: pane.hostId,
                    blockId: pane.blockId,
                    agentHint: agentKindHint,
                    isActiveRun: { [weak vm] in
                        let st = vm?.workspace.hosts
                            .first(where: { $0.id == pane.hostId })?
                            .blocks[pane.blockId]?.statusState
                        return st == "working" || st == "blocked"
                    }
                )
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.didBecomeActiveNotification)) { _ in
            hasClipboardImage = UIPasteboard.general.hasImages
        }
        .onReceive(NotificationCenter.default.publisher(for: UIPasteboard.changedNotification)) { _ in
            hasClipboardImage = UIPasteboard.general.hasImages
        }
        .onDisappear {
            store.stopPolling()
            store.cancelPostTurnUsageProbe()
            composerFocused = false
            composerController.resignFocus()
        }
        .onChange(of: isWorking) { working in
            if !working {
                liveActivityExpanded = false
            }
        }
        .onChange(of: isAgentBusy) { busy in
            if busy {
                store.cancelPostTurnUsageProbe()
            } else {
                if isActive && activeAgentKey == "agy" && queuedMessages.isEmpty {
                    let hid = pane.hostId
                    let sid = pane.sessionId
                    let bid = pane.blockId
                    let akey = activeAgentKey
                    let ahint = agentKindHint
                    store.schedulePostTurnUsageProbe(
                        hostId: hid,
                        sessionId: sid,
                        blockId: bid,
                        agentKey: akey,
                        agentHint: ahint,
                        hasQueuedMessages: { [weak vm] in
                            !(vm?.queuedChatMessages(hostId: hid, blockId: bid).isEmpty ?? true)
                        },
                        isBusy: { [weak vm] in
                            let st = vm?.workspace.hosts
                                .first(where: { $0.id == hid })?
                                .blocks[bid]?.statusState
                            return st == "working" || st == "blocked"
                        }
                    )
                }
            }
        }
        .onChange(of: agentKindHint) { newHint in
            guard isActive,
                  let newHint, !newHint.isEmpty,
                  !store.didManuallySelectSession,
                  let selKind = store.selectedAgentKind, !selKind.isEmpty,
                  selKind != newHint
            else { return }
            store.selectedSessionId = nil
            store.selectedSessionPath = nil
            store.selectedAgentKind = nil
            store.snapshot = nil
            TerminalAgentUsageCache.shared.clearSession(hostId: pane.hostId, blockId: pane.blockId)
            Task {
                await store.refresh(
                    hostId: pane.hostId,
                    blockId: pane.blockId,
                    agentHint: newHint,
                    forceReload: true,
                    initial: true
                )
            }
        }
        .onChange(of: blockMeta?.rawPwd ?? blockMeta?.pwd) { newPwd in
            guard isActive,
                  !store.didManuallySelectSession,
                  let newPwd, !newPwd.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            else { return }
            Task {
                await store.refresh(
                    hostId: pane.hostId,
                    blockId: pane.blockId,
                    agentHint: agentKindHint,
                    forceReload: false,
                    initial: store.snapshot == nil
                )
            }
        }
        .onChange(of: effectiveStatusState) { _ in
            guard isActive else { return }
            Task {
                await store.refresh(
                    hostId: pane.hostId,
                    blockId: pane.blockId,
                    agentHint: agentKindHint,
                    forceReload: false,
                    initial: false
                )
            }
        }
        .onChange(of: vm.chatQueueDispatchTick[paneQueueKey]) { tick in
            guard isActive, (tick ?? 0) > 0 else { return }
            store.sentPromptThisTurn = true
            store.triggerBurstPolling(seconds: 12)
            Task {
                try? await Task.sleep(nanoseconds: 400_000_000)
                await store.refresh(
                    hostId: pane.hostId,
                    blockId: pane.blockId,
                    agentHint: agentKindHint,
                    forceReload: false,
                    initial: false
                )
            }
        }
        .onChange(of: store.draftText) { newDraft in
            if parseActiveAtMention(newDraft) != nil {
                loadWorkspaceFilesIfNeeded()
            }
        }
        .onChange(of: isActive) { active in
            if active {
                RettyBridge.shared.ensureTerminal(
                    hostId: pane.hostId,
                    sessionId: pane.sessionId,
                    blockId: pane.blockId
                )
                store.startPolling(
                    hostId: pane.hostId,
                    blockId: pane.blockId,
                    agentHint: agentKindHint,
                    isActiveRun: { [weak vm] in
                        let st = vm?.workspace.hosts
                            .first(where: { $0.id == pane.hostId })?
                            .blocks[pane.blockId]?.statusState
                        return st == "working" || st == "blocked"
                    }
                )
            } else {
                store.stopPolling()
                store.cancelPostTurnUsageProbe()
                composerFocused = false
                composerController.resignFocus()
            }
        }
        .sheet(item: $store.inspectedStepGroup) { group in
            StepGroupInspectorSheet(
                group: group,
                theme: theme,
                lang: lang,
                onCopy: { text in
                    UIPasteboard.general.string = text
                    onToast(L10n.tr("pane.copied", lang: lang))
                }
            )
        }
        .sheet(isPresented: $showModelPicker) {
            let modelCmd = activeAgentKey == "opencode" ? "/models" : "/model"
            let rawActiveModel = store.snapshot?.usage?.model
                ?? store.snapshot?.model
                ?? modelCatalog?.currentModel
                ?? ""
            let rawActiveEffort = store.snapshot?.usage?.thinkingLevel ?? ""
            ModelPickerSheet(
                catalog: modelCatalog,
                isLoading: modelCatalogLoading,
                errorMessage: modelCatalogError,
                activeAgentKey: activeAgentKey,
                activeModelRaw: rawActiveModel,
                activeEffortRaw: rawActiveEffort,
                theme: theme,
                lang: lang,
                onSelect: { modelId, modelLabel, effort in
                    showModelPicker = false
                    switchModelGraphically(modelId: modelId, modelLabel: modelLabel, effort: effort)
                },
                onRefresh: {
                    loadModelCatalog(force: true)
                },
                onOpenTerminalPicker: {
                    showModelPicker = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                        openInteractiveSlash(modelCmd)
                    }
                }
            )
            .presentationDetents([.medium, .large])
            .presentationDragIndicator(.visible)
        }
        .photosPicker(isPresented: $showPhotoPicker, selection: $photoPickerItem, matching: .images)
        .onChange(of: photoPickerItem) { item in
            guard let item else { return }
            photoPickerItem = nil
            loadingPhotoCount += 1
            Task {
                defer {
                    Task { @MainActor in
                        loadingPhotoCount = max(0, loadingPhotoCount - 1)
                    }
                }
                if let rawData = try? await item.loadTransferable(type: Data.self), !rawData.isEmpty {
                    let uiImg = UIImage(data: rawData)
                    // Normalize HEIC/unusual formats to JPEG/PNG so remote CLI agents always decode them
                    let rawExt = item.supportedContentTypes.first?.preferredFilenameExtension?.lowercased() ?? "jpg"
                    let (finalExt, finalData): (String, Data) = {
                        if ["png", "jpg", "jpeg", "webp", "gif"].contains(rawExt) {
                            return (rawExt, rawData)
                        }
                        if let jpeg = uiImg?.jpegData(compressionQuality: 0.9) {
                            return ("jpg", jpeg)
                        }
                        return (rawExt, rawData)
                    }()
                    let name = "photo_\(Int(Date().timeIntervalSince1970)).\(finalExt)"
                    await MainActor.run {
                        withAnimation(.easeOut(duration: 0.16)) {
                            pendingAttachments.append(
                                PendingChatAttachment(
                                    id: UUID(),
                                    name: name,
                                    data: finalData,
                                    thumbnail: uiImg,
                                    isImage: true
                                )
                            )
                        }
                        UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    }
                }
            }
        }
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [.item],
            allowsMultipleSelection: false
        ) { result in
            guard case .success(let urls) = result, let url = urls.first else { return }
            let access = url.startAccessingSecurityScopedResource()
            defer { if access { url.stopAccessingSecurityScopedResource() } }
            if let data = try? Data(contentsOf: url), !data.isEmpty {
                let name = url.lastPathComponent
                let thumb = UIImage(data: data)
                withAnimation(.easeOut(duration: 0.16)) {
                    pendingAttachments.append(
                        PendingChatAttachment(
                            id: UUID(),
                            name: name,
                            data: data,
                            thumbnail: thumb,
                            isImage: thumb != nil
                        )
                    )
                }
                UIImpactFeedbackGenerator(style: .light).impactOccurred()
            }
        }
    }

    // MARK: - Collapsible Live Tasks / Steps Card

    @ViewBuilder
    private func tasksChecklistCard(_ tasks: [AgentTaskItem]) -> some View {
        let total = tasks.count
        let doneCount = tasks.filter { $0.status == "done" || $0.status == "skipped" }.count
        let activeItem = tasks.first { $0.status == "in_progress" }
        let allDone = doneCount == total
        let expanded = tasksExpandedOverride ?? (activeItem != nil)
        let badgeColor = allDone
            ? Color(rgb: theme.online)
            : (activeItem != nil ? Color(rgb: theme.accent) : Color(rgb: theme.textDim))
        let headerTitle: String = {
            if let cur = activeItem {
                return cur.activeForm ?? cur.title
            } else if allDone {
                return L10n.fmt("chat.tasks_all_done", lang: lang, "\(total)")
            } else {
                return L10n.fmt("chat.tasks_title", lang: lang, "\(doneCount)", "\(total)")
            }
        }()

        VStack(spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.18)) {
                    tasksExpandedOverride = !expanded
                }
            } label: {
                HStack(spacing: 8) {
                    Text("\(doneCount)/\(total)")
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(badgeColor)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2.5)
                        .background(Capsule().fill(badgeColor.opacity(theme.dark ? 0.22 : 0.14)))

                    Text(headerTitle)
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(activeItem != nil ? Color(rgb: theme.text) : Color(rgb: theme.textDim))
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    Image(systemName: expanded ? "chevron.down" : "chevron.up")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color(rgb: theme.textFaint))
                }
                .padding(.horizontal, 11)
                .padding(.vertical, 8)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if expanded {
                Divider().overlay(Color(rgb: theme.borderSubtle))
                let taskRows = VStack(alignment: .leading, spacing: 5) {
                    ForEach(tasks) { item in
                        let inProg = item.status == "in_progress"
                        let isDone = item.status == "done" || item.status == "skipped"
                        let label = inProg ? (item.activeForm ?? item.title) : item.title
                        HStack(spacing: 8) {
                            taskStatusIcon(item.status)
                            Text(label)
                                .font(.system(size: 12.5, weight: inProg ? .medium : .regular))
                                .foregroundStyle(
                                    inProg ? Color(rgb: theme.text)
                                    : (item.status == "failed" ? Color(rgb: theme.error)
                                       : (isDone ? Color(rgb: theme.textFaint) : Color(rgb: theme.textDim)))
                                )
                                .strikethrough(isDone)
                                .lineLimit(2)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 3.5)
                        .background(
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(inProg ? Color(rgb: theme.accent).opacity(theme.dark ? 0.14 : 0.09) : .clear)
                        )
                    }
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 7)

                let maxVisibleCount = horizontalSizeClass == .compact ? 4 : 5
                let scrollHeight: CGFloat = horizontalSizeClass == .compact ? 128 : 168
                if tasks.count > maxVisibleCount {
                    ScrollView(.vertical, showsIndicators: true) {
                        taskRows
                    }
                    .frame(height: scrollHeight)
                } else {
                    taskRows
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(rgb: theme.paneHeaderBg))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(Color(rgb: theme.borderSubtle), lineWidth: 0.7)
                )
        )
        .padding(.horizontal, 12)
        .padding(.top, 4)
    }

    @ViewBuilder
    private func taskStatusIcon(_ status: String) -> some View {
        switch status {
        case "done":
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 13))
                .foregroundStyle(Color(rgb: theme.online))
        case "in_progress":
            Image(systemName: "circle.inset.filled")
                .font(.system(size: 13))
                .foregroundStyle(Color(rgb: theme.accent))
        case "failed":
            Image(systemName: "xmark.circle.fill")
                .font(.system(size: 13))
                .foregroundStyle(Color(rgb: theme.error))
        case "skipped":
            Image(systemName: "minus.circle")
                .font(.system(size: 13))
                .foregroundStyle(Color(rgb: theme.textFaint))
        default:
            Image(systemName: "circle")
                .font(.system(size: 13))
                .foregroundStyle(Color(rgb: theme.border))
        }
    }

    // MARK: - Blocked / Structured Permission & Diff Approval Card

    private var blockedAlertBanner: some View {
        let approval = store.snapshot?.pendingApproval
        let tailLines = store.snapshot?.liveTailLines ?? []
        let toolBadge = approval?.toolName ?? L10n.tr("chat.waiting_approval", lang: lang)
        let headline = approval?.summary
            ?? blockMeta?.statusTitle
            ?? L10n.tr("chat.waiting_approval", lang: lang)
        let filePath = approval?.filePath.flatMap { $0 == headline ? nil : $0 }
        let cmdPreview = approval?.commandPreview
        let diffPreview = approval?.diffPreview
        let showFallbackTail = cmdPreview == nil && diffPreview == nil && !tailLines.isEmpty
        let options: [AgentApprovalOption] = {
            if let opts = approval?.options, !opts.isEmpty {
                return opts
            }
            return [
                AgentApprovalOption(label: L10n.tr("chat.quick_confirm", lang: lang), inputSeq: "enter", style: "approve"),
                AgentApprovalOption(label: L10n.tr("chat.quick_yes", lang: lang), inputSeq: "yes", style: "allow_session"),
                AgentApprovalOption(label: L10n.tr("chat.quick_no", lang: lang), inputSeq: "no", style: "reject"),
                AgentApprovalOption(label: "Esc", inputSeq: "esc", style: "neutral"),
            ]
        }()

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 7) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 13))
                    .foregroundStyle(Color(rgb: theme.blocked))

                Text(toolBadge)
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(Color(rgb: theme.blocked))
                    .padding(.horizontal, 6.5)
                    .padding(.vertical, 2)
                    .background(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(Color(rgb: theme.blocked).opacity(theme.dark ? 0.24 : 0.16))
                    )

                Text(headline)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Color(rgb: theme.text))
                    .lineLimit(1)

                Spacer(minLength: 4)

                Button {
                    onSwitchToTerminal()
                } label: {
                    Text(L10n.tr("chat.open_terminal", lang: lang))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color(rgb: theme.text))
                        .padding(.horizontal, 8.5)
                        .padding(.vertical, 4.5)
                        .background(
                            Capsule()
                                .fill(theme.dark ? Color.white.opacity(0.10) : Color.black.opacity(0.07))
                        )
                }
                .buttonStyle(.plain)
            }

            if let filePath, !filePath.isEmpty {
                Text(filePath)
                    .font(.custom("JetBrainsMono-Regular", size: 11))
                    .foregroundStyle(Color(rgb: theme.textDim))
                    .lineLimit(1)
            }

            if let cmd = cmdPreview, !cmd.isEmpty {
                HStack(spacing: 0) {
                    Rectangle()
                        .fill(Color(rgb: theme.blocked))
                        .frame(width: 2.5)
                    Text("$ \(cmd)")
                        .font(.custom("JetBrainsMono-Regular", size: 11.5))
                        .foregroundStyle(Color(rgb: theme.text))
                        .lineLimit(5)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .background(Color(rgb: theme.paneBg).opacity(0.84))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }

            if let diff = diffPreview, !diff.isEmpty {
                let diffLines = Array(diff.components(separatedBy: "\n").prefix(22))
                ScrollView([.vertical, .horizontal], showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 1) {
                        ForEach(Array(diffLines.enumerated()), id: \.offset) { _, line in
                            let isAdd = line.hasPrefix("+") && !line.hasPrefix("+++")
                            let isDel = line.hasPrefix("-") && !line.hasPrefix("---")
                            let isHunk = line.hasPrefix("@@")
                            let fg: Color = isAdd ? Color(rgb: theme.online)
                                : (isDel ? Color(rgb: theme.error)
                                   : (isHunk ? Color(rgb: theme.accent) : Color(rgb: theme.textDim)))
                            let bg: Color = isAdd ? Color(rgb: theme.online).opacity(theme.dark ? 0.16 : 0.12)
                                : (isDel ? Color(rgb: theme.error).opacity(theme.dark ? 0.16 : 0.12)
                                   : (isHunk ? Color(rgb: theme.accent).opacity(theme.dark ? 0.12 : 0.08) : .clear))
                            Text(line)
                                .font(.custom("JetBrainsMono-Regular", size: 10.5))
                                .foregroundStyle(fg)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 1)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(bg)
                        }
                    }
                    .padding(.vertical, 4)
                }
                .frame(maxHeight: 150)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color(rgb: theme.paneBg).opacity(0.86))
                        .overlay(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .stroke(Color(rgb: theme.borderSubtle), lineWidth: 0.6)
                        )
                )
            }

            if showFallbackTail {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(tailLines.suffix(3).enumerated()), id: \.offset) { _, line in
                        Text(line)
                            .font(.custom("JetBrainsMono-Regular", size: 11))
                            .foregroundStyle(Color(rgb: theme.textDim))
                            .lineLimit(2)
                    }
                }
                .padding(.horizontal, 9)
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .fill(Color(rgb: theme.paneBg).opacity(0.75))
                )
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(options) { opt in
                        let (tint, filled, icon): (Color, Bool, String?) = {
                            switch opt.style {
                            case "approve": return (Color(rgb: theme.online), true, "checkmark")
                            case "allow_session": return (Color(rgb: theme.accent), false, "checkmark.shield")
                            case "reject": return (Color(rgb: theme.error), false, "xmark")
                            default: return (Color(rgb: theme.textDim), false, nil)
                            }
                        }()
                        quickActionPill(
                            title: opt.label,
                            systemImage: icon,
                            tint: tint,
                            filled: filled
                        ) {
                            sendQuickInput(opt.inputSeq)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(Color(rgb: theme.blocked).opacity(theme.dark ? 0.13 : 0.09))
        .overlay(
            Rectangle()
                .fill(Color(rgb: theme.blocked).opacity(0.35))
                .frame(height: 0.6),
            alignment: .bottom
        )
    }

    private func quickActionPill(
        title: String,
        systemImage: String?,
        tint: Color,
        filled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 4) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.system(size: 10.5, weight: .bold))
                }
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
            }
            .foregroundStyle(filled ? .white : tint)
            .padding(.horizontal, 10)
            .padding(.vertical, 5.5)
            .background(
                Capsule()
                    .fill(filled ? tint : tint.opacity(theme.dark ? 0.16 : 0.12))
            )
        }
        .buttonStyle(.plain)
    }

    private func sendQuickInput(_ seq: String) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        store.triggerBurstPolling(seconds: 12)
        Task {
            do {
                try await RettyBridge.shared.sendAgentQuickInput(
                    hostId: pane.hostId,
                    sessionId: pane.sessionId,
                    blockId: pane.blockId,
                    sequence: seq
                )
                try? await Task.sleep(nanoseconds: 350_000_000)
                await store.refresh(
                    hostId: pane.hostId,
                    blockId: pane.blockId,
                    agentHint: agentKindHint,
                    forceReload: false,
                    initial: false
                )
            } catch {
                onToast(error.localizedDescription)
            }
        }
    }

    // MARK: - Main Conversation Scroll Content

    @ViewBuilder
    private var chatBodyContent: some View {
        if store.isLoading && store.snapshot == nil {
            VStack(spacing: 12) {
                ProgressView()
                Text(L10n.tr("chat.loading_transcript", lang: lang))
                    .font(.system(size: 14))
                    .foregroundStyle(Color(rgb: theme.textDim))
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let err = store.errorMessage, store.snapshot == nil {
            VStack(spacing: 14) {
                Image(systemName: "bubble.left.and.exclamationmark.bubble.right")
                    .font(.system(size: 32))
                    .foregroundStyle(Color(rgb: theme.textFaint))
                Text(err)
                    .font(.system(size: 14))
                    .foregroundStyle(Color(rgb: theme.textDim))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 28)

                HStack(spacing: 10) {
                    Button {
                        Task {
                            await store.refresh(
                                hostId: pane.hostId,
                                blockId: pane.blockId,
                                agentHint: agentKindHint,
                                forceReload: true,
                                initial: true
                            )
                        }
                    } label: {
                        Text(L10n.tr("chat.retry", lang: lang))
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .background(Capsule().fill(Color(rgb: theme.accent)))
                    }
                    .buttonStyle(.plain)

                    Button {
                        onSwitchToTerminal()
                    } label: {
                        Text(L10n.tr("chat.open_terminal", lang: lang))
                            .font(.system(size: 13.5, weight: .medium))
                            .foregroundStyle(Color(rgb: theme.text))
                            .padding(.horizontal, 16)
                            .padding(.vertical, 8)
                            .background(
                                Capsule()
                                    .fill(theme.dark ? Color.white.opacity(0.08) : Color.black.opacity(0.06))
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let snap = store.snapshot {
            if snap.turns.isEmpty && store.pendingPrompts.isEmpty {
                VStack(spacing: 10) {
                    ProgramGlyphCard(
                        glyph: snap.agentGlyph,
                        theme: theme,
                        size: 40,
                        statusColor: nil,
                        ringColor: Color(rgb: theme.paneBg)
                    )
                    Text(L10n.tr("chat.empty_session", lang: lang))
                        .font(.system(size: 14.5))
                        .foregroundStyle(Color(rgb: theme.textDim))
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                GeometryReader { scrollGeo in
                    ScrollViewReader { proxy in
                        ScrollView {
                            let totalTurns = snap.turns.count
                            let startIdx = max(0, totalTurns - visibleTurnLimit)
                            let visibleTurns = Array(snap.turns[startIdx...])
                            // Use windowed eager VStack (recent turns first) so SwiftUI computes
                            // exact content height quickly on open/keyboard resize without rendering
                            // hundreds of historical turns up front.
                            VStack(alignment: .leading, spacing: 20) {
                                if startIdx > 0 || snap.hasEarlierHistory {
                                    HStack {
                                        Spacer(minLength: 0)
                                        Button {
                                            loadEarlierBatch()
                                        } label: {
                                            HStack(spacing: 6) {
                                                if store.isLoadingEarlier {
                                                    ProgressView()
                                                        .scaleEffect(0.72)
                                                        .frame(width: 14, height: 14)
                                                } else {
                                                    Image(systemName: store.loadEarlierError ? "arrow.clockwise" : "clock.arrow.circlepath")
                                                        .font(.system(size: 11.5, weight: .medium))
                                                }
                                                Text(earlierHistoryLabel(startIdx: startIdx, snap: snap))
                                                    .font(.system(size: 12.5, weight: .medium))
                                            }
                                            .foregroundStyle(
                                                store.isLoadingEarlier
                                                    ? Color(rgb: theme.accent)
                                                    : (store.loadEarlierError ? Color(rgb: theme.error) : Color(rgb: theme.textDim))
                                            )
                                            .padding(.horizontal, 13)
                                            .padding(.vertical, 6)
                                            .background(
                                                Capsule()
                                                    .fill(Color(rgb: theme.paneHeaderBg))
                                                    .overlay(
                                                        Capsule().stroke(
                                                            store.isLoadingEarlier
                                                                ? Color(rgb: theme.accent).opacity(0.6)
                                                                : (store.loadEarlierError ? Color(rgb: theme.error).opacity(0.6) : Color(rgb: theme.border)),
                                                            lineWidth: 0.8
                                                        )
                                                    )
                                            )
                                        }
                                        .buttonStyle(.plain)
                                        Spacer(minLength: 0)
                                    }
                                }

                                ForEach(visibleTurns) { turn in
                                    AgentTurnView(
                                        turn: turn,
                                        agentGlyph: snap.agentGlyph,
                                        theme: theme,
                                        lang: lang,
                                        isTimelineExpanded: store.expandedTurnIds.contains(turn.id),
                                        thumbImages: store.thumbImages,
                                        onToggleTimeline: {
                                            withAnimation(.easeInOut(duration: 0.2)) {
                                                store.toggleTurnExpanded(turn.id)
                                            }
                                        },
                                        onInspectGroup: { group in
                                            store.inspectedStepGroup = group
                                        },
                                        onNeedThumb: { img in
                                            store.loadThumbnailIfNeeded(
                                                hostId: pane.hostId,
                                                blockId: pane.blockId,
                                                image: img
                                            )
                                        },
                                        onTapImage: { img in
                                            onOpenImagePath(img.path)
                                        },
                                        onCopyText: { text in
                                            UIPasteboard.general.string = text
                                            onToast(L10n.tr("pane.copied", lang: lang))
                                        }
                                    )
                                    .id(turn.id)
                                }

                                // Optimistic user bubbles shown immediately (0ms) after Send until JSONL flushes
                                ForEach(store.pendingPrompts) { pending in
                                    VStack(alignment: .leading, spacing: 10) {
                                        HStack {
                                            Spacer(minLength: 42)
                                            VStack(alignment: .leading, spacing: 6) {
                                                if !pending.attachmentNames.isEmpty {
                                                    HStack(spacing: 6) {
                                                        ForEach(Array(pending.attachmentNames.enumerated()), id: \.offset) { idx, name in
                                                            if idx < pending.attachmentThumbs.count, let uiImg = pending.attachmentThumbs[idx] {
                                                                Image(uiImage: uiImg)
                                                                    .resizable()
                                                                    .scaledToFill()
                                                                    .frame(width: 62, height: 62)
                                                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                                                    .overlay(
                                                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                                            .stroke(Color(rgb: theme.border), lineWidth: 0.6)
                                                                    )
                                                            } else {
                                                                HStack(spacing: 4) {
                                                                    Image(systemName: "paperclip")
                                                                        .font(.system(size: 11))
                                                                    Text(name)
                                                                        .font(.system(size: 11.5))
                                                                        .lineLimit(1)
                                                                }
                                                                .foregroundStyle(Color(rgb: theme.text))
                                                                .padding(.horizontal, 8)
                                                                .padding(.vertical, 5)
                                                                .background(
                                                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                                        .fill(theme.dark ? Color.white.opacity(0.12) : Color.black.opacity(0.07))
                                                                )
                                                            }
                                                        }
                                                    }
                                                }
                                                if !pending.text.isEmpty {
                                                    Text(pending.text)
                                                        .font(.system(size: 15))
                                                        .foregroundStyle(Color(rgb: theme.text))
                                                        .multilineTextAlignment(.leading)
                                                        .fixedSize(horizontal: false, vertical: true)
                                                }
                                            }
                                            .padding(.horizontal, 14)
                                            .padding(.vertical, 10)
                                            .background(
                                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                                    .fill(
                                                        theme.dark
                                                            ? Color.white.opacity(0.09)
                                                            : Color.black.opacity(0.055)
                                                    )
                                            )
                                        }
                                        HStack(spacing: 8) {
                                            ProgressView()
                                                .scaleEffect(0.72)
                                            Text(
                                                !pending.attachmentNames.isEmpty && uploadStatusText != nil
                                                    ? (uploadStatusText ?? L10n.tr("chat.thinking", lang: lang))
                                                    : L10n.tr("chat.thinking", lang: lang)
                                            )
                                            .font(.system(size: 13.5))
                                            .foregroundStyle(Color(rgb: theme.textDim))
                                        }
                                    }
                                    .id(pending.id)
                                }

                                // Collapsible live terminal activity bar (collapsed by default to a single updating line)
                                if isWorking && !inlineVtOpen {
                                    VStack(alignment: .leading, spacing: 6) {
                                        HStack(spacing: 6) {
                                            Button {
                                                withAnimation(.easeInOut(duration: 0.16)) {
                                                    liveActivityExpanded.toggle()
                                                }
                                            } label: {
                                                HStack(spacing: 6) {
                                                    ProgressView()
                                                        .scaleEffect(0.6)
                                                        .frame(width: 11, height: 11)
                                                    Text(L10n.tr("chat.live_terminal_activity", lang: lang))
                                                        .font(.system(size: 11.5, weight: .semibold))
                                                        .foregroundStyle(Color(rgb: theme.working))
                                                        .fixedSize()
                                                    if !liveActivityExpanded, let lastLine = snap.liveTailLines.last, !lastLine.isEmpty {
                                                        Text(lastLine)
                                                            .font(.custom("JetBrainsMono-Regular", size: 10.5))
                                                            .foregroundStyle(Color(rgb: theme.textDim))
                                                            .lineLimit(1)
                                                            .truncationMode(.tail)
                                                    }
                                                    Spacer(minLength: 4)
                                                    Image(systemName: liveActivityExpanded ? "chevron.down" : "chevron.right")
                                                        .font(.system(size: 10, weight: .semibold))
                                                        .foregroundStyle(Color(rgb: theme.textFaint))
                                                }
                                                .contentShape(Rectangle())
                                            }
                                            .buttonStyle(.plain)

                                            Button {
                                                onSwitchToTerminal()
                                            } label: {
                                                Image(systemName: "terminal")
                                                    .font(.system(size: 11))
                                                    .foregroundStyle(Color(rgb: theme.textDim))
                                                    .frame(width: 22, height: 22)
                                            }
                                            .buttonStyle(.plain)
                                        }

                                        if liveActivityExpanded && !snap.liveTailLines.isEmpty {
                                            VStack(alignment: .leading, spacing: 3) {
                                                ForEach(Array(snap.liveTailLines.suffix(5).enumerated()), id: \.offset) { _, line in
                                                    Text(line)
                                                        .font(.custom("JetBrainsMono-Regular", size: 11))
                                                        .foregroundStyle(Color(rgb: theme.textDim))
                                                        .lineLimit(1)
                                                }
                                            }
                                        }
                                    }
                                    .padding(.horizontal, 11)
                                    .padding(.vertical, 7.5)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(
                                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                                            .fill(Color(rgb: theme.paneHeaderBg))
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 11, style: .continuous)
                                                    .stroke(Color(rgb: theme.working).opacity(0.28), lineWidth: 0.8)
                                            )
                                    )
                                    .id("agent_live_activity")
                                }

                                Color.clear
                                    .frame(height: 1)
                                    .id("agent_chat_bottom")
                                    .background(
                                        GeometryReader { g in
                                            Color.clear.preference(
                                                key: ChatBottomMaxYKey.self,
                                                value: g.frame(in: .named("agentChatScrollSpace")).maxY
                                            )
                                        }
                                    )
                            }
                            .padding(.horizontal, 16)
                            .padding(.top, 14)
                            .padding(.bottom, 18)
                            .frame(maxWidth: 780)
                            .frame(maxWidth: .infinity)
                            .background(
                                ScrollViewBottomDeltaPreserver(
                                    controller: scrollController,
                                    onUserScrollUp: {
                                        if followLatest {
                                            followLatest = false
                                        }
                                        if isPinnedToBottom {
                                            isPinnedToBottom = false
                                        }
                                    },
                                    onReachTop: {
                                        guard !isPinnedToBottom else { return }
                                        loadEarlierBatch()
                                    }
                                )
                            )
                        }
                        .frame(width: scrollGeo.size.width, height: scrollGeo.size.height)
                        .coordinateSpace(name: "agentChatScrollSpace")
                        .scrollDismissesKeyboard(.interactively)
                        .onPreferenceChange(ChatBottomMaxYKey.self) { maxY in
                            guard !isKeyboardAnimating,
                                  scrollGeo.size.height > 40,
                                  abs(scrollGeo.size.height - lastScrollViewportHeight) < 2
                            else { return }
                            let atBottom = maxY <= scrollGeo.size.height + 96
                            if isPinnedToBottom != atBottom {
                                isPinnedToBottom = atBottom
                            }
                            let settledAtBottom = maxY <= scrollGeo.size.height + 24
                            if settledAtBottom && !followLatest && vm.chatFollowLatest && !userDisabledFollow {
                                followLatest = true
                            }
                            let shouldShowBtn = !atBottom
                            if showScrollToBottom != shouldShowBtn {
                                showScrollToBottom = shouldShowBtn
                            }
                        }
                        .onChange(of: scrollGeo.size.height) { newHeight in
                            let prevHeight = lastScrollViewportHeight
                            lastScrollViewportHeight = newHeight
                            guard prevHeight > 40, newHeight > 40 else { return }
                            // Viewport resized (keyboard popup/dismiss, tasks/queued card, inline VT):
                            // keep the bottom locked in view if the user was already pinned at the bottom.
                            if abs(newHeight - prevHeight) > 12 && isPinnedToBottom {
                                isKeyboardAnimating = true
                                showScrollToBottom = false
                                proxy.scrollTo("agent_chat_bottom", anchor: .bottom)
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) {
                                    if isPinnedToBottom {
                                        proxy.scrollTo("agent_chat_bottom", anchor: .bottom)
                                    }
                                }
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.28) {
                                    if isPinnedToBottom {
                                        proxy.scrollTo("agent_chat_bottom", anchor: .bottom)
                                    }
                                    isKeyboardAnimating = false
                                }
                            }
                        }
                        .onAppear {
                            lastScrollViewportHeight = scrollGeo.size.height
                            followLatest = vm.chatFollowLatest
                            isPinnedToBottom = true
                            showScrollToBottom = false
                            scrollController.isInitialScrollReady = false
                            scrollController.pendingPrependAnchor = nil
                            proxy.scrollTo("agent_chat_bottom", anchor: .bottom)
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.06) {
                                proxy.scrollTo("agent_chat_bottom", anchor: .bottom)
                            }
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                                scrollController.isInitialScrollReady = true
                            }
                        }
                        .onChange(of: snap.turns.count) { newCount in
                            if newCount > 0 && isPinnedToBottom && !store.isLoadingEarlier {
                                DispatchQueue.main.async {
                                    proxy.scrollTo("agent_chat_bottom", anchor: .bottom)
                                }
                            }
                        }
                        .onChange(of: isKeyboardAnimating) { anim in
                            scrollController.isKeyboardAnimating = anim
                        }
                        .onChange(of: vm.chatFollowLatest) { newVal in
                            followLatest = newVal
                            userDisabledFollow = !newVal
                            if newVal {
                                isPinnedToBottom = true
                                showScrollToBottom = false
                                proxy.scrollTo("agent_chat_bottom", anchor: .bottom)
                            }
                        }
                        .onChange(of: store.selectedSessionPath) { _ in
                            visibleTurnLimit = 16
                            store.loadEarlierError = false
                            scrollController.isInitialScrollReady = false
                            scrollController.pendingPrependAnchor = nil
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                                scrollController.isInitialScrollReady = true
                            }
                        }
                        .onChange(of: liveScrollSignature(snap)) { _ in
                            if followLatest && !store.isLoadingEarlier {
                                DispatchQueue.main.async {
                                    proxy.scrollTo("agent_chat_bottom", anchor: .bottom)
                                }
                            }
                        }
                        .onChange(of: store.pendingPrompts.count) { newCount in
                            if newCount > 0 {
                                if vm.chatFollowLatest && !userDisabledFollow {
                                    followLatest = true
                                }
                                isPinnedToBottom = true
                                showScrollToBottom = false
                                // Defer by one layout tick so the newly appended bubble is measured first
                                DispatchQueue.main.async {
                                    proxy.scrollTo("agent_chat_bottom", anchor: .bottom)
                                }
                            }
                        }
                        .onChange(of: composerFocused) { focused in
                            if focused && isPinnedToBottom {
                                isKeyboardAnimating = true
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                                    proxy.scrollTo("agent_chat_bottom", anchor: .bottom)
                                }
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.30) {
                                    if isPinnedToBottom {
                                        proxy.scrollTo("agent_chat_bottom", anchor: .bottom)
                                    }
                                    isKeyboardAnimating = false
                                }
                            }
                        }
                        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { note in
                            guard isPinnedToBottom else { return }
                            isKeyboardAnimating = true
                            let dur = (note.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? Double) ?? 0.25
                            DispatchQueue.main.async {
                                withAnimation(.easeOut(duration: min(max(dur, 0.12), 0.32))) {
                                    proxy.scrollTo("agent_chat_bottom", anchor: .bottom)
                                }
                            }
                        }
                        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidShowNotification)) { _ in
                            if isPinnedToBottom {
                                DispatchQueue.main.async {
                                    proxy.scrollTo("agent_chat_bottom", anchor: .bottom)
                                    isKeyboardAnimating = false
                                    showScrollToBottom = false
                                }
                            } else {
                                isKeyboardAnimating = false
                            }
                        }
                        .onReceive(NotificationCenter.default.publisher(for: .rettyAgentChatScrollBottom)) { note in
                            if (note.object as? String) == pane.id {
                                isPinnedToBottom = true
                                showScrollToBottom = false
                                withAnimation(.easeOut(duration: 0.22)) {
                                    proxy.scrollTo("agent_chat_bottom", anchor: .bottom)
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    private func loadEarlierBatch() {
        guard let snap = store.snapshot, !store.isLoading, !store.isLoadingEarlier else { return }
        let startIdx = max(0, snap.turns.count - visibleTurnLimit)
        if startIdx > 0 {
            scrollController.capturePrependAnchor()
            visibleTurnLimit += 16
        } else if snap.hasEarlierHistory {
            Task {
                let added = await store.loadEarlierHistory(
                    hostId: pane.hostId,
                    blockId: pane.blockId,
                    agentHint: agentKindHint,
                    beforeApply: {
                        scrollController.capturePrependAnchor()
                    }
                )
                if added > 0 {
                    visibleTurnLimit += min(16, added)
                }
            }
        }
    }

    private func earlierHistoryLabel(startIdx: Int, snap: AgentConversationSnapshot) -> String {
        let isZh = lang.resolvedCode == "zh-Hans"
        if store.isLoadingEarlier {
            return isZh ? "正在加载更早历史…" : "Loading earlier history…"
        }
        if store.loadEarlierError {
            return isZh ? "加载失败，点击重试" : "Failed to load — tap to retry"
        }
        if startIdx > 0 {
            let step = min(startIdx, 16)
            return isZh ? "上滑或点击显示更早 \(step) 轮（共 \(startIdx) 轮）" : "Scroll up or tap for \(step) earlier (\(startIdx) hidden)"
        }
        let mb = Double(snap.earlierBytes) / (1024.0 * 1024.0)
        let sizeStr = mb >= 1.0
            ? String(format: "%.1f MB", mb)
            : "\(max(1, Int(snap.earlierBytes / 1024))) KB"
        return isZh ? "上滑或点击加载更早历史（约 \(sizeStr)）" : "Scroll up or tap to load earlier (~\(sizeStr))"
    }

    private func liveScrollSignature(_ snap: AgentConversationSnapshot) -> String {
        let last = snap.turns.last
        let lastId = last?.id ?? ""
        let tlCount = last?.timeline.count ?? 0
        let rLen = last?.finalResponse?.count ?? 0
        let tail = snap.liveTailLines.last ?? ""
        return "\(lastId):\(tlCount):\(rLen):\(tail)"
    }

    // MARK: - Upload Status & Clipboard Paste Quick Bar

    @ViewBuilder
    private func uploadStatusBanner(_ message: String) -> some View {
        HStack(spacing: 7) {
            ProgressView()
                .scaleEffect(0.68)
                .frame(width: 14, height: 14)
            Text(message)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(Color(rgb: theme.accent))
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color(rgb: theme.accent).opacity(theme.dark ? 0.16 : 0.10))
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(Color(rgb: theme.accent).opacity(0.32), lineWidth: 0.7)
                )
        )
        .padding(.horizontal, 12)
        .padding(.top, 4)
    }

    @ViewBuilder
    private var clipboardImageQuickBar: some View {
        HStack {
            Button {
                pasteClipboardImage()
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: "doc.on.clipboard")
                        .font(.system(size: 11.5, weight: .semibold))
                    Text(lang.resolvedCode == "zh-Hans" ? "粘贴剪贴板图片" : "Paste Clipboard Image")
                        .font(.system(size: 12, weight: .medium))
                }
                .foregroundStyle(Color(rgb: theme.accent))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(
                    Capsule()
                        .fill(Color(rgb: theme.accent).opacity(theme.dark ? 0.18 : 0.11))
                        .overlay(
                            Capsule()
                                .stroke(Color(rgb: theme.accent).opacity(0.30), lineWidth: 0.7)
                        )
                )
            }
            .buttonStyle(.plain)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 14)
        .padding(.top, 4)
    }

    private func pasteClipboardImage() {
        let pb = UIPasteboard.general
        guard let image = pb.image else {
            onToast(lang.resolvedCode == "zh-Hans" ? "剪贴板中没有图片" : "No image on clipboard")
            hasClipboardImage = false
            return
        }
        guard let data = image.pngData() ?? image.jpegData(compressionQuality: 0.9), !data.isEmpty else {
            onToast(lang.resolvedCode == "zh-Hans" ? "无法读取剪贴板图片" : "Failed to read clipboard image")
            return
        }
        let name = "clipboard_\(Int(Date().timeIntervalSince1970)).png"
        usedPasteboardChangeCount = pb.changeCount
        withAnimation(.easeOut(duration: 0.16)) {
            pendingAttachments.append(
                PendingChatAttachment(
                    id: UUID(),
                    name: name,
                    data: data,
                    thumbnail: image,
                    isImage: true
                )
            )
        }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    private func formatByteSize(_ bytes: Int) -> String {
        if bytes >= 1024 * 1024 {
            return String(format: "%.1f MB", Double(bytes) / (1024.0 * 1024.0))
        } else if bytes >= 1024 {
            return "\((bytes + 512) / 1024) KB"
        }
        return "\(bytes) B"
    }

    // MARK: - Bottom Composer Pill

    private var chatComposerBar: some View {
        let trimmed = store.draftText.trimmingCharacters(in: .whitespacesAndNewlines)
        let canSend = (!trimmed.isEmpty || !pendingAttachments.isEmpty) && !store.isSending && loadingPhotoCount == 0
        let usage = store.snapshot?.usage
        let isZh = lang.resolvedCode == "zh-Hans"
        let modelText = (usage?.model ?? store.snapshot?.model).map { formatShortModel($0) }
        let thinkingText = usage?.thinkingLevel
        let modeText = usage?.modeLabel

        return VStack(alignment: .leading, spacing: 8) {
                if !pendingAttachments.isEmpty || loadingPhotoCount > 0 {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        if loadingPhotoCount > 0 {
                            ProgressView()
                                .scaleEffect(0.65)
                                .frame(width: 12, height: 12)
                            Text(
                                lang.resolvedCode == "zh-Hans"
                                    ? "正在处理图片…"
                                    : "Preparing photo…"
                            )
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Color(rgb: theme.accent))
                        } else {
                            Circle()
                                .fill(Color(rgb: theme.online))
                                .frame(width: 6, height: 6)
                            Text(
                                lang.resolvedCode == "zh-Hans"
                                    ? "已附加 \(pendingAttachments.count) 个附件 · 发送时上传"
                                    : "\(pendingAttachments.count) attached · uploads on send"
                            )
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Color(rgb: theme.textDim))
                        }
                        Spacer(minLength: 0)
                        if !pendingAttachments.isEmpty {
                            Button {
                                withAnimation(.easeOut(duration: 0.15)) {
                                    pendingAttachments.removeAll()
                                }
                            } label: {
                                Text(lang.resolvedCode == "zh-Hans" ? "清空" : "Clear")
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(Color(rgb: theme.textFaint))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(pendingAttachments) { att in
                                if att.isImage, let thumb = att.thumbnail {
                                    ZStack(alignment: .topTrailing) {
                                        ZStack(alignment: .bottomLeading) {
                                            Image(uiImage: thumb)
                                                .resizable()
                                                .scaledToFill()
                                                .frame(width: 60, height: 60)
                                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                                .overlay(
                                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                                        .stroke(Color(rgb: theme.border), lineWidth: 0.7)
                                                )

                                            Text(formatByteSize(att.data.count))
                                                .font(.system(size: 8.5, weight: .semibold, design: .monospaced))
                                                .foregroundStyle(.white)
                                                .padding(.horizontal, 4)
                                                .padding(.vertical, 1)
                                                .background(
                                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                                        .fill(Color.black.opacity(0.68))
                                                )
                                                .padding(3)
                                        }

                                        Button {
                                            withAnimation(.easeOut(duration: 0.15)) {
                                                pendingAttachments.removeAll { $0.id == att.id }
                                            }
                                        } label: {
                                            Image(systemName: "xmark")
                                                .font(.system(size: 8.5, weight: .bold))
                                                .foregroundStyle(.white)
                                                .frame(width: 18, height: 18)
                                                .background(Circle().fill(Color.black.opacity(0.75)))
                                        }
                                        .buttonStyle(.plain)
                                        .offset(x: 4, y: -4)
                                    }
                                    .padding(.top, 4)
                                    .padding(.trailing, 4)
                                } else {
                                    HStack(spacing: 5) {
                                        Image(systemName: "paperclip")
                                            .font(.system(size: 11))
                                            .foregroundStyle(Color(rgb: theme.textDim))
                                        Text(att.name)
                                            .font(.system(size: 11.5, weight: .medium))
                                            .foregroundStyle(Color(rgb: theme.text))
                                            .lineLimit(1)
                                            .frame(maxWidth: 140, alignment: .leading)
                                        Text(formatByteSize(att.data.count))
                                            .font(.system(size: 9.5, design: .monospaced))
                                            .foregroundStyle(Color(rgb: theme.textFaint))
                                        Button {
                                            withAnimation(.easeOut(duration: 0.15)) {
                                                pendingAttachments.removeAll { $0.id == att.id }
                                            }
                                        } label: {
                                            Image(systemName: "xmark.circle.fill")
                                                .font(.system(size: 14))
                                                .foregroundStyle(Color(rgb: theme.textFaint))
                                        }
                                        .buttonStyle(.plain)
                                    }
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 6)
                                    .background(
                                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                                            .fill(Color(rgb: theme.paneBg))
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                                    .stroke(Color(rgb: theme.borderSubtle), lineWidth: 0.7)
                                            )
                                    )
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, 4)
                .padding(.top, 2)
            }

                // Top row inside composer card: full-width multiline input (native UITextView for reliable CJK IME clear)
                ChatComposerTextView(
                    text: $store.draftText,
                    isFocused: $composerFocused,
                    controller: composerController,
                    placeholder: composerPlaceholder,
                    textColor: UIColor(rgb: theme.text),
                    placeholderColor: UIColor(rgb: theme.textFaint),
                    tintColor: UIColor(rgb: theme.accent),
                    keyboardAppearance: theme.dark ? .dark : .light,
                    maxLines: 6
                )
                .frame(minHeight: 34)
                .padding(.top, 2)
                .padding(.horizontal, 4)

                // Bottom toolbar inside composer card:
                // Left: + (attach/session), Inline VT, Mode pill; Right: Model, Thinking, Keyboard hide, Send/Stop
                HStack(spacing: 6) {
                    Menu {
                        Button {
                            pasteClipboardImage()
                        } label: {
                            Label(
                                isZh ? "粘贴剪贴板图片" : "Paste Clipboard Image",
                                systemImage: "doc.on.clipboard"
                            )
                        }
                        Button {
                            showPhotoPicker = true
                        } label: {
                            Label(L10n.tr("chat.attach_photo", lang: lang), systemImage: "photo")
                        }
                        Button {
                            showFileImporter = true
                        } label: {
                            Label(L10n.tr("chat.attach_file", lang: lang), systemImage: "doc")
                        }
                        Divider()
                        Menu {
                            if store.availableSessions.isEmpty {
                                Text(L10n.tr("chat.no_other_sessions", lang: lang))
                            } else {
                                ForEach(store.availableSessions) { cand in
                                    Button {
                                        store.selectSession(cand, hostId: pane.hostId, blockId: pane.blockId)
                                    } label: {
                                        HStack {
                                            Text("\(cand.agentDisplayName) · \(cand.title)")
                                            if cand.path == store.selectedSessionPath {
                                                Image(systemName: "checkmark")
                                            }
                                        }
                                    }
                                }
                            }
                        } label: {
                            Label(
                                isZh ? "切换会话" : "Switch Session",
                                systemImage: "arrow.left.arrow.right"
                            )
                        }
                        Button {
                            store.selectedSessionId = nil
                            store.selectedSessionPath = nil
                            store.selectedAgentKind = nil
                            store.refreshSessionList(
                                hostId: pane.hostId,
                                blockId: pane.blockId,
                                agentHint: agentKindHint
                            )
                            Task {
                                await store.refresh(
                                    hostId: pane.hostId,
                                    blockId: pane.blockId,
                                    agentHint: agentKindHint,
                                    forceReload: true,
                                    initial: false
                                )
                            }
                        } label: {
                            Label(L10n.tr("chat.reload_transcript", lang: lang), systemImage: "arrow.clockwise")
                        }
                    } label: {
                        Image(systemName: "plus")
                            .font(.system(size: 16, weight: .medium))
                            .foregroundStyle(Color(rgb: theme.text))
                            .frame(width: 30, height: 30)
                            .background(
                                Circle()
                                    .fill(theme.dark ? Color.white.opacity(0.08) : Color.black.opacity(0.05))
                            )
                    }
                    .buttonStyle(.plain)

                    Button {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            inlineVtOpen.toggle()
                        }
                        if inlineVtOpen {
                            store.triggerBurstPolling(seconds: 20)
                        }
                    } label: {
                        Image(systemName: "terminal")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(inlineVtOpen ? Color(rgb: theme.accent) : Color(rgb: theme.textDim))
                            .frame(width: 30, height: 30)
                            .background(
                                Circle()
                                    .fill(inlineVtOpen
                                          ? Color(rgb: theme.accent).opacity(theme.dark ? 0.24 : 0.16)
                                          : (theme.dark ? Color.white.opacity(0.08) : Color.black.opacity(0.05)))
                            )
                    }
                    .buttonStyle(.plain)

                    if let mode = modeText {
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            sendQuickInput(activeAgentKey == "opencode" ? "tab" : "shift_tab")
                            store.triggerBurstPolling(seconds: 4)
                        } label: {
                            Text(mode)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(Color(rgb: theme.blocked))
                                .lineLimit(1)
                                .padding(.horizontal, 6.5)
                                .padding(.vertical, 3.5)
                                .background(
                                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                                        .fill(Color(rgb: theme.blocked).opacity(theme.dark ? 0.22 : 0.14))
                                )
                        }
                        .buttonStyle(.plain)
                    }

                    Spacer(minLength: 4)

                    // Model selector pill with leading circular ctx progress ring
                    HStack(spacing: 0) {
                        if let ctxPct = usage?.contextPercent {
                            let clampedPct = max(0, min(100, ctxPct))
                            let ringColor: Color = clampedPct >= 90
                                ? Color(rgb: theme.error)
                                : (clampedPct >= 70 ? Color(rgb: theme.blocked) : Color(rgb: theme.online))
                            Button {
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                let toks = usage?.contextTokens ?? 0
                                let win = usage?.contextWindow ?? 0
                                let detail: String
                                if toks > 0 && win > 0 {
                                    detail = "ctx \(clampedPct)% (\(formatCompactTokens(toks)) / \(formatCompactTokens(win)))"
                                } else if toks > 0 {
                                    detail = "ctx \(clampedPct)% (\(formatCompactTokens(toks)))"
                                } else {
                                    detail = "ctx \(clampedPct)%"
                                }
                                onToast(detail)
                            } label: {
                                ZStack {
                                    Circle()
                                        .stroke(
                                            theme.dark ? Color.white.opacity(0.16) : Color.black.opacity(0.12),
                                            lineWidth: 1.6
                                        )
                                        .frame(width: 11, height: 11)
                                    Circle()
                                        .trim(from: 0, to: CGFloat(max(2, clampedPct)) / 100.0)
                                        .stroke(
                                            ringColor,
                                            style: StrokeStyle(lineWidth: 1.6, lineCap: .round)
                                        )
                                        .rotationEffect(.degrees(-90))
                                        .frame(width: 11, height: 11)
                                }
                                .padding(.leading, 5.5)
                                .padding(.trailing, 2.5)
                                .padding(.vertical, 4)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Context \(clampedPct)%")
                        }

                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            openModelPicker()
                        } label: {
                            HStack(spacing: 3) {
                                Text(modelText ?? (isZh ? "模型" : "Model"))
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(Color(rgb: theme.textDim))
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                                Image(systemName: "chevron.down")
                                    .font(.system(size: 8.5, weight: .semibold))
                                    .foregroundStyle(Color(rgb: theme.textFaint))
                            }
                            .padding(.leading, usage?.contextPercent != nil ? 2 : 6.5)
                            .padding(.trailing, 6.5)
                            .padding(.vertical, 4)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    .frame(maxWidth: horizontalSizeClass == .compact ? 124 : 178)
                    .background(
                        RoundedRectangle(cornerRadius: 6.5, style: .continuous)
                            .fill(theme.dark ? Color.white.opacity(0.06) : Color.black.opacity(0.05))
                    )

                    // Thinking / Effort level pill
                    if ["agy", "claude", "hermes", "codex"].contains(activeAgentKey) {
                        let isHermes = activeAgentKey == "hermes"
                        let rawActiveModel = usage?.model ?? store.snapshot?.model ?? ""
                        let effortVariants: [AgentModelEffortVariant] = {
                            if let cat = modelCatalog, cat.agent == activeAgentKey {
                                if let matched = cat.models.first(where: { !$0.effortVariants.isEmpty && iosModelMatchesActive($0, activeRaw: rawActiveModel) }) {
                                    return matched.effortVariants
                                }
                                if !cat.effortOptions.isEmpty {
                                    return cat.effortOptions
                                }
                            }
                            switch activeAgentKey {
                            case "hermes":
                                return [
                                    AgentModelEffortVariant(label: "Off", effort: "none", modelId: nil),
                                    AgentModelEffortVariant(label: "Low", effort: "low", modelId: nil),
                                    AgentModelEffortVariant(label: "Medium", effort: "medium", modelId: nil),
                                    AgentModelEffortVariant(label: "High", effort: "high", modelId: nil),
                                    AgentModelEffortVariant(label: "XHigh", effort: "xhigh", modelId: nil),
                                    AgentModelEffortVariant(label: "Max", effort: "max", modelId: nil),
                                ]
                            case "agy":
                                return [
                                    AgentModelEffortVariant(label: "Low", effort: "low", modelId: nil),
                                    AgentModelEffortVariant(label: "Medium", effort: "medium", modelId: nil),
                                    AgentModelEffortVariant(label: "High", effort: "high", modelId: nil),
                                    AgentModelEffortVariant(label: "XHigh", effort: "xhigh", modelId: nil),
                                ]
                            case "codex":
                                return [
                                    AgentModelEffortVariant(label: "Low", effort: "low", modelId: nil),
                                    AgentModelEffortVariant(label: "Medium", effort: "medium", modelId: nil),
                                    AgentModelEffortVariant(label: "High", effort: "high", modelId: nil),
                                    AgentModelEffortVariant(label: "XHigh", effort: "xhigh", modelId: nil),
                                    AgentModelEffortVariant(label: "Max", effort: "max", modelId: nil),
                                ]
                            default:
                                return [
                                    AgentModelEffortVariant(label: "Low", effort: "low", modelId: nil),
                                    AgentModelEffortVariant(label: "Medium", effort: "medium", modelId: nil),
                                    AgentModelEffortVariant(label: "High", effort: "high", modelId: nil),
                                    AgentModelEffortVariant(label: "Max", effort: "max", modelId: nil),
                                ]
                            }
                        }()
                        Menu {
                            ForEach(effortVariants) { ev in
                                Button {
                                    if let mid = ev.modelId {
                                        switchModelGraphically(modelId: mid, modelLabel: nil, effort: nil)
                                    } else {
                                        sendDirectEffort(ev.effort)
                                    }
                                } label: {
                                    let lbl = iosLocalizedEffortLabel(effort: ev.effort, fallback: ev.label, isZh: isZh)
                                    if let cur = thinkingText, cur.caseInsensitiveCompare(ev.label) == .orderedSame {
                                        Label(lbl, systemImage: "checkmark")
                                    } else {
                                        Text(lbl)
                                    }
                                }
                            }
                            Divider()
                            if activeAgentKey == "claude" || activeAgentKey == "agy" {
                                Button(isZh ? "切换模式 (⇧Tab)" : "Cycle Mode (⇧Tab)") {
                                    sendQuickInput("shift_tab")
                                    store.triggerBurstPolling(seconds: 4)
                                }
                            }
                            Button(
                                isHermes
                                    ? (isZh ? "在终端中打开 /reasoning…" : "Open /reasoning in terminal…")
                                    : activeAgentKey == "codex"
                                        ? (isZh ? "在终端中打开 /model…" : "Open /model in terminal…")
                                        : (isZh ? "在终端中打开 /effort…" : "Open /effort in terminal…")
                            ) {
                                openInteractiveSlash(isHermes ? "/reasoning" : (activeAgentKey == "codex" ? "/model" : "/effort"))
                            }
                        } label: {
                            thinkingPillLabel(thinkingText, isZh: isZh)
                        }
                    } else {
                        Button {
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            if activeAgentKey == "pi" || activeAgentKey == "omp" {
                                sendQuickInput("shift_tab")
                                store.triggerBurstPolling(seconds: 4)
                            } else {
                                openModelPicker()
                            }
                        } label: {
                            thinkingPillLabel(thinkingText, isZh: isZh)
                        }
                        .buttonStyle(.plain)
                    }

                    if composerFocused {
                        Button {
                            composerFocused = false
                            UIApplication.shared.sendAction(
                                #selector(UIResponder.resignFirstResponder),
                                to: nil,
                                from: nil,
                                for: nil
                            )
                        } label: {
                            Image(systemName: "keyboard.chevron.compact.down")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(Color(rgb: theme.textDim))
                                .frame(width: 30, height: 30)
                                .background(
                                    Circle()
                                        .fill(theme.dark ? Color.white.opacity(0.08) : Color.black.opacity(0.05))
                                )
                        }
                        .buttonStyle(.plain)
                        .transition(.opacity.combined(with: .scale(scale: 0.85)))
                    }

                    if canSend {
                        Button {
                            submitPrompt()
                        } label: {
                            Image(systemName: "arrow.up")
                                .font(.system(size: 14, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 30, height: 30)
                                .background(Circle().fill(Color(rgb: theme.accent)))
                        }
                        .buttonStyle(.plain)
                    } else if isWorking {
                        Button {
                            interruptAgent()
                        } label: {
                            Image(systemName: "stop.fill")
                                .font(.system(size: 11, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 30, height: 30)
                                .background(Circle().fill(Color(rgb: theme.error)))
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(L10n.tr("chat.stop_agent", lang: lang))
                    } else {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Color(rgb: theme.textFaint))
                            .frame(width: 30, height: 30)
                            .background(
                                Circle()
                                    .fill(theme.dark ? Color.white.opacity(0.07) : Color.black.opacity(0.05))
                            )
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color(rgb: theme.paneHeaderBg))
                    .overlay(
                        RoundedRectangle(cornerRadius: 18, style: .continuous)
                            .stroke(Color(rgb: theme.border), lineWidth: 0.8)
                    )
                    .shadow(color: .black.opacity(theme.dark ? 0.25 : 0.07), radius: 10, y: 2)
            )
        .padding(.horizontal, 12)
        .padding(.top, 6)
        .padding(.bottom, 5)
    }

    private var activeAgentKey: String {
        store.snapshot?.agent ?? agentKindHint ?? "claude"
    }

    private struct AtMentionCandidate: Identifiable {
        let path: String
        let name: String
        let parent: String
        var id: String { path }
    }

    private func parseActiveAtMention(_ draft: String) -> (startIndex: String.Index, query: String)? {
        var idx = draft.endIndex
        while idx > draft.startIndex {
            idx = draft.index(before: idx)
            let ch = draft[idx]
            if ch == "@" {
                let prevOk: Bool
                if idx == draft.startIndex {
                    prevOk = true
                } else {
                    let prev = draft[draft.index(before: idx)]
                    prevOk = prev.isWhitespace || "([{\"'`".contains(prev)
                }
                guard prevOk else { return nil }
                let afterAt = draft.index(after: idx)
                let q = String(draft[afterAt...])
                if q.contains("\n") || q.contains("\r") { return nil }
                return (idx, q)
            }
            if ch.isWhitespace {
                return nil
            }
        }
        return nil
    }

    private var activeAtMentionSpan: (startIndex: String.Index, query: String)? {
        parseActiveAtMention(store.draftText)
    }

    private var filteredAtMentions: [AtMentionCandidate] {
        guard let span = activeAtMentionSpan, !workspaceFiles.isEmpty else { return [] }
        let q = span.query.trimmingCharacters(in: .whitespaces)
            .replacingOccurrences(of: "./", with: "")
            .lowercased()
        var scored: [(Int, Int, String)] = []
        for path in workspaceFiles {
            let depth = path.filter { $0 == "/" }.count
            if q.isEmpty {
                scored.append((0, depth, path))
                continue
            }
            let low = path.lowercased()
            let nameLow = low.split(separator: "/").last.map(String.init) ?? low
            let score: Int
            if nameLow == q {
                score = 1000
            } else if nameLow.hasPrefix(q) {
                score = 850 - min(nameLow.count, 80)
            } else if let r = nameLow.range(of: q) {
                let pos = nameLow.distance(from: nameLow.startIndex, to: r.lowerBound)
                score = 650 - min(pos, 80) - min(nameLow.count, 80)
            } else if let r = low.range(of: q) {
                let pos = low.distance(from: low.startIndex, to: r.lowerBound)
                score = 450 - min(pos, 120) - min(depth, 20) * 5
            } else {
                continue
            }
            scored.append((score, depth, path))
        }
        scored.sort {
            if $0.0 != $1.0 { return $0.0 > $1.0 }
            if $0.1 != $1.1 { return $0.1 < $1.1 }
            return $0.2 < $1.2
        }
        return scored.prefix(12).map { _, _, p in
            if let slash = p.lastIndex(of: "/") {
                return AtMentionCandidate(
                    path: p,
                    name: String(p[p.index(after: slash)...]),
                    parent: String(p[..<slash])
                )
            }
            return AtMentionCandidate(path: p, name: p, parent: "")
        }
    }

    private func loadWorkspaceFilesIfNeeded() {
        let curCwd = blockMeta?.rawPwd ?? blockMeta?.pwd
        guard !workspaceFilesLoading else { return }
        if !workspaceFiles.isEmpty && workspaceFilesCwd == curCwd {
            return
        }
        workspaceFilesLoading = true
        workspaceFilesCwd = curCwd
        let hid = pane.hostId
        let bid = pane.blockId
        Task {
            let files = (try? await RettyBridge.shared.listAgentFiles(hostId: hid, blockId: bid)) ?? []
            await MainActor.run {
                workspaceFilesLoading = false
                if !files.isEmpty {
                    workspaceFiles = files
                    workspaceFilesCwd = curCwd
                }
            }
        }
    }

    private func applyAtMention(_ relPath: String) {
        guard let span = activeAtMentionSpan else { return }
        let prefix = String(store.draftText[..<span.startIndex])
        let token = relPath.contains(where: \.isWhitespace) ? "@\"\(relPath)\" " : "@\(relPath) "
        store.draftText = prefix + token
        composerFocused = true
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    @ViewBuilder
    private var atMentionStrip: some View {
        let items = filteredAtMentions
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                if items.isEmpty && workspaceFilesLoading {
                    HStack(spacing: 6) {
                        ProgressView()
                            .scaleEffect(0.7)
                        Text(lang.resolvedCode == "zh-Hans" ? "扫描工作区文件…" : "Scanning files…")
                            .font(.system(size: 11.5))
                            .foregroundStyle(Color(rgb: theme.textDim))
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                } else {
                    ForEach(items) { item in
                        Button {
                            applyAtMention(item.path)
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: "doc.text")
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(Color(rgb: theme.accent))
                                Text(item.name)
                                    .font(.custom("JetBrainsMono-Medium", size: 11.5))
                                    .foregroundStyle(Color(rgb: theme.text))
                                    .lineLimit(1)
                                if !item.parent.isEmpty {
                                    Text(item.parent)
                                        .font(.custom("JetBrainsMono-Regular", size: 10))
                                        .foregroundStyle(Color(rgb: theme.textFaint))
                                        .lineLimit(1)
                                }
                            }
                            .padding(.horizontal, 9)
                            .padding(.vertical, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(Color(rgb: theme.paneHeaderBg))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .stroke(Color(rgb: theme.border), lineWidth: 0.7)
                                    )
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 3)
        }
    }

    private var filteredSlashCommands: [AgentSlashCommand] {
        let trimmed = store.draftText.trimmingCharacters(in: .whitespaces)
        guard trimmed.hasPrefix("/"), !trimmed.contains("\n"), !trimmed.contains(" ") else {
            return []
        }
        let q = trimmed.lowercased()
        let all = AgentSlashCommand.builtIn(for: activeAgentKey)
        let prefix = all.filter { $0.command.lowercased().hasPrefix(q) }
        let sub = q.count > 1 ? all.filter {
            !$0.command.lowercased().hasPrefix(q) && (
                $0.command.lowercased().contains(q.dropFirst()) ||
                $0.description.lowercased().contains(q.dropFirst())
            )
        } : []
        return Array((prefix + sub).prefix(10))
    }

    @ViewBuilder
    private var slashCommandStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(filteredSlashCommands) { cmd in
                    Button {
                        if cmd.takesArgs && !cmd.isInteractive {
                            store.draftText = "\(cmd.command) "
                            composerFocused = true
                        } else {
                            submitPrompt(overrideText: cmd.command)
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Text(cmd.command)
                                .font(.custom("JetBrainsMono-Medium", size: 12))
                                .foregroundStyle(Color(rgb: theme.accent))
                            Text(cmd.description)
                                .font(.system(size: 11))
                                .foregroundStyle(Color(rgb: theme.textDim))
                                .lineLimit(1)
                            if cmd.isInteractive {
                                Text("VT")
                                    .font(.custom("JetBrainsMono-Medium", size: 9))
                                    .foregroundStyle(Color(rgb: theme.textDim))
                                    .padding(.horizontal, 4)
                                    .padding(.vertical, 1)
                                    .background(
                                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                                            .fill(theme.dark ? Color.white.opacity(0.10) : Color.black.opacity(0.07))
                                    )
                            }
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color(rgb: theme.paneHeaderBg))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .stroke(Color(rgb: theme.border), lineWidth: 0.7)
                                )
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
        }
    }

    @ViewBuilder
    private var inlineVtCard: some View {
        let lines = store.snapshot?.vtScreenLines ?? []
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Circle()
                    .fill(Color(rgb: theme.online))
                    .frame(width: 7, height: 7)
                Text(inlineVtCmdLabel ?? "Inline VT")
                    .font(.custom("JetBrainsMono-Medium", size: 11.5))
                    .foregroundStyle(Color(rgb: theme.text))
                    .lineLimit(1)
                Spacer(minLength: 4)
                Button {
                    onSwitchToTerminal()
                } label: {
                    Text(L10n.tr("chat.open_terminal", lang: lang))
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(Color(rgb: theme.textDim))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(
                            Capsule().fill(theme.dark ? Color.white.opacity(0.08) : Color.black.opacity(0.06))
                        )
                }
                .buttonStyle(.plain)
                Button {
                    if inlineVtCmdLabel != nil {
                        sendQuickInput("esc")
                    }
                    withAnimation(.easeInOut(duration: 0.16)) {
                        inlineVtOpen = false
                        inlineVtCmdLabel = nil
                    }
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundStyle(Color(rgb: theme.textDim))
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)

            Divider().overlay(Color(rgb: theme.borderSubtle))

            ScrollView([.vertical, .horizontal], showsIndicators: true) {
                Text(lines.isEmpty ? "…" : lines.joined(separator: "\n"))
                    .font(.custom("JetBrainsMono-Regular", size: 10.5))
                    .foregroundStyle(Color(red: 0.86, green: 0.89, blue: 0.94))
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 7)
            }
            .frame(maxHeight: 190)
            .background(Color(red: 0.05, green: 0.06, blue: 0.09))

            Divider().overlay(Color(rgb: theme.borderSubtle))

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    inlineVtKey("↑", seq: "up", accent: false)
                    inlineVtKey("↓", seq: "down", accent: false)
                    inlineVtKey("←", seq: "left", accent: false)
                    inlineVtKey("→", seq: "right", accent: false)
                    inlineVtKey("Tab", seq: "tab", accent: false)
                    inlineVtKey("⇧Tab", seq: "shift_tab", accent: false)
                    inlineVtKey("Space", seq: "space", accent: false)
                    inlineVtKey("⏎", seq: "enter", accent: true)
                    inlineVtKey("Esc", seq: "esc", accent: false)
                    inlineVtKey("Ctrl+C", seq: "ctrl_c", accent: false)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(rgb: theme.paneHeaderBg))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(Color(rgb: theme.accent).opacity(0.42), lineWidth: 0.9)
                )
        )
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .padding(.horizontal, 12)
        .padding(.top, 4)
        .padding(.bottom, 2)
    }

    private func inlineVtKey(_ title: String, seq: String, accent: Bool) -> some View {
        Button {
            sendQuickInput(seq)
        } label: {
            Text(title)
                .font(.custom("JetBrainsMono-Medium", size: 11.5))
                .foregroundStyle(accent ? Color.white : Color(rgb: theme.text))
                .padding(.horizontal, 9)
                .padding(.vertical, 5)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(accent
                              ? Color(rgb: theme.accent)
                              : (theme.dark ? Color.white.opacity(0.10) : Color.black.opacity(0.07)))
                )
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func usageFooterStrip(_ usage: AgentUsageSummary?) -> some View {
        let usageCmd = activeAgentKey == "codex" ? "/status" : (activeAgentKey == "opencode" ? "/sessions" : (activeAgentKey == "omp" || activeAgentKey == "pi" ? "/session" : "/usage"))
        let hasUsageMetrics = usage.map {
            $0.planLabel != nil || $0.contextPercent != nil || $0.contextTokens > 0 || !$0.quotaWindows.isEmpty
        } ?? false
        let supportsSlashUsage = activeAgentKey == "agy" || activeAgentKey == "claude" || activeAgentKey == "codex"
        let isCompact = horizontalSizeClass == .compact

        if agentKindHint != nil && (hasUsageMetrics || supportsSlashUsage) {
            Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    guard !isAgentBusy, !store.isProbingUsage else { return }
                    Task {
                        await store.probeUsageViaSlash(
                            hostId: pane.hostId,
                            sessionId: pane.sessionId,
                            blockId: pane.blockId,
                            agentKey: activeAgentKey,
                            agentHint: agentKindHint,
                            manual: true
                        )
                    }
                } label: {
                    let ctxPct = usage?.contextPercent
                    let toks = usage?.contextTokens ?? 0
                    let win = usage?.contextWindow ?? 0
                    let costText = usage?.costLabel.flatMap { (!$0.isEmpty && $0 != "$0.00") ? $0 : nil }
                    let fullCtxLabel: String? = {
                        if let pct = ctxPct {
                            if toks > 0 && win > 0 {
                                return "\(pct)% · \(formatCompactTokens(toks))/\(formatCompactTokens(win))"
                            } else if toks > 0 {
                                return "\(pct)% · \(formatCompactTokens(toks))"
                            }
                            return "ctx \(pct)%"
                        } else if toks > 0 {
                            return win > 0
                                ? "\(formatCompactTokens(toks))/\(formatCompactTokens(win))"
                                : "\(formatCompactTokens(toks)) tok"
                        }
                        return nil
                    }()
                    let compactCtxLabel: String? = {
                        if let pct = ctxPct {
                            return toks > 0 ? "\(pct)% \(formatCompactTokens(toks))" : "ctx \(pct)%"
                        } else if toks > 0 {
                            return win > 0
                                ? "\(formatCompactTokens(toks))/\(formatCompactTokens(win))"
                                : "\(formatCompactTokens(toks)) tok"
                        }
                        return nil
                    }()
                    let fullLeftInfo = HStack(spacing: 6) {
                        if let plan = usage?.planLabel {
                            Text(plan)
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(Color(rgb: theme.accent))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background(
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .fill(Color(rgb: theme.accent).opacity(theme.dark ? 0.22 : 0.14))
                                )
                        }
                        if let ctxText = fullCtxLabel {
                            Text(ctxText)
                                .font(.custom("JetBrainsMono-Regular", size: 9.5))
                                .foregroundStyle(Color(rgb: theme.textDim))
                                .lineLimit(1)
                        }
                        if let cost = costText {
                            Text(cost)
                                .font(.custom("JetBrainsMono-Regular", size: 9.5))
                                .foregroundStyle(Color(rgb: theme.textFaint))
                                .lineLimit(1)
                        }
                    }
                    let compactLeftInfo = HStack(spacing: 5) {
                        if let plan = usage?.planLabel {
                            Text(plan)
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(Color(rgb: theme.accent))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1.5)
                                .background(
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .fill(Color(rgb: theme.accent).opacity(theme.dark ? 0.22 : 0.14))
                                )
                        }
                        if let ctxText = compactCtxLabel {
                            Text(ctxText)
                                .font(.custom("JetBrainsMono-Regular", size: 9.5))
                                .foregroundStyle(Color(rgb: theme.textDim))
                                .lineLimit(1)
                        }
                    }
                    let fullRightQuotas = HStack(spacing: isCompact ? 9 : 12) {
                        ForEach((usage?.quotaWindows ?? []).prefix(2)) { qw in
                            let fullReset = qw.resetHint?.trimmingCharacters(in: .whitespacesAndNewlines)
                            let resetLabel = (fullReset?.isEmpty == false) ? fullReset : nil
                            HStack(spacing: 4) {
                                usageMiniBar(percent: qw.usedPercent, width: isCompact ? 22 : 28)
                                Text("\(qw.label) \(qw.usedPercent)%")
                                    .font(.custom("JetBrainsMono-Regular", size: 9.5))
                                    .foregroundStyle(qw.usedPercent >= 85 ? Color(rgb: theme.blocked) : Color(rgb: theme.textDim))
                                    .lineLimit(1)
                                if let rh = resetLabel {
                                    Text(rh)
                                        .font(.custom("JetBrainsMono-Regular", size: 9.5))
                                        .foregroundStyle(Color(rgb: theme.textFaint))
                                        .lineLimit(1)
                                }
                            }
                        }
                        if store.isProbingUsage {
                            ProgressView()
                                .controlSize(.mini)
                                .scaleEffect(0.75)
                        } else if usage?.quotaWindows.isEmpty ?? true {
                            Text(usageCmd)
                                .font(.custom("JetBrainsMono-Regular", size: 9.5))
                                .foregroundStyle(Color(rgb: theme.textFaint))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .fill(theme.dark ? Color.white.opacity(0.08) : Color.black.opacity(0.06))
                                )
                        }
                    }
                    let compactRightQuotas = HStack(spacing: 7) {
                        ForEach((usage?.quotaWindows ?? []).prefix(2)) { qw in
                            let compactReset = qw.resetHint.map(formatCompactResetHint).flatMap { $0.isEmpty ? nil : $0 }
                            HStack(spacing: 3.5) {
                                usageMiniBar(percent: qw.usedPercent, width: 18)
                                Text("\(qw.label) \(qw.usedPercent)%")
                                    .font(.custom("JetBrainsMono-Regular", size: 9.5))
                                    .foregroundStyle(qw.usedPercent >= 85 ? Color(rgb: theme.blocked) : Color(rgb: theme.textDim))
                                    .lineLimit(1)
                                if let rh = compactReset {
                                    Text(rh)
                                        .font(.custom("JetBrainsMono-Regular", size: 9))
                                        .foregroundStyle(Color(rgb: theme.textFaint))
                                        .lineLimit(1)
                                }
                            }
                        }
                        if store.isProbingUsage {
                            ProgressView()
                                .controlSize(.mini)
                                .scaleEffect(0.75)
                        } else if usage?.quotaWindows.isEmpty ?? true {
                            Text(usageCmd)
                                .font(.custom("JetBrainsMono-Regular", size: 9.5))
                                .foregroundStyle(Color(rgb: theme.textFaint))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .fill(theme.dark ? Color.white.opacity(0.08) : Color.black.opacity(0.06))
                                )
                        }
                    }

                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) {
                            fullLeftInfo.fixedSize(horizontal: true, vertical: false)
                            Spacer(minLength: 8)
                            fullRightQuotas.fixedSize(horizontal: true, vertical: false)
                        }
                        .frame(maxWidth: .infinity)

                        HStack(spacing: 6) {
                            compactLeftInfo.fixedSize(horizontal: true, vertical: false)
                            Spacer(minLength: 6)
                            compactRightQuotas.fixedSize(horizontal: true, vertical: false)
                        }
                        .frame(maxWidth: .infinity)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 9) {
                                fullLeftInfo
                                fullRightQuotas
                            }
                        }
                    }
                    .padding(.horizontal, 2)
                    .padding(.vertical, 2)
                    .opacity(store.isProbingUsage ? 0.72 : 1.0)
                }
                .buttonStyle(.plain)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, isCompact ? 10 : 12)
                .padding(.bottom, 6)
        }
    }

    @ViewBuilder
    private func thinkingPillLabel(_ level: String?, isZh: Bool) -> some View {
        Text("✦ \(level ?? (isZh ? "思考" : "Think"))")
            .font(.system(size: 10, weight: .medium))
            .foregroundStyle(level != nil ? Color(rgb: theme.accent) : Color(rgb: theme.textFaint))
            .lineLimit(1)
            .padding(.horizontal, 5.5)
            .padding(.vertical, 2)
            .background(
                RoundedRectangle(cornerRadius: 5, style: .continuous)
                    .fill(level != nil
                          ? Color(rgb: theme.accent).opacity(theme.dark ? 0.18 : 0.12)
                          : (theme.dark ? Color.white.opacity(0.06) : Color.black.opacity(0.05)))
            )
    }

    private func openInteractiveSlash(_ cmd: String) {
        withAnimation(.easeOut(duration: 0.18)) {
            inlineVtOpen = true
            inlineVtCmdLabel = cmd
        }
        composerFocused = false
        store.triggerBurstPolling(seconds: 20)
        Task {
            try? await RettyBridge.shared.sendAgentChatPrompt(
                hostId: pane.hostId,
                sessionId: pane.sessionId,
                blockId: pane.blockId,
                text: cmd
            )
        }
    }

    private func openModelPicker() {
        composerFocused = false
        showModelPicker = true
        let needsFetch = modelCatalog == nil
            || modelCatalog?.agent != activeAgentKey
            || (modelCatalog?.models.isEmpty ?? true)
        if needsFetch && !modelCatalogLoading {
            loadModelCatalog(force: false)
        }
    }

    private func loadModelCatalog(force: Bool) {
        modelCatalogLoading = true
        modelCatalogError = nil
        let agentKey = activeAgentKey
        Task {
            do {
                let cat = try await RettyBridge.shared.fetchAgentModels(
                    hostId: pane.hostId,
                    sessionId: pane.sessionId,
                    blockId: pane.blockId,
                    agentKind: agentKey,
                    forceRefresh: force
                )
                await MainActor.run {
                    modelCatalog = cat
                    modelCatalogLoading = false
                    modelCatalogError = nil
                }
            } catch {
                await MainActor.run {
                    modelCatalogLoading = false
                    modelCatalogError = error.localizedDescription
                }
            }
        }
    }

    private func switchModelGraphically(modelId: String?, modelLabel: String?, effort: String?) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        store.triggerBurstPolling(seconds: 7)
        let agentKey = activeAgentKey
        Task {
            try? await RettyBridge.shared.switchAgentModel(
                hostId: pane.hostId,
                sessionId: pane.sessionId,
                blockId: pane.blockId,
                agentKind: agentKey,
                modelId: modelId,
                modelLabel: modelLabel,
                effort: effort
            )
            try? await Task.sleep(nanoseconds: 350_000_000)
            await store.refresh(
                hostId: pane.hostId,
                blockId: pane.blockId,
                agentHint: blockMeta?.agentChatKind,
                forceReload: false,
                initial: false
            )
        }
    }

    private func sendDirectEffort(_ level: String) {
        switchModelGraphically(modelId: nil, modelLabel: nil, effort: level)
    }

    @ViewBuilder
    private var queuedMessagesCard: some View {
        let items = queuedMessages
        let count = items.count
        let isZh = lang.resolvedCode == "zh-Hans"
        let rowsContent = VStack(spacing: 4) {
            ForEach(Array(items.enumerated()), id: \.element.id) { idx, q in
                let firstThumb = q.attachments.compactMap { $0.thumbnail }.first
                let attCount = q.attachments.count
                let previewText: String = {
                    if !q.text.isEmpty { return q.text }
                    return isZh
                        ? "[\(attCount) 个附件]"
                        : "[\(attCount) \(attCount == 1 ? "attachment" : "attachments")]"
                }()

                HStack(spacing: 6) {
                    Text("\(idx + 1).")
                        .font(.system(size: 10.5, weight: .semibold, design: .rounded))
                        .foregroundStyle(Color(rgb: theme.textFaint))
                        .frame(width: 14, alignment: .leading)

                    if let thumb = firstThumb {
                        Image(uiImage: thumb)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 20, height: 20)
                            .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                    }

                    if attCount > 0 {
                        HStack(spacing: 2) {
                            Image(systemName: "paperclip")
                                .font(.system(size: 9))
                            Text("\(attCount)")
                                .font(.system(size: 9.5, weight: .medium))
                        }
                        .foregroundStyle(Color(rgb: theme.textDim))
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1.5)
                        .background(
                            RoundedRectangle(cornerRadius: 4, style: .continuous)
                                .fill(theme.dark ? Color.white.opacity(0.08) : Color.black.opacity(0.06))
                        )
                    }

                    Text(previewText)
                        .font(.system(size: 12))
                        .foregroundStyle(Color(rgb: theme.text))
                        .lineLimit(1)
                        .frame(maxWidth: .infinity, alignment: .leading)

                    Button {
                        editQueuedMessage(q.id)
                    } label: {
                        Image(systemName: "pencil")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundStyle(Color(rgb: theme.textDim))
                            .frame(width: 24, height: 22)
                            .background(
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .fill(theme.dark ? Color.white.opacity(0.07) : Color.black.opacity(0.05))
                            )
                    }
                    .buttonStyle(.plain)

                    Button {
                        sendQueuedMessageNow(q.id)
                    } label: {
                        HStack(spacing: 2.5) {
                            Image(systemName: "arrow.up")
                                .font(.system(size: 10, weight: .bold))
                            Text(isZh ? "发送" : "Send")
                                .font(.system(size: 10.5, weight: .semibold))
                        }
                        .foregroundStyle(Color(rgb: theme.accent))
                        .padding(.horizontal, 6.5)
                        .frame(height: 22)
                        .background(
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .fill(Color(rgb: theme.accent).opacity(theme.dark ? 0.22 : 0.14))
                        )
                    }
                    .buttonStyle(.plain)

                    Button {
                        withAnimation(.easeOut(duration: 0.15)) {
                            _ = vm.removeQueuedChatMessage(hostId: pane.hostId, blockId: pane.blockId, id: q.id)
                        }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(Color(rgb: theme.textFaint))
                            .frame(width: 20, height: 22)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(theme.dark ? Color.white.opacity(0.04) : Color.black.opacity(0.03))
                )
            }
        }
        .padding(.horizontal, 7)
        .padding(.vertical, 5)

        VStack(spacing: 0) {
            HStack(spacing: 5) {
                Circle()
                    .fill(Color(rgb: theme.accent))
                    .frame(width: 5.5, height: 5.5)
                Text(isZh ? "待发送队列 (\(count))" : "Queued (\(count))")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(Color(rgb: theme.text))
                Spacer(minLength: 4)
                Text(isZh ? "空闲时自动发送" : "Auto-sends when idle")
                    .font(.system(size: 10))
                    .foregroundStyle(Color(rgb: theme.textFaint))
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(Color(rgb: theme.accent).opacity(theme.dark ? 0.11 : 0.07))

            Divider().overlay(Color(rgb: theme.borderSubtle))

            if count > 3 {
                ScrollView(.vertical, showsIndicators: false) {
                    rowsContent
                }
                .frame(height: 106)
            } else {
                rowsContent
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(Color(rgb: theme.paneHeaderBg))
                .overlay(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .stroke(Color(rgb: theme.accent).opacity(0.32), lineWidth: 0.8)
                )
        )
        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
        .padding(.horizontal, 12)
        .padding(.top, 4)
    }

    private func editQueuedMessage(_ id: UUID) {
        guard let item = vm.removeQueuedChatMessage(hostId: pane.hostId, blockId: pane.blockId, id: id) else { return }
        if !item.attachments.isEmpty {
            pendingAttachments = item.attachments + pendingAttachments
        }
        let existing = store.draftText.trimmingCharacters(in: .whitespacesAndNewlines)
        if existing.isEmpty {
            store.draftText = item.text
        } else if !item.text.isEmpty {
            store.draftText = "\(item.text)\n\(existing)"
        }
        composerFocused = true
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    private func sendQueuedMessageNow(_ id: UUID) {
        guard !isAnySending else { return }
        store.sentPromptThisTurn = true
        store.cancelPostTurnUsageProbe()
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        vm.sendQueuedChatMessageNow(
            hostId: pane.hostId,
            sessionId: pane.sessionId,
            blockId: pane.blockId,
            id: id,
            agentKey: activeAgentKey,
            isBusy: isAgentBusy
        )
    }

    private func usageMiniBar(percent: Int, width: CGFloat) -> some View {
        let clamped = max(0, min(100, percent))
        let fillColor: Color = clamped >= 90
            ? Color(rgb: theme.error)
            : (clamped >= 70 ? Color(rgb: theme.blocked) : Color(rgb: theme.online))
        let fillW = max(clamped > 0 ? 2 : 0, width * CGFloat(clamped) / 100.0)
        return ZStack(alignment: .leading) {
            Capsule()
                .fill(theme.dark ? Color.white.opacity(0.14) : Color.black.opacity(0.11))
                .frame(width: width, height: 4.5)
            Capsule()
                .fill(fillColor)
                .frame(width: fillW, height: 4.5)
        }
    }

    private func formatCompactTokens(_ tokens: UInt64) -> String {
        if tokens >= 1_000_000 {
            return String(format: "%.1fM", Double(tokens) / 1_000_000.0)
        } else if tokens >= 10_000 {
            return "\((tokens + 500) / 1_000)K"
        } else if tokens >= 1_000 {
            return String(format: "%.1fK", Double(tokens) / 1_000.0)
        }
        return "\(tokens)"
    }

    private func formatShortModel(_ raw: String) -> String {
        let low = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if low.hasPrefix("claude-") {
            let parts = low.dropFirst("claude-".count).split(separator: "-")
            if parts.count >= 3, parts[1].allSatisfy({ $0.isNumber }) {
                return "\(parts[0].capitalized) \(parts[1]).\(parts[2])"
            }
        }
        if low.hasPrefix("gemini-") {
            return raw.split(separator: "-").prefix(3).map { $0.capitalized }.joined(separator: " ")
        }
        return String(raw.prefix(24))
    }

    private func submitPrompt(overrideText: String? = nil) {
        guard loadingPhotoCount == 0 else { return }
        let rawText = overrideText ?? composerController.flushAndReadText() ?? store.draftText
        let text = rawText.trimmingCharacters(in: .whitespacesAndNewlines)
        let staged = pendingAttachments
        guard (!text.isEmpty || !staged.isEmpty), !store.isSending else { return }
        store.draftText = ""
        composerController.forceClear { [weak store] in
            store?.draftText = ""
        }
        pendingAttachments = []
        let slashInfo = staged.isEmpty ? AgentSlashCommand.classify(text) : nil

        // Queue normal messages while the agent is busy (or behind existing queued/pending items)
        if slashInfo == nil && (isAgentBusy || !store.pendingPrompts.isEmpty || !queuedMessages.isEmpty || isAnySending) {
            withAnimation(.easeOut(duration: 0.16)) {
                vm.enqueueChatMessage(
                    hostId: pane.hostId,
                    sessionId: pane.sessionId,
                    blockId: pane.blockId,
                    text: text,
                    attachments: staged
                )
            }
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            return
        }

        dispatchPromptNow(text: text, staged: staged)
    }

    private func dispatchPromptNow(
        text: String,
        staged: [PendingChatAttachment],
        sendImmediately: Bool = false
    ) {
        guard (!text.isEmpty || !staged.isEmpty), !isAnySending else { return }
        store.isSending = true
        let useAltM = sendImmediately && activeAgentKey == "agy" && isAgentBusy
        let slashInfo = staged.isEmpty ? AgentSlashCommand.classify(text) : nil
        let isInteractive = slashInfo?.isInteractive == true
        let isSessionReset = slashInfo?.isSessionReset == true
        let isExit = slashInfo?.isExit == true

        if isExit {
            inlineVtOpen = false
            inlineVtCmdLabel = nil
            composerFocused = false
            store.pendingPrompts.removeAll()
            vm.clearChatQueue(hostId: pane.hostId, blockId: pane.blockId)
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            Task {
                try? await RettyBridge.shared.sendAgentChatPrompt(
                    hostId: pane.hostId,
                    sessionId: pane.sessionId,
                    blockId: pane.blockId,
                    text: text
                )
                store.isSending = false
                onSwitchToTerminal()
            }
            return
        }

        if isInteractive {
            withAnimation(.easeInOut(duration: 0.18)) {
                inlineVtOpen = true
                inlineVtCmdLabel = text
            }
            composerFocused = false
            store.triggerBurstPolling(seconds: 20)
        } else if isSessionReset {
            inlineVtOpen = false
            inlineVtCmdLabel = nil
            store.selectedSessionId = nil
            store.selectedSessionPath = nil
            store.snapshot = nil
            store.pendingPrompts.removeAll()
            store.triggerBurstPolling(seconds: 12)
        } else {
            store.sentPromptThisTurn = true
            store.cancelPostTurnUsageProbe()
            store.enqueueOptimisticPrompt(text, attachments: staged)
            vm.markChatPromptDispatched(hostId: pane.hostId, sessionId: pane.sessionId, blockId: pane.blockId)
        }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        Task {
            do {
                if !staged.isEmpty {
                    let total = staged.count
                    for (idx, att) in staged.enumerated() {
                        uploadStatusText = lang.resolvedCode == "zh-Hans"
                            ? "正在上传附件 \(idx + 1)/\(total): \(att.name)…"
                            : "Uploading \(idx + 1)/\(total): \(att.name)…"
                        try await RettyBridge.shared.attachFileAndWait(
                            hostId: pane.hostId,
                            sessionId: pane.sessionId,
                            blockId: pane.blockId,
                            name: att.name,
                            data: att.data
                        )
                    }
                    // Give the remote CLI agent time to ingest the pasted image path(s)
                    // after upload & paste have genuinely completed.
                    try? await Task.sleep(nanoseconds: 450_000_000)
                    uploadStatusText = nil
                }

                if !text.isEmpty {
                    let payload = staged.isEmpty ? text : " \(text)"
                    try await RettyBridge.shared.sendAgentChatPrompt(
                        hostId: pane.hostId,
                        sessionId: pane.sessionId,
                        blockId: pane.blockId,
                        text: payload,
                        submitKey: useAltM ? "alt_m" : nil
                    )
                } else if !staged.isEmpty {
                    try await RettyBridge.shared.sendAgentQuickInput(
                        hostId: pane.hostId,
                        sessionId: pane.sessionId,
                        blockId: pane.blockId,
                        sequence: useAltM ? "alt_m" : "enter"
                    )
                }

                try? await Task.sleep(nanoseconds: isSessionReset ? 750_000_000 : 400_000_000)
                await store.refresh(
                    hostId: pane.hostId,
                    blockId: pane.blockId,
                    agentHint: agentKindHint,
                    forceReload: isSessionReset,
                    initial: isSessionReset
                )
            } catch {
                uploadStatusText = nil
                if !staged.isEmpty {
                    store.pendingPrompts.removeAll { $0.text == text && $0.attachmentNames.count == staged.count }
                }
                onToast(error.localizedDescription)
            }
            uploadStatusText = nil
            store.isSending = false
        }
    }

    private func interruptAgent() {
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        Task {
            try? await RettyBridge.shared.interruptAgentChat(
                hostId: pane.hostId,
                sessionId: pane.sessionId,
                blockId: pane.blockId
            )
            onToast(L10n.tr("chat.interrupt_sent", lang: lang))
        }
    }
}

// MARK: - Single Conversation Turn (User Bubble + Collapsible Work Timeline + Final Markdown)

private struct AgentTurnView: View {
    let turn: AgentTurn
    let agentGlyph: String
    let theme: ThemePalette
    let lang: AppLanguage
    let isTimelineExpanded: Bool
    let thumbImages: [String: UIImage]
    let onToggleTimeline: () -> Void
    let onInspectGroup: (AgentStepGroupData) -> Void
    let onNeedThumb: (AgentImageRef) -> Void
    let onTapImage: (AgentImageRef) -> Void
    let onCopyText: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            // 1. User message bubble (when present)
            if !turn.userText.isEmpty || !turn.userImages.isEmpty {
                VStack(alignment: .trailing, spacing: 6) {
                    if !turn.userImages.isEmpty {
                        ImageThumbnailStrip(
                            images: turn.userImages,
                            thumbImages: thumbImages,
                            theme: theme,
                            onNeedThumb: onNeedThumb,
                            onTapImage: onTapImage
                        )
                    }
                    if !turn.userText.isEmpty {
                        HStack {
                            Spacer(minLength: 42)
                            Text(turn.userText)
                                .font(.system(size: 15))
                                .foregroundStyle(Color(rgb: theme.text))
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                                .textSelection(.enabled)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 10)
                                .background(
                                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                                        .fill(
                                            theme.dark
                                                ? Color.white.opacity(0.09)
                                                : Color.black.opacity(0.055)
                                        )
                                )
                        }
                    }
                }
            }

            // 2. Collapsible Work Summary Header + Connected Timeline Rail
            if let summary = turn.workSummary {
                VStack(alignment: .leading, spacing: 10) {
                    Button {
                        onToggleTimeline()
                    } label: {
                        HStack(spacing: 8) {
                            ProgramGlyphCard(
                                glyph: agentGlyph,
                                theme: theme,
                                size: 18,
                                statusColor: turn.inProgress ? Color(rgb: theme.working) : nil,
                                ringColor: Color(rgb: theme.paneBg)
                            )

                            Text(summary.headline)
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(Color(rgb: theme.textDim))
                                .lineLimit(2)

                            Image(systemName: isTimelineExpanded ? "chevron.down" : "chevron.right")
                                .font(.system(size: 11.5, weight: .semibold))
                                .foregroundStyle(Color(rgb: theme.textFaint))

                            Spacer(minLength: 0)
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if isTimelineExpanded && !turn.timeline.isEmpty {
                        VStack(alignment: .leading, spacing: 0) {
                            ForEach(Array(turn.timeline.enumerated()), id: \.element.id) { idx, block in
                                let isLast = idx == turn.timeline.count - 1
                                TimelineBlockRow(
                                    block: block,
                                    showConnectorBelow: !isLast,
                                    theme: theme,
                                    thumbImages: thumbImages,
                                    onInspectGroup: onInspectGroup,
                                    onNeedThumb: onNeedThumb,
                                    onTapImage: onTapImage
                                )
                            }
                        }
                        .padding(.top, 2)
                    }
                }
            } else if turn.inProgress {
                HStack(spacing: 8) {
                    ProgressView()
                        .scaleEffect(0.75)
                    Text(L10n.tr("chat.thinking", lang: lang))
                        .font(.system(size: 13.5))
                        .foregroundStyle(Color(rgb: theme.textDim))
                }
            }

            // 3. Final Assistant Markdown Reply
            if let reply = turn.finalResponse, !reply.isEmpty {
                let inlineImgPaths = extractStandaloneImagePaths(reply)
                let linkedImages = extractMarkdownImageRefs(reply).filter { !inlineImgPaths.contains($0.path) }
                VStack(alignment: .leading, spacing: 6) {
                    AgentMarkdownView(
                        markdown: reply,
                        theme: theme,
                        lang: lang,
                        onCopy: onCopyText,
                        thumbImages: thumbImages,
                        onNeedThumb: onNeedThumb,
                        onOpenImagePath: { path in
                            let fn = (path as NSString).lastPathComponent
                            onTapImage(
                                AgentImageRef(
                                    path: path,
                                    filename: fn.isEmpty ? "image" : fn,
                                    mimeType: nil
                                )
                            )
                        }
                    )
                    .padding(.top, 2)

                    if !linkedImages.isEmpty {
                        ReplyImageGallery(
                            images: linkedImages,
                            thumbImages: thumbImages,
                            theme: theme,
                            onNeedThumb: onNeedThumb,
                            onTapImage: onTapImage
                        )
                        .padding(.top, 2)
                    }

                    HStack(spacing: 12) {
                        Button {
                            onCopyText(reply)
                        } label: {
                            HStack(spacing: 4) {
                                Image(systemName: "doc.on.doc")
                                    .font(.system(size: 11))
                                Text(L10n.tr("common.copy", lang: lang))
                                    .font(.system(size: 11.5, weight: .medium))
                            }
                            .foregroundStyle(Color(rgb: theme.textFaint))
                        }
                        .buttonStyle(.plain)
                        Spacer()
                    }
                    .padding(.top, 2)
                }
            }
        }
    }
}

// MARK: - Timeline Block Row (Connected Vertical Rail matching Reference Screenshot)

private struct TimelineBlockRow: View {
    let block: TimelineBlock
    let showConnectorBelow: Bool
    let theme: ThemePalette
    let thumbImages: [String: UIImage]
    let onInspectGroup: (AgentStepGroupData) -> Void
    let onNeedThumb: (AgentImageRef) -> Void
    let onTapImage: (AgentImageRef) -> Void

    var body: some View {
        switch block {
        case .stepGroup(let group):
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .top, spacing: 11) {
                    // Left icon + vertical timeline connector
                    VStack(spacing: 0) {
                        Image(systemName: sfSymbol(for: group.iconKind))
                            .font(.system(size: 13, weight: .medium))
                            .foregroundStyle(Color(rgb: theme.textDim))
                            .frame(width: 20, height: 22)
                        if showConnectorBelow || !group.images.isEmpty {
                            Rectangle()
                                .fill(Color(rgb: theme.border))
                                .frame(width: 1)
                                .frame(minHeight: 16, maxHeight: .infinity)
                        }
                    }

                    Button {
                        onInspectGroup(group)
                    } label: {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(group.summary)
                                .font(.system(size: 14.5))
                                .foregroundStyle(Color(rgb: theme.textDim))
                                .multilineTextAlignment(.leading)
                                .frame(maxWidth: .infinity, alignment: .leading)

                            HStack(spacing: 5) {
                                if let dur = group.durationSecs, dur > 0 {
                                    Text(formatDurationShort(dur))
                                        .font(.system(size: 13))
                                        .foregroundStyle(Color(rgb: theme.textFaint))
                                        .monospacedDigit()
                                }
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(Color(rgb: theme.textFaint))
                            }
                        }
                        .padding(.bottom, group.images.isEmpty ? 14 : 10)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }

                // Inline horizontal thumbnail strip directly beneath image-reading step groups
                if !group.images.isEmpty {
                    ImageThumbnailStrip(
                        images: group.images,
                        thumbImages: thumbImages,
                        theme: theme,
                        onNeedThumb: onNeedThumb,
                        onTapImage: onTapImage
                    )
                    .padding(.leading, 31)
                    .padding(.bottom, 14)
                }
            }

        case .agentNote(_, let text, let isThinking):
            HStack(alignment: .top, spacing: 11) {
                VStack(spacing: 0) {
                    Image(systemName: isThinking ? "sparkles" : "text.alignleft")
                        .font(.system(size: 12.5, weight: .medium))
                        .foregroundStyle(Color(rgb: theme.textFaint))
                        .frame(width: 20, height: 22)
                    if showConnectorBelow {
                        Rectangle()
                            .fill(Color(rgb: theme.border))
                            .frame(width: 1)
                            .frame(minHeight: 16, maxHeight: .infinity)
                    }
                }

                Text(text)
                    .font(.system(size: isThinking ? 13.5 : 15))
                    .italic(isThinking)
                    .foregroundStyle(Color(rgb: isThinking ? theme.textDim : theme.text))
                    .fixedSize(horizontal: false, vertical: true)
                    .textSelection(.enabled)
                    .padding(.bottom, 14)
            }
        }
    }

    private func sfSymbol(for iconKind: String) -> String {
        switch iconKind {
        case "command": return "terminal"
        case "image": return "photo"
        case "file": return "doc.text"
        case "search": return "magnifyingglass"
        default: return "wrench.and.screwdriver"
        }
    }
}

// MARK: - Horizontal Image Thumbnail Carousel

private struct ImageThumbnailStrip: View {
    let images: [AgentImageRef]
    let thumbImages: [String: UIImage]
    let theme: ThemePalette
    let onNeedThumb: (AgentImageRef) -> Void
    let onTapImage: (AgentImageRef) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(images) { img in
                    Button {
                        onTapImage(img)
                    } label: {
                        ZStack {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color(rgb: theme.paneHeaderBg))
                            if let uiImg = thumbImages[img.path] {
                                Image(uiImage: uiImg)
                                    .resizable()
                                    .aspectRatio(contentMode: .fill)
                                    .frame(width: 66, height: 92)
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            } else {
                                VStack(spacing: 4) {
                                    Image(systemName: "photo")
                                        .font(.system(size: 16))
                                        .foregroundStyle(Color(rgb: theme.textFaint))
                                    Text(img.filename)
                                        .font(.system(size: 8.5))
                                        .foregroundStyle(Color(rgb: theme.textFaint))
                                        .lineLimit(2)
                                        .multilineTextAlignment(.center)
                                        .padding(.horizontal, 4)
                                }
                            }
                        }
                        .frame(width: 66, height: 92)
                        .overlay(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .stroke(Color(rgb: theme.borderSubtle), lineWidth: 0.8)
                        )
                    }
                    .buttonStyle(.plain)
                    .onAppear {
                        onNeedThumb(img)
                    }
                }
            }
            .padding(.vertical, 2)
        }
    }
}

private struct ReplyImageGallery: View {
    let images: [AgentImageRef]
    let thumbImages: [String: UIImage]
    let theme: ThemePalette
    let onNeedThumb: (AgentImageRef) -> Void
    let onTapImage: (AgentImageRef) -> Void

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 10) {
                ForEach(images) { img in
                    Button {
                        onTapImage(img)
                    } label: {
                        VStack(alignment: .leading, spacing: 0) {
                            ZStack {
                                Color(rgb: theme.paneHeaderBg)
                                if let uiImg = thumbImages[img.path] {
                                    Image(uiImage: uiImg)
                                        .resizable()
                                        .scaledToFill()
                                        .frame(width: 210, height: 112)
                                        .clipped()
                                } else {
                                    VStack(spacing: 6) {
                                        ProgressView()
                                            .scaleEffect(0.75)
                                        Image(systemName: "photo")
                                            .font(.system(size: 16))
                                            .foregroundStyle(Color(rgb: theme.textFaint))
                                    }
                                }
                            }
                            .frame(width: 210, height: 112)

                            HStack(spacing: 5) {
                                Image(systemName: "photo")
                                    .font(.system(size: 10))
                                    .foregroundStyle(Color(rgb: theme.textFaint))
                                Text(img.filename)
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(Color(rgb: theme.textDim))
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 6)
                            .background(Color(rgb: theme.paneHeaderBg))
                        }
                        .frame(width: 210)
                        .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .stroke(Color(rgb: theme.borderSubtle), lineWidth: 0.8)
                        )
                    }
                    .buttonStyle(.plain)
                    .onAppear {
                        onNeedThumb(img)
                    }
                }
            }
            .padding(.vertical, 2)
        }
    }
}

// MARK: - Step Group Inspector Sheet (Expandable Tool Call Details)

private struct StepGroupInspectorSheet: View {
    let group: AgentStepGroupData
    let theme: ThemePalette
    let lang: AppLanguage
    let onCopy: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    ForEach(group.toolCalls) { tc in
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 8) {
                                Image(systemName: toolSymbol(for: tc.category))
                                    .font(.system(size: 12.5, weight: .semibold))
                                    .foregroundStyle(
                                        tc.isError ? Color(rgb: theme.error) : Color(rgb: theme.accent)
                                    )
                                Text(tc.title)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(Color(rgb: theme.text))
                                    .lineLimit(2)
                                Spacer(minLength: 4)
                                if let dur = tc.durationSecs, dur > 0 {
                                    Text(formatDurationShort(dur))
                                        .font(.system(size: 12))
                                        .foregroundStyle(Color(rgb: theme.textFaint))
                                        .monospacedDigit()
                                }
                                if tc.isError {
                                    Text("ERR")
                                        .font(.system(size: 10, weight: .bold))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 2)
                                        .background(Capsule().fill(Color(rgb: theme.error)))
                                }
                            }

                            if !tc.inputPreview.isEmpty {
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text(tc.name)
                                            .font(.system(size: 11, weight: .semibold))
                                            .foregroundStyle(Color(rgb: theme.textFaint))
                                        Spacer()
                                        Button {
                                            onCopy(tc.inputPreview)
                                        } label: {
                                            Image(systemName: "doc.on.doc")
                                                .font(.system(size: 11))
                                                .foregroundStyle(Color(rgb: theme.textDim))
                                        }
                                        .buttonStyle(.plain)
                                    }
                                    ScrollView(.horizontal, showsIndicators: false) {
                                        Text(tc.inputPreview)
                                            .font(.custom("JetBrainsMono-Regular", size: 12))
                                            .foregroundStyle(Color(rgb: theme.text))
                                            .textSelection(.enabled)
                                    }
                                }
                                .padding(10)
                                .background(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(Color(rgb: theme.paneBg))
                                )
                            }

                            if let diff = tc.diffPreview, !diff.isEmpty {
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text("Diff")
                                            .font(.system(size: 11, weight: .semibold))
                                            .foregroundStyle(Color(rgb: theme.textFaint))
                                        Spacer()
                                        Button {
                                            onCopy(diff)
                                        } label: {
                                            Image(systemName: "doc.on.doc")
                                                .font(.system(size: 11))
                                                .foregroundStyle(Color(rgb: theme.textDim))
                                        }
                                        .buttonStyle(.plain)
                                    }
                                    ScrollView(.horizontal, showsIndicators: false) {
                                        VStack(alignment: .leading, spacing: 1.5) {
                                            ForEach(Array(diff.components(separatedBy: .newlines).enumerated()), id: \.offset) { _, line in
                                                let isAdd = line.hasPrefix("+") && !line.hasPrefix("+++")
                                                let isDel = line.hasPrefix("-") && !line.hasPrefix("---")
                                                let isHunk = line.hasPrefix("@@")
                                                Text(line.isEmpty ? " " : line)
                                                    .font(.custom("JetBrainsMono-Regular", size: 11.5))
                                                    .foregroundStyle(
                                                        isAdd
                                                            ? Color(rgb: theme.online)
                                                            : (isDel
                                                                ? Color(rgb: theme.error)
                                                                : (isHunk ? Color(rgb: theme.accent) : Color(rgb: theme.textDim)))
                                                    )
                                                    .padding(.horizontal, 4)
                                                    .padding(.vertical, 1)
                                                    .background(
                                                        isAdd
                                                            ? Color(rgb: theme.online).opacity(theme.dark ? 0.14 : 0.10)
                                                            : (isDel
                                                                ? Color(rgb: theme.error).opacity(theme.dark ? 0.14 : 0.10)
                                                                : Color.clear)
                                                    )
                                            }
                                        }
                                        .textSelection(.enabled)
                                    }
                                    .frame(maxHeight: 220)
                                }
                                .padding(10)
                                .background(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(Color(rgb: theme.paneBg))
                                )
                            }

                            if let out = tc.outputPreview, !out.isEmpty {
                                ScrollView(.horizontal, showsIndicators: false) {
                                    Text(out)
                                        .font(.custom("JetBrainsMono-Regular", size: 11.5))
                                        .foregroundStyle(
                                            tc.isError ? Color(rgb: theme.error) : Color(rgb: theme.textDim)
                                        )
                                        .textSelection(.enabled)
                                }
                                .frame(maxHeight: 180)
                                .padding(10)
                                .background(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(
                                            theme.dark
                                                ? Color.white.opacity(0.035)
                                                : Color.black.opacity(0.03)
                                        )
                                )
                            }
                        }
                        .padding(12)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(Color(rgb: theme.paneHeaderBg))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .stroke(Color(rgb: theme.borderSubtle), lineWidth: 0.8)
                                )
                        )
                    }
                }
                .padding(16)
            }
            .background(Color(rgb: theme.paneBg).ignoresSafeArea())
            .navigationTitle(group.summary)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(L10n.tr("common.done", lang: lang)) {
                        dismiss()
                    }
                }
            }
        }
    }

    private func toolSymbol(for category: String) -> String {
        switch category {
        case "command": return "terminal"
        case "read_image": return "photo"
        case "read_file": return "doc.text"
        case "write_file": return "pencil.line"
        case "search", "web": return "magnifyingglass"
        case "subagent": return "person.2"
        default: return "wrench"
        }
    }
}

// MARK: - Lightweight Native Markdown Renderer (Headings, Lists, Blockquotes, Tables, Copyable Code Blocks)

private enum MarkdownTableAlign {
    case leading
    case center
    case trailing

    var frameAlignment: Alignment {
        switch self {
        case .leading: return .leading
        case .center: return .center
        case .trailing: return .trailing
        }
    }

    var textAlignment: TextAlignment {
        switch self {
        case .leading: return .leading
        case .center: return .center
        case .trailing: return .trailing
        }
    }
}

private struct MarkdownTableData {
    let headers: [String]
    let alignments: [MarkdownTableAlign]
    let rows: [[String]]
}

private enum MarkdownBlock: Identifiable {
    case heading(id: Int, level: Int, text: String)
    case paragraph(id: Int, text: String)
    case bullet(id: Int, marker: String, text: String)
    case quote(id: Int, text: String)
    case divider(id: Int)
    case table(id: Int, data: MarkdownTableData)
    case code(id: Int, language: String, content: String)
    case image(id: Int, alt: String, target: String)

    var id: Int {
        switch self {
        case .heading(let id, _, _): return id
        case .paragraph(let id, _): return id
        case .bullet(let id, _, _): return id
        case .quote(let id, _): return id
        case .divider(let id): return id
        case .table(let id, _): return id
        case .code(let id, _, _): return id
        case .image(let id, _, _): return id
        }
    }
}

private let rasterImageExtensions: Set<String> = [
    "png", "jpg", "jpeg", "webp", "gif", "bmp", "tiff", "tif", "heic", "heif", "avif"
]

private func isRasterImagePath(_ raw: String) -> Bool {
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        .trimmingCharacters(in: CharacterSet(charactersIn: "<>"))
    guard !trimmed.isEmpty, !RettyViewModel.hasEllipsisPathSegment(trimmed) else { return false }
    let noFrag = trimmed.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? trimmed
    let noQuery = noFrag.split(separator: "?", maxSplits: 1, omittingEmptySubsequences: false).first.map(String.init) ?? noFrag
    let filename = (noQuery as NSString).lastPathComponent
    guard let dotIdx = filename.lastIndex(of: ".") else { return false }
    let stem = String(filename[..<dotIdx])
    if stem.isEmpty || stem.allSatisfy({ $0 == "." || $0 == "…" }) {
        return false
    }
    let ext = String(filename[filename.index(after: dotIdx)...]).lowercased()
    return rasterImageExtensions.contains(ext)
}

private func decodeFileURLPath(_ raw: String) -> String {
    if let httpUrl = RettyViewModel.extractHttpUrl(from: raw) {
        return httpUrl
    }
    var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    if s.hasPrefix("<") && s.hasSuffix(">") && s.count >= 2 {
        s = String(s.dropFirst().dropLast())
    }
    if s.lowercased().hasPrefix("file://") {
        if let url = URL(string: s), url.isFileURL {
            var p = url.path
            if p.count >= 3 {
                let chars = Array(p)
                if chars[0] == "/", chars[1].isLetter, chars[2] == ":" {
                    p.removeFirst()
                }
            }
            return p
        }
        var rest = String(s.dropFirst("file://".count))
        if rest.lowercased().hasPrefix("localhost/") {
            rest = String(rest.dropFirst("localhost".count))
        }
        let decoded = rest.removingPercentEncoding ?? rest
        if decoded.count >= 3 {
            let chars = Array(decoded)
            if chars[0] == "/", chars[1].isLetter, chars[2] == ":" {
                return String(decoded.dropFirst())
            }
        }
        return decoded
    }
    return s
}

private func parseMarkdownLinkTarget(_ s: String, openParen: String.Index) -> (target: String, closeParen: String.Index)? {
    var idx = s.index(after: openParen)
    var depth = 1
    while idx < s.endIndex {
        let ch = s[idx]
        if ch == "\\" {
            let next = s.index(after: idx)
            if next < s.endIndex {
                idx = s.index(after: next)
                continue
            }
        } else if ch == "(" {
            depth += 1
        } else if ch == ")" {
            depth -= 1
            if depth == 0 {
                let inner = String(s[s.index(after: openParen)..<idx]).trimmingCharacters(in: .whitespaces)
                var target = inner
                if target.hasPrefix("<"), let gt = target.firstIndex(of: ">") {
                    target = String(target[target.index(after: target.startIndex)..<gt])
                } else if let quoteIdx = target.firstIndex(where: { $0 == "\"" || $0 == "'" }) {
                    target = String(target[..<quoteIdx]).trimmingCharacters(in: .whitespaces)
                }
                guard !target.isEmpty else { return nil }
                return (target, idx)
            }
        }
        idx = s.index(after: idx)
    }
    return nil
}

private func parseStandaloneMarkdownImage(_ line: String) -> (alt: String, target: String)? {
    let t = line.trimmingCharacters(in: .whitespaces)
    guard t.hasPrefix("![") else { return nil }
    let altStart = t.index(t.startIndex, offsetBy: 2)
    guard let closeBracket = t[altStart...].firstIndex(of: "]") else { return nil }
    let openParen = t.index(after: closeBracket)
    guard openParen < t.endIndex, t[openParen] == "(" else { return nil }
    guard let (target, closeParen) = parseMarkdownLinkTarget(t, openParen: openParen) else { return nil }
    guard t.index(after: closeParen) == t.endIndex else { return nil }
    let lower = target.lowercased()
    guard isRasterImagePath(target) || lower.hasPrefix("http://") || lower.hasPrefix("https://") else {
        return nil
    }
    let alt = String(t[altStart..<closeBracket]).trimmingCharacters(in: .whitespaces)
    return (alt, target)
}

private func extractStandaloneImagePaths(_ markdown: String) -> Set<String> {
    var result: Set<String> = []
    var inCode = false
    for line in markdown.components(separatedBy: .newlines) {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("```") {
            inCode.toggle()
            continue
        }
        if inCode { continue }
        if let img = parseStandaloneMarkdownImage(trimmed) {
            result.insert(decodeFileURLPath(img.target))
        }
    }
    return result
}

private func extractMarkdownImageRefs(_ markdown: String) -> [AgentImageRef] {
    var refs: [AgentImageRef] = []
    var seen: Set<String> = []
    var inCode = false
    for line in markdown.components(separatedBy: .newlines) {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed.hasPrefix("```") {
            inCode.toggle()
            continue
        }
        if inCode { continue }
        var idx = line.startIndex
        while idx < line.endIndex {
            if line[idx] == "[" {
                let labelStart = line.index(after: idx)
                if let closeBracket = line[labelStart...].firstIndex(of: "]") {
                    let openParen = line.index(after: closeBracket)
                    if openParen < line.endIndex, line[openParen] == "(",
                       let (target, closeParen) = parseMarkdownLinkTarget(line, openParen: openParen)
                    {
                        let decoded = decodeFileURLPath(target)
                        if isRasterImagePath(decoded), !seen.contains(decoded) {
                            seen.insert(decoded)
                            let fn = (decoded as NSString).lastPathComponent
                            let label = String(line[labelStart..<closeBracket]).trimmingCharacters(in: .whitespaces)
                            refs.append(
                                AgentImageRef(
                                    path: decoded,
                                    filename: fn.isEmpty ? (label.isEmpty ? "image" : label) : fn,
                                    mimeType: nil
                                )
                            )
                        }
                        idx = line.index(after: closeParen)
                        continue
                    }
                }
            }
            idx = line.index(after: idx)
        }
    }
    return refs
}

struct AgentMarkdownView: View {
    let markdown: String
    let theme: ThemePalette
    let lang: AppLanguage
    var compact: Bool = false
    let onCopy: (String) -> Void
    var thumbImages: [String: UIImage] = [:]
    var onNeedThumb: ((AgentImageRef) -> Void)? = nil
    var onOpenImagePath: ((String) -> Void)? = nil

    var body: some View {
        let blocks = parseBlocks(markdown)
        VStack(alignment: .leading, spacing: compact ? 6 : 10) {
            ForEach(blocks) { block in
                switch block {
                case .heading(_, let level, let text):
                    inlineMarkdownText(text)
                        .font(.system(
                            size: compact
                                ? (level == 1 ? 15 : (level == 2 ? 14 : (level == 3 ? 13 : 12.5)))
                                : (level == 1 ? 19 : (level == 2 ? 17 : (level == 3 ? 15.5 : 14.5))),
                            weight: .bold
                        ))
                        .foregroundStyle(Color(rgb: theme.text))
                        .padding(.top, level <= 2 ? (compact ? 2 : 4) : (compact ? 1 : 2))
                        .textSelection(.enabled)

                case .paragraph(_, let text):
                    inlineMarkdownText(text)
                        .font(.system(size: compact ? 12.5 : 15.5))
                        .foregroundStyle(compact ? Color(rgb: theme.textDim) : Color(rgb: theme.text))
                        .lineSpacing(compact ? 2.5 : 3)
                        .textSelection(.enabled)

                case .bullet(_, let marker, let text):
                    HStack(alignment: .firstTextBaseline, spacing: compact ? 6 : 7) {
                        Text(marker)
                            .font(.system(size: compact ? 12 : 14, weight: .semibold))
                            .foregroundStyle(Color(rgb: theme.textDim))
                        inlineMarkdownText(text)
                            .font(.system(size: compact ? 12.5 : 15))
                            .foregroundStyle(compact ? Color(rgb: theme.textDim) : Color(rgb: theme.text))
                            .lineSpacing(compact ? 2 : 2.5)
                            .textSelection(.enabled)
                    }
                    .padding(.leading, compact ? 2 : 4)

                case .quote(_, let text):
                    HStack(spacing: compact ? 8 : 10) {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(Color(rgb: theme.accent).opacity(0.65))
                            .frame(width: 3)
                        inlineMarkdownText(text)
                            .font(.system(size: compact ? 12 : 14.5))
                            .foregroundStyle(Color(rgb: theme.textDim))
                            .textSelection(.enabled)
                    }
                    .padding(.vertical, 2)

                case .divider:
                    Rectangle()
                        .fill(Color(rgb: theme.borderSubtle))
                        .frame(height: 0.8)
                        .padding(.vertical, compact ? 2 : 4)

                case .table(_, let tableData):
                    markdownTableView(tableData)

                case .code(_, let language, let content):
                    VStack(alignment: .leading, spacing: 0) {
                        HStack {
                            Text(language.isEmpty ? "code" : language)
                                .font(.system(size: compact ? 10 : 11, weight: .semibold))
                                .foregroundStyle(Color(rgb: theme.textFaint))
                            Spacer()
                            Button {
                                onCopy(content)
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "doc.on.doc")
                                        .font(.system(size: compact ? 10 : 11))
                                    Text(L10n.tr("common.copy", lang: lang))
                                        .font(.system(size: compact ? 10 : 11, weight: .medium))
                                }
                                .foregroundStyle(Color(rgb: theme.textDim))
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, compact ? 10 : 12)
                        .padding(.vertical, compact ? 5 : 7)
                        .background(
                            theme.dark ? Color.white.opacity(0.05) : Color.black.opacity(0.04)
                        )

                        ScrollView(.horizontal, showsIndicators: false) {
                            Text(content)
                                .font(.custom("JetBrainsMono-Regular", size: compact ? 11 : 12.5))
                                .foregroundStyle(Color(rgb: theme.text))
                                .textSelection(.enabled)
                                .padding(compact ? 10 : 12)
                        }
                    }
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color(rgb: theme.paneHeaderBg))
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .stroke(Color(rgb: theme.borderSubtle), lineWidth: 0.8)
                    )

                case .image(_, let alt, let target):
                    markdownImageCard(alt: alt, target: target)
                }
            }
        }
        .tint(Color(rgb: theme.accent))
        .environment(\.openURL, OpenURLAction { url in
            let raw = url.absoluteString
            let scheme = url.scheme?.lowercased()
            if scheme == "http" || scheme == "https" {
                if let validUrl = RettyViewModel.extractHttpUrl(from: raw),
                   isRasterImagePath(validUrl),
                   let openImg = onOpenImagePath {
                    openImg(validUrl)
                    return .handled
                }
                if !RettyViewModel.isValidHttpUrl(raw) {
                    onCopy(raw)
                    return .handled
                }
                return .systemAction
            }
            if let unwrapped = RettyViewModel.extractHttpUrl(from: raw) {
                if isRasterImagePath(unwrapped), let openImg = onOpenImagePath {
                    openImg(unwrapped)
                    return .handled
                }
                if let openable = URL(string: unwrapped) {
                    UIApplication.shared.open(openable)
                    return .handled
                }
            }
            let decoded = url.isFileURL ? decodeFileURLPath(url.absoluteString) : decodeFileURLPath(raw)
            if isRasterImagePath(decoded), let openImg = onOpenImagePath {
                openImg(decoded)
                return .handled
            }
            if !decoded.isEmpty {
                onCopy(decoded)
                return .handled
            }
            return .systemAction
        })
    }

    @ViewBuilder
    private func markdownImageCard(alt: String, target: String) -> some View {
        let decodedPath = decodeFileURLPath(target)
        let isRemoteHttp = RettyViewModel.extractHttpUrl(from: decodedPath) != nil
        let fn = (decodedPath as NSString).lastPathComponent
        let filename = fn.isEmpty ? (alt.isEmpty ? "image" : alt) : fn
        let caption = alt.isEmpty ? filename : alt
        let ref = AgentImageRef(path: decodedPath, filename: filename, mimeType: nil)

        Button {
            if let openImg = onOpenImagePath {
                openImg(decodedPath)
            } else if isRemoteHttp, let url = URL(string: decodedPath) {
                UIApplication.shared.open(url)
            }
        } label: {
            VStack(alignment: .leading, spacing: 0) {
                ZStack {
                    Color(rgb: theme.paneHeaderBg)
                    if let uiImg = thumbImages[decodedPath] {
                        Image(uiImage: uiImg)
                            .resizable()
                            .scaledToFit()
                            .frame(maxWidth: .infinity, maxHeight: 240)
                    } else if isRemoteHttp, let url = URL(string: decodedPath) {
                        AsyncImage(url: url) { phase in
                            switch phase {
                            case .success(let image):
                                image
                                    .resizable()
                                    .scaledToFit()
                                    .frame(maxWidth: .infinity, maxHeight: 240)
                            case .failure:
                                HStack(spacing: 6) {
                                    Image(systemName: "photo")
                                        .foregroundStyle(Color(rgb: theme.textFaint))
                                    Text(filename)
                                        .font(.system(size: 12))
                                        .foregroundStyle(Color(rgb: theme.textDim))
                                        .lineLimit(1)
                                }
                                .frame(maxWidth: .infinity, minHeight: 88)
                            default:
                                ProgressView()
                                    .frame(maxWidth: .infinity, minHeight: 110)
                            }
                        }
                    } else {
                        VStack(spacing: 6) {
                            ProgressView()
                                .scaleEffect(0.8)
                            Text(filename)
                                .font(.system(size: 11.5))
                                .foregroundStyle(Color(rgb: theme.textFaint))
                                .lineLimit(1)
                                .truncationMode(.middle)
                                .padding(.horizontal, 12)
                        }
                        .frame(maxWidth: .infinity, minHeight: 112)
                    }
                }
                .frame(maxWidth: .infinity)

                HStack(spacing: 6) {
                    Image(systemName: "photo")
                        .font(.system(size: 10.5))
                        .foregroundStyle(Color(rgb: theme.textFaint))
                    Text(caption)
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(Color(rgb: theme.textDim))
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Spacer(minLength: 4)
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 10, weight: .medium))
                        .foregroundStyle(Color(rgb: theme.textFaint))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(Color(rgb: theme.paneHeaderBg))
            }
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(Color(rgb: theme.borderSubtle), lineWidth: 0.8)
            )
        }
        .buttonStyle(.plain)
        .onAppear {
            if !isRemoteHttp {
                onNeedThumb?(ref)
            }
        }
    }

    private func computeTableColumnWidths(_ table: MarkdownTableData) -> [CGFloat] {
        let colCount = table.headers.count
        guard colCount > 0 else { return [] }
        var widths: [CGFloat] = Array(repeating: 100, count: colCount)
        for col in 0..<colCount {
            var maxChars = table.headers[col].count
            for row in table.rows {
                if col < row.count {
                    maxChars = max(maxChars, row[col].count)
                }
            }
            // Estimate comfortable reading column width: compact for short labels,
            // capped at 230pt so long prose wraps cleanly into multi-line cells without overlap.
            let est: CGFloat
            if maxChars <= 10 {
                est = 96
            } else if maxChars <= 24 {
                est = 148
            } else if maxChars <= 48 {
                est = 190
            } else {
                est = 230
            }
            widths[col] = est
        }
        return widths
    }

    @ViewBuilder
    private func markdownTableView(_ table: MarkdownTableData) -> some View {
        let colCount = table.headers.count
        let colWidths = computeTableColumnWidths(table)
        let headerBg = theme.dark ? Color.white.opacity(0.06) : Color.black.opacity(0.045)
        let stripeBg = theme.dark ? Color.white.opacity(0.025) : Color.black.opacity(0.02)

        ScrollView(.horizontal, showsIndicators: true) {
            VStack(alignment: .leading, spacing: 0) {
                // Header Row
                HStack(alignment: .top, spacing: 0) {
                    ForEach(0..<colCount, id: \.self) { col in
                        let align = col < table.alignments.count ? table.alignments[col] : .leading
                        let w = col < colWidths.count ? colWidths[col] : 160
                        inlineMarkdownText(table.headers[col])
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Color(rgb: theme.text))
                            .multilineTextAlignment(align.textAlignment)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(width: w, alignment: align.frameAlignment)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 9)
                            .textSelection(.enabled)

                        if col < colCount - 1 {
                            Rectangle()
                                .fill(Color(rgb: theme.borderSubtle))
                                .frame(width: 0.6)
                        }
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .background(headerBg)

                Rectangle()
                    .fill(Color(rgb: theme.border))
                    .frame(height: 0.8)

                // Body Rows
                ForEach(Array(table.rows.enumerated()), id: \.offset) { rIdx, row in
                    HStack(alignment: .top, spacing: 0) {
                        ForEach(0..<colCount, id: \.self) { col in
                            let align = col < table.alignments.count ? table.alignments[col] : .leading
                            let w = col < colWidths.count ? colWidths[col] : 160
                            let cellText = col < row.count ? row[col] : ""
                            inlineMarkdownText(cellText)
                                .font(.system(size: 13))
                                .foregroundStyle(Color(rgb: theme.text))
                                .multilineTextAlignment(align.textAlignment)
                                .lineSpacing(2.5)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(width: w, alignment: align.frameAlignment)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 9)
                                .textSelection(.enabled)

                            if col < colCount - 1 {
                                Rectangle()
                                    .fill(Color(rgb: theme.borderSubtle))
                                    .frame(width: 0.6)
                            }
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .background(rIdx.isMultiple(of: 2) ? Color.clear : stripeBg)

                    if rIdx < table.rows.count - 1 {
                        Rectangle()
                            .fill(Color(rgb: theme.borderSubtle))
                            .frame(height: 0.6)
                    }
                }
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(rgb: theme.paneHeaderBg))
        )
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Color(rgb: theme.borderSubtle), lineWidth: 0.8)
        )
    }

    private func inlineMarkdownText(_ raw: String) -> Text {
        let normalized = raw
            .replacingOccurrences(of: "<br/>", with: "\n", options: .caseInsensitive)
            .replacingOccurrences(of: "<br />", with: "\n", options: .caseInsensitive)
            .replacingOccurrences(of: "<br>", with: "\n", options: .caseInsensitive)
        let opts = AttributedString.MarkdownParsingOptions(
            interpretedSyntax: .inlineOnlyPreservingWhitespace
        )
        if let attr = try? AttributedString(markdown: normalized, options: opts) {
            return Text(attr)
        }
        return Text(normalized)
    }

    private func splitTableRow(_ line: String) -> [String] {
        var s = line.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("|") {
            s.removeFirst()
        }
        if s.hasSuffix("|") && !s.hasSuffix("\\|") {
            s.removeLast()
        }
        var cells: [String] = []
        var cur = ""
        var escaped = false
        for ch in s {
            if escaped {
                cur.append(ch)
                escaped = false
            } else if ch == "\\" {
                escaped = true
            } else if ch == "|" {
                cells.append(cur.trimmingCharacters(in: .whitespaces))
                cur = ""
            } else {
                cur.append(ch)
            }
        }
        if escaped {
            cur.append("\\")
        }
        cells.append(cur.trimmingCharacters(in: .whitespaces))
        return cells
    }

    private func parseTableSeparator(_ line: String) -> [MarkdownTableAlign]? {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        guard trimmed.contains("|") || trimmed.contains("-") else { return nil }
        let cells = splitTableRow(trimmed)
        guard !cells.isEmpty else { return nil }
        var aligns: [MarkdownTableAlign] = []
        var sawDash = false
        for cell in cells {
            let c = cell.trimmingCharacters(in: .whitespaces)
            guard !c.isEmpty else { return nil }
            let leftColon = c.hasPrefix(":")
            let rightColon = c.hasSuffix(":")
            let core = c.trimmingCharacters(in: CharacterSet(charactersIn: ":"))
            guard !core.isEmpty, core.allSatisfy({ $0 == "-" }) else {
                return nil
            }
            sawDash = true
            if leftColon && rightColon {
                aligns.append(.center)
            } else if rightColon {
                aligns.append(.trailing)
            } else {
                aligns.append(.leading)
            }
        }
        return sawDash ? aligns : nil
    }

    private func isHorizontalRule(_ trimmed: String) -> Bool {
        let stripped = trimmed.replacingOccurrences(of: " ", with: "")
        guard stripped.count >= 3 else { return false }
        return stripped.allSatisfy({ $0 == "-" })
            || stripped.allSatisfy({ $0 == "*" })
            || stripped.allSatisfy({ $0 == "_" })
    }

    private func parseBlocks(_ raw: String) -> [MarkdownBlock] {
        var out: [MarkdownBlock] = []
        let lines = raw.components(separatedBy: .newlines)
        var i = 0
        var nextId = 0
        var paraBuf: [String] = []

        func flushPara() {
            let joined = paraBuf.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            paraBuf.removeAll()
            if !joined.isEmpty {
                out.append(.paragraph(id: nextId, text: joined))
                nextId += 1
            }
        }

        while i < lines.count {
            let line = lines[i]
            let trimmed = line.trimmingCharacters(in: .whitespaces)

            if trimmed.hasPrefix("```") {
                flushPara()
                let langTag = String(trimmed.dropFirst(3)).trimmingCharacters(in: .whitespaces)
                var codeLines: [String] = []
                i += 1
                while i < lines.count && !lines[i].trimmingCharacters(in: .whitespaces).hasPrefix("```") {
                    codeLines.append(lines[i])
                    i += 1
                }
                out.append(.code(id: nextId, language: langTag, content: codeLines.joined(separator: "\n")))
                nextId += 1
                i += 1
                continue
            }

            if trimmed.isEmpty {
                flushPara()
                i += 1
                continue
            }

            // GFM Table: header row containing `|` followed by valid `| --- |` separator row
            if trimmed.contains("|"),
               i + 1 < lines.count,
               let aligns = parseTableSeparator(lines[i + 1]) {
                let rawHeaders = splitTableRow(trimmed)
                let colCount = max(rawHeaders.count, aligns.count)
                if colCount >= 1 {
                    flushPara()
                    var headers = rawHeaders
                    while headers.count < colCount { headers.append("") }
                    var normAligns = aligns
                    while normAligns.count < colCount { normAligns.append(.leading) }

                    var bodyRows: [[String]] = []
                    i += 2
                    while i < lines.count {
                        let rTrim = lines[i].trimmingCharacters(in: .whitespaces)
                        if rTrim.isEmpty || !rTrim.contains("|") {
                            break
                        }
                        var cells = splitTableRow(rTrim)
                        while cells.count < colCount { cells.append("") }
                        if cells.count > colCount {
                            cells = Array(cells.prefix(colCount))
                        }
                        bodyRows.append(cells)
                        i += 1
                    }
                    out.append(
                        .table(
                            id: nextId,
                            data: MarkdownTableData(
                                headers: Array(headers.prefix(colCount)),
                                alignments: Array(normAligns.prefix(colCount)),
                                rows: bodyRows
                            )
                        )
                    )
                    nextId += 1
                    continue
                }
            }

            if isHorizontalRule(trimmed) {
                flushPara()
                out.append(.divider(id: nextId))
                nextId += 1
                i += 1
                continue
            }

            if let img = parseStandaloneMarkdownImage(trimmed) {
                flushPara()
                out.append(.image(id: nextId, alt: img.alt, target: img.target))
                nextId += 1
                i += 1
                continue
            }

            if trimmed.hasPrefix("#### ") {
                flushPara()
                out.append(.heading(id: nextId, level: 4, text: String(trimmed.dropFirst(5))))
                nextId += 1
                i += 1
                continue
            }
            if trimmed.hasPrefix("### ") {
                flushPara()
                out.append(.heading(id: nextId, level: 3, text: String(trimmed.dropFirst(4))))
                nextId += 1
                i += 1
                continue
            }
            if trimmed.hasPrefix("## ") {
                flushPara()
                out.append(.heading(id: nextId, level: 2, text: String(trimmed.dropFirst(3))))
                nextId += 1
                i += 1
                continue
            }
            if trimmed.hasPrefix("# ") {
                flushPara()
                out.append(.heading(id: nextId, level: 1, text: String(trimmed.dropFirst(2))))
                nextId += 1
                i += 1
                continue
            }

            if trimmed.hasPrefix("> ") {
                flushPara()
                out.append(.quote(id: nextId, text: String(trimmed.dropFirst(2))))
                nextId += 1
                i += 1
                continue
            }

            if trimmed.hasPrefix("- ") || trimmed.hasPrefix("* ") {
                flushPara()
                out.append(.bullet(id: nextId, marker: "•", text: String(trimmed.dropFirst(2))))
                nextId += 1
                i += 1
                continue
            }

            if let dotIdx = trimmed.firstIndex(of: "."),
               dotIdx > trimmed.startIndex,
               trimmed[trimmed.startIndex..<dotIdx].allSatisfy(\.isNumber) {
                let afterDot = trimmed.index(after: dotIdx)
                if afterDot < trimmed.endIndex && trimmed[afterDot] == " " {
                    flushPara()
                    let num = String(trimmed[trimmed.startIndex...dotIdx])
                    let body = String(trimmed[trimmed.index(after: afterDot)...])
                    out.append(.bullet(id: nextId, marker: num, text: body))
                    nextId += 1
                    i += 1
                    continue
                }
            }

            paraBuf.append(line)
            i += 1
        }
        flushPara()
        return out
    }
}

private func formatDurationShort(_ secs: UInt64) -> String {
    if secs < 60 {
        return "\(secs)s"
    } else if secs < 3600 {
        let m = secs / 60
        let s = secs % 60
        return s == 0 ? "\(m)m" : "\(m)m \(s)s"
    } else {
        let h = secs / 3600
        let m = (secs % 3600) / 60
        return m == 0 ? "\(h)h" : "\(h)h \(m)m"
    }
}

extension Notification.Name {
    static let rettyAgentChatScrollBottom = Notification.Name("retty.agentChat.scrollBottom")
}

// MARK: - Terminal-Mode Agent Usage Bar

@MainActor
final class TerminalAgentUsageCache: ObservableObject {
    static let shared = TerminalAgentUsageCache()
    @Published private var entries: [String: AgentUsageSummary] = [:]

    func get(hostId: String, blockId: String) -> AgentUsageSummary? {
        entries["\(hostId):\(blockId)"]
    }

    func set(_ usage: AgentUsageSummary, hostId: String, blockId: String) {
        let key = "\(hostId):\(blockId)"
        if entries[key] != usage {
            entries[key] = usage
        }
    }

    struct CachedSession {
        let sessionId: String
        let sessionPath: String
        let agentKind: String
        let cachedAt: Date
    }

    private var sessions: [String: CachedSession] = [:]
    private var revs: [String: UInt64] = [:]

    func cachedSession(hostId: String, blockId: String, agentKind: String, maxAge: TimeInterval = 30) -> CachedSession? {
        let key = "\(hostId):\(blockId)"
        guard let item = sessions[key],
              item.agentKind == agentKind,
              Date().timeIntervalSince(item.cachedAt) < maxAge
        else { return nil }
        return item
    }

    func setSession(sessionId: String, sessionPath: String, agentKind: String, hostId: String, blockId: String) {
        guard !sessionPath.isEmpty else { return }
        sessions["\(hostId):\(blockId)"] = CachedSession(
            sessionId: sessionId,
            sessionPath: sessionPath,
            agentKind: agentKind,
            cachedAt: Date()
        )
    }

    func clearSession(hostId: String, blockId: String) {
        let key = "\(hostId):\(blockId)"
        sessions.removeValue(forKey: key)
        revs.removeValue(forKey: key)
    }

    func rev(hostId: String, blockId: String) -> UInt64? {
        revs["\(hostId):\(blockId)"]
    }

    func setRev(_ rev: UInt64, hostId: String, blockId: String) {
        revs["\(hostId):\(blockId)"] = rev
    }

    func clear(hostId: String, blockId: String) {
        let key = "\(hostId):\(blockId)"
        entries.removeValue(forKey: key)
        sessions.removeValue(forKey: key)
        revs.removeValue(forKey: key)
    }
}

/// Compact bottom usage & quota strip shown in Terminal mode ONLY when a supported AI agent
/// (`claude`, `codex`, `agy`) is running in the pane.
struct TerminalAgentUsageBar: View {
    let hostId: String
    let sessionId: String
    let blockId: String
    let agentKind: String
    let isWorking: Bool
    let isActive: Bool
    var pollEnabled: Bool = true
    let theme: ThemePalette

    @ObservedObject private var cache = TerminalAgentUsageCache.shared
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @State private var isRefreshing: Bool = false
    @State private var isProbingUsage: Bool = false
    @State private var wasWorking: Bool = false

    private var usage: AgentUsageSummary? {
        cache.get(hostId: hostId, blockId: blockId)
    }

    private var usageCmd: String {
        agentKind == "codex" ? "/status" : (agentKind == "omp" || agentKind == "pi" ? "/session" : "/usage")
    }

    var body: some View {
        VStack(spacing: 0) {
            if let usage, !usage.isEmpty {
                Rectangle()
                    .fill(Color(rgb: theme.border).opacity(theme.dark ? 0.5 : 0.7))
                    .frame(height: 0.5)

                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    guard !isWorking, !isProbingUsage else { return }
                    isProbingUsage = true
                    Task {
                        defer { isProbingUsage = false }
                        if let fresh = await RettyBridge.shared.probeAgentChatUsage(
                            hostId: hostId,
                            sessionId: sessionId,
                            blockId: blockId,
                            agentKind: agentKind,
                            activeModel: usage.model,
                            manual: true
                        ) {
                            let merged = usage.mergingQuota(from: fresh)
                            if !merged.isEmpty {
                                TerminalAgentUsageCache.shared.set(merged, hostId: hostId, blockId: blockId)
                            }
                        }
                        await pollOnce()
                    }
                } label: {
                    let isCompact = horizontalSizeClass == .compact
                    let leftCluster = HStack(spacing: 5) {
                        if let plan = usage.planLabel {
                            Text(plan)
                                .font(.system(size: isCompact ? 9 : 9.5, weight: .semibold))
                                .foregroundStyle(Color(rgb: theme.accent))
                                .padding(.horizontal, isCompact ? 4.5 : 5)
                                .padding(.vertical, 1.5)
                                .background(
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .fill(Color(rgb: theme.accent).opacity(theme.dark ? 0.22 : 0.14))
                                )
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        if let model = usage.model {
                            Text(formatShortModelShared(model))
                                .font(.system(size: isCompact ? 9.5 : 10, weight: .medium))
                                .foregroundStyle(Color(rgb: theme.textDim))
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }
                    }
                    let fullRightMetrics = HStack(spacing: 9) {
                        if let ctxPct = usage.contextPercent {
                            HStack(spacing: 3.5) {
                                terminalUsageMiniBar(percent: ctxPct, width: 18)
                                Text(usage.contextTokens > 0
                                     ? "ctx \(ctxPct)% (\(formatCompactTokensShared(usage.contextTokens)))"
                                     : "ctx \(ctxPct)%")
                                    .font(.custom("JetBrainsMono-Regular", size: 9.5))
                                    .foregroundStyle(Color(rgb: theme.textDim))
                                    .lineLimit(1)
                            }
                        } else if usage.contextTokens > 0 {
                            Text("\(formatCompactTokensShared(usage.contextTokens)) tok")
                                .font(.custom("JetBrainsMono-Regular", size: 9.5))
                                .foregroundStyle(Color(rgb: theme.textDim))
                                .lineLimit(1)
                        }

                        ForEach(usage.quotaWindows.prefix(2)) { qw in
                            let fullReset = qw.resetHint?.trimmingCharacters(in: .whitespacesAndNewlines)
                            let resetLabel = (fullReset?.isEmpty == false) ? fullReset : nil
                            HStack(spacing: 3.5) {
                                terminalUsageMiniBar(percent: qw.usedPercent, width: 18)
                                Text("\(qw.label) \(qw.usedPercent)%")
                                    .font(.custom("JetBrainsMono-Regular", size: 9.5))
                                    .foregroundStyle(qw.usedPercent >= 85 ? Color(rgb: theme.blocked) : Color(rgb: theme.textDim))
                                    .lineLimit(1)
                                if let rh = resetLabel {
                                    Text(rh)
                                        .font(.custom("JetBrainsMono-Regular", size: 9))
                                        .foregroundStyle(Color(rgb: theme.textFaint))
                                        .lineLimit(1)
                                }
                            }
                        }

                        if isProbingUsage {
                            ProgressView()
                                .controlSize(.mini)
                                .scaleEffect(0.72)
                        } else if usage.quotaWindows.isEmpty {
                            Text(usageCmd)
                                .font(.custom("JetBrainsMono-Regular", size: 9.5))
                                .foregroundStyle(Color(rgb: theme.textFaint))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .fill(theme.dark ? Color.white.opacity(0.08) : Color.black.opacity(0.06))
                                )
                        }
                    }
                    let compactRightMetrics = HStack(spacing: 6.5) {
                        if let ctxPct = usage.contextPercent {
                            HStack(spacing: 3) {
                                terminalUsageMiniBar(percent: ctxPct, width: 14)
                                Text(usage.contextTokens > 0
                                     ? "ctx \(ctxPct)% \(formatCompactTokensShared(usage.contextTokens))"
                                     : "ctx \(ctxPct)%")
                                    .font(.custom("JetBrainsMono-Regular", size: 9))
                                    .foregroundStyle(Color(rgb: theme.textDim))
                                    .lineLimit(1)
                            }
                        } else if usage.contextTokens > 0 {
                            Text("\(formatCompactTokensShared(usage.contextTokens)) tok")
                                .font(.custom("JetBrainsMono-Regular", size: 9))
                                .foregroundStyle(Color(rgb: theme.textDim))
                                .lineLimit(1)
                        }

                        ForEach(usage.quotaWindows.prefix(2)) { qw in
                            let compactReset = qw.resetHint.map(formatCompactResetHint).flatMap { $0.isEmpty ? nil : $0 }
                            HStack(spacing: 3) {
                                terminalUsageMiniBar(percent: qw.usedPercent, width: 14)
                                Text("\(qw.label) \(qw.usedPercent)%")
                                    .font(.custom("JetBrainsMono-Regular", size: 9))
                                    .foregroundStyle(qw.usedPercent >= 85 ? Color(rgb: theme.blocked) : Color(rgb: theme.textDim))
                                    .lineLimit(1)
                                if let rh = compactReset {
                                    Text(rh)
                                        .font(.custom("JetBrainsMono-Regular", size: 8.5))
                                        .foregroundStyle(Color(rgb: theme.textFaint))
                                        .lineLimit(1)
                                }
                            }
                        }

                        if isProbingUsage {
                            ProgressView()
                                .controlSize(.mini)
                                .scaleEffect(0.72)
                        } else if usage.quotaWindows.isEmpty {
                            Text(usageCmd)
                                .font(.custom("JetBrainsMono-Regular", size: 9.5))
                                .foregroundStyle(Color(rgb: theme.textFaint))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(
                                    RoundedRectangle(cornerRadius: 4, style: .continuous)
                                        .fill(theme.dark ? Color.white.opacity(0.08) : Color.black.opacity(0.06))
                                )
                        }
                    }

                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 6) {
                            leftCluster.fixedSize(horizontal: true, vertical: false)
                            Spacer(minLength: 6)
                            fullRightMetrics.fixedSize(horizontal: true, vertical: false)
                        }
                        .frame(maxWidth: .infinity)

                        HStack(spacing: 5) {
                            leftCluster
                            Spacer(minLength: 4)
                            compactRightMetrics.fixedSize(horizontal: true, vertical: false)
                        }
                        .frame(maxWidth: .infinity)

                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                leftCluster
                                fullRightMetrics
                            }
                        }
                    }
                    .padding(.horizontal, isCompact ? 10 : 12)
                    .padding(.vertical, 4.5)
                    .background(Color(rgb: theme.paneBg))
                    .opacity(isProbingUsage ? 0.72 : 1.0)
                }
                .buttonStyle(.plain)
                .fixedSize(horizontal: false, vertical: true)
            } else {
                // Concrete 0pt view so SwiftUI always mounts and executes .task/.onAppear
                // even before the first usage snapshot arrives.
                Color.clear.frame(height: 0)
            }
        }
        .onAppear {
            wasWorking = isWorking
        }
        .onChange(of: isWorking) { nowWorking in
            let prev = wasWorking
            wasWorking = nowWorking
            if prev && !nowWorking && isActive && pollEnabled {
                Task {
                    try? await Task.sleep(nanoseconds: 900_000_000)
                    await pollOnce(forceDiscover: true)
                }
            }
        }
        .task(id: "\(hostId):\(blockId):\(agentKind):\(isActive):\(pollEnabled)") {
            guard isActive else { return }
            if !pollEnabled {
                // Chat mode drives polling into TerminalAgentUsageCache; do one initial seed if cache is still empty.
                if usage == nil {
                    await pollOnce()
                }
                return
            }
            await pollOnce()
            while !Task.isCancelled {
                let delayNs: UInt64 = isWorking ? 4_000_000_000 : 15_000_000_000
                try? await Task.sleep(nanoseconds: delayNs)
                if Task.isCancelled { break }
                await pollOnce()
            }
        }
    }

    @MainActor
    private func pollOnce(forceDiscover: Bool = false) async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        let cached = forceDiscover
            ? nil
            : TerminalAgentUsageCache.shared.cachedSession(
                hostId: hostId,
                blockId: blockId,
                agentKind: agentKind
            )
        let knownRev = forceDiscover
            ? nil
            : TerminalAgentUsageCache.shared.rev(hostId: hostId, blockId: blockId)
        do {
            guard let snap = try await RettyBridge.shared.fetchAgentChatSnapshotIfChanged(
                hostId: hostId,
                blockId: blockId,
                sessionId: cached?.sessionId,
                sessionPath: cached?.sessionPath,
                agentKind: agentKind,
                forceReload: false,
                knownRev: knownRev
            ) else {
                return
            }
            if !snap.sessionPath.isEmpty {
                TerminalAgentUsageCache.shared.setSession(
                    sessionId: snap.sessionId,
                    sessionPath: snap.sessionPath,
                    agentKind: snap.agent,
                    hostId: hostId,
                    blockId: blockId
                )
            } else {
                TerminalAgentUsageCache.shared.clearSession(hostId: hostId, blockId: blockId)
            }
            if let rev = snap.snapshotRev {
                TerminalAgentUsageCache.shared.setRev(rev, hostId: hostId, blockId: blockId)
            }
            if let u = snap.usage, !u.isEmpty {
                TerminalAgentUsageCache.shared.set(u, hostId: hostId, blockId: blockId)
            }
        } catch {
            TerminalAgentUsageCache.shared.clearSession(hostId: hostId, blockId: blockId)
        }
    }

    private func terminalUsageMiniBar(percent: Int, width: CGFloat) -> some View {
        let clamped = max(0, min(100, percent))
        let fillColor: Color = clamped >= 90
            ? Color(rgb: theme.error)
            : (clamped >= 70 ? Color(rgb: theme.blocked) : Color(rgb: theme.online))
        let fillW = max(clamped > 0 ? 2 : 0, width * CGFloat(clamped) / 100.0)
        return ZStack(alignment: .leading) {
            Capsule()
                .fill(theme.dark ? Color.white.opacity(0.14) : Color.black.opacity(0.11))
                .frame(width: width, height: 4.5)
            Capsule()
                .fill(fillColor)
                .frame(width: fillW, height: 4.5)
        }
    }
}

private func formatCompactResetHint(_ raw: String) -> String {
    let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !trimmed.isEmpty else { return "" }
    let toks = trimmed.split(whereSeparator: \.isWhitespace).map(String.init)
    let isDuration = !toks.isEmpty && toks.allSatisfy { tok in
        guard tok.count >= 2, let last = tok.last?.lowercased().first, ["d", "h", "m"].contains(last) else {
            return false
        }
        return tok.dropLast().allSatisfy(\.isNumber)
    }
    if isDuration {
        var out = ""
        var kept = 0
        for tok in toks {
            let num = Int(tok.dropLast()) ?? 0
            if num == 0 { continue }
            let unit = tok.last!.lowercased()
            out += "\(num)\(unit)"
            kept += 1
            if kept >= 2 { break }
        }
        if !out.isEmpty { return out }
    }
    return trimmed
}

private func formatCompactTokensShared(_ tokens: UInt64) -> String {
    if tokens >= 1_000_000 {
        return String(format: "%.1fM", Double(tokens) / 1_000_000.0)
    } else if tokens >= 10_000 {
        return "\((tokens + 500) / 1_000)K"
    } else if tokens >= 1_000 {
        return String(format: "%.1fK", Double(tokens) / 1_000.0)
    }
    return "\(tokens)"
}

private func formatShortModelShared(_ raw: String) -> String {
    let low = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    if low.hasPrefix("claude-") {
        let parts = low.dropFirst("claude-".count).split(separator: "-")
        if parts.count >= 3, parts[1].allSatisfy({ $0.isNumber }) {
            return "\(parts[0].capitalized) \(parts[1]).\(parts[2])"
        }
    }
    if low.hasPrefix("gemini-") {
        return raw.split(separator: "-").prefix(3).map { $0.capitalized }.joined(separator: " ")
    }
    return String(raw.prefix(24))
}

/// Compact Desktop-style stacked 2–3 row progress-bar pill rendered inside the iPad pane
/// titlebar in Terminal mode ONLY when a supported AI agent (`claude`, `codex`, `agy`) is running.
struct TerminalAgentUsageHeaderPill: View {
    let hostId: String
    let sessionId: String
    let blockId: String
    let agentKind: String
    let isWorking: Bool
    let isActive: Bool
    var pollEnabled: Bool = true
    let theme: ThemePalette

    @ObservedObject private var cache = TerminalAgentUsageCache.shared
    @State private var isRefreshing: Bool = false
    @State private var isProbingUsage: Bool = false
    @State private var wasWorking: Bool = false

    private var usage: AgentUsageSummary? {
        cache.get(hostId: hostId, blockId: blockId)
    }

    private var usageCmd: String {
        agentKind == "codex" ? "/status" : (agentKind == "omp" || agentKind == "pi" ? "/session" : "/usage")
    }

    var body: some View {
        ZStack {
            if let usage, !usage.isEmpty {
                let rows: [(String, Int, String?)] = {
                    var out: [(String, Int, String?)] = []
                    if let ctxPct = usage.contextPercent {
                        let tokHint = usage.contextTokens > 0 ? formatCompactTokensShared(usage.contextTokens) : nil
                        out.append(("ctx", ctxPct, tokHint))
                    }
                    for qw in usage.quotaWindows.prefix(2) {
                        let rh = qw.resetHint.map(formatCompactResetHint).flatMap { $0.isEmpty ? nil : $0 }
                        out.append((qw.label, qw.usedPercent, rh))
                    }
                    return out
                }()
                let hasAnyHint = rows.contains { $0.2 != nil }
                let rowCount = rows.count
                let rowH: CGFloat = rowCount >= 3 ? 8.5 : (rowCount == 2 ? 10.0 : 18.0)
                let barW: CGFloat = rowCount >= 3 ? 24.0 : 28.0
                let barH: CGFloat = rowCount >= 3 ? 3.0 : (rowCount == 2 ? 3.5 : 4.0)
                let fontSz: CGFloat = rowCount >= 3 ? 8.0 : (rowCount == 2 ? 8.5 : 9.5)
                let rowGap: CGFloat = rowCount >= 3 ? 0.5 : (rowCount == 2 ? 1.5 : 0.0)
                let pillBg = theme.dark ? Color.white.opacity(0.06) : Color.black.opacity(0.05)

                Button {
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    guard !isWorking, !isProbingUsage else { return }
                    isProbingUsage = true
                    Task {
                        defer { isProbingUsage = false }
                        if let fresh = await RettyBridge.shared.probeAgentChatUsage(
                            hostId: hostId,
                            sessionId: sessionId,
                            blockId: blockId,
                            agentKind: agentKind,
                            activeModel: usage.model,
                            manual: true
                        ) {
                            let merged = usage.mergingQuota(from: fresh)
                            if !merged.isEmpty {
                                TerminalAgentUsageCache.shared.set(merged, hostId: hostId, blockId: blockId)
                            }
                        }
                        await pollOnce()
                    }
                } label: {
                    VStack(alignment: .leading, spacing: rowGap) {
                        if !rows.isEmpty {
                            ForEach(Array(rows.enumerated()), id: \.offset) { _, item in
                                let lbl = item.0
                                let pct = max(0, min(100, item.1))
                                let hint = item.2
                                let fillColor: Color = pct >= 90
                                    ? Color(rgb: theme.error)
                                    : (pct >= 70 ? Color(rgb: theme.blocked) : Color(rgb: theme.online))
                                let fillW = max(pct > 0 ? 2 : 0, barW * CGFloat(pct) / 100.0)
                                let pctColor = pct >= 85 ? Color(rgb: theme.blocked) : Color(rgb: theme.textDim)

                                HStack(spacing: 3.5) {
                                    Text(lbl)
                                        .font(.custom("JetBrainsMono-Regular", size: fontSz))
                                        .foregroundStyle(Color(rgb: theme.textFaint))
                                        .frame(width: rowCount >= 2 ? 15 : 18, alignment: .leading)
                                        .lineLimit(1)
                                    ZStack(alignment: .leading) {
                                        Capsule()
                                            .fill(theme.dark ? Color.white.opacity(0.14) : Color.black.opacity(0.11))
                                            .frame(width: barW, height: barH)
                                        Capsule()
                                            .fill(fillColor)
                                            .frame(width: fillW, height: barH)
                                    }
                                    Text("\(pct)%")
                                        .font(.custom("JetBrainsMono-Regular", size: fontSz))
                                        .foregroundStyle(pctColor)
                                        .frame(width: rowCount >= 2 ? 21 : 25, alignment: .trailing)
                                        .lineLimit(1)
                                    if hasAnyHint {
                                        Text(hint ?? "")
                                            .font(.custom("JetBrainsMono-Regular", size: max(7.0, fontSz - 0.5)))
                                            .foregroundStyle(Color(rgb: theme.textFaint))
                                            .frame(minWidth: rowCount >= 2 ? 30 : 36, alignment: .trailing)
                                            .lineLimit(1)
                                    }
                                }
                                .frame(height: rowH)
                            }
                        } else {
                            Text(usage.contextTokens > 0
                                 ? "\(formatCompactTokensShared(usage.contextTokens)) tok"
                                 : usageCmd)
                                .font(.custom("JetBrainsMono-Regular", size: 9.5))
                                .foregroundStyle(Color(rgb: theme.textDim))
                                .frame(height: 18)
                        }
                    }
                    .padding(.horizontal, 5.5)
                    .padding(.vertical, rowCount >= 3 ? 1.0 : 2.0)
                    .background(
                        RoundedRectangle(cornerRadius: 5.5, style: .continuous)
                            .fill(isProbingUsage
                                  ? Color(rgb: theme.accent).opacity(theme.dark ? 0.22 : 0.14)
                                  : pillBg)
                    )
                }
                .buttonStyle(.plain)
            } else {
                Color.clear.frame(width: 0, height: 0)
            }
        }
        .onAppear {
            wasWorking = isWorking
        }
        .onChange(of: isWorking) { nowWorking in
            let prev = wasWorking
            wasWorking = nowWorking
            if prev && !nowWorking && isActive && pollEnabled {
                Task {
                    try? await Task.sleep(nanoseconds: 900_000_000)
                    await pollOnce(forceDiscover: true)
                }
            }
        }
        .task(id: "\(hostId):\(blockId):\(agentKind):\(isActive):\(pollEnabled)") {
            guard isActive else { return }
            if !pollEnabled {
                // Chat mode drives polling into TerminalAgentUsageCache; do one initial seed if cache is still empty.
                if usage == nil {
                    await pollOnce()
                }
                return
            }
            await pollOnce()
            while !Task.isCancelled {
                let delayNs: UInt64 = isWorking ? 4_000_000_000 : 15_000_000_000
                try? await Task.sleep(nanoseconds: delayNs)
                if Task.isCancelled { break }
                await pollOnce()
            }
        }
    }

    @MainActor
    private func pollOnce(forceDiscover: Bool = false) async {
        guard !isRefreshing else { return }
        isRefreshing = true
        defer { isRefreshing = false }
        let cached = forceDiscover
            ? nil
            : TerminalAgentUsageCache.shared.cachedSession(
                hostId: hostId,
                blockId: blockId,
                agentKind: agentKind
            )
        let knownRev = forceDiscover
            ? nil
            : TerminalAgentUsageCache.shared.rev(hostId: hostId, blockId: blockId)
        do {
            guard let snap = try await RettyBridge.shared.fetchAgentChatSnapshotIfChanged(
                hostId: hostId,
                blockId: blockId,
                sessionId: cached?.sessionId,
                sessionPath: cached?.sessionPath,
                agentKind: agentKind,
                forceReload: false,
                knownRev: knownRev
            ) else {
                return
            }
            if !snap.sessionPath.isEmpty {
                TerminalAgentUsageCache.shared.setSession(
                    sessionId: snap.sessionId,
                    sessionPath: snap.sessionPath,
                    agentKind: snap.agent,
                    hostId: hostId,
                    blockId: blockId
                )
            } else {
                TerminalAgentUsageCache.shared.clearSession(hostId: hostId, blockId: blockId)
            }
            if let rev = snap.snapshotRev {
                TerminalAgentUsageCache.shared.setRev(rev, hostId: hostId, blockId: blockId)
            }
            if let u = snap.usage, !u.isEmpty {
                TerminalAgentUsageCache.shared.set(u, hostId: hostId, blockId: blockId)
            }
        } catch {
            TerminalAgentUsageCache.shared.clearSession(hostId: hostId, blockId: blockId)
        }
    }
}

private func iosLocalizedEffortLabel(effort: String, fallback: String, isZh: Bool) -> String {
    guard isZh else { return fallback }
    switch effort.lowercased() {
    case "none": return "关闭 (Off)"
    case "minimal": return "极低 (Minimal)"
    case "low": return "低 (Low)"
    case "medium": return "中 (Medium)"
    case "high": return "高 (High)"
    case "xhigh": return "极高 (XHigh)"
    case "max": return "最高 (Max)"
    case "ultra": return "极限 (Ultra)"
    default: return fallback
    }
}

private func iosModelMatchesActive(_ opt: AgentModelOption, activeRaw: String) -> Bool {
    let active = activeRaw.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !active.isEmpty else { return false }
    let aLow = active.lowercased()
    let idLow = opt.id.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    let lblLow = opt.label.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    if aLow == idLow || aLow == lblLow { return true }
    if opt.effortVariants.contains(where: { ($0.modelId ?? "").caseInsensitiveCompare(active) == .orderedSame }) {
        return true
    }
    let aBase = aLow.split(separator: "(").first.map { String($0).trimmingCharacters(in: .whitespaces) } ?? aLow
    if !aBase.isEmpty && aBase == lblLow { return true }
    let aShort = formatShortModelShared(active).lowercased()
    let lblShort = formatShortModelShared(opt.label).lowercased()
    let idShort = formatShortModelShared(opt.id).lowercased()
    return !aShort.isEmpty && (aShort == lblShort || aShort == idShort)
}

private struct ModelPickerSheet: View {
    let catalog: AgentModelCatalog?
    let isLoading: Bool
    let errorMessage: String?
    let activeAgentKey: String
    let activeModelRaw: String
    let activeEffortRaw: String
    let theme: ThemePalette
    let lang: AppLanguage
    let onSelect: (String?, String?, String?) -> Void
    let onRefresh: () -> Void
    let onOpenTerminalPicker: () -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var searchText: String = ""

    private var isZh: Bool { lang.resolvedCode == "zh-Hans" }

    private var filteredModels: [AgentModelOption] {
        let all = catalog?.models ?? []
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return all }
        return all.filter { opt in
            opt.label.lowercased().contains(q)
                || opt.id.lowercased().contains(q)
                || (opt.group?.lowercased().contains(q) ?? false)
                || (opt.description?.lowercased().contains(q) ?? false)
        }
    }

    private var groupedSections: [(title: String, items: [AgentModelOption])] {
        var order: [String] = []
        var map: [String: [AgentModelOption]] = [:]
        for opt in filteredModels {
            let key = opt.group ?? ""
            if map[key] == nil {
                order.append(key)
                map[key] = []
            }
            map[key]?.append(opt)
        }
        return order.map { ($0, map[$0] ?? []) }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if (catalog?.models.count ?? 0) > 8 {
                    HStack(spacing: 8) {
                        Image(systemName: "magnifyingglass")
                            .font(.system(size: 13))
                            .foregroundStyle(Color(rgb: theme.textFaint))
                        TextField(isZh ? "筛选模型…" : "Filter models…", text: $searchText)
                            .font(.system(size: 14))
                            .foregroundStyle(Color(rgb: theme.text))
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        if !searchText.isEmpty {
                            Button {
                                searchText = ""
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 14))
                                    .foregroundStyle(Color(rgb: theme.textFaint))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color(rgb: theme.paneHeaderBg))
                    )
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                }

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 6) {
                        if isLoading && filteredModels.isEmpty {
                            HStack(spacing: 10) {
                                ProgressView()
                                    .controlSize(.small)
                                Text(isZh ? "正在获取可用模型…" : "Fetching available models…")
                                    .font(.system(size: 13))
                                    .foregroundStyle(Color(rgb: theme.textDim))
                            }
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.vertical, 28)
                        } else if filteredModels.isEmpty {
                            Text(
                                errorMessage
                                    ?? (isZh ? "未发现可用模型" : "No available models found")
                            )
                            .font(.system(size: 13))
                            .foregroundStyle(Color(rgb: theme.textFaint))
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.vertical, 24)
                        } else {
                            ForEach(Array(groupedSections.enumerated()), id: \.offset) { _, section in
                                if !section.title.isEmpty {
                                    Text(section.title)
                                        .font(.system(size: 11, weight: .semibold))
                                        .foregroundStyle(Color(rgb: theme.textFaint))
                                        .padding(.horizontal, 6)
                                        .padding(.top, 8)
                                        .padding(.bottom, 2)
                                }
                                ForEach(section.items) { opt in
                                    modelRow(opt)
                                }
                            }
                        }

                        Divider()
                            .padding(.vertical, 8)

                        Button {
                            onOpenTerminalPicker()
                        } label: {
                            HStack(spacing: 8) {
                                Image(systemName: "terminal")
                                    .font(.system(size: 12))
                                Text(
                                    activeAgentKey == "opencode"
                                        ? (isZh ? "在终端中打开 /models…" : "Open /models in terminal…")
                                        : (isZh ? "在终端中打开 /model…" : "Open /model in terminal…")
                                )
                                .font(.system(size: 13))
                                Spacer()
                            }
                            .foregroundStyle(Color(rgb: theme.textFaint))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 9)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                }
            }
            .background(Color(rgb: theme.paneBg).ignoresSafeArea())
            .navigationTitle(isZh ? "切换模型" : "Switch Model")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        onRefresh()
                    } label: {
                        if isLoading {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "arrow.clockwise")
                                .font(.system(size: 13, weight: .medium))
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(isZh ? "关闭" : "Done") {
                        dismiss()
                    }
                    .font(.system(size: 14, weight: .medium))
                }
            }
        }
    }

    @ViewBuilder
    private func modelRow(_ opt: AgentModelOption) -> some View {
        let isCur = iosModelMatchesActive(opt, activeRaw: activeModelRaw)
        let defaultVariant: AgentModelEffortVariant? = {
            guard !opt.effortVariants.isEmpty else { return nil }
            if !activeEffortRaw.isEmpty,
               let match = opt.effortVariants.first(where: { $0.label.caseInsensitiveCompare(activeEffortRaw) == .orderedSame }) {
                return match
            }
            if let defEff = opt.defaultEffort,
               let match = opt.effortVariants.first(where: { $0.effort.caseInsensitiveCompare(defEff) == .orderedSame }) {
                return match
            }
            return opt.effortVariants.first
        }()

        VStack(alignment: .leading, spacing: 7) {
            Button {
                let targetId = defaultVariant?.modelId ?? opt.id
                let targetEffort = activeAgentKey == "codex" ? defaultVariant?.effort : nil
                onSelect(targetId, opt.label, targetEffort)
            } label: {
                HStack(spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(opt.label)
                            .font(.system(size: 14, weight: isCur ? .semibold : .medium))
                            .foregroundStyle(isCur ? Color(rgb: theme.accent) : Color(rgb: theme.text))
                            .lineLimit(1)
                        if let desc = opt.description, !desc.isEmpty {
                            Text(desc)
                                .font(.system(size: 11.5))
                                .foregroundStyle(Color(rgb: theme.textFaint))
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 6)
                    if isCur {
                        Image(systemName: "checkmark")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(Color(rgb: theme.accent))
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if !opt.effortVariants.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(opt.effortVariants) { ev in
                            let evActive = isCur
                                && !activeEffortRaw.isEmpty
                                && ev.label.caseInsensitiveCompare(activeEffortRaw) == .orderedSame
                            Button {
                                let mid = ev.modelId ?? opt.id
                                let eff = ev.modelId == nil ? ev.effort : nil
                                onSelect(mid, opt.label, eff)
                            } label: {
                                Text(ev.label)
                                    .font(.system(size: 11.5, weight: evActive ? .semibold : .medium))
                                    .foregroundStyle(evActive ? Color.white : Color(rgb: theme.textDim))
                                    .padding(.horizontal, 9)
                                    .padding(.vertical, 4.5)
                                    .background(
                                        Capsule(style: .continuous)
                                            .fill(
                                                evActive
                                                    ? Color(rgb: theme.accent)
                                                    : (theme.dark ? Color.white.opacity(0.09) : Color.black.opacity(0.06))
                                            )
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .fill(
                    isCur
                        ? Color(rgb: theme.accent).opacity(theme.dark ? 0.16 : 0.10)
                        : Color(rgb: theme.paneHeaderBg)
                )
        )
        .overlay(
            RoundedRectangle(cornerRadius: 11, style: .continuous)
                .stroke(
                    isCur ? Color(rgb: theme.accent).opacity(0.45) : Color(rgb: theme.borderSubtle),
                    lineWidth: 0.7
                )
        )
    }
}
