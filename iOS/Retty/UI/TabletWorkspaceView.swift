import SwiftUI

/// Wide / iPad Screen (`>= 700pt`):
/// Exact 3-level layout matching macOS Retty:
///   Level 1: Collapsible Left Sidebar (`264pt`, Eye & Settings in sidebar only)
///   Level 2: Top Horizontal Capsule Tab Bar (horizontal stacked icons + far-right `+` & `NewFloat`)
///   Level 3: Recursive Tiled Split Panes (draggable dividers) + Floating Panes
///            Pane Header: left (Glyph + Title + CWD), flush-right (Git Branch + Split R/D + Float + Zoom + Close)
///            Neutral subtle `theme.border` (no blue focus border).
private enum TabletPaneDropZone: Equatable {
    case left, right, top, bottom, center
}

private enum ActiveTabletDrag: Equatable {
    case tab(
        hostId: String,
        sessionId: String,
        windowId: String,
        title: String,
        glyph: String,
        location: CGPoint,
        targetBeforeWindowId: String?,
        insertIndicatorRect: CGRect?,
        orderChanged: Bool
    )
    case pane(
        hostId: String,
        sessionId: String,
        sourceWindowId: String,
        blockId: String,
        title: String,
        glyph: String,
        location: CGPoint,
        hoverTabWindowId: String?,
        hoverPaneBlockId: String?,
        hoverPaneZone: TabletPaneDropZone?,
        hoverPreviewRect: CGRect?
    )

    var location: CGPoint {
        switch self {
        case .tab(_, _, _, _, _, let loc, _, _, _): return loc
        case .pane(_, _, _, _, _, _, let loc, _, _, _, _): return loc
        }
    }

    var title: String {
        switch self {
        case .tab(_, _, _, let t, _, _, _, _, _): return t
        case .pane(_, _, _, _, let t, _, _, _, _, _, _): return t
        }
    }

    var glyph: String {
        switch self {
        case .tab(_, _, _, _, let g, _, _, _, _): return g
        case .pane(_, _, _, _, _, let g, _, _, _, _, _): return g
        }
    }
}

private struct TabFramePreferenceKey: PreferenceKey {
    static var defaultValue: [String: CGRect] = [:]
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, rhs in rhs })
    }
}

private struct PaneFramePreferenceKey: PreferenceKey {
    static var defaultValue: [String: CGRect] = [:]
    static func reduce(value: inout [String: CGRect], nextValue: () -> [String: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, rhs in rhs })
    }
}

@MainActor
private final class TabletDragState: ObservableObject {
    @Published var active: ActiveTabletDrag? = nil
    var tabFrames: [String: CGRect] = [:]
    var paneFrames: [String: CGRect] = [:]

    func updateTabDrag(
        hostId: String,
        sessionId: String,
        windowId: String,
        title: String,
        glyph: String,
        location: CGPoint,
        orderedWindowIds: [String]
    ) {
        let visible = orderedWindowIds.compactMap { id -> (String, CGRect)? in
            guard let r = tabFrames[id] else { return nil }
            return (id, r)
        }
        var before: String? = nil
        var indX: CGFloat? = nil
        var indMinY: CGFloat = visible.first?.1.minY ?? location.y - 12
        var indMaxY: CGFloat = visible.first?.1.maxY ?? location.y + 12

        for (id, r) in visible {
            if location.x < r.midX {
                before = id
                indX = r.minX
                indMinY = r.minY
                indMaxY = r.maxY
                break
            }
        }
        if indX == nil, let last = visible.last?.1 {
            indX = last.maxX
            indMinY = last.minY
            indMaxY = last.maxY
            before = nil
        }

        let curIdx = orderedWindowIds.firstIndex(of: windowId) ?? -1
        let changed: Bool = {
            if curIdx < 0 { return false }
            if before == windowId { return false }
            if before == nil { return curIdx != orderedWindowIds.count - 1 }
            if curIdx + 1 < orderedWindowIds.count && orderedWindowIds[curIdx + 1] == before { return false }
            return true
        }()

        let indRect: CGRect? = (changed && indX != nil)
            ? CGRect(x: indX! - 1.5, y: indMinY + 3, width: 3, height: max(indMaxY - indMinY - 6, 14))
            : nil

        active = .tab(
            hostId: hostId,
            sessionId: sessionId,
            windowId: windowId,
            title: title,
            glyph: glyph,
            location: location,
            targetBeforeWindowId: before,
            insertIndicatorRect: indRect,
            orderChanged: changed
        )
    }

    func finishTabDrag(vm: RettyViewModel) {
        guard case let .tab(hostId, sessionId, windowId, _, _, _, beforeId, _, changed) = active else {
            active = nil
            return
        }
        active = nil
        if changed {
            vm.moveWindow(hostId: hostId, sessionId: sessionId, windowId: windowId, beforeWindowId: beforeId)
        }
    }

    func updatePaneDrag(
        hostId: String,
        sessionId: String,
        sourceWindowId: String,
        blockId: String,
        title: String,
        glyph: String,
        location: CGPoint
    ) {
        // 1. Hovering another Tab pill -> move pane to that tab
        for (wid, rect) in tabFrames where wid != sourceWindowId {
            if rect.insetBy(dx: -4, dy: -4).contains(location) {
                active = .pane(
                    hostId: hostId,
                    sessionId: sessionId,
                    sourceWindowId: sourceWindowId,
                    blockId: blockId,
                    title: title,
                    glyph: glyph,
                    location: location,
                    hoverTabWindowId: wid,
                    hoverPaneBlockId: nil,
                    hoverPaneZone: nil,
                    hoverPreviewRect: nil
                )
                return
            }
        }

        // 2. Hovering another Pane -> compute Left/Right/Top/Bottom 28% split or Center swap
        for (bid, rect) in paneFrames where bid != blockId {
            guard rect.contains(location) else { continue }
            let w = max(rect.width, 1)
            let h = max(rect.height, 1)
            let nx = min(max((location.x - rect.minX) / w, 0), 1)
            let ny = min(max((location.y - rect.minY) / h, 0), 1)
            let dL = nx, dR = 1 - nx, dT = ny, dB = 1 - ny
            let minEdge = min(min(dL, dR), min(dT, dB))
            let zone: TabletPaneDropZone = {
                if minEdge < 0.28 {
                    if minEdge == dL { return .left }
                    if minEdge == dR { return .right }
                    if minEdge == dT { return .top }
                    return .bottom
                }
                return .center
            }()

            let preview: CGRect = {
                switch zone {
                case .left: return CGRect(x: rect.minX, y: rect.minY, width: w * 0.5, height: h)
                case .right: return CGRect(x: rect.minX + w * 0.5, y: rect.minY, width: w * 0.5, height: h)
                case .top: return CGRect(x: rect.minX, y: rect.minY, width: w, height: h * 0.5)
                case .bottom: return CGRect(x: rect.minX, y: rect.minY + h * 0.5, width: w, height: h * 0.5)
                case .center: return rect
                }
            }()

            active = .pane(
                hostId: hostId,
                sessionId: sessionId,
                sourceWindowId: sourceWindowId,
                blockId: blockId,
                title: title,
                glyph: glyph,
                location: location,
                hoverTabWindowId: nil,
                hoverPaneBlockId: bid,
                hoverPaneZone: zone,
                hoverPreviewRect: preview
            )
            return
        }

        active = .pane(
            hostId: hostId,
            sessionId: sessionId,
            sourceWindowId: sourceWindowId,
            blockId: blockId,
            title: title,
            glyph: glyph,
            location: location,
            hoverTabWindowId: nil,
            hoverPaneBlockId: nil,
            hoverPaneZone: nil,
            hoverPreviewRect: nil
        )
    }

    func finishPaneDrag(session: SessionState?, vm: RettyViewModel) {
        guard case let .pane(hostId, sessionId, sourceWindowId, blockId, _, _, _, hoverTabId, hoverBlockId, zone, _) = active else {
            active = nil
            return
        }
        active = nil

        if let targetTab = hoverTabId, let session {
            if let anchor = session.orderedPanes.first(where: { $0.windowId == targetTab })?.blockId,
               anchor != blockId {
                vm.moveBlock(
                    hostId: hostId,
                    sessionId: sessionId,
                    blockId: blockId,
                    anchorBlockId: anchor,
                    direction: "horizontal",
                    side: "after"
                )
                vm.focusPane(hostId: hostId, sessionId: sessionId, windowId: targetTab, blockId: blockId)
            }
            return
        }

        guard let targetBlock = hoverBlockId, let zone else { return }
        switch zone {
        case .left:
            vm.moveBlock(hostId: hostId, sessionId: sessionId, blockId: blockId, anchorBlockId: targetBlock, direction: "horizontal", side: "before")
        case .right:
            vm.moveBlock(hostId: hostId, sessionId: sessionId, blockId: blockId, anchorBlockId: targetBlock, direction: "horizontal", side: "after")
        case .top:
            vm.moveBlock(hostId: hostId, sessionId: sessionId, blockId: blockId, anchorBlockId: targetBlock, direction: "vertical", side: "before")
        case .bottom:
            vm.moveBlock(hostId: hostId, sessionId: sessionId, blockId: blockId, anchorBlockId: targetBlock, direction: "vertical", side: "after")
        case .center:
            vm.swapBlocks(hostId: hostId, sessionId: sessionId, blockId: blockId, otherBlockId: targetBlock)
        }
        vm.focusPane(hostId: hostId, sessionId: sessionId, windowId: sourceWindowId, blockId: blockId)
    }
}

