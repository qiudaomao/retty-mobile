import SwiftUI
import UIKit

/// Compact / iPhone Level 2 Screen pushed natively onto `NavigationStack`:
/// - Native transparent navigation bar with standard iOS Back button + left-edge interactive swipe back to Sessions.
/// - Mid-screen horizontal swipe smoothly pages across ALL panes of ALL tabs (`orderedPanes`) in the session.
/// - Compact visual layout-map indicator bar at the bottom (tracks screen bottom or rides directly above the keyboard).
struct PhonePanePagerView: View {
    @ObservedObject var vm: RettyViewModel
    let hostId: String
    let sessionId: String

    @State private var currentBlockId: String = ""
    @State private var keyboardBottomInset: CGFloat = 0
    @State private var lastSystemKeyboardMinY: CGFloat? = nil
    @State private var lastActivePaneWasChat: Bool? = nil
    @State private var draftsByPane: [String: String] = [:]
    @State private var inputFocusTick: Int = 0

    private var host: HostState? {
        vm.workspace.hosts.first { $0.id == hostId } ?? vm.activeHost
    }

    private var session: SessionState? {
        host?.sessions.first { $0.sessionId == sessionId } ?? vm.activeSession
    }

    private var panes: [OrderedPaneRef] {
        session?.orderedPanes ?? []
    }

