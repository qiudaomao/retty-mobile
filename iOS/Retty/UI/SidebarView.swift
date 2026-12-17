import SwiftUI

/// Native iOS Level 1 Sessions Screen (Compact / iPhone):
/// - Transparent native `NavigationStack` navigation bar with "Retty" title + Eye & Add Host toolbar buttons.
/// - Native iOS HIG sizing (40pt vertical stacked session cards, 17pt titles, 13.5pt subtitles, inset grouped cards).
/// - Apple Mail-style floating Liquid Glass bottom bar (floating Glass Search pill + Glass Settings circle button).
struct PhoneSessionsView: View {
    @ObservedObject var vm: RettyViewModel

    var body: some View {
        let theme = vm.theme
        let lang = vm.appLanguage
        let query = vm.sidebarFilter.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let waitingCount = vm.workspace.waitingItems.filter { $0.state == "blocked" || $0.state == "error" }.count

        ZStack {
            Color(rgb: theme.workspaceBg).ignoresSafeArea()

            if vm.workspace.hosts.isEmpty {
                VStack(spacing: 14) {
                    Spacer()
                    RettyIcons.globe(color: Color(rgb: theme.textFaint), size: 42)
                    Text(L10n.tr("hosts.empty_title", lang: lang))
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(Color(rgb: theme.text))
                    Text(L10n.tr("hosts.empty_subtitle", lang: lang))
                        .font(.system(size: 15))
                        .foregroundStyle(Color(rgb: theme.textDim))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 36)
                    Button {
                        vm.openAddHostDialog()
                    } label: {
                        HStack(spacing: 8) {
                            RettyIcons.plus(color: .white, size: 16)
                            Text(L10n.tr("hosts.add_host", lang: lang))
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(.white)
                        }
                        .padding(.horizontal, 22)
                        .padding(.vertical, 12)
                        .background(Capsule().fill(Color(rgb: theme.accent)))
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 6)
                    Spacer()
                }
                .padding(.bottom, 70)
            } else {
                List {
                    ForEach(vm.workspace.hosts) { host in
                        let collapsed = vm.collapsedHosts.contains(host.id)
                        let filteredSessions: [SessionState] = {
                            guard !query.isEmpty else { return host.sessions }
                            return host.sessions.filter { s in
                                host.label.lowercased().contains(query)
                                    || s.label.lowercased().contains(query)
                                    || s.orderedPanes.contains { p in
                                        p.paneTitle.lowercased().contains(query)
                                            || p.program.lowercased().contains(query)
                                            || (p.pwd?.lowercased().contains(query) == true)
                                    }
                            }
                        }()

                        Section {
                            if !collapsed {
                                if host.status != "online",
                                   vm.hostErrorTimedOut.contains(host.id),
                                   let err = host.error, !err.isEmpty {
                                    Text(err)
                                        .font(.system(size: 13))
                                        .foregroundStyle(Color(rgb: theme.error))
                                        .listRowBackground(Color(rgb: theme.error, alpha: 0.10))
                                        .listRowSeparator(.hidden)
                                }

                                ForEach(filteredSessions) { session in
                                    let isSelected = vm.selectedHostId == host.id && vm.selectedSessionId == session.sessionId
                                    PhoneSessionRow(
                                        host: host,
                                        session: session,
                                        focusedBlockId: vm.focusedBlockId,
                                        selected: isSelected,
                                        theme: theme,
                                        lang: lang,
                                        onTap: {
                                            vm.openSession(hostId: host.id, sessionId: session.sessionId, enterCompactPane: true)
                                        },
                                        onRename: {
                                            vm.renameTarget = .session(hostId: host.id, sessionId: session.sessionId, current: session.label)
                                        },
                                        onClose: {
                                            vm.closeSession(hostId: host.id, sessionId: session.sessionId)
                                        }
                                    )
                                    .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                                    .listRowBackground(Color(rgb: theme.sidebarBg))
                                    .listRowSeparatorTint(Color(rgb: theme.borderSubtle))
                                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                        Button(role: .destructive) {
                                            vm.closeSession(hostId: host.id, sessionId: session.sessionId)
                                        } label: {
                                            Label(L10n.tr("common.delete", lang: lang), systemImage: "trash")
                                        }

                                        Button {
                                            vm.renameTarget = .session(hostId: host.id, sessionId: session.sessionId, current: session.label)
                                        } label: {
                                            Label(L10n.tr("common.rename", lang: lang), systemImage: "pencil")
                                        }
                                        .tint(Color(rgb: theme.accent))
                                    }
                                }
                            }
                        } header: {
                            PhoneHostHeaderRow(
                                host: host,
                                collapsed: collapsed,
                                errorTimedOut: vm.hostErrorTimedOut.contains(host.id),
                                theme: theme,
                                onToggle: { vm.toggleHostCollapsed(host.id) },
                                onNewSession: { vm.newSession(hostId: host.id) },
                                onReconnect: { vm.reconnectHost(host.id) },
                                onEdit: { vm.openEditHostDialog(host) }
                            )
                            .textCase(nil)
                            .listRowInsets(EdgeInsets(top: 6, leading: 4, bottom: 4, trailing: 4))
                        }
                    }
                }
                .listStyle(.insetGrouped)
                .scrollContentBackground(.hidden)
                .scrollDismissesKeyboard(.interactively)
                .environment(\.defaultMinListRowHeight, 10)
            }
        }
        .navigationBarTitleDisplayMode(.inline)
        .toolbarBackground(.hidden, for: .navigationBar)
        .toolbar {
            if #available(iOS 26.0, *) {
                ToolbarItem(placement: .topBarLeading) {
                    phoneTitleHeader(theme: theme)
                }
                .sharedBackgroundVisibility(.hidden)
            } else {
                ToolbarItem(placement: .topBarLeading) {
                    phoneTitleHeader(theme: theme)
                }
            }
        }
        // Floating Apple Mail-style Liquid Glass bottom bar: [Eye] [Search pill] [Settings]
        .safeAreaInset(edge: .bottom) {
            HStack(spacing: 10) {
                Button {
                    vm.waitingSheetOpen = true
                } label: {
                    ZStack(alignment: .topTrailing) {
                        RettyIcons.eye(
                            color: waitingCount > 0 ? Color(rgb: theme.blocked) : Color(rgb: theme.text),
                            size: 20
                        )
                        if waitingCount > 0 {
                            Circle()
                                .fill(Color(rgb: theme.blocked))
                                .frame(width: 7, height: 7)
                                .offset(x: 3, y: -2)
                        }
                    }
                    .frame(width: 48, height: 48)
                    .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .rettyGlassCircle()

                HStack(spacing: 10) {
                    RettyIcons.search(color: Color(rgb: theme.textDim), size: 17)
                    TextField(L10n.tr("common.search", lang: lang), text: $vm.sidebarFilter)
                        .font(.system(size: 16))
                        .foregroundStyle(Color(rgb: theme.text))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    if !vm.sidebarFilter.isEmpty {
                        Button {
                            vm.sidebarFilter = ""
                        } label: {
                            RettyIcons.close(color: Color(rgb: theme.textDim), size: 13)
                                .frame(width: 24, height: 24)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 16)
                .frame(height: 48)
                .rettyGlassCapsule()

                Button {
                    vm.settingsSheetOpen = true
                } label: {
                    RettyIcons.settings(color: Color(rgb: theme.text), size: 20)
                        .frame(width: 48, height: 48)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .rettyGlassCircle()
            }
            .padding(.horizontal, 16)
            .padding(.top, 6)
            .padding(.bottom, 10)
        }
    }

    private func phoneTitleHeader(theme: ThemePalette) -> some View {
        HStack(spacing: 8) {
            Image("RettyDino")
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: 26, height: 26)
            Text("Retty")
                .font(.system(size: 24, weight: .bold))
                .foregroundStyle(Color(rgb: theme.text))
                .lineLimit(1)
        }
        .fixedSize()
        .allowsHitTesting(false)
    }
}

/// Host connection indicator dot: solid green when online, smoothly breathing yellow while
/// connecting/reconnecting during the disconnect grace window, and steady yellow after timeout.
private struct HostStatusDot: View {
    let status: String
    let errorTimedOut: Bool
    let theme: ThemePalette
    let size: CGFloat

    var body: some View {
        if status == "online" {
            Circle()
                .fill(Color(rgb: theme.online))
                .frame(width: size, height: size)
        } else if !errorTimedOut {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                let breath = 0.5 - 0.5 * cos((t.truncatingRemainder(dividingBy: 1.8) / 1.8) * .pi * 2.0)
                ZStack {
                    Circle()
                        .fill(Color(rgb: theme.blocked, alpha: 0.18 + 0.34 * breath))
                        .frame(width: size + 4.5 + 2.5 * breath, height: size + 4.5 + 2.5 * breath)
                    Circle()
                        .fill(Color(rgb: theme.blocked, alpha: 0.55 + 0.45 * breath))
                        .frame(width: size, height: size)
                }
            }
            .frame(width: size, height: size)
        } else {
            Circle()
                .fill(Color(rgb: theme.error))
                .frame(width: size, height: size)
        }
    }
}