struct TabletWorkspaceView: View {
    @ObservedObject var vm: RettyViewModel
    @StateObject private var dragState = TabletDragState()
    @State private var keyboardBottomInset: CGFloat = 0
    @State private var lastSystemKeyboardMinY: CGFloat? = nil
    @State private var trailingSafeArea: CGFloat = 0
    @State private var duoFilterExpanded: Bool = false
    @State private var draftsByPane: [String: String] = [:]
    @State private var inputFocusTick: Int = 0

    var body: some View {
        let theme = vm.theme
        let host = vm.activeHost
        let session = vm.activeSession
        let activeWindow = vm.activeWindow
        // On iPhone Duo unfolded landscape, iOS reserves a ~76pt right-side column for the
        // clock/Wi-Fi ring. Reuse that right rail for Eye, Action (⌘), Filter, and Settings
        // so the sidebar stays uncluttered and the terminal never collides with the status ring.
        let useRightUtilityRail = trailingSafeArea > 40
        let waitingCount = vm.workspace.waitingItems.filter { $0.state == "blocked" || $0.state == "error" }.count

        ZStack(alignment: .topLeading) {
            HStack(spacing: 0) {
                if vm.sidebarVisibleOnTablet {
                    SidebarView(
                        vm: vm,
                        isCompact: false,
                        useRightUtilityRail: useRightUtilityRail,
                        filterBarExpanded: $duoFilterExpanded
                    )
                    .frame(width: 288)
                    .ignoresSafeArea(.container, edges: .bottom)
                }

                VStack(spacing: 0) {
                    if !vm.verticalTabs || !vm.sidebarVisibleOnTablet {
                        TabletTabBarView(
                            vm: vm,
                            dragState: dragState,
                            host: host,
                            session: session,
                            activeWindow: activeWindow,
                            hideActionButton: useRightUtilityRail
                        )
                    }

                // Optional inline terminal scrollback search bar (⌘F or Action Menu)
                if vm.searchOpen {
                    HStack(spacing: 8) {
                        HStack(spacing: 6) {
                            RettyIcons.search(color: Color(rgb: theme.textFaint), size: 13.5)
                            TextField(L10n.tr("pane.find_placeholder", lang: vm.appLanguage), text: Binding(
                                get: { vm.searchQuery },
                                set: { vm.updateSearchQuery($0) }
                            ))
                            .font(.system(size: 13.5))
                            .foregroundStyle(Color(rgb: theme.text))
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color(rgb: theme.sidebarBg))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .stroke(Color(rgb: theme.border), lineWidth: 0.75)
                                )
                        )
                        .frame(maxWidth: 320)

                        Button { vm.stepSearch(next: false) } label: {
                            RettyIcons.arrowUp(color: Color(rgb: theme.text), size: 14)
                                .frame(width: 28, height: 28)
                        }
                        .buttonStyle(.plain)

                        Button { vm.stepSearch(next: true) } label: {
                            RettyIcons.arrowDown(color: Color(rgb: theme.text), size: 14)
                                .frame(width: 28, height: 28)
                        }
                        .buttonStyle(.plain)

                        Button {
                            vm.searchOpen = false
                            vm.updateSearchQuery("")
                        } label: {
                            RettyIcons.close(color: Color(rgb: theme.textDim), size: 12.5)
                                .frame(width: 28, height: 28)
                        }
                        .buttonStyle(.plain)

                        Spacer()
                    }
                    .padding(.horizontal, 10)
                    .padding(.bottom, 6)
                }

                // Level 3: Tiled & Floating Split Panes
                ZStack {
                    Color(rgb: theme.workspaceBg)

                    if let host, let session, let activeWindow {
                        let zoomedId = activeWindow.zoomedBlockId
                        let tiledLayer = activeWindow.layers.first { $0.kind != "floating" }
                        let floatingLayers = activeWindow.layers.filter { $0.kind == "floating" }
                        let anchorTiledId = tiledLayer?.blocks.first?.blockId

                        Group {
                            if let zoomedId {
                                TabletPaneCardView(
                                    host: host,
                                    session: session,
                                    window: activeWindow,
                                    blockId: zoomedId,
                                    isZoomed: true,
                                    isFloating: false,
                                    anchorTiledBlockId: anchorTiledId,
                                    vm: vm,
                                    dragState: dragState,
                                    keyboardVisible: keyboardBottomInset > 0
                                )
                            } else if let layout = tiledLayer?.layout {
                                RecursiveSplitTreeView(
                                    node: layout,
                                    host: host,
                                    session: session,
                                    window: activeWindow,
                                    anchorTiledBlockId: anchorTiledId,
                                    vm: vm,
                                    dragState: dragState,
                                    keyboardVisible: keyboardBottomInset > 0
                                )
                            } else if let firstBlock = tiledLayer?.blocks.first?.blockId {
                                TabletPaneCardView(
                                    host: host,
                                    session: session,
                                    window: activeWindow,
                                    blockId: firstBlock,
                                    isZoomed: false,
                                    isFloating: false,
                                    anchorTiledBlockId: anchorTiledId,
                                    vm: vm,
                                    dragState: dragState,
                                    keyboardVisible: keyboardBottomInset > 0
                                )
                            }
                        }

                        // Floating panes overlay
                        if zoomedId == nil && !floatingLayers.isEmpty {
                            GeometryReader { geo in
                                ForEach(Array(floatingLayers.enumerated()), id: \.offset) { _, fl in
                                    if let bid = fl.blocks.first?.blockId {
                                        let bx = (fl.bounds?.indices.contains(0) == true ? fl.bounds![0] : 0.15) * geo.size.width
                                        let by = (fl.bounds?.indices.contains(1) == true ? fl.bounds![1] : 0.15) * geo.size.height
                                        let bw = (fl.bounds?.indices.contains(2) == true ? fl.bounds![2] : 0.55) * geo.size.width
                                        let bh = (fl.bounds?.indices.contains(3) == true ? fl.bounds![3] : 0.55) * geo.size.height

                                        TabletPaneCardView(
                                            host: host,
                                            session: session,
                                            window: activeWindow,
                                            blockId: bid,
                                            isZoomed: false,
                                            isFloating: true,
                                            anchorTiledBlockId: anchorTiledId,
                                            vm: vm,
                                            dragState: dragState,
                                            keyboardVisible: keyboardBottomInset > 0
                                        )
                                        .frame(width: max(bw, 220), height: max(bh, 160))
                                        .shadow(color: .black.opacity(0.28), radius: 12, x: 0, y: 6)
                                        .position(x: bx + bw / 2, y: by + bh / 2)
                                    }
                                }
                            }
                        }
                    } else {
                        Text(vm.workspace.hosts.isEmpty
                            ? L10n.tr("tablet.empty_no_hosts", lang: vm.appLanguage)
                            : L10n.tr("tablet.empty_select_session", lang: vm.appLanguage))
                            .font(.system(size: 14))
                            .foregroundStyle(Color(rgb: theme.textDim))
                    }

                    // Floating Selection Action Pill on iPad (overlaid so entering/leaving selection NEVER resizes panes!)
                    if vm.selectionActive, let host, let bid = vm.focusedBlockId {
                        VStack {
                            Spacer()
                            HStack(spacing: 8) {
                                Button {
                                    if let txt = RettyBridge.shared.selectionText(hostId: host.id, blockId: bid), !txt.isEmpty {
                                        UIPasteboard.general.string = txt
                                        vm.showToast(L10n.tr("pane.copied", lang: vm.appLanguage))
                                    }
                                    RettyBridge.shared.selectionClear(hostId: host.id, blockId: bid)
                                    vm.selectionActive = false
                                } label: {
                                    HStack(spacing: 6) {
                                        Image(systemName: "doc.on.doc")
                                            .font(.system(size: 13, weight: .semibold))
                                        Text(L10n.tr("pane.copy_selection", lang: vm.appLanguage))
                                            .font(.system(size: 13.5, weight: .semibold))
                                    }
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 16)
                                    .padding(.vertical, 9)
                                    .background(Capsule().fill(Color(rgb: theme.accent)))
                                }
                                .buttonStyle(.plain)

                                Button {
                                    RettyBridge.shared.selectionClear(hostId: host.id, blockId: bid)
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
                    }
                }
                .padding(.top, 6)
                .padding(.leading, 6)
                .padding(.trailing, useRightUtilityRail ? 2 : 6)
                .padding(.bottom, keyboardBottomInset > 0 ? 6 : 8)

                if vm.terminalInputField,
                   let activePane = session?.orderedPanes.first(where: { $0.blockId == vm.focusedBlockId })
                    ?? session?.orderedPanes.first(where: { $0.windowId == activeWindow?.windowId })
                    ?? session?.orderedPanes.first,
                   !vm.isAgentChatActive(hostId: activePane.hostId, blockId: activePane.blockId) {
                    let pKey = "\(activePane.hostId):\(activePane.blockId)"
                    TerminalInputFieldBar(
                        pane: activePane,
                        text: Binding(
                            get: { draftsByPane[pKey] ?? "" },
                            set: { draftsByPane[pKey] = $0 }
                        ),
                        theme: theme,
                        lang: vm.appLanguage,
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
                            vm.clearPane(hostId: activePane.hostId, sessionId: activePane.sessionId, blockId: activePane.blockId)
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
            }
            .padding(.bottom, keyboardBottomInset)
            .ignoresSafeArea(.container, edges: .bottom)
            .ignoresSafeArea(.keyboard, edges: .bottom)
            .background(Color(rgb: theme.workspaceBg))
            .onReceive(NotificationCenter.default.publisher(for: .rettyTerminalFocusInputField)) { _ in
                inputFocusTick += 1
            }
            }

            if useRightUtilityRail {
                HStack(spacing: 0) {
                    Spacer(minLength: 0)
                    VStack(spacing: 14) {
                        Spacer(minLength: 112)

                        // Eye (Waiting & Activity)
                        Button {
                            vm.waitingSheetOpen = true
                        } label: {
                            ZStack(alignment: .topTrailing) {
                                Image(systemName: "eye")
                                    .font(.system(size: 18, weight: .medium))
                                    .foregroundStyle(waitingCount > 0 ? Color(rgb: theme.blocked) : Color(rgb: theme.text))
                                if waitingCount > 0 {
                                    Circle()
                                        .fill(Color(rgb: theme.blocked))
                                        .frame(width: 7, height: 7)
                                        .offset(x: 4, y: -3)
                                }
                            }
                            .frame(width: 44, height: 44)
                            .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .rettyGlassCircle()

                        // Action Menu (⌘)
                        Button {
                            vm.toggleActionMenu()
                        } label: {
                            Image(systemName: "command")
                                .font(.system(size: 17, weight: .medium))
                                .foregroundStyle(vm.actionMenuOpen ? Color(rgb: theme.accent) : Color(rgb: theme.text))
                                .frame(width: 44, height: 44)
                                .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .rettyGlassCircle()

                        // Filter / Search sessions
                        Button {
                            withAnimation(.easeOut(duration: 0.18)) {
                                if !vm.sidebarVisibleOnTablet {
                                    vm.sidebarVisibleOnTablet = true
                                    duoFilterExpanded = true
                                } else if duoFilterExpanded || !vm.sidebarFilter.isEmpty {
                                    vm.sidebarFilter = ""
                                    duoFilterExpanded = false
                                } else {
                                    duoFilterExpanded = true
                                }
                            }
                        } label: {
                            Image(systemName: "magnifyingglass")
                                .font(.system(size: 17, weight: .medium))
                                .foregroundStyle((duoFilterExpanded || !vm.sidebarFilter.isEmpty) ? Color(rgb: theme.accent) : Color(rgb: theme.text))
                                .frame(width: 44, height: 44)
                                .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .rettyGlassCircle()

                        // Settings
                        Button {
                            vm.settingsSheetOpen = true
                        } label: {
                            Image(systemName: "gearshape")
                                .font(.system(size: 18, weight: .medium))
                                .foregroundStyle(Color(rgb: theme.text))
                                .frame(width: 44, height: 44)
                                .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .rettyGlassCircle()
                    }
                    .frame(width: trailingSafeArea)
                    .padding(.bottom, max(keyboardBottomInset + 10, 16))
                }
                .ignoresSafeArea(.container, edges: [.trailing, .bottom])
                .ignoresSafeArea(.keyboard, edges: .bottom)
            }

            // Live Drag-and-Drop Overlay (insertion bar, pane drop-zone highlight, floating ghost pill)
            if let activeDrag = dragState.active {
                let accent = Color(rgb: theme.accent)
                if case let .tab(_, _, _, _, _, _, _, indRect, _) = activeDrag, let r = indRect {
                    Capsule()
                        .fill(accent)
                        .frame(width: r.width, height: r.height)
                        .position(x: r.midX, y: r.midY)
                        .allowsHitTesting(false)
                }

                if case let .pane(_, _, _, _, _, _, _, _, _, _, previewRect) = activeDrag, let r = previewRect {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(accent.opacity(0.22))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(accent.opacity(0.85), lineWidth: 2)
                        )
                        .frame(width: r.width, height: r.height)
                        .position(x: r.midX, y: r.midY)
                        .allowsHitTesting(false)
                }

                HStack(spacing: 7) {
                    ProgramGlyphCard(
                        glyph: activeDrag.glyph,
                        theme: theme,
                        size: 18,
                        ringColor: Color(rgb: theme.sidebarActive)
                    )
                    Text(activeDrag.title)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(Color(rgb: theme.text))
                        .lineLimit(1)
                        .frame(maxWidth: 180, alignment: .leading)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(
                    Capsule()
                        .fill(.ultraThinMaterial)
                        .overlay(Capsule().stroke(accent.opacity(0.85), lineWidth: 1))
                )
                .shadow(color: .black.opacity(0.28), radius: 12, y: 6)
                .position(x: activeDrag.location.x, y: max(activeDrag.location.y - 34, 24))
                .allowsHitTesting(false)
            }
        }
        .coordinateSpace(name: "RettyTabletWorkspace")
        .onPreferenceChange(TabFramePreferenceKey.self) { dragState.tabFrames = $0 }
        .onPreferenceChange(PaneFramePreferenceKey.self) { dragState.paneFrames = $0 }
        .background(
            GeometryReader { geo in
                Color.clear
                    .onAppear { trailingSafeArea = geo.safeAreaInsets.trailing }
                    .onChange(of: geo.safeAreaInsets.trailing) { trailingSafeArea = $0 }
            }
        )
        .background(Color(rgb: theme.workspaceBg).ignoresSafeArea())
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
    }

    private func updateKeyboardInset(from note: Notification) {
        guard let endFrame = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
        let dur = (note.userInfo?[UIResponder.keyboardAnimationDurationUserInfoKey] as? Double) ?? 0.22
        let keyWindow = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first { $0.isKeyWindow }
        let winBounds = keyWindow?.bounds ?? UIScreen.main.bounds
        let localEnd: CGRect = keyWindow?.convert(endFrame, from: nil) ?? endFrame
        // Ignore floating mini iPad keyboards that do not dock along the bottom edge
        let isFloatingKeyboard = localEnd.width > 0 && localEnd.width < winBounds.width * 0.85
        lastSystemKeyboardMinY = (!isFloatingKeyboard && localEnd.minY < winBounds.height - 1) ? localEnd.minY : nil
        var effectiveMinY = localEnd.minY
        if !isFloatingKeyboard, let win = keyWindow, effectiveMinY < winBounds.height - 1 {
            effectiveMinY = RettyTerminalUIView.effectiveKeyboardTopInWindow(win, fallbackMinY: effectiveMinY)
        }
        let overlap = isFloatingKeyboard ? 0 : max(0, winBounds.height - effectiveMinY)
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
        let fallback = lastSystemKeyboardMinY ?? winH
        let topY = RettyTerminalUIView.effectiveKeyboardTopInWindow(win, fallbackMinY: fallback)
        let needed: CGFloat = topY < winH - 1 ? max(0, winH - topY) : 0
        if abs(needed - keyboardBottomInset) > 0.5 {
            withAnimation(.easeOut(duration: 0.12)) {
                keyboardBottomInset = needed
            }
        }
    }
}

private struct TabletTabBarView: View {
    @ObservedObject var vm: RettyViewModel
    @ObservedObject var dragState: TabletDragState
    let host: HostState?
    let session: SessionState?
    let activeWindow: WindowViewState?
    var hideActionButton: Bool = false

    var body: some View {
        let theme = vm.theme
        let trackBg = theme.dark
            ? Color(rgb: theme.paneBg, alpha: 0.66)
            : Color(rgb: theme.sidebarHover, alpha: 0.70)
        let trackBorder = theme.dark
            ? Color.white.opacity(0.09)
            : Color(rgb: theme.border, alpha: 0.45)
        let activePillBg = theme.dark ? Color(rgb: theme.sidebarActive) : Color(rgb: theme.tabActiveBg)
        let activePillBorder = theme.dark
            ? Color.white.opacity(0.11)
            : Color(rgb: theme.border, alpha: 0.65)
        let sepColor = theme.dark ? Color.white.opacity(0.12) : Color.black.opacity(0.12)

        HStack(spacing: 8) {
            if !vm.sidebarVisibleOnTablet {
                HStack(spacing: 6) {
                    if !hideActionButton {
                        Button {
                            vm.toggleActionMenu()
                        } label: {
                            Image(systemName: "command")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(vm.actionMenuOpen ? Color(rgb: theme.accent) : Color(rgb: theme.text))
                                .frame(width: 34, height: 34)
                                .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .rettyGlassCircle()
                    }

                    Button {
                        withAnimation(.easeOut(duration: 0.18)) {
                            vm.sidebarVisibleOnTablet.toggle()
                        }
                    } label: {
                        RettyIcons.sidebar(color: Color(rgb: theme.text), size: 15)
                            .frame(width: 34, height: 34)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .rettyGlassCircle()

                    TabletSessionSwitcherButton(
                        vm: vm,
                        host: host,
                        session: session,
                        activeWindow: activeWindow
                    )
                }
            }

            // Unified frosted capsule track containing tabs (hidden when Vertical Tabs is enabled):
            // - Grows with tab count up to `tabMaxW` (216pt) per tab (never stretching full width for few tabs)
            // - Smoothly shrinks uniformly down to `tabMinW` (108pt) when exceeding available container width
            // - Scrolls horizontally inside the clipped outer capsule once tabs hit `tabMinW`, keeping
            //   crisp rounded pill corners on BOTH left and right ends at all times.
            if !vm.verticalTabs, let host, let session, !session.windows.isEmpty {
                let tabMaxW: CGFloat = 216
                let tabMinW: CGFloat = 108
                let sepW: CGFloat = 1
                let trackPad: CGFloat = 2.5
                let tabCount = session.windows.count
                let sepTotal = CGFloat(max(tabCount - 1, 0)) * sepW
                let idealTrackW = CGFloat(tabCount) * tabMaxW + sepTotal + trackPad * 2 + 2

                GeometryReader { geo in
                    let availW = max(geo.size.width, tabMinW + trackPad * 2)
                    let capsuleW = min(idealTrackW, availW)
                    let innerAvailW = max(capsuleW - trackPad * 2 - sepTotal, tabMinW)
                    let perTabW = max(min(floor(innerAvailW / CGFloat(max(tabCount, 1))), tabMaxW), tabMinW)

                    ScrollViewReader { proxy in
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 0) {
                                ForEach(Array(session.windows.enumerated()), id: \.element.windowId) { idx, win in
                                    let selected = win.windowId == activeWindow?.windowId
                                    let prevSelected = idx > 0 && session.windows[idx - 1].windowId == activeWindow?.windowId

                                    if idx > 0 && !selected && !prevSelected {
                                        Rectangle()
                                            .fill(sepColor)
                                            .frame(width: sepW, height: 14)
                                    }

                                    let panesInWin = session.orderedPanes.filter { $0.windowId == win.windowId }
                                    let repPane: OrderedPaneRef? = {
                                        if selected {
                                            return panesInWin.first { $0.blockId == vm.focusedBlockId } ?? panesInWin.first
                                        }
                                        if let remembered = vm.lastFocusedBlockByWindow[win.windowId],
                                           let match = panesInWin.first(where: { $0.blockId == remembered }) {
                                            return match
                                        }
                                        return panesInWin.first
                                    }()
                                    let repMeta = repPane.flatMap { host.blocks[$0.blockId] }
                                    let customLabel: String? = {
                                        guard let raw = win.label?.trimmingCharacters(in: .whitespacesAndNewlines),
                                              !raw.isEmpty,
                                              !raw.hasPrefix("Window ")
                                        else { return nil }
                                        return raw
                                    }()
                                    let activePaneTitle: String? = {
                                        if let st = repMeta?.statusTitle, !st.isEmpty { return st }
                                        if let t = repMeta?.title, !t.isEmpty { return t }
                                        if let pt = repPane?.paneTitle, !pt.isEmpty { return pt }
                                        return nil
                                    }()
                                    let tabTitle = customLabel
                                        ?? activePaneTitle
                                        ?? L10n.fmt("common.tab_index", lang: vm.appLanguage, idx + 1)

                                    let tabGlyphs: [String] = {
                                        var list: [String] = []
                                        if let rep = repPane {
                                            list.append(host.blocks[rep.blockId]?.glyph ?? "terminal")
                                        }
                                        for p in panesInWin where p.blockId != repPane?.blockId {
                                            list.append(host.blocks[p.blockId]?.glyph ?? "terminal")
                                        }
                                        return list.isEmpty ? ["terminal"] : list
                                    }()
                                    let ringCol = selected
                                        ? activePillBg
                                        : Color(rgb: theme.dark ? theme.paneBg : theme.sidebarHover)
                                    let badge = panesInWin
                                        .compactMap { statusBadgeColor(state: $0.statusState, unseen: $0.unseen, theme: theme) }
                                        .first

                                    let isBeingDragged: Bool = {
                                        if case let .tab(_, _, wid, _, _, _, _, _, _) = dragState.active {
                                            return wid == win.windowId
                                        }
                                        return false
                                    }()
                                    let isPaneDropHover: Bool = {
                                        if case let .pane(_, _, _, _, _, _, _, hoverTab, _, _, _) = dragState.active {
                                            return hoverTab == win.windowId
                                        }
                                        return false
                                    }()
                                    let primaryGlyph = tabGlyphs.first ?? "terminal"
                                    let orderedIds = session.windows.map(\.windowId)

                                    HStack(spacing: 6) {
                                        HorizontalStackedTabGlyphs(
                                            glyphs: tabGlyphs,
                                            theme: theme,
                                            ringColor: ringCol,
                                            tileSize: 17,
                                            statusColor: badge
                                        )
                                        Text(tabTitle)
                                            .font(.system(size: 12, weight: selected ? .semibold : .regular))
                                            .foregroundStyle(selected ? Color(rgb: theme.text) : Color(rgb: theme.textDim))
                                            .lineLimit(1)
                                            .truncationMode(.tail)
                                        Spacer(minLength: 0)
                                        if panesInWin.count > 1 {
                                            Text("\(panesInWin.count)")
                                                .font(.system(size: 10))
                                                .foregroundStyle(Color(rgb: theme.textFaint))
                                        }
                                        Button {
                                            vm.closeWindow(hostId: host.id, sessionId: session.sessionId, windowId: win.windowId)
                                        } label: {
                                            RettyIcons.close(color: Color(rgb: theme.textFaint), size: 10.5)
                                                .frame(width: 18, height: 18)
                                                .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)
                                    }
                                    .padding(.horizontal, 9)
                                    .frame(width: perTabW, height: 29)
                                    .opacity(isBeingDragged ? 0.35 : 1.0)
                                    .background(
                                        Group {
                                            if isPaneDropHover {
                                                Capsule()
                                                    .fill(Color(rgb: theme.accent).opacity(0.22))
                                                    .overlay(Capsule().stroke(Color(rgb: theme.accent), lineWidth: 1.5))
                                            } else if selected {
                                                Capsule()
                                                    .fill(activePillBg)
                                                    .overlay(Capsule().stroke(activePillBorder, lineWidth: 0.75))
                                            }
                                        }
                                    )
                                    .background(
                                        GeometryReader { tabGeo in
                                            Color.clear.preference(
                                                key: TabFramePreferenceKey.self,
                                                value: [win.windowId: tabGeo.frame(in: .named("RettyTabletWorkspace"))]
                                            )
                                        }
                                    )
                                    .contentShape(Capsule())
                                    .id(win.windowId)
                                    .onTapGesture {
                                        vm.selectWindow(hostId: host.id, sessionId: session.sessionId, windowId: win.windowId)
                                    }
                                    .simultaneousGesture(
                                        LongPressGesture(minimumDuration: 0.25)
                                            .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .named("RettyTabletWorkspace")))
                                            .onChanged { value in
                                                guard session.windows.count > 1 else { return }
                                                switch value {
                                                case .second(true, let drag):
                                                    if dragState.active == nil {
                                                        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                                                    }
                                                    let loc = drag?.location ?? dragState.tabFrames[win.windowId]?.origin ?? .zero
                                                    dragState.updateTabDrag(
                                                        hostId: host.id,
                                                        sessionId: session.sessionId,
                                                        windowId: win.windowId,
                                                        title: tabTitle,
                                                        glyph: primaryGlyph,
                                                        location: loc,
                                                        orderedWindowIds: orderedIds
                                                    )
                                                default:
                                                    break
                                                }
                                            }
                                            .onEnded { _ in
                                                dragState.finishTabDrag(vm: vm)
                                            }
                                    )
                                }
                            }
                        }
                        .clipShape(Capsule())
                        .onChange(of: activeWindow?.windowId) { newWin in
                            if let newWin {
                                withAnimation(.easeOut(duration: 0.18)) {
                                    proxy.scrollTo(newWin, anchor: .center)
                                }
                            }
                        }
                    }
                    .padding(trackPad)
                    .frame(width: capsuleW, height: 34)
                    .background(
                        Capsule()
                            .fill(trackBg)
                            .overlay(Capsule().stroke(trackBorder, lineWidth: 0.75))
                    )
                    .clipShape(Capsule())
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                }
                .frame(height: 34)
            } else {
                Spacer()
            }

            // Far-right macOS Retty Tab Bar buttons (Liquid Glass circles): [Add Tab (+)] [Add Floating Pane] [Phone Mode]
            HStack(spacing: 6) {
                if let host, let session {
                    Button {
                        vm.newTab(hostId: host.id, sessionId: session.sessionId, anchorBlockId: vm.focusedBlockId)
                    } label: {
                        RettyIcons.plus(color: Color(rgb: theme.text), size: 15)
                            .frame(width: 34, height: 34)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .rettyGlassCircle()

                    Button {
                        vm.newFloatingPane(
                            hostId: host.id,
                            sessionId: session.sessionId,
                            windowId: activeWindow?.windowId,
                            anchorBlockId: vm.focusedBlockId
                        )
                    } label: {
                        RettyIcons.newFloat(color: Color(rgb: theme.text), size: 15)
                            .frame(width: 34, height: 34)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .rettyGlassCircle()
                }

                Button {
                    withAnimation(.easeInOut(duration: 0.2)) {
                        vm.setTabletPhoneMode(true)
                    }
                } label: {
                    Image(systemName: "iphone")
                        .font(.system(size: 14.5, weight: .medium))
                        .foregroundStyle(Color(rgb: theme.text))
                        .frame(width: 34, height: 34)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .rettyGlassCircle()
                .accessibilityLabel(L10n.tr("layout.phone_mode", lang: vm.appLanguage))
            }
        }
        .frame(height: 48)
        .padding(.horizontal, 10)
        .background(Color(rgb: theme.workspaceBg))
    }
}

/// Collapsed-sidebar frosted pill button that opens a native iPadOS Popover to switch Sessions (and Tabs in Vertical Tabs mode).
private struct TabletSessionSwitcherButton: View {
    @ObservedObject var vm: RettyViewModel
    let host: HostState?
    let session: SessionState?
    let activeWindow: WindowViewState?

    var body: some View {
        let theme = vm.theme
        let lang = vm.appLanguage
        let verticalTabs = vm.verticalTabs

        let repPane: OrderedPaneRef? = {
            guard let session, let activeWindow else { return nil }
            let panes = session.orderedPanes.filter { $0.windowId == activeWindow.windowId }
            return panes.first { $0.blockId == vm.focusedBlockId } ?? panes.first
        }()
        let repMeta = repPane.flatMap { host?.blocks[$0.blockId] }
        let leadGlyph = repMeta?.glyph ?? "terminal"
        let sessionLabel = session?.label ?? L10n.tr("switcher.title", lang: lang)
        let tabLabel: String? = {
            guard verticalTabs, let activeWindow else { return nil }
            if let raw = activeWindow.label?.trimmingCharacters(in: .whitespacesAndNewlines),
               !raw.isEmpty,
               !raw.hasPrefix("Window ") {
                return raw
            }
            if let st = repMeta?.statusTitle, !st.isEmpty { return st }
            if let t = repMeta?.title, !t.isEmpty { return t }
            if let pt = repPane?.paneTitle, !pt.isEmpty { return pt }
            return nil
        }()

        Button {
            vm.sessionSwitcherOpen.toggle()
        } label: {
            ClampedWidthLayout(maxWidth: verticalTabs ? 280 : 200) {
                HStack(spacing: 6) {
                    if session != nil {
                        ProgramGlyphCard(
                            glyph: leadGlyph,
                            theme: theme,
                            size: 16,
                            ringColor: Color(rgb: theme.sidebarActive)
                        )
                    } else {
                        RettyIcons.globe(color: Color(rgb: theme.textDim), size: 13.5)
                    }

                    Text(sessionLabel)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(Color(rgb: theme.text))
                        .lineLimit(1)
                        .truncationMode(.tail)

                    if let tabLabel {
                        Text("·")
                            .font(.system(size: 12))
                            .foregroundStyle(Color(rgb: theme.textFaint))
                        Text(tabLabel)
                            .font(.system(size: 12))
                            .foregroundStyle(Color(rgb: theme.textDim))
                            .lineLimit(1)
                            .truncationMode(.tail)
                    }

                    RettyIcons.arrowDown(
                        color: vm.sessionSwitcherOpen ? Color(rgb: theme.text) : Color(rgb: theme.textDim),
                        size: 11
                    )
                }
                .padding(.horizontal, 11)
                .frame(height: 34)
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .rettyGlassCapsule()
        .popover(isPresented: $vm.sessionSwitcherOpen, arrowEdge: .top) {
            TabletSessionSwitcherPopover(vm: vm)
                .frame(width: 380, height: 520)
        }
    }
}

/// Hugs its child's intrinsic width while capping the proposed width at `maxWidth`
/// (unlike `.frame(maxWidth:)`, which greedily expands up to `maxWidth` inside flexible containers).
private struct ClampedWidthLayout: Layout {
    let maxWidth: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let child = subviews.first else { return .zero }
        let clampedW = proposal.width.map { min($0, maxWidth) } ?? maxWidth
        let measured = child.sizeThatFits(ProposedViewSize(width: clampedW, height: proposal.height))
        return CGSize(width: min(measured.width, clampedW), height: measured.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let child = subviews.first else { return }
        child.place(
            at: bounds.origin,
            anchor: .topLeading,
            proposal: ProposedViewSize(width: bounds.width, height: bounds.height)
        )
    }
}

struct TabletSessionSwitcherPopover: View {
    @ObservedObject var vm: RettyViewModel
    var enterCompactPane: Bool = false
    @State private var filterText: String = ""

    var body: some View {
        let theme = vm.theme
        let lang = vm.appLanguage
        let verticalTabs = vm.verticalTabs
        let query = filterText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        let visibleHosts: [(HostState, [SessionState])] = vm.workspace.hosts.compactMap { host in
            if query.isEmpty {
                return (host, host.sessions)
            }
            let matched = host.sessions.filter { s in
                host.label.lowercased().contains(query)
                    || s.label.lowercased().contains(query)
                    || s.windows.contains { ($0.label?.lowercased().contains(query) == true) }
                    || s.orderedPanes.contains { p in
                        p.paneTitle.lowercased().contains(query)
                            || p.program.lowercased().contains(query)
                            || (p.pwd?.lowercased().contains(query) == true)
                    }
            }
            if !matched.isEmpty || (host.sessions.isEmpty && host.label.lowercased().contains(query)) {
                return (host, matched)
            }
            return nil
        }

        VStack(spacing: 0) {
            // Header
            HStack {
                Text(L10n.tr(verticalTabs ? "switcher.title_with_tabs" : "switcher.title", lang: lang))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Color(rgb: theme.text))
                Spacer()
                Button {
                    vm.sessionSwitcherOpen = false
                    withAnimation(.easeOut(duration: 0.18)) {
                        if enterCompactPane {
                            vm.compactNavPath.removeAll()
                        } else {
                            vm.sidebarVisibleOnTablet = true
                        }
                    }
                } label: {
                    HStack(spacing: 5) {
                        RettyIcons.sidebar(color: Color(rgb: theme.textDim), size: 13)
                        Text(L10n.tr("switcher.sidebar", lang: lang))
                            .font(.system(size: 11.5, weight: .medium))
                            .foregroundStyle(Color(rgb: theme.textDim))
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .fill(Color(rgb: theme.sidebarHover))
                    )
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 11)

            Divider().overlay(Color(rgb: theme.borderSubtle))

            // Filter bar
            HStack(spacing: 7) {
                RettyIcons.search(color: Color(rgb: theme.textDim), size: 13)
                TextField(
                    L10n.tr(verticalTabs ? "switcher.filter_with_tabs" : "switcher.filter_placeholder", lang: lang),
                    text: $filterText
                )
                .font(.system(size: 13))
                .foregroundStyle(Color(rgb: theme.text))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                if !filterText.isEmpty {
                    Button { filterText = "" } label: {
                        RettyIcons.close(color: Color(rgb: theme.textDim), size: 10.5)
                            .frame(width: 20, height: 20)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 10)
            .frame(height: 32)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color(rgb: theme.paneBg))
                    .overlay(
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(Color(rgb: query.isEmpty ? theme.borderSubtle : theme.accent), lineWidth: 0.75)
                    )
            )
            .padding(.horizontal, 12)
            .padding(.vertical, 8)

            Divider().overlay(Color(rgb: theme.borderSubtle))

            // Host & Session list (+ nested tabs when Vertical Tabs is enabled)
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 4) {
                    if visibleHosts.isEmpty {
                        VStack(spacing: 4) {
                            Text(L10n.tr(query.isEmpty ? "hosts.empty_title" : "switcher.no_matches", lang: lang))
                                .font(.system(size: 13, weight: .medium))
                                .foregroundStyle(Color(rgb: theme.textDim))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 32)
                    } else {
                        ForEach(Array(visibleHosts.enumerated()), id: \.element.0.id) { hIdx, pair in
                            let (host, sessions) = pair
                            let isOnline = host.status == "online"

                            if hIdx > 0 {
                                Divider()
                                    .overlay(Color(rgb: theme.borderSubtle))
                                    .padding(.vertical, 4)
                            }

                            HStack(spacing: 7) {
                                ZStack(alignment: .bottomTrailing) {
                                    RettyIcons.globe(
                                        color: isOnline ? Color(rgb: theme.textDim) : Color(rgb: theme.textFaint),
                                        size: 13
                                    )
                                    HostStatusDot(
                                        status: host.status,
                                        errorTimedOut: vm.hostErrorTimedOut.contains(host.id),
                                        theme: theme,
                                        size: 5.5
                                    )
                                    .offset(x: 1, y: 1)
                                }
                                .frame(width: 18, height: 18)

                                Text(host.label)
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .foregroundStyle(Color(rgb: theme.textDim))
                                    .lineLimit(1)

                                Spacer()

                                Button {
                                    if isOnline {
                                        vm.sessionSwitcherOpen = false
                                        vm.newSession(hostId: host.id)
                                    } else {
                                        vm.reconnectHost(host.id)
                                    }
                                } label: {
                                    Group {
                                        if isOnline {
                                            RettyIcons.plus(color: Color(rgb: theme.textDim), size: 12.5)
                                        } else {
                                            RettyIcons.refresh(color: Color(rgb: theme.textDim), size: 12)
                                        }
                                    }
                                    .frame(width: 24, height: 24)
                                    .contentShape(Rectangle())
                                }
                                .buttonStyle(.plain)
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)

                            ForEach(sessions) { session in
                                let isSel = vm.selectedHostId == host.id && vm.selectedSessionId == session.sessionId
                                if verticalTabs {
                                    // Flat text Session header + ungrouped pill Tabs (matching Desktop)
                                    HStack(spacing: 6) {
                                        Button {
                                            vm.sessionSwitcherOpen = false
                                            vm.openSession(hostId: host.id, sessionId: session.sessionId, enterCompactPane: enterCompactPane)
                                        } label: {
                                            HStack(spacing: 6) {
                                                Text(session.label)
                                                    .font(.system(size: 12, weight: .medium))
                                                    .foregroundStyle(Color(rgb: theme.textDim))
                                                    .lineLimit(1)
                                                Spacer(minLength: 4)
                                            }
                                            .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)

                                        if isSel {
                                            Button {
                                                vm.sessionSwitcherOpen = false
                                                vm.newFloatingPane(
                                                    hostId: host.id,
                                                    sessionId: session.sessionId,
                                                    windowId: vm.activeWindow?.windowId,
                                                    anchorBlockId: vm.focusedBlockId
                                                )
                                            } label: {
                                                RettyIcons.newFloat(color: Color(rgb: theme.textDim), size: 12.5)
                                                    .frame(width: 22, height: 22)
                                                    .contentShape(Rectangle())
                                            }
                                            .buttonStyle(.plain)
                                        }

                                        Button {
                                            vm.sessionSwitcherOpen = false
                                            vm.newTab(hostId: host.id, sessionId: session.sessionId, anchorBlockId: isSel ? vm.focusedBlockId : nil)
                                        } label: {
                                            RettyIcons.plus(color: Color(rgb: theme.textDim), size: 12)
                                                .frame(width: 22, height: 22)
                                                .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)
                                    }
                                    .padding(.horizontal, 10)
                                    .padding(.top, 5)
                                    .padding(.bottom, 2)

                                    if !session.windows.isEmpty {
                                        SidebarVerticalTabsList(
                                            host: host,
                                            session: session,
                                            isSessionSelected: isSel,
                                            vm: vm,
                                            enterCompactPane: enterCompactPane,
                                            onSelectTab: { vm.sessionSwitcherOpen = false }
                                        )
                                        .padding(.bottom, 4)
                                    }
                                } else {
                                    let badgeColor = statusBadgeColor(state: session.topStatusState, unseen: session.unseen, theme: theme)
                                    let stackEntries = buildSessionStackEntries(
                                        host: host,
                                        session: session,
                                        focusedBlockId: vm.focusedBlockId
                                    )
                                    let rowBg: Color = isSel ? Color(rgb: theme.sidebarActive) : Color.clear

                                    HStack(spacing: 8) {
                                        Button {
                                            vm.sessionSwitcherOpen = false
                                            vm.openSession(hostId: host.id, sessionId: session.sessionId, enterCompactPane: enterCompactPane)
                                        } label: {
                                            HStack(spacing: 8) {
                                                VerticalStackedSessionGlyphs(
                                                    entries: stackEntries,
                                                    theme: theme,
                                                    statusColor: badgeColor
                                                )
                                                Text(session.label)
                                                    .font(.system(size: 13, weight: isSel ? .semibold : .regular))
                                                    .foregroundStyle(isSel ? Color(rgb: theme.text) : Color(rgb: theme.textDim))
                                                    .lineLimit(1)
                                                Spacer(minLength: 4)
                                                if sessionHasWorkingPane(host: host, session: session) {
                                                    SessionWorkingDots(color: Color(rgb: theme.working))
                                                }
                                            }
                                            .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)

                                        if !session.windows.isEmpty {
                                            Text("\(session.windows.count)")
                                                .font(.system(size: 10.5))
                                                .foregroundStyle(Color(rgb: theme.textFaint))
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(Capsule().fill(Color(rgb: theme.sidebarHover)))
                                        }
                                    }
                                    .padding(.horizontal, 9)
                                    .frame(height: 36)
                                    .background(
                                        Capsule().fill(rowBg)
                                    )
                                }
                            }
                        }
                    }
                }
                .padding(10)
            }
        }
        .background(Color(rgb: theme.sidebarBg))
    }
}

private struct RecursiveSplitTreeView: View {
    let node: LayoutNodeState
    let host: HostState
    let session: SessionState
    let window: WindowViewState
    let anchorTiledBlockId: String?
    @ObservedObject var vm: RettyViewModel
    @ObservedObject var dragState: TabletDragState
    var keyboardVisible: Bool = false

    @State private var dragRatio: Double? = nil

    var body: some View {
        if let split = node.split {
            let isHorizontal = split.direction == "horizontal"
            let ratio = min(max(dragRatio ?? split.ratio, 0.15), 0.85)
            let dividerSize: CGFloat = 8

            GeometryReader { geo in
                if isHorizontal {
                    let avail = max(geo.size.width - dividerSize, 2)
                    let beforeW = avail * ratio
                    let afterW = avail - beforeW
                    HStack(spacing: 0) {
                        RecursiveSplitTreeView(
                            node: split.before,
                            host: host,
                            session: session,
                            window: window,
                            anchorTiledBlockId: anchorTiledBlockId,
                            vm: vm,
                            dragState: dragState,
                            keyboardVisible: keyboardVisible
                        )
                        .frame(width: beforeW)

                        ZStack {
                            Color.clear
                            RoundedRectangle(cornerRadius: 1)
                                .fill(Color(rgb: vm.theme.border))
                                .frame(width: 2, height: 28)
                        }
                        .frame(width: dividerSize)
                        .contentShape(Rectangle())
                        .gesture(
                            DragGesture()
                                .onChanged { val in
                                    let next = min(max((beforeW + val.translation.width) / avail, 0.15), 0.85)
                                    dragRatio = next
                                }
                                .onEnded { _ in
                                    if let finalRatio = dragRatio,
                                       let bId = split.before.lastBlockId(),
                                       let aId = split.after.firstBlockId() {
                                        vm.resizeSplitRatio(
                                            hostId: host.id,
                                            sessionId: session.sessionId,
                                            direction: split.direction,
                                            beforeBlockId: bId,
                                            afterBlockId: aId,
                                            ratio: finalRatio
                                        )
                                    }
                                    dragRatio = nil
                                }
                        )

                        RecursiveSplitTreeView(
                            node: split.after,
                            host: host,
                            session: session,
                            window: window,
                            anchorTiledBlockId: anchorTiledBlockId,
                            vm: vm,
                            dragState: dragState,
                            keyboardVisible: keyboardVisible
                        )
                        .frame(width: afterW)
                    }
                } else {
                    let avail = max(geo.size.height - dividerSize, 2)
                    let beforeH = avail * ratio
                    let afterH = avail - beforeH
                    VStack(spacing: 0) {
                        RecursiveSplitTreeView(
                            node: split.before,
                            host: host,
                            session: session,
                            window: window,
                            anchorTiledBlockId: anchorTiledBlockId,
                            vm: vm,
                            dragState: dragState,
                            keyboardVisible: keyboardVisible
                        )
                        .frame(height: beforeH)

                        ZStack {
                            Color.clear
                            RoundedRectangle(cornerRadius: 1)
                                .fill(Color(rgb: vm.theme.border))
                                .frame(width: 28, height: 2)
                        }
                        .frame(height: dividerSize)
                        .contentShape(Rectangle())
                        .gesture(
                            DragGesture()
                                .onChanged { val in
                                    let next = min(max((beforeH + val.translation.height) / avail, 0.15), 0.85)
                                    dragRatio = next
                                }
                                .onEnded { _ in
                                    if let finalRatio = dragRatio,
                                       let bId = split.before.lastBlockId(),
                                       let aId = split.after.firstBlockId() {
                                        vm.resizeSplitRatio(
                                            hostId: host.id,
                                            sessionId: session.sessionId,
                                            direction: split.direction,
                                            beforeBlockId: bId,
                                            afterBlockId: aId,
                                            ratio: finalRatio
                                        )
                                    }
                                    dragRatio = nil
                                }
                        )

                        RecursiveSplitTreeView(
                            node: split.after,
                            host: host,
                            session: session,
                            window: window,
                            anchorTiledBlockId: anchorTiledBlockId,
                            vm: vm,
                            dragState: dragState,
                            keyboardVisible: keyboardVisible
                        )
                        .frame(height: afterH)
                    }
                }
            }
        } else if let bid = node.blockId {
            TabletPaneCardView(
                host: host,
                session: session,
                window: window,
                blockId: bid,
                isZoomed: false,
                isFloating: false,
                anchorTiledBlockId: anchorTiledBlockId,
                vm: vm,
                dragState: dragState,
                keyboardVisible: keyboardVisible
            )
        }
    }
}

private struct TabletPaneCardView: View {
    let host: HostState
    let session: SessionState
    let window: WindowViewState
    let blockId: String
    let isZoomed: Bool
    let isFloating: Bool
    let anchorTiledBlockId: String?
    @ObservedObject var vm: RettyViewModel
    @ObservedObject var dragState: TabletDragState
    var keyboardVisible: Bool = false

    var body: some View {
        let theme = vm.theme
        let focused = vm.focusedBlockId == blockId
        let meta = host.blocks[blockId]
        let paneRef = session.orderedPanes.first { $0.blockId == blockId }
            ?? OrderedPaneRef(
                hostId: host.id,
                sessionId: session.sessionId,
                windowId: window.windowId,
                windowIndex: 0,
                windowCount: session.windows.count,
                windowTitle: window.label ?? L10n.tr("common.tab", lang: vm.appLanguage),
                blockId: blockId,
                paneTitle: meta?.title ?? blockId,
                program: meta?.program ?? "",
                pwd: meta?.pwd,
                statusState: meta?.statusState,
                unseen: meta?.unseen == true,
                isFloating: isFloating,
                paneIndexInWindow: 0,
                panesInWindow: 1,
                globalIndex: 0,
                totalPanes: 1
            )
        let glyph = meta?.glyph ?? "terminal"
        let isWorking = meta?.statusState == "working"
        let hasUnseen = (meta?.unseen == true) && !focused
        let workingEffect = vm.workingIconEffect
        let showWorkingGlow = isWorking && workingEffect != .off
        // Match macOS Retty: active working halo replaces the static working dot unless a higher-priority/unseen alert exists
        let badgeColor: Color? = {
            if showWorkingGlow && !hasUnseen { return nil }
            return statusBadgeColor(state: meta?.statusState, unseen: hasUnseen, theme: theme)
        }()
        let workingAccentRgb = programAccentColor(glyph: glyph, dark: theme.dark, fallback: theme.working)
        let useCutout = vm.paneIconCutout
        let borderColor: Color = {
            if isFloating {
                return focused ? Color(rgb: theme.accent) : Color(rgb: theme.border)
            }
            return theme.dark ? Color.white.opacity(0.095) : Color.black.opacity(0.08)
        }()

        let cardBody = VStack(spacing: 0) {
            // Exact macOS Retty Pane Header:
            // Cutout mode: 30pt height, indented past the 31pt top-left cutout pocket.
            // Classic mode: 34pt height with inline 20×20 icon + working glow.
            HStack(spacing: 8) {
                HStack(spacing: 7) {
                    if !useCutout {
                        ZStack {
                            if showWorkingGlow {
                                WorkingIconGlowView(
                                    effect: workingEffect,
                                    colorRgb: workingAccentRgb,
                                    isDark: theme.dark,
                                    size: 26
                                )
                            }
                            ProgramGlyphCard(
                                glyph: glyph,
                                theme: theme,
                                size: 20,
                                statusColor: badgeColor,
                                ringColor: Color(rgb: theme.paneBg)
                            )
                        }
                        .frame(width: 20, height: 20)
                    }
                    Text(paneRef.paneTitle)
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(focused ? Color(rgb: theme.text) : Color(rgb: theme.textDim))
                        .lineLimit(1)
                        .layoutPriority(1)
                    if let pwd = meta?.pwd, !pwd.isEmpty {
                        Text(pwd)
                            .font(.system(size: 12))
                            .foregroundStyle(Color(rgb: theme.textDim, alpha: 0.78))
                            .lineLimit(1)
                            .onTapGesture {
                                UIPasteboard.general.string = meta?.rawPwd ?? pwd
                            }
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                // Flush-right pane controls
                HStack(spacing: 2) {
                    if let branch = meta?.gitBranch, !branch.isEmpty {
                        let badgeBg = theme.dark ? Color.white.opacity(0.05) : Color.black.opacity(0.04)
                        HStack(spacing: 4) {
                            RettyIcons.gitBranch(color: Color(rgb: theme.textDim), size: 11.5)
                            Text((meta?.gitWorktreeCount ?? 0) > 1 ? "\(branch) (\(meta!.gitWorktreeCount))" : branch)
                                .font(.system(size: 10.5))
                                .foregroundStyle(Color(rgb: theme.textDim))
                                .lineLimit(1)
                        }
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2.5)
                        .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(badgeBg))
                        .padding(.trailing, 4)
                    }

                    let chatOn = vm.isAgentChatActive(hostId: host.id, blockId: blockId)
                    let hasAgent = meta?.agentChatKind != nil
                    if let agentKind = meta?.agentChatKind {
                        TerminalAgentUsageHeaderPill(
                            hostId: host.id,
                            sessionId: session.sessionId,
                            blockId: blockId,
                            agentKind: agentKind,
                            isWorking: isWorking,
                            isActive: true,
                            pollEnabled: !chatOn,
                            theme: theme
                        )
                        .padding(.trailing, 3)
                    }
                    if hasAgent || chatOn {
                        paneHeaderBtn {
                            withAnimation(.easeInOut(duration: 0.18)) {
                                vm.toggleAgentChat(hostId: host.id, blockId: blockId)
                            }
                        } content: {
                            Image(systemName: chatOn ? "terminal" : "bubble.left.and.text.bubble.right")
                                .font(.system(size: 12.5, weight: .medium))
                                .foregroundStyle(Color(rgb: theme.accent))
                        }
                    }

                    paneHeaderBtn {
                        vm.splitPane(hostId: host.id, sessionId: session.sessionId, blockId: blockId, direction: "horizontal")
                    } content: {
                        RettyIcons.splitRight(color: Color(rgb: theme.textDim), size: 14)
                    }

                    paneHeaderBtn {
                        vm.splitPane(hostId: host.id, sessionId: session.sessionId, blockId: blockId, direction: "vertical")
                    } content: {
                        RettyIcons.splitDown(color: Color(rgb: theme.textDim), size: 14)
                    }

                    paneHeaderBtn {
                        if isFloating {
                            vm.unfloatPane(hostId: host.id, sessionId: session.sessionId, blockId: blockId, targetBlockId: anchorTiledBlockId)
                        } else {
                            vm.floatPane(hostId: host.id, sessionId: session.sessionId, windowId: window.windowId, blockId: blockId)
                        }
                    } content: {
                        RettyIcons.floatToggle(isFloating: isFloating, color: Color(rgb: theme.textDim), size: 14)
                    }

                    paneHeaderBtn {
                        vm.zoomPane(hostId: host.id, sessionId: session.sessionId, blockId: blockId)
                    } content: {
                        RettyIcons.zoom(
                            zoomed: isZoomed,
                            color: isZoomed ? Color(rgb: theme.accent) : Color(rgb: theme.textDim),
                            size: 13.5
                        )
                    }

                    paneHeaderBtn {
                        vm.closePane(hostId: host.id, sessionId: session.sessionId, blockId: blockId)
                    } content: {
                        RettyIcons.close(color: Color(rgb: theme.textDim), size: 12.5)
                    }
                }
                .fixedSize(horizontal: true, vertical: false)
            }
            .frame(height: useCutout ? PaneCutoutMetrics.headerHeight : 34)
            .padding(.bottom, useCutout ? max(PaneCutoutMetrics.notchSize - PaneCutoutMetrics.headerHeight, 0) : 0)
            .padding(.leading, useCutout ? (PaneCutoutMetrics.notchSize + 10) : 10)
            .padding(.trailing, 8)
            .background(Color(rgb: useCutout ? theme.paneBg : theme.paneHeaderBg))
            .contentShape(Rectangle())
            .onTapGesture {
                vm.focusPane(hostId: host.id, sessionId: session.sessionId, windowId: window.windowId, blockId: blockId)
            }
            .simultaneousGesture(
                LongPressGesture(minimumDuration: 0.25)
                    .sequenced(before: DragGesture(minimumDistance: 0, coordinateSpace: .named("RettyTabletWorkspace")))
                    .onChanged { value in
                        guard !isFloating && !isZoomed else { return }
                        switch value {
                        case .second(true, let drag):
                            if dragState.active == nil {
                                UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                            }
                            let loc = drag?.location ?? dragState.paneFrames[blockId]?.origin ?? .zero
                            dragState.updatePaneDrag(
                                hostId: host.id,
                                sessionId: session.sessionId,
                                sourceWindowId: window.windowId,
                                blockId: blockId,
                                title: paneRef.paneTitle,
                                glyph: glyph,
                                location: loc
                            )
                        default:
                            break
                        }
                    }
                    .onEnded { _ in
                        dragState.finishPaneDrag(session: session, vm: vm)
                    }
            )

            if vm.isAgentChatActive(hostId: host.id, blockId: blockId) {
                AgentChatView(
                    vm: vm,
                    pane: paneRef,
                    blockMeta: meta,
                    theme: theme,
                    lang: vm.appLanguage,
                    isActive: focused,
                    showUsageFooter: false,
                    onSwitchToTerminal: {
                        withAnimation(.easeInOut(duration: 0.18)) {
                            vm.setAgentChatActive(false, hostId: host.id, blockId: blockId)
                        }
                    },
                    onOpenImagePath: { path in
                        vm.openTerminalLink(
                            hostId: host.id,
                            blockId: blockId,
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
                .id("chat:\(host.id):\(blockId)")
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                LiveTerminalView(
                    pane: paneRef,
                    isActive: focused,
                    resizeEvenWhenInactive: true,
                    peerOwner: meta?.peerOwner,
                    theme: theme,
                    lang: vm.appLanguage,
                    fitWidth: true,
                    smoothScrolling: vm.smoothScrolling,
                    copyOnSelect: vm.copyOnSelect,
                    selectionActive: vm.selectionActive && focused,
                    keyboardVisible: keyboardVisible,
                    fontSizePt: vm.workspace.fontSize,
                    ctrlArmed: vm.ctrlArmed,
                    altArmed: vm.altArmed,
                    inputFieldEnabled: vm.terminalInputField,
                    onConsumeStickyMods: {
                        vm.ctrlArmed = false
                        vm.altArmed = false
                    },
                    onSelectionModeChanged: { active in
                        if active && !focused {
                            vm.focusPane(hostId: host.id, sessionId: session.sessionId, windowId: window.windowId, blockId: blockId)
                        }
                        vm.selectionActive = active
                    },
                    onTextCopied: { _ in
                        vm.showToast(L10n.tr("pane.copied", lang: vm.appLanguage))
                    },
                    onToastMessage: { msg in
                        vm.showToast(msg)
                    },
                    onFontSizeChanged: { vm.setFontSize($0) },
                    onFocusRequested: {
                        if !focused {
                            vm.focusPane(hostId: host.id, sessionId: session.sessionId, windowId: window.windowId, blockId: blockId)
                        }
                    },
                    onInterceptImeRequest: vm.terminalInputField ? {
                        NotificationCenter.default.post(name: .rettyTerminalFocusInputField, object: nil)
                    } : nil,
                    onToggleCtrl: { vm.ctrlArmed.toggle() },
                    onToggleAlt: { vm.altArmed.toggle() },
                    onToggleInputField: {
                        let next = !vm.terminalInputField
                        vm.terminalInputField = next
                        if next {
                            NotificationCenter.default.post(name: .rettyTerminalFocusInputField, object: nil)
                        } else {
                            NotificationCenter.default.post(
                                name: .rettyTerminalFocusDirectSurface,
                                object: "\(host.id):\(blockId)"
                            )
                        }
                    },
                    onClearTerminal: {
                        vm.clearPane(hostId: host.id, sessionId: session.sessionId, blockId: blockId)
                    },
                    onOpenTerminalLink: { link in
                        vm.openTerminalLink(hostId: host.id, blockId: blockId, link: link)
                    },
                    onOpenKittyImage: { image, title in
                        vm.openKittyImage(image, title: title)
                    }
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }

        let isBeingDragged: Bool = {
            if case let .pane(_, _, _, bid, _, _, _, _, _, _, _) = dragState.active {
                return bid == blockId
            }
            return false
        }()

        Group {
            if useCutout {
                ZStack(alignment: .topLeading) {
                    cardBody
                        .background(Color(rgb: theme.paneBg))
                        .clipShape(NotchedPaneShape())
                        .overlay(
                            NotchedPaneShape(inset: 0.5)
                                .stroke(borderColor, lineWidth: 1.0)
                        )
                        .shadow(
                            color: Color.black.opacity(theme.dark ? (isFloating ? 0.34 : 0.16) : (isFloating ? 0.14 : 0.06)),
                            radius: isFloating ? 10 : 3.5,
                            x: 0,
                            y: isFloating ? 5 : 1.5
                        )

                    if showWorkingGlow {
                        WorkingIconGlowView(
                            effect: workingEffect,
                            colorRgb: workingAccentRgb,
                            isDark: theme.dark,
                            size: PaneCutoutMetrics.cornerIconSize + 6
                        )
                        .offset(
                            x: PaneCutoutMetrics.cornerIconInset - 3,
                            y: PaneCutoutMetrics.cornerIconInset - 3
                        )
                    }

                    ProgramGlyphCard(
                        glyph: glyph,
                        theme: theme,
                        size: PaneCutoutMetrics.cornerIconSize,
                        statusColor: badgeColor,
                        ringColor: Color(rgb: theme.workspaceBg)
                    )
                    .shadow(
                        color: Color.black.opacity(theme.dark ? 0.28 : 0.12),
                        radius: 2,
                        x: 0,
                        y: 1
                    )
                    .offset(
                        x: PaneCutoutMetrics.cornerIconInset,
                        y: PaneCutoutMetrics.cornerIconInset
                    )
                }
            } else {
                cardBody
                    .clipShape(RoundedRectangle(cornerRadius: PaneCutoutMetrics.cornerRadius, style: .continuous))
                    .background(
                        RoundedRectangle(cornerRadius: PaneCutoutMetrics.cornerRadius, style: .continuous)
                            .fill(Color(rgb: theme.paneBg))
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: PaneCutoutMetrics.cornerRadius, style: .continuous)
                            .stroke(borderColor, lineWidth: 1.0)
                    )
                    .shadow(
                        color: Color.black.opacity(theme.dark ? (isFloating ? 0.34 : 0.14) : (isFloating ? 0.14 : 0.06)),
                        radius: isFloating ? 10 : 3,
                        x: 0,
                        y: isFloating ? 5 : 1
                    )
            }
        }
        .opacity(isBeingDragged ? 0.45 : 1.0)
        .background(
            GeometryReader { paneGeo in
                Color.clear.preference(
                    key: PaneFramePreferenceKey.self,
                    value: isFloating ? [:] : [blockId: paneGeo.frame(in: .named("RettyTabletWorkspace"))]
                )
            }
        )
    }

    private func paneHeaderBtn<C: View>(action: @escaping () -> Void, @ViewBuilder content: () -> C) -> some View {
        Button(action: action) {
            content()
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