    var body: some View {
        let theme = vm.theme
        let lang = vm.appLanguage
        let currentIndex = panes.firstIndex { $0.blockId == currentBlockId } ?? 0
        let currentPane = panes.indices.contains(currentIndex) ? panes[currentIndex] : panes.first
        let blockMeta = currentPane.flatMap { host?.blocks[$0.blockId] }
        let currentPaneChatActive = currentPane.map {
            vm.isAgentChatActive(hostId: $0.hostId, blockId: $0.blockId)
        } ?? false
        let activePaneModeKey = currentPane.map {
            "\($0.hostId):\($0.blockId):\(currentPaneChatActive ? "chat" : "term")"
        } ?? ""

        VStack(spacing: 0) {
            // Optional inline scrollback search bar
            if vm.searchOpen {
                HStack(spacing: 8) {
                    HStack(spacing: 6) {
                        RettyIcons.search(color: Color(rgb: theme.textFaint), size: 15)
                        TextField(L10n.tr("pane.find_placeholder", lang: lang), text: Binding(
                            get: { vm.searchQuery },
                            set: { vm.updateSearchQuery($0) }
                        ))
                        .font(.system(size: 15))
                        .foregroundStyle(Color(rgb: theme.text))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .rettyGlassCapsule()

                    Button { vm.stepSearch(next: false) } label: {
                        RettyIcons.arrowUp(color: Color(rgb: theme.text), size: 16)
                            .frame(width: 34, height: 34)
                    }
                    .buttonStyle(.plain)
                    .rettyGlassCircle()

                    Button { vm.stepSearch(next: true) } label: {
                        RettyIcons.arrowDown(color: Color(rgb: theme.text), size: 16)
                            .frame(width: 34, height: 34)
                    }
                    .buttonStyle(.plain)
                    .rettyGlassCircle()

                    Button {
                        vm.searchOpen = false
                        vm.updateSearchQuery("")
                    } label: {
                        RettyIcons.close(color: Color(rgb: theme.textDim), size: 14)
                            .frame(width: 34, height: 34)
                    }
                    .buttonStyle(.plain)
                    .rettyGlassCircle()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
            }

            // Swipeable Pane Pager across all panes of all tabs
            ZStack {
                Color(rgb: theme.paneBg)

                if panes.isEmpty {
                    VStack(spacing: 12) {
                        Text(host?.status == "online"
                            ? L10n.tr("pane.empty_in_session", lang: lang)
                            : L10n.fmt("pane.connecting_host", lang: lang, host?.label ?? L10n.tr("host_form.host", lang: lang)))
                            .font(.system(size: 15))
                            .foregroundStyle(Color(rgb: theme.textDim))
                        if let host, let session, host.status == "online" {
                            Button {
                                vm.newTab(hostId: host.id, sessionId: session.sessionId, anchorBlockId: nil)
                            } label: {
                                HStack(spacing: 6) {
                                    RettyIcons.plus(color: .white, size: 15)
                                    Text(L10n.tr("cmd.new_tab", lang: lang))
                                        .font(.system(size: 15, weight: .semibold))
                                        .foregroundStyle(.white)
                                }
                                .padding(.horizontal, 18)
                                .padding(.vertical, 10)
                                .background(Capsule().fill(Color(rgb: theme.accent)))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                } else {
                    GeometryReader { pagerGeo in
                        TabView(selection: $currentBlockId) {
                            ForEach(panes) { pane in
                                let paneChatActive = vm.isAgentChatActive(
                                    hostId: pane.hostId,
                                    blockId: pane.blockId
                                )
                                Group {
                                    if paneChatActive {
                                        AgentChatView(
                                            vm: vm,
                                            pane: pane,
                                            blockMeta: host?.blocks[pane.blockId],
                                            theme: theme,
                                            lang: lang,
                                            isActive: pane.blockId == currentBlockId,
                                            onSwitchToTerminal: {
                                                withAnimation(.easeInOut(duration: 0.18)) {
                                                    vm.setAgentChatActive(false, hostId: pane.hostId, blockId: pane.blockId)
                                                }
                                            },
                                            onOpenImagePath: { path in
                                                vm.openTerminalLink(
                                                    hostId: pane.hostId,
                                                    blockId: pane.blockId,
                                                    link: DetectedTerminalLink(
                                                        kind: .imagePath,
                                                        target: path,
                                                        startCol: 0,
                                                        endCol: 0
                                                    )
                                                )
                                            },
                                            onToast: { msg in
                                                vm.showToast(msg)
                                            }
                                        )
                                        .id("chat:\(pane.hostId):\(pane.blockId)")
                                    } else {
                                        let paneMeta = host?.blocks[pane.blockId]
                                        VStack(spacing: 0) {
                                            LiveTerminalView(
                                                pane: pane,
                                                isActive: pane.blockId == currentBlockId,
                                                peerOwner: paneMeta?.peerOwner,
                                                theme: theme,
                                                lang: lang,
                                                fitWidth: vm.fitWidthOnPhone,
                                                smoothScrolling: vm.smoothScrolling,
                                                copyOnSelect: vm.copyOnSelect,
                                                selectionActive: vm.selectionActive,
                                                keyboardVisible: keyboardBottomInset > 0,
                                                fontSizePt: vm.workspace.fontSize,
                                                ctrlArmed: vm.ctrlArmed,
                                                altArmed: vm.altArmed,
                                                inputFieldEnabled: vm.terminalInputField,
                                                onConsumeStickyMods: {
                                                    vm.ctrlArmed = false
                                                    vm.altArmed = false
                                                },
                                                onSelectionModeChanged: { vm.selectionActive = $0 },
                                                onTextCopied: { _ in
                                                    vm.showToast(L10n.tr("pane.copied", lang: lang))
                                                },
                                                onToastMessage: { msg in
                                                    vm.showToast(msg)
                                                },
                                                onFontSizeChanged: { vm.setFontSize($0) },
                                                onFocusRequested: nil,
                                                onInterceptImeRequest: vm.terminalInputField ? {
                                                    inputFocusTick += 1
                                                } : nil,
                                                onToggleCtrl: { vm.ctrlArmed.toggle() },
                                                onToggleAlt: { vm.altArmed.toggle() },
                                                onToggleInputField: {
                                                    let next = !vm.terminalInputField
                                                    vm.terminalInputField = next
                                                    if next {
                                                        inputFocusTick += 1
                                                    } else {
                                                        NotificationCenter.default.post(
                                                            name: .rettyTerminalFocusDirectSurface,
                                                            object: "\(pane.hostId):\(pane.blockId)"
                                                        )
                                                    }
                                                },
                                                onClearTerminal: {
                                                    vm.clearPane(hostId: pane.hostId, sessionId: pane.sessionId, blockId: pane.blockId)
                                                },
                                                onOpenTerminalLink: { link in
                                                    vm.openTerminalLink(hostId: pane.hostId, blockId: pane.blockId, link: link)
                                                },
                                                onOpenKittyImage: { image, title in
                                                    vm.openKittyImage(image, title: title)
                                                }
                                            )
                                            .frame(maxWidth: .infinity, maxHeight: .infinity)

                                            if let agentKind = paneMeta?.agentChatKind {
                                                TerminalAgentUsageBar(
                                                    hostId: pane.hostId,
                                                    sessionId: pane.sessionId,
                                                    blockId: pane.blockId,
                                                    agentKind: agentKind,
                                                    isWorking: pane.statusState == "working" || paneMeta?.statusState == "working",
                                                    isActive: pane.blockId == (currentPane?.blockId ?? currentBlockId),
                                                    theme: theme
                                                )
                                            }
                                        }
                                    }
                                }
                                .frame(width: pagerGeo.size.width, height: pagerGeo.size.height)
                                .clipped()
                                .tag(pane.blockId)
                            }
                        }
                        .tabViewStyle(.page(indexDisplayMode: .never))
                        .frame(width: pagerGeo.size.width, height: pagerGeo.size.height)
                        .clipped()
                        .background(
                            EdgeSwipeBackCoordinator(
                                allowContentSwipeBack: currentIndex == 0
                                    && !vm.selectionActive
                                    && vm.fitWidthOnPhone
                            )
                        )
                    }
                }

                // Floating Selection Action Pill (overlaid so entering/leaving selection NEVER resizes the terminal or snaps scrollback to bottom!)
                if vm.selectionActive, let pane = currentPane {
                    VStack {
                        Spacer()
                        HStack(spacing: 8) {
                            Button {
                                if let txt = RettyBridge.shared.selectionText(hostId: pane.hostId, blockId: pane.blockId), !txt.isEmpty {
                                    UIPasteboard.general.string = txt
                                    vm.showToast(L10n.tr("pane.copied", lang: lang))
                                }
                                RettyBridge.shared.selectionClear(hostId: pane.hostId, blockId: pane.blockId)
                                vm.selectionActive = false
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "doc.on.doc")
                                        .font(.system(size: 13, weight: .semibold))
                                    Text(L10n.tr("pane.copy_selection", lang: lang))
                                        .font(.system(size: 13.5, weight: .semibold))
                                }
                                .foregroundStyle(.white)
                                .padding(.horizontal, 16)
                                .padding(.vertical, 9)
                                .background(Capsule().fill(Color(rgb: theme.accent)))
                            }
                            .buttonStyle(.plain)

                            Button {
                                RettyBridge.shared.selectionClear(hostId: pane.hostId, blockId: pane.blockId)
                                vm.selectionActive = false
                            } label: {
                                RettyIcons.close(color: Color(rgb: theme.text), size: 13)
                                    .frame(width: 36, height: 36)
                                    .contentShape(Circle())
                            }
                            .buttonStyle(.plain)
                            .rettyGlassCircle()
                        }
                        .shadow(color: .black.opacity(0.24), radius: 10, y: 4)
                        .padding(.bottom, 12)
                    }
                    .transition(.opacity.combined(with: .move(edge: .bottom)))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .clipped()

            // Optional bottom terminal input field (buffered compose before committing to terminal)
            if let cp = currentPane,
               vm.terminalInputField,
               !vm.isAgentChatActive(hostId: cp.hostId, blockId: cp.blockId) {
                let pKey = "\(cp.hostId):\(cp.blockId)"
                TerminalInputFieldBar(
                    pane: cp,
                    text: Binding(
                        get: { draftsByPane[pKey] ?? "" },
                        set: { draftsByPane[pKey] = $0 }
                    ),
                    theme: theme,
                    lang: lang,
                    ctrlArmed: vm.ctrlArmed,
                    altArmed: vm.altArmed,
                    focusRequestTick: inputFocusTick,
                    onConsumeFocusRequest: { inputFocusTick = 0 },
                    onToggleCtrl: { vm.ctrlArmed.toggle() },
                    onToggleAlt: { vm.altArmed.toggle() },
                    onConsumeStickyMods: {
                        vm.ctrlArmed = false
                        vm.altArmed = false
                    },
                    onClearTerminal: {
                        vm.clearPane(hostId: cp.hostId, sessionId: cp.sessionId, blockId: cp.blockId)
                    },
                    onCollapse: { wasFocused in
                        vm.terminalInputField = false
                        if wasFocused {
                            NotificationCenter.default.post(
                                name: .rettyTerminalFocusDirectSurface,
                                object: pKey
                            )
                        }
                    }
                )
            }

            // Visual Tab/Pane Mini-Layout Indicator Strip (always rides flush above keyboard or at screen bottom)
            if let host, let session, !session.windows.isEmpty {
                SessionLayoutIndicatorBar(
                    host: host,
                    session: session,
                    activeWindowId: currentPane?.windowId ?? session.activeWindowId,
                    activeBlockId: currentBlockId,
                    theme: theme,
                    onSelectPane: { winId, blockId in
                        withAnimation(.easeOut(duration: 0.2)) {
                            currentBlockId = blockId
                        }
                        vm.focusPane(hostId: host.id, sessionId: session.sessionId, windowId: winId, blockId: blockId)
                    },
                    onMoveWindow: { winId, beforeWinId in
                        vm.moveWindow(hostId: host.id, sessionId: session.sessionId, windowId: winId, beforeWindowId: beforeWinId)
                    }
                )
                .zIndex(2)
            }
        }
        .padding(.bottom, keyboardBottomInset)
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .background(Color(rgb: theme.paneBg).ignoresSafeArea())
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { note in
            updateKeyboardInset(from: note)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidChangeFrameNotification)) { note in
            updateKeyboardInset(from: note)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidShowNotification)) { note in
            updateKeyboardInset(from: note)
        }
        .onReceive(NotificationCenter.default.publisher(for: .rettyKeyboardAccessoryFrameChanged)) { _ in
            reconcileAccessoryInset()
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { note in
            lastSystemKeyboardMinY = nil
            let dur = (note.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? Double) ?? 0.22
            withAnimation(.easeOut(duration: dur)) {
                keyboardBottomInset = 0
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidHideNotification)) { _ in
            lastSystemKeyboardMinY = nil
            if keyboardBottomInset != 0 {
                keyboardBottomInset = 0
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar {
            // Centered tappable [Process Icon + Comet/Breathing halo + superscript status dot] [Title / Subtitle]
            if #available(iOS 27.1, *) {
                if vm.isWideScreen && vm.tabletPhoneMode {
                    ToolbarItem(placement: .topBarLeading) {
                        Button {
                            vm.sessionSwitcherOpen.toggle()
                        } label: {
                            Image(systemName: "sidebar.left")
                                .foregroundStyle(vm.sessionSwitcherOpen ? Color(rgb: theme.accent) : Color(rgb: theme.text))
                        }
                        .accessibilityLabel(L10n.tr("switcher.title", lang: lang))
                        .popover(isPresented: $vm.sessionSwitcherOpen, arrowEdge: .top) {
                            TabletSessionSwitcherPopover(vm: vm, enterCompactPane: true)
                                .frame(
                                    idealWidth: vm.isWideScreen ? 380 : nil,
                                    minHeight: vm.isWideScreen ? 460 : nil,
                                    idealHeight: vm.isWideScreen ? 520 : nil
                                )
                                .frame(width: vm.isWideScreen ? 380 : nil, height: vm.isWideScreen ? 520 : nil)
                        }
                    }
                    .axisBehavior(.horizontalOnly)
                }

                ToolbarItem(placement: .principal) {
                    paneHeaderPrincipal(
                        currentPane: currentPane,
                        blockMeta: blockMeta,
                        theme: theme,
                        lang: lang
                    )
                }
                .axisBehavior(.horizontalOnly)

                ToolbarItemGroup(placement: .topBarTrailing) {
                    if let cp = currentPane {
                        let chatOn = vm.isAgentChatActive(hostId: cp.hostId, blockId: cp.blockId)
                        let hasAgent = blockMeta?.agentChatKind != nil
                        if hasAgent || chatOn {
                            Button {
                                withAnimation(.easeInOut(duration: 0.18)) {
                                    vm.toggleAgentChat(hostId: cp.hostId, blockId: cp.blockId)
                                }
                            } label: {
                                Image(systemName: chatOn ? "terminal" : "bubble.left.and.text.bubble.right")
                                    .foregroundStyle(Color(rgb: theme.accent))
                            }
                            .accessibilityLabel(L10n.tr(chatOn ? "chat.switch_terminal" : "chat.switch_chat", lang: lang))
                        }
                    }

                    if vm.isWideScreen && vm.tabletPhoneMode {
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                vm.setTabletPhoneMode(false)
                            }
                        } label: {
                            Image(systemName: "ipad.landscape")
                                .foregroundStyle(Color(rgb: theme.accent))
                        }
                        .accessibilityLabel(L10n.tr("layout.tablet_mode", lang: lang))
                    }

                    Button {
                        vm.searchOpen.toggle()
                        if !vm.searchOpen { vm.updateSearchQuery("") }
                    } label: {
                        Image(systemName: "magnifyingglass")
                            .foregroundStyle(vm.searchOpen ? Color(rgb: theme.accent) : Color(rgb: theme.text))
                    }
                    .accessibilityLabel(L10n.tr("common.search", lang: lang))
                }
                .axisBehavior(.verticalPreferred)
            } else {
                if vm.isWideScreen && vm.tabletPhoneMode {
                    ToolbarItem(placement: .topBarLeading) {
                        Button {
                            vm.sessionSwitcherOpen.toggle()
                        } label: {
                            Image(systemName: "sidebar.left")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(vm.sessionSwitcherOpen ? Color(rgb: theme.accent) : Color(rgb: theme.text))
                        }
                        .accessibilityLabel(L10n.tr("switcher.title", lang: lang))
                        .popover(isPresented: $vm.sessionSwitcherOpen, arrowEdge: .top) {
                            TabletSessionSwitcherPopover(vm: vm, enterCompactPane: true)
                                .frame(
                                    idealWidth: vm.isWideScreen ? 380 : nil,
                                    minHeight: vm.isWideScreen ? 460 : nil,
                                    idealHeight: vm.isWideScreen ? 520 : nil
                                )
                                .frame(width: vm.isWideScreen ? 380 : nil, height: vm.isWideScreen ? 520 : nil)
                        }
                    }
                }

                ToolbarItem(placement: .principal) {
                    paneHeaderPrincipal(
                        currentPane: currentPane,
                        blockMeta: blockMeta,
                        theme: theme,
                        lang: lang
                    )
                }

                ToolbarItemGroup(placement: .topBarTrailing) {
                    if let cp = currentPane {
                        let chatOn = vm.isAgentChatActive(hostId: cp.hostId, blockId: cp.blockId)
                        let hasAgent = blockMeta?.agentChatKind != nil
                        if hasAgent || chatOn {
                            Button {
                                withAnimation(.easeInOut(duration: 0.18)) {
                                    vm.toggleAgentChat(hostId: cp.hostId, blockId: cp.blockId)
                                }
                            } label: {
                                Image(systemName: chatOn ? "terminal" : "bubble.left.and.text.bubble.right")
                                    .font(.system(size: 15, weight: .medium))
                                    .foregroundStyle(Color(rgb: theme.accent))
                            }
                            .accessibilityLabel(L10n.tr(chatOn ? "chat.switch_terminal" : "chat.switch_chat", lang: lang))
                        }
                    }

                    if vm.isWideScreen && vm.tabletPhoneMode {
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                vm.setTabletPhoneMode(false)
                            }
                        } label: {
                            Image(systemName: "ipad.landscape")
                                .font(.system(size: 15, weight: .medium))
                                .foregroundStyle(Color(rgb: theme.accent))
                        }
                        .accessibilityLabel(L10n.tr("layout.tablet_mode", lang: lang))
                    }

                    Button {
                        vm.searchOpen.toggle()
                        if !vm.searchOpen { vm.updateSearchQuery("") }
                    } label: {
                        RettyIcons.search(
                            color: vm.searchOpen ? Color(rgb: theme.accent) : Color(rgb: theme.text),
                            size: 17
                        )
                    }
                }
            }
        }
        .onAppear {
            if let focused = vm.focusedBlockId, panes.contains(where: { $0.blockId == focused }) {
                currentBlockId = focused
            } else if let first = panes.first {
                currentBlockId = first.blockId
            }
            if let initialPane = panes.first(where: { $0.blockId == currentBlockId }) ?? panes.first {
                lastActivePaneWasChat = vm.isAgentChatActive(hostId: initialPane.hostId, blockId: initialPane.blockId)
            }
        }
        .onDisappear {
            vm.searchOpen = false
            vm.sessionSwitcherOpen = false
        }
        .onChange(of: panes.map(\.blockId)) { ids in
            if !ids.contains(currentBlockId) {
                if let focused = vm.focusedBlockId, ids.contains(focused) {
                    currentBlockId = focused
                } else if let first = ids.first {
                    currentBlockId = first
                }
            }
        }
        .onChange(of: vm.focusedBlockId) { newFocused in
            if let newFocused, newFocused != currentBlockId, panes.contains(where: { $0.blockId == newFocused }) {
                withAnimation(.easeOut(duration: 0.2)) {
                    currentBlockId = newFocused
                }
            }
        }
        .onChange(of: currentBlockId) { newId in
            guard let idx = panes.firstIndex(where: { $0.blockId == newId }) else { return }
            let pane = panes[idx]
            if pane.blockId != vm.focusedBlockId {
                vm.focusPane(hostId: pane.hostId, sessionId: pane.sessionId, windowId: pane.windowId, blockId: pane.blockId)
            }
            // Pre-warm neighbor panes for zero-latency horizontal swipe
            for delta in -1...1 {
                let adjIdx = idx + delta
                if panes.indices.contains(adjIdx) {
                    let adj = panes[adjIdx]
                    RettyBridge.shared.ensureTerminal(hostId: adj.hostId, sessionId: adj.sessionId, blockId: adj.blockId)
                }
            }
        }
        .onChange(of: activePaneModeKey) { newKey in
            guard !currentBlockId.isEmpty, !newKey.isEmpty else { return }
            let nowChat = currentPaneChatActive
            if let prevWasChat = lastActivePaneWasChat {
                inputFocusTick = 0
                if prevWasChat != nowChat || nowChat {
                    dismissActiveKeyboard()
                }
            }
            lastActivePaneWasChat = nowChat
        }
    }

    private func dismissActiveKeyboard() {
        RettyTerminalUIView.resignActiveKeyboardOwner()
        UIApplication.shared.sendAction(
            #selector(UIResponder.resignFirstResponder),
            to: nil,
            from: nil,
            for: nil
        )
    }

    @ViewBuilder
    private func paneHeaderPrincipal(
        currentPane: OrderedPaneRef?,
        blockMeta: BlockMetaState?,
        theme: ThemePalette,
        lang: AppLanguage
    ) -> some View {
        let glyph = blockMeta?.glyph ?? "terminal"
        let isWorking = currentPane?.statusState == "working"
        let showGlow = isWorking && vm.workingIconEffect != .off
        let badge: Color? = {
            if showGlow && currentPane?.unseen != true { return nil }
            return statusBadgeColor(state: currentPane?.statusState, unseen: currentPane?.unseen == true, theme: theme)
        }()
        let glowAccent = programAccentColor(glyph: glyph, dark: theme.dark, fallback: theme.working)

        HStack(spacing: 8) {
            ZStack {
                if showGlow {
                    WorkingIconGlowView(
                        effect: vm.workingIconEffect,
                        colorRgb: glowAccent,
                        isDark: theme.dark,
                        size: 28
                    )
                }
                ProgramGlyphCard(
                    glyph: glyph,
                    theme: theme,
                    size: 22,
                    statusColor: badge,
                    ringColor: Color(rgb: theme.paneBg)
                )
            }
            .frame(width: 28, height: 28)

            VStack(alignment: .leading, spacing: 1) {
                Text(currentPane.map { "\($0.windowTitle) · \($0.paneTitle)" } ?? (session?.label ?? L10n.tr("common.terminal", lang: lang)))
                    .font(.system(size: 13.5, weight: .semibold))
                    .foregroundStyle(Color(rgb: theme.text))
                    .lineLimit(1)
                let sub: String = {
                    if let br = blockMeta?.gitBranch, !br.isEmpty {
                        return "\(br) · \(currentPane?.pwd ?? "")"
                    }
                    return currentPane?.pwd ?? host?.label ?? ""
                }()
                if !sub.isEmpty {
                    Text(sub)
                        .font(.system(size: 10.5))
                        .foregroundStyle(Color(rgb: theme.textDim))
                        .lineLimit(1)
                }
            }
        }
        .frame(maxWidth: vm.isWideScreen ? 640 : 240)
        .contentShape(Rectangle())
        .onTapGesture {
            vm.sessionPanesSheetOpen = true
        }
    }

    private func updateKeyboardInset(from note: Notification) {
        guard let endFrame = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
        let dur = (note.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? Double) ?? 0.22
        let keyWindow = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first { $0.isKeyWindow }
        let winH = keyWindow?.bounds.height ?? UIScreen.main.bounds.height
        let safeBottom = keyWindow?.safeAreaInsets.bottom ?? 0
        let rawEndMinY: CGFloat = {
            if let win = keyWindow {
                return win.convert(endFrame, from: nil).minY
            }
            return endFrame.minY
        }()
        lastSystemKeyboardMinY = rawEndMinY < winH - 1 ? rawEndMinY : nil
        var localEndMinY = rawEndMinY
        if let win = keyWindow, localEndMinY < winH - 1 {
            localEndMinY = RettyTerminalUIView.effectiveKeyboardTopInWindow(win, fallbackMinY: localEndMinY)
        }
        // VStack ignores keyboard safe area (keeping only home-indicator safeBottom), so pad
        // by the exact distance from (winH - safeBottom) up to localEndMinY (top of accessory bar).
        let overlap = max(0, (winH - safeBottom) - localEndMinY)
        guard abs(overlap - keyboardBottomInset) > 0.5 else { return }
        withAnimation(.easeOut(duration: max(dur, 0.05))) {
            keyboardBottomInset = overlap
        }
    }

    private func reconcileAccessoryInset() {
        if RettyAccessoryInputView.active == nil && RettyTerminalUIView.hasActiveKeyboardOwner {
            return
        }
        guard let win = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .flatMap(\.windows)
            .first(where: { $0.isKeyWindow })
        else { return }
        let winH = win.bounds.height
        let safeBottom = win.safeAreaInsets.bottom
        let fallback = lastSystemKeyboardMinY ?? winH
        let topY = RettyTerminalUIView.effectiveKeyboardTopInWindow(win, fallbackMinY: fallback)
        let needed: CGFloat = topY < winH - 1 ? max(0, (winH - safeBottom) - topY) : 0
        if abs(needed - keyboardBottomInset) > 0.5 {
            withAnimation(.easeOut(duration: 0.12)) {
                keyboardBottomInset = needed
            }
        }
    }
}

private struct PhoneThumbFrameKey: PreferenceKey {
    static var defaultValue: [String: CGRect] = [:]
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, rhs in rhs })
    }
}