private struct PhoneHostHeaderRow: View {
    let host: HostState
    let collapsed: Bool
    let errorTimedOut: Bool
    let theme: ThemePalette
    let onToggle: () -> Void
    let onNewSession: () -> Void
    let onReconnect: () -> Void
    let onEdit: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button(action: onToggle) {
                HStack(spacing: 8) {
                    ZStack(alignment: .bottomTrailing) {
                        RettyIcons.globe(
                            color: host.status == "online" ? Color(rgb: theme.textDim) : Color(rgb: theme.textFaint),
                            size: 17
                        )
                        HostStatusDot(
                            status: host.status,
                            errorTimedOut: errorTimedOut,
                            theme: theme,
                            size: 7
                        )
                        .offset(x: 1.5, y: 1.5)
                    }
                    .frame(width: 24, height: 24)

                    Text(host.label)
                        .font(.system(size: 14.5, weight: .semibold))
                        .foregroundStyle(Color(rgb: theme.textDim))
                        .lineLimit(1)

                    if collapsed && !host.sessions.isEmpty {
                        Text("\(host.sessions.count)")
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(Color(rgb: theme.textFaint))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(Color(rgb: theme.sidebarHover)))
                    }

                    if host.backend == "herdr-core" {
                        Text("HC")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(Color(rgb: theme.textFaint))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 2)
                            .background(RoundedRectangle(cornerRadius: 5).fill(Color(rgb: theme.sidebarHover)))
                    }

                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button(action: onEdit) {
                RettyIcons.edit(color: Color(rgb: theme.textDim), size: 15.5)
                    .frame(width: 34, height: 34)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button(action: host.status == "online" ? onNewSession : onReconnect) {
                Group {
                    if host.status == "online" {
                        RettyIcons.plus(color: Color(rgb: theme.textDim), size: 16.5)
                    } else {
                        RettyIcons.refresh(color: Color(rgb: theme.textDim), size: 15.5)
                    }
                }
                .frame(width: 34, height: 34)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 4)
    }
}