// MARK: - Bottom Visual Tab & Split-Layout Indicator Strip
/// Draws a miniature wireframe of each tab's actual split-pane layout (`[ ]  [][]  [ ]`),
/// highlighting the currently active small pane as the user swipes, supporting tap-to-jump
/// and touch-and-hold drag left/right to reorder tabs.
private struct SessionLayoutIndicatorBar: View {
    let host: HostState
    let session: SessionState
    let activeWindowId: String?
    let activeBlockId: String
    let theme: ThemePalette
    let onSelectPane: (String, String) -> Void
    let onMoveWindow: (String, String?) -> Void

    @State private var thumbFrames: [String: CGRect] = [:]
    @State private var draggingWindowId: String? = nil
    @State private var insertBeforeId: String? = nil
    @State private var insertChanged: Bool = false

    private func recomputeInsert(dragId: String, x: CGFloat) {
        let ordered = session.windows.map(\.windowId)
        let visible = ordered.compactMap { id -> (String, CGRect)? in
            guard let r = thumbFrames[id] else { return nil }
            return (id, r)
        }
        guard !visible.isEmpty else { return }
        var before: String? = nil
        for (id, r) in visible {
            if x < r.midX {
                before = id
                break
            }
        }
        let curIdx = ordered.firstIndex(of: dragId) ?? -1
        let changed: Bool = {
            if curIdx < 0 { return false }
            if before == dragId { return false }
            if before == nil { return curIdx != ordered.count - 1 }
            if curIdx + 1 < ordered.count && ordered[curIdx + 1] == before { return false }
            return true
        }()
        insertBeforeId = before
        insertChanged = changed
    }