private struct PhoneSessionRow: View {
    let host: HostState
    let session: SessionState
    let focusedBlockId: String?
    let selected: Bool
    let theme: ThemePalette
    let lang: AppLanguage
    let onTap: () -> Void
    let onRename: () -> Void
    let onClose: () -> Void

    private var stackEntries: [SessionStackEntry] {
        buildSessionStackEntries(host: host, session: session, focusedBlockId: focusedBlockId)
    }

    var body: some View {
        let badgeColor = statusBadgeColor(state: session.topStatusState, unseen: session.unseen, theme: theme)
        let paneCount = session.orderedPanes.count
        let subtitle = session.topStatusTitle
            ?? session.orderedPanes.first?.pwd
            ?? L10n.fmt("common.tabs_panes_count", lang: lang, session.windows.count, paneCount)

        Button(action: onTap) {
            HStack(spacing: 12) {
                VerticalStackedSessionGlyphs(
                    entries: stackEntries,
                    theme: theme,
                    statusColor: badgeColor,
                    slotWidth: 34
                )

                VStack(alignment: .leading, spacing: 2) {
                    Text(session.label)
                        .font(.system(size: 15.5, weight: .semibold))
                        .foregroundStyle(Color(rgb: theme.text))
                        .lineLimit(1)
                    Text(subtitle)
                        .font(.system(size: 12.5))
                        .foregroundStyle(Color(rgb: theme.textDim))
                        .lineLimit(1)
                }

                Spacer(minLength: 6)

                if sessionHasWorkingPane(host: host, session: session) {
                    SessionWorkingDots(color: Color(rgb: theme.working))
                }

                Text("\(paneCount)")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(Color(rgb: theme.textDim))
                    .padding(.horizontal, 7.5)
                    .padding(.vertical, 2.5)
                    .background(
                        Capsule()
                            .fill(Color(rgb: theme.sidebarHover))
                    )

                Image(systemName: "chevron.right")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Color(rgb: theme.textFaint))
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 8.5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button(L10n.tr("session.rename", lang: lang), action: onRename)
            Button(L10n.tr("session.close", lang: lang), role: .destructive, action: onClose)
        }
    }
}

private func sessionHasWorkingPane(host: HostState, session: SessionState) -> Bool {
    if session.topStatusState == "working" { return true }
    return session.orderedPanes.contains { p in
        p.statusState == "working" || host.blocks[p.blockId]?.statusState == "working"
    }
}

/// Exact macOS Retty sidebar pulsing `"···"` indicator (`sidebar.rs:31-36 & 526-538`)
/// shown whenever any pane/tab in the session has an active working agent.
private struct SessionWorkingDots: View {
    let color: Color

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
            let elapsed = timeline.date.timeIntervalSinceReferenceDate
            let delta = (elapsed.truncatingRemainder(dividingBy: 1.2)) / 1.2
            let alpha = 0.35 + 0.65 * abs(sin(delta * .pi * 2.0))
            Text("···")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(color)
                .opacity(alpha)
                .frame(minWidth: 18)
        }
    }
}

private func buildSessionStackEntries(
    host: HostState,
    session: SessionState,
    focusedBlockId: String?
) -> [SessionStackEntry] {
    if !session.orderedPanes.isEmpty {
        return session.orderedPanes.map { p in
            let meta = host.blocks[p.blockId]
            let prio: Int = {
                switch meta?.statusState {
                case "blocked": return 5
                case "error": return 4
                case "working": return 3
                default:
                    if meta?.unseen == true { return 2 }
                    if meta?.statusState == "done" { return 1 }
                    return 0
                }
            }()
            return SessionStackEntry(
                glyph: meta?.glyph ?? "terminal",
                statusPriority: prio,
                isActive: p.blockId == focusedBlockId,
                lastActivityMs: meta?.lastActivityMs ?? 0
            )
        }
    }
    return (session.glyphs.isEmpty ? ["terminal"] : session.glyphs)
        .map { SessionStackEntry(glyph: $0, statusPriority: 0, isActive: false, lastActivityMs: 0) }
}

/// Wide / iPad Left Sidebar matching macOS Retty (`src/ui/workspace/sidebar.rs`):
/// Eye (Waiting) lives in the top bar and Settings lives in the bottom footer — strictly sidebar only.
struct SidebarView: View {
    @ObservedObject var vm: RettyViewModel
    let isCompact: Bool