    var body: some View {
        GeometryReader { geo in
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(session.windows) { win in
                            if draggingWindowId != nil && insertChanged && insertBeforeId == win.windowId {
                                Capsule()
                                    .fill(Color(rgb: theme.accent))
                                    .frame(width: 2.5, height: 22)
                            }
                            let isWinActive = win.windowId == activeWindowId
                            MiniWindowLayoutTile(
                                host: host,
                                window: win,
                                session: session,
                                isActiveWindow: isWinActive,
                                activeBlockId: activeBlockId,
                                theme: theme,
                                onSelectBlock: { blockId in
                                    onSelectPane(win.windowId, blockId)
                                }
                            )
                            .opacity(draggingWindowId == win.windowId ? 0.4 : 1.0)
                            .background(
                                GeometryReader { tGeo in
                                    Color.clear.preference(
                                        key: PhoneThumbFrameKey.self,
                                        value: [win.windowId: tGeo.frame(in: .named("PhoneIndicatorStrip"))]
                                    )
                                }
                            )
                            .simultaneousGesture(
                                LongPressGesture(minimumDuration: 0.25)
                                    .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .named("PhoneIndicatorStrip")))
                                    .onChanged { value in
                                        guard session.windows.count > 1 else { return }
                                        switch value {
                                        case .second(true, let drag):
                                            if draggingWindowId == nil {
                                                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                                                draggingWindowId = win.windowId
                                            }
                                            if let loc = drag?.location {
                                                recomputeInsert(dragId: win.windowId, x: loc.x)
                                            }
                                        default:
                                            break
                                        }
                                    }
                                    .onEnded { _ in
                                        let activeId = draggingWindowId
                                        let before = insertBeforeId
                                        let changed = insertChanged
                                        draggingWindowId = nil
                                        insertBeforeId = nil
                                        insertChanged = false
                                        if let activeId, changed {
                                            onMoveWindow(activeId, before)
                                        }
                                    }
                            )
                            .id(win.windowId)
                        }
                        if draggingWindowId != nil && insertChanged && insertBeforeId == nil {
                            Capsule()
                                .fill(Color(rgb: theme.accent))
                                .frame(width: 2.5, height: 22)
                        }
                    }
                    .padding(.horizontal, 14)
                    .frame(minWidth: geo.size.width, minHeight: geo.size.height)
                }
                .onChange(of: activeWindowId) { newWin in
                    if let newWin {
                        withAnimation(.easeOut(duration: 0.2)) {
                            proxy.scrollTo(newWin, anchor: .center)
                        }
                    }
                }
            }
        }
        .coordinateSpace(name: "PhoneIndicatorStrip")
        .onPreferenceChange(PhoneThumbFrameKey.self) { thumbFrames = $0 }
        .frame(height: 36)
        .background(
            Color(rgb: theme.paneBg)
                .overlay(alignment: .top) {
                    Rectangle()
                        .fill(Color(rgb: theme.borderSubtle, alpha: 0.7))
                        .frame(height: 0.5)
                }
        )
    }
}

private struct MiniWindowLayoutTile: View {
    let host: HostState
    let window: WindowViewState
    let session: SessionState
    let isActiveWindow: Bool
    let activeBlockId: String
    let theme: ThemePalette
    let onSelectBlock: (String) -> Void

    var body: some View {
        let tiledLayer = window.layers.first { $0.kind != "floating" }
        let floatingLayers = window.layers.filter { $0.kind == "floating" }
        let fallbackBlock = tiledLayer?.blocks.first?.blockId
            ?? session.orderedPanes.first { $0.windowId == window.windowId }?.blockId

        ZStack {
            if let layout = tiledLayer?.layout {
                MiniLayoutNodeView(
                    host: host,
                    node: layout,
                    isActiveWindow: isActiveWindow,
                    activeBlockId: activeBlockId,
                    theme: theme,
                    onSelectBlock: onSelectBlock
                )
            } else if let bid = fallbackBlock {
                let meta = host.blocks[bid]
                let statusDot = statusBadgeColor(state: meta?.statusState, unseen: meta?.unseen == true, theme: theme)
                let runningAgent = isAgentGlyph(meta?.glyph ?? "")
                MiniPaneRect(
                    blockId: bid,
                    isActivePane: bid == activeBlockId,
                    isActiveWindow: isActiveWindow,
                    isAgent: runningAgent,
                    statusDotColor: statusDot,
                    theme: theme,
                    onTap: { onSelectBlock(bid) }
                )
            }

            // Miniature floating pane badge overlaid if this tab has floating panes
            if let fl = floatingLayers.first, let fbid = fl.blocks.first?.blockId {
                let fActive = fbid == activeBlockId
                let fMeta = host.blocks[fbid]
                let fDot = statusBadgeColor(state: fMeta?.statusState, unseen: fMeta?.unseen == true, theme: theme)
                let fAgent = isAgentGlyph(fMeta?.glyph ?? "")
                let fBase = fAgent ? Color(rgb: 0x9B6BFF) : Color(rgb: theme.accent)
                ZStack(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: 2, style: .continuous)
                        .fill(fActive ? fBase : (fAgent ? fBase.opacity(0.28) : Color(rgb: theme.paneBg)))
                        .overlay(
                            RoundedRectangle(cornerRadius: 2, style: .continuous)
                                .stroke(
                                    fActive ? fBase : (fAgent ? fBase.opacity(0.85) : Color(rgb: theme.textDim, alpha: 0.8)),
                                    lineWidth: 0.85
                                )
                        )
                    if let fDot {
                        Circle()
                            .fill(fDot)
                            .overlay(Circle().stroke(Color(rgb: theme.paneBg), lineWidth: 0.6))
                            .frame(width: 3.5, height: 3.5)
                            .padding(1.2)
                    }
                }
                .frame(width: 14, height: 9)
                .shadow(color: .black.opacity(0.25), radius: 1.5, x: 0, y: 0.5)
                .offset(x: 4, y: 2)
                .onTapGesture { onSelectBlock(fbid) }
            }
        }
        .frame(width: 34, height: 22)
        .padding(3)
        .background(
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(isActiveWindow ? Color(rgb: theme.sidebarHover, alpha: 0.85) : Color.clear)
                .overlay(
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .stroke(
                            isActiveWindow ? Color(rgb: theme.accent, alpha: 0.45) : Color(rgb: theme.borderSubtle, alpha: 0.6),
                            lineWidth: isActiveWindow ? 1 : 0.5
                        )
                )
        )
        .animation(.easeOut(duration: 0.16), value: activeBlockId)
    }
}