    var body: some View {
        let theme = vm.theme
        let lang = vm.appLanguage
        let query = vm.sidebarFilter.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let waitingCount = vm.workspace.waitingItems.filter { $0.state == "blocked" || $0.state == "error" }.count

        Group {
            // Hosts -> Sessions list (or empty state)
            if vm.workspace.hosts.isEmpty {
                VStack(spacing: 10) {
                    Spacer()
                    Text(L10n.tr("hosts.empty_title", lang: lang))
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(Color(rgb: theme.text))
                    Text(L10n.tr("hosts.empty_subtitle", lang: lang))
                        .font(.system(size: 12.5))
                        .foregroundStyle(Color(rgb: theme.textDim))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 20)
                    Button {
                        vm.openAddHostDialog()
                    } label: {
                        HStack(spacing: 6) {
                            RettyIcons.plus(color: .white, size: 13.5)
                            Text(L10n.tr("hosts.add_host", lang: lang))
                                .font(.system(size: 13.5, weight: .medium))
                                .foregroundStyle(.white)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 9)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color(rgb: theme.accent))
                        )
                    }
                    .buttonStyle(.plain)
                    .padding(.top, 6)
                    Spacer()
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List {
                    ForEach(vm.workspace.hosts) { host in
                        let collapsed = vm.collapsedHosts.contains(host.id)
                        let filteredSessions: [SessionState] = {
                            guard !query.isEmpty else { return host.sessions }
                            return host.sessions.filter { s in
                                host.label.lowercased().contains(query)
                                    || s.label.lowercased().contains(query)
                                    || s.orderedPanes.contains { p in
                                        p.paneTitle.lowercased().contains(query)
                                            || p.program.lowercased().contains(query)
                                            || (p.pwd?.lowercased().contains(query) == true)
                                    }
                            }
                        }()

                        HostHeaderRow(
                            host: host,
                            collapsed: collapsed,
                            errorTimedOut: vm.hostErrorTimedOut.contains(host.id),
                            theme: theme,
                            onToggle: { vm.toggleHostCollapsed(host.id) },
                            onNewSession: { vm.newSession(hostId: host.id) },
                            onReconnect: { vm.reconnectHost(host.id) },
                            onEdit: { vm.openEditHostDialog(host) }
                        )
                        .listRowInsets(EdgeInsets(top: 2, leading: 8, bottom: 2, trailing: 8))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)

                        if !collapsed {
                            if host.status != "online",
                               vm.hostErrorTimedOut.contains(host.id),
                               let err = host.error, !err.isEmpty {
                                Text(err)
                                    .font(.system(size: 11))
                                    .foregroundStyle(Color(rgb: theme.error))
                                    .lineLimit(4)
                                    .listRowInsets(EdgeInsets(top: 0, leading: 34, bottom: 6, trailing: 14))
                                    .listRowBackground(Color.clear)
                                    .listRowSeparator(.hidden)
                            }
                            ForEach(filteredSessions) { session in
                                let isSelected = vm.selectedHostId == host.id && vm.selectedSessionId == session.sessionId
                                SessionRow(
                                    host: host,
                                    session: session,
                                    focusedBlockId: vm.focusedBlockId,
                                    selected: isSelected,
                                    theme: theme,
                                    lang: lang,
                                    onTap: {
                                        vm.openSession(hostId: host.id, sessionId: session.sessionId, enterCompactPane: isCompact)
                                    },
                                    onRename: {
                                        vm.renameTarget = .session(hostId: host.id, sessionId: session.sessionId, current: session.label)
                                    },
                                    onClose: {
                                        vm.closeSession(hostId: host.id, sessionId: session.sessionId)
                                    }
                                )
                                .listRowInsets(EdgeInsets(top: 1, leading: 8, bottom: 1, trailing: 8))
                                .listRowBackground(Color.clear)
                                .listRowSeparator(.hidden)
                                .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                    Button(role: .destructive) {
                                        vm.closeSession(hostId: host.id, sessionId: session.sessionId)
                                    } label: {
                                        Label(L10n.tr("common.delete", lang: lang), systemImage: "trash")
                                    }

                                    Button {
                                        vm.renameTarget = .session(hostId: host.id, sessionId: session.sessionId, current: session.label)
                                    } label: {
                                        Label(L10n.tr("common.rename", lang: lang), systemImage: "pencil")
                                    }
                                    .tint(Color(rgb: theme.accent))
                                }
                            }
                        }
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
                .environment(\.defaultMinListRowHeight, 10)
            }
        }
        .background(Color(rgb: theme.sidebarBg).ignoresSafeArea(edges: .vertical))
        // Transparent floating top header: [Dino] Retty      [Eye] [⌘] [Sidebar]
        .safeAreaInset(edge: .top) {
            HStack(spacing: 6) {
                HStack(spacing: 6) {
                    Image("RettyDino")
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .frame(width: 22, height: 22)
                        .opacity(0.88)
                    Text("Retty")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Color(rgb: theme.text, alpha: 0.68))
                }
                .padding(.leading, 4)

                Spacer()

                // Eye (Waiting & Activity) — glass circle
                Button {
                    vm.waitingSheetOpen = true
                } label: {
                    ZStack(alignment: .topTrailing) {
                        RettyIcons.eye(
                            color: waitingCount > 0 ? Color(rgb: theme.blocked) : Color(rgb: theme.text),
                            size: 15.5
                        )
                        if waitingCount > 0 {
                            Circle()
                                .fill(Color(rgb: theme.blocked))
                                .frame(width: 6.5, height: 6.5)
                                .offset(x: 2.5, y: -2.5)
                        }
                    }
                    .frame(width: 34, height: 34)
                    .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .rettyGlassCircle()

                // ⌘ Command icon — opens macOS-style Action Menu & Shortcuts (glass circle)
                if !isCompact {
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

                    // Show / Hide Sidebar button to the right of Action Menu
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
                }
            }
            .frame(height: 48)
            .padding(.horizontal, 10)
            .background(Color.clear)
        }
        // Floating Liquid Glass bottom bar (matching iPhone Apple Mail-style glass pills)
        .safeAreaInset(edge: .bottom) {
            HStack(spacing: 8) {
                HStack(spacing: 7) {
                    RettyIcons.search(color: Color(rgb: theme.textDim), size: 14)
                    TextField(L10n.tr("common.filter", lang: lang), text: $vm.sidebarFilter)
                        .font(.system(size: 13.5))
                        .foregroundStyle(Color(rgb: theme.text))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    if !vm.sidebarFilter.isEmpty {
                        Button {
                            vm.sidebarFilter = ""
                        } label: {
                            RettyIcons.close(color: Color(rgb: theme.textDim), size: 11)
                                .frame(width: 20, height: 20)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
                .frame(height: 38)
                .rettyGlassCapsule()

                Button {
                    vm.settingsSheetOpen = true
                } label: {
                    RettyIcons.settings(color: Color(rgb: theme.text), size: 16)
                        .frame(width: 38, height: 38)
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .rettyGlassCircle()
            }
            .padding(.horizontal, 10)
            .padding(.top, 6)
            .padding(.bottom, 10)
        }
    }
}

private struct HostHeaderRow: View {
    let host: HostState
    let collapsed: Bool
    let errorTimedOut: Bool
    let theme: ThemePalette
    let onToggle: () -> Void
    let onNewSession: () -> Void
    let onReconnect: () -> Void
    let onEdit: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            Button(action: onToggle) {
                HStack(spacing: 7) {
                    ZStack(alignment: .bottomTrailing) {
                        RettyIcons.globe(
                            color: host.status == "online" ? Color(rgb: theme.textDim) : Color(rgb: theme.textFaint),
                            size: 13.5
                        )
                        HostStatusDot(
                            status: host.status,
                            errorTimedOut: errorTimedOut,
                            theme: theme,
                            size: 6
                        )
                        .offset(x: 1, y: 1)
                    }
                    .frame(width: 20, height: 20)

                    Text(host.label)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color(rgb: theme.textDim))
                        .lineLimit(1)

                    if collapsed && !host.sessions.isEmpty {
                        Text("\(host.sessions.count)")
                            .font(.system(size: 10))
                            .foregroundStyle(Color(rgb: theme.textFaint))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Capsule().fill(Color(rgb: theme.sidebarHover)))
                    }

                    if host.backend == "herdr-core" {
                        Text("HC")
                            .font(.system(size: 9, weight: .bold))
                            .foregroundStyle(Color(rgb: theme.textFaint))
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(RoundedRectangle(cornerRadius: 4).fill(Color(rgb: theme.sidebarHover)))
                    }

                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button(action: onEdit) {
                RettyIcons.edit(color: Color(rgb: theme.textFaint), size: 12.5)
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button(action: host.status == "online" ? onNewSession : onReconnect) {
                Group {
                    if host.status == "online" {
                        RettyIcons.plus(color: Color(rgb: theme.textDim), size: 13)
                    } else {
                        RettyIcons.refresh(color: Color(rgb: theme.textDim), size: 12.5)
                    }
                }
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 5)
    }
}

private struct SessionRow: View {
    let host: HostState
    let session: SessionState
    let focusedBlockId: String?
    let selected: Bool
    let theme: ThemePalette
    let lang: AppLanguage
    let onTap: () -> Void
    let onRename: () -> Void
    let onClose: () -> Void

    private var stackEntries: [SessionStackEntry] {
        buildSessionStackEntries(host: host, session: session, focusedBlockId: focusedBlockId)
    }

    var body: some View {
        let badgeColor = statusBadgeColor(state: session.topStatusState, unseen: session.unseen, theme: theme)
        let paneCount = session.orderedPanes.count
        let subtitle = session.topStatusTitle
            ?? session.orderedPanes.first?.pwd
            ?? L10n.fmt("common.tabs_panes_count", lang: lang, session.windows.count, paneCount)

        Button(action: onTap) {
            HStack(spacing: 8) {
                VerticalStackedSessionGlyphs(
                    entries: stackEntries,
                    theme: theme,
                    statusColor: badgeColor
                )

                VStack(alignment: .leading, spacing: 2) {
                    Text(session.label)
                        .font(.system(size: 13.5, weight: selected ? .semibold : .medium))
                        .foregroundStyle(Color(rgb: theme.text))
                        .lineLimit(1)
                    Text(subtitle)
                        .font(.system(size: 11))
                        .foregroundStyle(Color(rgb: theme.textDim))
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                if sessionHasWorkingPane(host: host, session: session) {
                    SessionWorkingDots(color: Color(rgb: theme.working))
                }

                Text("\(paneCount)")
                    .font(.system(size: 11))
                    .foregroundStyle(Color(rgb: theme.textFaint))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                            .fill(Color(rgb: theme.sidebarHover))
                    )
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 7)
            .background(
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(selected ? Color(rgb: theme.sidebarActive) : Color.clear)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button(L10n.tr("session.rename", lang: lang), action: onRename)
            Button(L10n.tr("session.close", lang: lang), role: .destructive, action: onClose)
        }
    }
}