private struct MiniLayoutNodeView: View {
    let host: HostState
    let node: LayoutNodeState
    let isActiveWindow: Bool
    let activeBlockId: String
    let theme: ThemePalette
    let onSelectBlock: (String) -> Void

    var body: some View {
        if let split = node.split {
            let isHorizontal = split.direction == "horizontal"
            let ratio = min(max(split.ratio, 0.2), 0.8)
            let gap: CGFloat = 1.5

            GeometryReader { geo in
                if isHorizontal {
                    let avail = max(geo.size.width - gap, 2)
                    HStack(spacing: gap) {
                        MiniLayoutNodeView(
                            host: host,
                            node: split.before,
                            isActiveWindow: isActiveWindow,
                            activeBlockId: activeBlockId,
                            theme: theme,
                            onSelectBlock: onSelectBlock
                        )
                        .frame(width: avail * ratio)

                        MiniLayoutNodeView(
                            host: host,
                            node: split.after,
                            isActiveWindow: isActiveWindow,
                            activeBlockId: activeBlockId,
                            theme: theme,
                            onSelectBlock: onSelectBlock
                        )
                        .frame(width: avail * (1 - ratio))
                    }
                } else {
                    let avail = max(geo.size.height - gap, 2)
                    VStack(spacing: gap) {
                        MiniLayoutNodeView(
                            host: host,
                            node: split.before,
                            isActiveWindow: isActiveWindow,
                            activeBlockId: activeBlockId,
                            theme: theme,
                            onSelectBlock: onSelectBlock
                        )
                        .frame(height: avail * ratio)

                        MiniLayoutNodeView(
                            host: host,
                            node: split.after,
                            isActiveWindow: isActiveWindow,
                            activeBlockId: activeBlockId,
                            theme: theme,
                            onSelectBlock: onSelectBlock
                        )
                        .frame(height: avail * (1 - ratio))
                    }
                }
            }
        } else if let bid = node.blockId {
            let meta = host.blocks[bid]
            let statusDot = statusBadgeColor(state: meta?.statusState, unseen: meta?.unseen == true, theme: theme)
            let runningAgent = isAgentGlyph(meta?.glyph ?? "")
            MiniPaneRect(
                blockId: bid,
                isActivePane: bid == activeBlockId,
                isActiveWindow: isActiveWindow,
                isAgent: runningAgent,
                statusDotColor: statusDot,
                theme: theme,
                onTap: { onSelectBlock(bid) }
            )
        }
    }
}

private struct MiniPaneRect: View {
    let blockId: String
    let isActivePane: Bool
    let isActiveWindow: Bool
    let isAgent: Bool
    let statusDotColor: Color?
    let theme: ThemePalette
    let onTap: () -> Void

    private var agentViolet: Color {
        theme.dark ? Color(rgb: 0x9B6BFF) : Color(rgb: 0x7C3AED)
    }

    var body: some View {
        let fillColor: Color = {
            if isActivePane {
                return isAgent ? agentViolet : Color(rgb: theme.accent)
            } else if isAgent {
                return agentViolet.opacity(isActiveWindow ? 0.34 : 0.22)
            } else if isActiveWindow {
                return Color(rgb: theme.textDim, alpha: 0.22)
            } else {
                return Color(rgb: theme.textFaint, alpha: 0.14)
            }
        }()
        let strokeColor: Color = {
            if isActivePane {
                return isAgent ? agentViolet : Color(rgb: theme.accent)
            } else if isAgent {
                return agentViolet.opacity(isActiveWindow ? 0.85 : 0.62)
            } else if isActiveWindow {
                return Color(rgb: theme.textDim, alpha: 0.55)
            } else {
                return Color(rgb: theme.textFaint, alpha: 0.40)
            }
        }()

        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 2.2, style: .continuous)
                .fill(fillColor)
                .overlay(
                    RoundedRectangle(cornerRadius: 2.2, style: .continuous)
                        .stroke(strokeColor, lineWidth: 0.75)
                )

            if let dotColor = statusDotColor {
                Circle()
                    .fill(dotColor)
                    .overlay(
                        Circle()
                            .stroke(Color(rgb: theme.paneBg), lineWidth: 0.65)
                    )
                    .frame(width: 4, height: 4)
                    .padding(1.5)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
    }
}

/// Coordinates UIKit's `UINavigationController.interactivePopGestureRecognizer` (left screen edge
/// from any pane) and iOS 26 `interactiveContentPopGestureRecognizer` (full-screen drag-right when
/// on the first pane of the first tab, with an iOS 16–25 pan fallback) with SwiftUI's `TabView(.page)`
/// scroll view.
private struct EdgeSwipeBackCoordinator: UIViewRepresentable {
    let allowContentSwipeBack: Bool

    func makeUIView(context: Context) -> CoordinatorHostView {
        CoordinatorHostView()
    }

    func updateUIView(_ uiView: CoordinatorHostView, context: Context) {
        uiView.allowContentSwipeBack = allowContentSwipeBack
        uiView.wireEdgeSwipeIfNeeded()
    }

    final class CoordinatorHostView: UIView, UIGestureRecognizerDelegate {
        var allowContentSwipeBack: Bool = false
        private weak var wiredNav: UINavigationController?
        private weak var fallbackPanHost: UIView?
        private var fallbackPan: UIPanGestureRecognizer?

        override func didMoveToWindow() {
            super.didMoveToWindow()
            if window != nil {
                DispatchQueue.main.async { [weak self] in
                    self?.wireEdgeSwipeIfNeeded()
                }
            } else {
                cleanup()
            }
        }

        deinit {
            cleanup()
        }

        private func cleanup() {
            if #available(iOS 26.0, *), let nav = wiredNav {
                nav.interactiveContentPopGestureRecognizer?.isEnabled = true
            }
            if let pan = fallbackPan, let host = fallbackPanHost {
                host.removeGestureRecognizer(pan)
            }
            fallbackPan = nil
            fallbackPanHost = nil
        }

        func wireEdgeSwipeIfNeeded() {
            guard let nav = findNavigationController(),
                  let popGesture = nav.interactivePopGestureRecognizer
            else { return }
            wiredNav = nav
            popGesture.isEnabled = true

            var contentPopGesture: UIGestureRecognizer?
            if #available(iOS 26.0, *), let contentPop = nav.interactiveContentPopGestureRecognizer {
                contentPop.isEnabled = allowContentSwipeBack
                contentPopGesture = contentPop
            } else if let rootView = nav.topViewController?.view {
                if fallbackPan == nil || fallbackPanHost !== rootView {
                    if let old = fallbackPan, let oldHost = fallbackPanHost {
                        oldHost.removeGestureRecognizer(old)
                    }
                    let pan = UIPanGestureRecognizer(target: self, action: #selector(handleFallbackSwipeBack(_:)))
                    pan.delegate = self
                    rootView.addGestureRecognizer(pan)
                    fallbackPan = pan
                    fallbackPanHost = rootView
                }
                fallbackPan?.isEnabled = allowContentSwipeBack
                contentPopGesture = fallbackPan
            }

            if let rootView = nav.topViewController?.view {
                wireScrollViews(in: rootView, popGesture: popGesture, contentPopGesture: contentPopGesture)
            }
        }

        @objc private func handleFallbackSwipeBack(_ gr: UIPanGestureRecognizer) {
            guard allowContentSwipeBack, let nav = wiredNav, nav.viewControllers.count > 1 else { return }
            if gr.state == .ended {
                let tx = gr.translation(in: gr.view).x
                let vx = gr.velocity(in: gr.view).x
                if tx > 64 || vx > 500 {
                    nav.popViewController(animated: true)
                }
            }
        }

        override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            if gestureRecognizer === fallbackPan, let pan = fallbackPan {
                guard allowContentSwipeBack else { return false }
                let v = pan.velocity(in: pan.view)
                return v.x > 0 && abs(v.x) > abs(v.y) * 1.25
            }
            return true
        }

        private func wireScrollViews(
            in view: UIView,
            popGesture: UIGestureRecognizer,
            contentPopGesture: UIGestureRecognizer?
        ) {
            if let sv = view as? UIScrollView {
                sv.panGestureRecognizer.require(toFail: popGesture)
                if let contentPopGesture {
                    sv.panGestureRecognizer.require(toFail: contentPopGesture)
                }
            }
            for sub in view.subviews {
                wireScrollViews(in: sub, popGesture: popGesture, contentPopGesture: contentPopGesture)
            }
        }

        private func findNavigationController() -> UINavigationController? {
            var responder: UIResponder? = self
            while let r = responder {
                if let vc = r as? UIViewController {
                    return vc.navigationController ?? (vc as? UINavigationController)
                }
                responder = r.next
            }
            return nil
        }
    }
}

// MARK: - Bottom Terminal Input Field Bar (Optional Buffered Compose Mode)

struct TerminalInputFieldBar: View {
    let pane: OrderedPaneRef
    @Binding var text: String
    let theme: ThemePalette
    let lang: AppLanguage
    let ctrlArmed: Bool
    let altArmed: Bool
    let focusRequestTick: Int
    var onConsumeFocusRequest: (() -> Void)? = nil
    let onToggleCtrl: () -> Void
    let onToggleAlt: () -> Void
    let onConsumeStickyMods: () -> Void
    let onClearTerminal: () -> Void
    let onCollapse: (_ wasFocused: Bool) -> Void

    @FocusState private var inputFocused: Bool

    private func commit(sendEnter: Bool) {
        let payload = text
        if !payload.isEmpty {
            text = ""
        }
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        if !payload.isEmpty {
            if payload.contains("\n") {
                RettyBridge.shared.sendPaste(
                    hostId: pane.hostId,
                    sessionId: pane.sessionId,
                    blockId: pane.blockId,
                    text: payload
                )
            } else {
                RettyBridge.shared.sendText(
                    hostId: pane.hostId,
                    sessionId: pane.sessionId,
                    blockId: pane.blockId,
                    text: payload
                )
            }
        }
        if sendEnter {
            if payload.contains("\n") {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.035) {
                    RettyBridge.shared.sendKey(
                        hostId: pane.hostId,
                        sessionId: pane.sessionId,
                        blockId: pane.blockId,
                        keyName: "enter",
                        mods: 0
                    )
                }
            } else {
                RettyBridge.shared.sendKey(
                    hostId: pane.hostId,
                    sessionId: pane.sessionId,
                    blockId: pane.blockId,
                    keyName: "enter",
                    mods: 0
                )
            }
        }
    }

    private func sendKey(_ keyName: String, mods: UInt16 = 0) {
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        var effective = mods
        if ctrlArmed { effective |= 2 }
        if altArmed { effective |= 4 }
        RettyBridge.shared.sendKey(
            hostId: pane.hostId,
            sessionId: pane.sessionId,
            blockId: pane.blockId,
            keyName: keyName,
            mods: effective
        )
        if mods == 0 && (ctrlArmed || altArmed) {
            onConsumeStickyMods()
        }
    }

    var body: some View {
        let dividerColor = theme.dark ? Color.white.opacity(0.08) : Color.black.opacity(0.08)
        let pillBg = theme.dark ? Color.white.opacity(0.08) : Color.black.opacity(0.05)
        let pillBorder = theme.dark ? Color.white.opacity(0.12) : Color.black.opacity(0.10)
        let hasText = !text.isEmpty

        VStack(spacing: 0) {
            Rectangle()
                .fill(dividerColor)
                .frame(height: 0.5)

            HStack(alignment: .bottom, spacing: 6) {
                // Switch back to direct terminal input
                Button {
                    let wasFocused = inputFocused
                    inputFocused = false
                    onCollapse(wasFocused)
                } label: {
                    Image(systemName: "terminal")
                        .font(.system(size: 13.5, weight: .medium))
                        .foregroundStyle(Color(rgb: theme.textDim))
                        .frame(width: 34, height: 34)
                        .background(
                            Circle()
                                .fill(pillBg)
                                .overlay(Circle().stroke(pillBorder, lineWidth: 0.5))
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.tr("terminal.input_toggle", lang: lang))

                // Buffered multi-line input field
                TextField(
                    L10n.tr("terminal.input_placeholder", lang: lang),
                    text: $text,
                    axis: .vertical
                )
                .font(.system(size: 14.5))
                .foregroundStyle(Color(rgb: theme.text))
                .lineLimit(1...4)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled(false)
                .focused($inputFocused)
                .padding(.horizontal, 12)
                .padding(.vertical, 7.5)
                .background(
                    RoundedRectangle(cornerRadius: 17, style: .continuous)
                        .fill(pillBg)
                        .overlay(
                            RoundedRectangle(cornerRadius: 17, style: .continuous)
                                .stroke(pillBorder, lineWidth: 0.6)
                        )
                )

                // Insert text without Enter (when text is non-empty)
                if hasText {
                    Button {
                        commit(sendEnter: false)
                    } label: {
                        Image(systemName: "arrow.right")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Color(rgb: theme.text))
                            .frame(width: 34, height: 34)
                            .background(
                                Circle()
                                    .fill(pillBg)
                                    .overlay(Circle().stroke(pillBorder, lineWidth: 0.5))
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L10n.tr("terminal.input_insert", lang: lang))
                }

                // Send text + Enter (or bare Enter when empty)
                Button {
                    commit(sendEnter: true)
                } label: {
                    Image(systemName: "return")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(hasText ? .white : Color(rgb: theme.textDim))
                        .frame(width: 34, height: 34)
                        .background(
                            Circle()
                                .fill(hasText ? Color(rgb: theme.accent) : pillBg)
                                .overlay(
                                    Circle()
                                        .stroke(hasText ? Color.clear : pillBorder, lineWidth: 0.5)
                                )
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.tr("terminal.input_send", lang: lang))
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(Color(rgb: theme.paneBg))

            // Compact quick-key strip while the input field has keyboard focus
            if inputFocused {
                Rectangle()
                    .fill(dividerColor)
                    .frame(height: 0.5)

                HStack(spacing: 6) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 5) {
                            quickKeyChip("⎋") { sendKey("escape") }
                            quickKeyChip("⇥") { sendKey("tab") }
                            quickKeyChip("⌃", active: ctrlArmed) { onToggleCtrl() }
                            quickKeyChip("⌥", active: altArmed) { onToggleAlt() }
                            quickKeyChip("↑") { sendKey("up") }
                            quickKeyChip("↓") { sendKey("down") }
                            quickKeyChip("←") { sendKey("left") }
                            quickKeyChip("→") { sendKey("right") }
                            quickKeyChip("^C") { sendKey("c", mods: 2) }
                            quickKeyChip("^D") { sendKey("d", mods: 2) }
                            quickSymbolChip("doc.on.clipboard") {
                                if let s = UIPasteboard.general.string, !s.isEmpty {
                                    text += s
                                }
                            }
                            quickSymbolChip("eraser") { onClearTerminal() }
                            quickKeyChip("/") { text += "/" }
                            quickKeyChip("-") { text += "-" }
                            quickKeyChip("|") { text += "|" }
                        }
                    }

                    Rectangle()
                        .fill(dividerColor)
                        .frame(width: 0.75, height: 20)

                    // Active Input Field toggle chip (tap to return to direct terminal input)
                    Button {
                        inputFocused = false
                        onCollapse(true)
                    } label: {
                        RettyIcons.editNote(color: .white, size: 17)
                            .frame(width: 34, height: 30)
                            .background(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(Color(rgb: theme.accent))
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(L10n.tr("terminal.input_toggle", lang: lang))

                    Button {
                        inputFocused = false
                    } label: {
                        Image(systemName: "keyboard.chevron.compact.down")
                            .font(.system(size: 14, weight: .medium))
                            .foregroundStyle(Color(rgb: theme.text))
                            .frame(width: 36, height: 30)
                            .background(
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(Color(rgb: theme.sidebarHover))
                            )
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(Color(rgb: theme.sidebarBg))
            }
        }
        .onChange(of: focusRequestTick) { tick in
            if tick > 0 {
                onConsumeFocusRequest?()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) {
                    inputFocused = true
                }
            }
        }
        .onAppear {
            if focusRequestTick > 0 {
                onConsumeFocusRequest?()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) {
                    inputFocused = true
                }
            }
        }
    }

    private func quickKeyChip(_ label: String, active: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                .foregroundStyle(active ? .white : Color(rgb: theme.text))
                .padding(.horizontal, 9)
                .frame(minWidth: 32, minHeight: 30)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(active ? Color(rgb: theme.accent) : Color(rgb: theme.sidebarHover))
                )
        }
        .buttonStyle(.plain)
    }

    private func quickSymbolChip(_ systemName: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemName)
                .font(.system(size: 13.5, weight: .medium))
                .foregroundStyle(Color(rgb: theme.text))
                .frame(width: 34, height: 30)
                .background(
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .fill(Color(rgb: theme.sidebarHover))
                )
        }
        .buttonStyle(.plain)
    }
}
