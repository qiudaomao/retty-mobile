import SwiftUI

/// Native iOS Level 1 Sessions Screen (Compact / iPhone):
/// - Transparent native `NavigationStack` navigation bar with "Retty" title + Eye & Add Host toolbar buttons.
/// - Native iOS HIG sizing (40pt vertical stacked session cards, 17pt titles, 13.5pt subtitles, inset grouped cards).
/// - Apple Mail-style floating Liquid Glass bottom bar (floating Glass Search pill + Glass Settings circle button).
struct PhoneSessionsView: View {
    @ObservedObject var vm: RettyViewModel
    @State private var collapsedSessions: Set<String> = []

    private func toggleSessionCollapsed(_ key: String) {
        if collapsedSessions.contains(key) {
            collapsedSessions.remove(key)
        } else {
            collapsedSessions.insert(key)
        }
    }

    var body: some View {
        let theme = vm.theme
        let lang = vm.appLanguage
        let query = vm.sidebarFilter.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let waitingCount = vm.workspace.waitingItems.filter { $0.state == "blocked" || $0.state == "error" }.count
        let cardBg = theme.dark ? Color.white.opacity(0.06) : Color(rgb: theme.paneBg)
        let rowDividerColor = theme.dark ? Color.white.opacity(0.09) : Color.black.opacity(0.08)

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

                        if vm.verticalTabs {
                            // Official Rex-style flat vertical tabs:
                            // Host header -> flat text Session header (+ / v) -> inset-grouped rounded card of flat tabs
                            Section {
                                if !collapsed,
                                   host.status != "online",
                                   vm.hostErrorTimedOut.contains(host.id),
                                   let err = host.error, !err.isEmpty {
                                    VStack(alignment: .leading, spacing: 6) {
                                        Text(err)
                                            .font(.system(size: 13))
                                            .foregroundStyle(Color(rgb: theme.error))
                                        if host.missingServer {
                                            Button {
                                                vm.installGuideHost = host
                                            } label: {
                                                Text(lang.resolvedCode == "zh-Hans" ? "安装指南 ↗" : "Install Guide ↗")
                                                    .font(.system(size: 12.5, weight: .semibold))
                                                    .foregroundStyle(Color(rgb: theme.accent))
                                                    .padding(.horizontal, 10)
                                                    .padding(.vertical, 4)
                                                    .background(Capsule().fill(Color(rgb: theme.accent, alpha: 0.14)))
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                    .listRowBackground(Color(rgb: theme.error, alpha: 0.10))
                                    .listRowSeparator(.hidden)
                                }
                            } header: {
                                PhoneHostHeaderRow(
                                    host: host,
                                    collapsed: collapsed,
                                    errorTimedOut: vm.hostErrorTimedOut.contains(host.id),
                                    metricsStyle: vm.hostMetricsStyle,
                                    effectiveMetrics: vm.effectiveHostMetrics(for: host),
                                    theme: theme,
                                    onToggle: { vm.toggleHostCollapsed(host.id) },
                                    onTapMetrics: { m in
                                        vm.showToast("\(host.label) · \(m.formattedDetail(isZh: vm.appLanguage.resolvedCode == "zh-Hans"))")
                                    },
                                    onNewSession: { vm.newSession(hostId: host.id) },
                                    onReconnect: { vm.reconnectHost(host.id) },
                                    onEdit: { vm.openEditHostDialog(host) }
                                )
                                .textCase(nil)
                                .listRowInsets(EdgeInsets(top: 6, leading: 14, bottom: 2, trailing: 6))
                            }

                            if !collapsed {
                                ForEach(filteredSessions) { session in
                                    let sessKey = "\(host.id)::\(session.sessionId)"
                                    let isSessCollapsed = collapsedSessions.contains(sessKey) && query.isEmpty
                                    Section {
                                        if !isSessCollapsed {
                                            if session.windows.isEmpty {
                                                Button {
                                                    vm.openSession(hostId: host.id, sessionId: session.sessionId, enterCompactPane: true)
                                                } label: {
                                                    HStack(spacing: 10) {
                                                        RettyIcons.plus(color: Color(rgb: theme.textDim), size: 15)
                                                        Text(L10n.tr("cmd.new_tab", lang: lang))
                                                            .font(.system(size: 15))
                                                            .foregroundStyle(Color(rgb: theme.textDim))
                                                        Spacer()
                                                    }
                                                    .padding(.horizontal, 14)
                                                    .padding(.vertical, 11)
                                                    .contentShape(Rectangle())
                                                }
                                                .buttonStyle(.plain)
                                                .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                                                .listRowBackground(cardBg)
                                                .listRowSeparator(.hidden)
                                            } else {
                                                ForEach(Array(session.windows.enumerated()), id: \.element.windowId) { wIdx, win in
                                                    let isLastTab = wIdx == session.windows.count - 1
                                                    PhoneVerticalTabRow(
                                                        host: host,
                                                        session: session,
                                                        window: win,
                                                        tabIndex: wIdx,
                                                        vm: vm
                                                    )
                                                    .overlay(alignment: .bottom) {
                                                        if !isLastTab {
                                                            Rectangle()
                                                                .fill(rowDividerColor)
                                                                .frame(height: 0.5)
                                                                .padding(.leading, 44)
                                                        }
                                                    }
                                                    .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                                                    .listRowBackground(cardBg)
                                                    .listRowSeparator(.hidden)
                                                    .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                                        Button(role: .destructive) {
                                                            vm.closeWindow(hostId: host.id, sessionId: session.sessionId, windowId: win.windowId)
                                                        } label: {
                                                            Label(L10n.tr("tab.close", lang: lang), systemImage: "trash")
                                                        }

                                                        Button {
                                                            let raw = win.label?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                                                            let current = raw.hasPrefix("Window ") ? "" : raw
                                                            vm.renameTarget = .window(
                                                                hostId: host.id,
                                                                sessionId: session.sessionId,
                                                                windowId: win.windowId,
                                                                current: current
                                                            )
                                                        } label: {
                                                            Label(L10n.tr("common.rename", lang: lang), systemImage: "pencil")
                                                        }
                                                        .tint(Color(rgb: theme.accent))
                                                    }
                                                }
                                            }
                                        }
                                    } header: {
                                        FlatSessionSectionHeader(
                                            host: host,
                                            session: session,
                                            collapsed: isSessCollapsed,
                                            isCompact: true,
                                            theme: theme,
                                            lang: lang,
                                            onToggleCollapse: {
                                                withAnimation(.easeOut(duration: 0.16)) {
                                                    toggleSessionCollapsed(sessKey)
                                                }
                                            },
                                            onNewTab: {
                                                vm.newTab(hostId: host.id, sessionId: session.sessionId, anchorBlockId: nil)
                                            },
                                            onRename: {
                                                vm.renameTarget = .session(hostId: host.id, sessionId: session.sessionId, current: session.label)
                                            },
                                            onClose: {
                                                vm.closeSession(hostId: host.id, sessionId: session.sessionId)
                                            }
                                        )
                                        .textCase(nil)
                                        .listRowInsets(EdgeInsets(top: 6, leading: 14, bottom: 4, trailing: 14))
                                    }
                                }
                            }
                        } else {
                            Section {
                                if !collapsed {
                                    if host.status != "online",
                                       vm.hostErrorTimedOut.contains(host.id),
                                       let err = host.error, !err.isEmpty {
                                        VStack(alignment: .leading, spacing: 6) {
                                            Text(err)
                                                .font(.system(size: 13))
                                                .foregroundStyle(Color(rgb: theme.error))
                                            if host.missingServer {
                                                Button {
                                                    vm.installGuideHost = host
                                                } label: {
                                                    Text(lang.resolvedCode == "zh-Hans" ? "安装指南 ↗" : "Install Guide ↗")
                                                        .font(.system(size: 12.5, weight: .semibold))
                                                        .foregroundStyle(Color(rgb: theme.accent))
                                                        .padding(.horizontal, 10)
                                                        .padding(.vertical, 4)
                                                        .background(Capsule().fill(Color(rgb: theme.accent, alpha: 0.14)))
                                                }
                                                .buttonStyle(.plain)
                                            }
                                        }
                                        .listRowBackground(Color(rgb: theme.error, alpha: 0.10))
                                        .listRowSeparator(.hidden)
                                    }

                                    ForEach(Array(filteredSessions.enumerated()), id: \.element.id) { sIdx, session in
                                        let isSelected = vm.selectedHostId == host.id && vm.selectedSessionId == session.sessionId
                                        let isLastSession = sIdx == filteredSessions.count - 1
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
                                        .overlay(alignment: .bottom) {
                                            if !isLastSession {
                                                Rectangle()
                                                    .fill(rowDividerColor)
                                                    .frame(height: 0.5)
                                                    .padding(.leading, 60)
                                            }
                                        }
                                        .listRowInsets(EdgeInsets(top: 0, leading: 0, bottom: 0, trailing: 0))
                                        .listRowBackground(cardBg)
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
                            } header: {
                                PhoneHostHeaderRow(
                                    host: host,
                                    collapsed: collapsed,
                                    errorTimedOut: vm.hostErrorTimedOut.contains(host.id),
                                    metricsStyle: vm.hostMetricsStyle,
                                    effectiveMetrics: vm.effectiveHostMetrics(for: host),
                                    theme: theme,
                                    onToggle: { vm.toggleHostCollapsed(host.id) },
                                    onTapMetrics: { m in
                                        vm.showToast("\(host.label) · \(m.formattedDetail(isZh: vm.appLanguage.resolvedCode == "zh-Hans"))")
                                    },
                                    onNewSession: { vm.newSession(hostId: host.id) },
                                    onReconnect: { vm.reconnectHost(host.id) },
                                    onEdit: { vm.openEditHostDialog(host) }
                                )
                                .textCase(nil)
                                .listRowInsets(EdgeInsets(top: 6, leading: 14, bottom: 4, trailing: 6))
                            }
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
        .modifier(
            PhoneSessionsBarsModifier(
                vm: vm,
                theme: theme,
                lang: lang,
                waitingCount: waitingCount,
                titleView: phoneTitleHeader(theme: theme)
            )
        )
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

/// Adapts the iPhone / compact Sessions screen chrome across iOS versions:
/// - iOS 27.1+ (iPhone Duo): Native `.bottomBar` items (`Eye`, `Search`, `Settings`) use
///   `.axisBehavior(.verticalPreferred)` so iOS places them into the iPhone Duo side bar, while
///   keeping the "Retty" header in the horizontal top bar. On standard iPhones they render as the
///   native Liquid Glass floating bottom bar (Eye · Search pill · Settings).
/// - iOS 26.x: Native `.searchable` + Liquid Glass `.bottomBar` (Eye · Search pill · Settings).
/// - iOS < 26: Custom `.safeAreaInset(edge: .bottom)` glass pill bar fallback.
private struct PhoneSessionsBarsModifier<TitleView: View>: ViewModifier {
    @ObservedObject var vm: RettyViewModel
    let theme: ThemePalette
    let lang: AppLanguage
    let waitingCount: Int
    let titleView: TitleView

    func body(content: Content) -> some View {
        if #available(iOS 27.1, *) {
            content
                .searchable(text: $vm.sidebarFilter, prompt: L10n.tr("common.search", lang: lang))
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        titleView
                    }
                    .sharedBackgroundVisibility(.hidden)
                    .axisBehavior(.horizontalOnly)

                    if vm.isWideScreen && vm.tabletPhoneMode {
                        ToolbarItem(placement: .topBarTrailing) {
                            tabletModeToolbarButton
                        }
                        .axisBehavior(.horizontalOnly)
                    }

                    ToolbarItem(placement: .bottomBar) {
                        eyeToolbarButton
                    }
                    .axisBehavior(.verticalPreferred)

                    ToolbarSpacer(.flexible, placement: .bottomBar)

                    DefaultToolbarItem(kind: .search, placement: .bottomBar)
                        .axisBehavior(.verticalPreferred)

                    ToolbarSpacer(.flexible, placement: .bottomBar)

                    ToolbarItem(placement: .bottomBar) {
                        settingsToolbarButton
                    }
                    .axisBehavior(.verticalPreferred)
                }
        } else if #available(iOS 26.0, *) {
            content
                .searchable(text: $vm.sidebarFilter, prompt: L10n.tr("common.search", lang: lang))
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        titleView
                    }
                    .sharedBackgroundVisibility(.hidden)

                    if vm.isWideScreen && vm.tabletPhoneMode {
                        ToolbarItem(placement: .topBarTrailing) {
                            tabletModeToolbarButton
                        }
                    }

                    ToolbarItem(placement: .bottomBar) {
                        eyeToolbarButton
                    }

                    ToolbarSpacer(.flexible, placement: .bottomBar)

                    DefaultToolbarItem(kind: .search, placement: .bottomBar)

                    ToolbarSpacer(.flexible, placement: .bottomBar)

                    ToolbarItem(placement: .bottomBar) {
                        settingsToolbarButton
                    }
                }
        } else {
            content
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        titleView
                    }
                    if vm.isWideScreen && vm.tabletPhoneMode {
                        ToolbarItem(placement: .topBarTrailing) {
                            tabletModeToolbarButton
                        }
                    }
                }
                .safeAreaInset(edge: .bottom) {
                    legacyBottomBar
                }
        }
    }

    private var tabletModeToolbarButton: some View {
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

    private var eyeToolbarButton: some View {
        Button {
            vm.waitingSheetOpen = true
        } label: {
            ZStack(alignment: .topTrailing) {
                Image(systemName: "eye")
                    .foregroundStyle(waitingCount > 0 ? Color(rgb: theme.blocked) : Color(rgb: theme.text))
                if waitingCount > 0 {
                    Circle()
                        .fill(Color(rgb: theme.blocked))
                        .frame(width: 7, height: 7)
                        .offset(x: 4, y: -3)
                }
            }
        }
        .accessibilityLabel(L10n.tr("waiting.title", lang: lang))
    }

    private var settingsToolbarButton: some View {
        Button {
            vm.settingsSheetOpen = true
        } label: {
            Image(systemName: "gearshape")
                .foregroundStyle(Color(rgb: theme.text))
        }
        .accessibilityLabel(L10n.tr("settings.title", lang: lang))
    }

    private var legacyBottomBar: some View {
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

/// Host connection indicator dot: solid green when online, smoothly breathing yellow while
/// connecting/reconnecting during the disconnect grace window, and steady yellow after timeout.
struct HostStatusDot: View {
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

private struct HostMetricsBadge: View {
    let metrics: HostMetricsState
    let style: String
    let theme: ThemePalette
    let compact: Bool
    let onTap: () -> Void

    private func heatColor(_ pct: Int) -> Color {
        if pct >= 85 {
            return Color(rgb: theme.error)
        } else if pct >= 60 {
            return Color(rgb: theme.blocked)
        } else {
            return Color(rgb: theme.online)
        }
    }

    var body: some View {
        let cpu = min(max(metrics.cpuPercent, 0), 100)
        let mem = min(max(metrics.memPercent, 0), 100)
        let track = theme.dark ? Color.white.opacity(0.14) : Color.black.opacity(0.11)
        Button(action: onTap) {
            if style == "ring" {
                let sz: CGFloat = compact ? 15 : 17
                let lw: CGFloat = compact ? 1.8 : 2.0
                HStack(spacing: compact ? 3.5 : 4.5) {
                    miniRing(pct: cpu, color: heatColor(cpu), label: "C", size: sz, lineWidth: lw, track: track)
                    miniRing(pct: mem, color: heatColor(mem), label: "M", size: sz, lineWidth: lw, track: track)
                }
                .padding(.horizontal, 2)
            } else {
                let barW: CGFloat = compact ? 4.0 : 4.5
                let barH: CGFloat = compact ? 14.5 : 16.0
                HStack(spacing: compact ? 2.5 : 3.0) {
                    miniBar(pct: cpu, color: heatColor(cpu), width: barW, height: barH, track: track)
                    miniBar(pct: mem, color: heatColor(mem), width: barW, height: barH, track: track)
                }
                .padding(.horizontal, 3)
            }
        }
        .buttonStyle(.plain)
    }

    private func miniRing(pct: Int, color: Color, label: String, size: CGFloat, lineWidth: CGFloat, track: Color) -> some View {
        ZStack {
            Circle()
                .stroke(track, lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: max(0.03, CGFloat(pct) / 100.0))
                .stroke(color, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text(label)
                .font(.system(size: compact ? 6.5 : 7.5, weight: .semibold))
                .foregroundStyle(Color(rgb: theme.textDim))
        }
        .frame(width: size, height: size)
    }

    private func miniBar(pct: Int, color: Color, width: CGFloat, height: CGFloat, track: Color) -> some View {
        let fillH = max(2.5, height * CGFloat(pct) / 100.0)
        return ZStack(alignment: .bottom) {
            Capsule().fill(track)
            Capsule()
                .fill(color)
                .frame(height: fillH)
        }
        .frame(width: width, height: height)
        .clipShape(Capsule())
    }
}

private struct PhoneHostHeaderRow: View {
    let host: HostState
    let collapsed: Bool
    let errorTimedOut: Bool
    let metricsStyle: String
    let effectiveMetrics: HostMetricsState?
    let theme: ThemePalette
    let onToggle: () -> Void
    let onTapMetrics: (HostMetricsState) -> Void
    let onNewSession: () -> Void
    let onReconnect: () -> Void
    let onEdit: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button(action: onToggle) {
                HStack(spacing: 12) {
                    ZStack {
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
                        .frame(width: 22, height: 22)
                    }
                    .frame(width: 34, height: 24)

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

                    if host.usingBackup && host.status == "online" {
                        Text(L10n.tr("host.backup_badge"))
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(Color(rgb: theme.working))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(RoundedRectangle(cornerRadius: 5).fill(Color(rgb: theme.working, alpha: 0.16)))
                    }

                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if (host.status == "online" || !errorTimedOut), metricsStyle != "off", let m = effectiveMetrics {
                HostMetricsBadge(
                    metrics: m,
                    style: metricsStyle,
                    theme: theme,
                    compact: false,
                    onTap: { onTapMetrics(m) }
                )
                .opacity(host.status == "online" ? 1.0 : 0.55)
            }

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
    }
}

private struct PhoneSessionRow: View {
    let host: HostState
    let session: SessionState
    let focusedBlockId: String?
    let selected: Bool
    var showNewTabButton: Bool = false
    let theme: ThemePalette
    let lang: AppLanguage
    let onTap: () -> Void
    var onNewTab: (() -> Void)? = nil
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

        HStack(spacing: 10) {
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

                    if !showNewTabButton {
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
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if showNewTabButton, let onNewTab {
                Button(action: onNewTab) {
                    RettyIcons.plus(color: Color(rgb: theme.textDim), size: 15)
                        .frame(width: 30, height: 30)
                        .background(Circle().fill(Color(rgb: theme.sidebarHover)))
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8.5)
        .contextMenu {
            Button(L10n.tr("session.rename", lang: lang), action: onRename)
            Button(L10n.tr("session.close", lang: lang), role: .destructive, action: onClose)
        }
    }
}

/// Official Rex-style flat text session section header used when Vertical Tabs is enabled:
/// `session-name                           (+)  v`
private struct FlatSessionSectionHeader: View {
    let host: HostState
    let session: SessionState
    let collapsed: Bool
    let isCompact: Bool
    let theme: ThemePalette
    let lang: AppLanguage
    let onToggleCollapse: () -> Void
    let onNewTab: () -> Void
    var onNewFloat: (() -> Void)? = nil
    let onRename: () -> Void
    let onClose: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button(action: onToggleCollapse) {
                HStack(spacing: 6) {
                    Text(session.label)
                        .font(.system(size: isCompact ? 15 : 12.5, weight: .medium))
                        .foregroundStyle(Color(rgb: theme.textDim))
                        .lineLimit(1)

                    if sessionHasWorkingPane(host: host, session: session) {
                        SessionWorkingDots(color: Color(rgb: theme.working))
                    }

                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if let onNewFloat, !isCompact {
                Button(action: onNewFloat) {
                    RettyIcons.newFloat(color: Color(rgb: theme.textDim), size: 13)
                        .frame(width: 24, height: 24)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }

            Button(action: onNewTab) {
                Image(systemName: "plus.circle")
                    .font(.system(size: isCompact ? 17 : 13.5, weight: .regular))
                    .foregroundStyle(Color(rgb: theme.textDim))
                    .frame(width: isCompact ? 28 : 24, height: isCompact ? 28 : 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button(action: onToggleCollapse) {
                Image(systemName: collapsed ? "chevron.right" : "chevron.down")
                    .font(.system(size: isCompact ? 13 : 11, weight: .semibold))
                    .foregroundStyle(Color(rgb: theme.textDim))
                    .frame(width: isCompact ? 24 : 20, height: isCompact ? 28 : 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, isCompact ? 0 : 10)
        .contextMenu {
            Button(L10n.tr("cmd.new_tab", lang: lang), action: onNewTab)
            Button(L10n.tr("session.rename", lang: lang), action: onRename)
            Button(L10n.tr("session.close", lang: lang), role: .destructive, action: onClose)
        }
    }
}

/// Flat vertical tab row inside an inset-grouped session card on iPhone (matching official Rex).
private struct PhoneVerticalTabRow: View {
    let host: HostState
    let session: SessionState
    let window: WindowViewState
    let tabIndex: Int
    @ObservedObject var vm: RettyViewModel

    var body: some View {
        let theme = vm.theme
        let lang = vm.appLanguage
        let panesInWin = session.orderedPanes.filter { $0.windowId == window.windowId }
        let repPane: OrderedPaneRef? = {
            if let remembered = vm.lastFocusedBlockByWindow[window.windowId],
               let match = panesInWin.first(where: { $0.blockId == remembered }) {
                return match
            }
            return panesInWin.first
        }()
        let repMeta = repPane.flatMap { host.blocks[$0.blockId] }
        let customLabel: String? = {
            guard let raw = window.label?.trimmingCharacters(in: .whitespacesAndNewlines),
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
            ?? L10n.fmt("common.tab_index", lang: lang, tabIndex + 1)
        let tabSubtitle: String? = {
            // Avoid repeating path if title already contains it
            if let br = repMeta?.gitBranch, !br.isEmpty {
                if let pwd = repPane?.pwd, !pwd.isEmpty, !tabTitle.contains(pwd) {
                    return "\(br) · \(pwd)"
                }
                return br
            }
            if let pwd = repPane?.pwd, !pwd.isEmpty, !tabTitle.contains(pwd) {
                return pwd
            }
            return nil
        }()
        let stackEntries = buildWindowStackEntries(
            host: host,
            panes: panesInWin,
            focusedBlockId: repPane?.blockId ?? vm.focusedBlockId
        )
        let badge = panesInWin
            .compactMap { statusBadgeColor(state: $0.statusState, unseen: $0.unseen, theme: theme) }
            .first
        let tabWorking = panesInWin.contains {
            $0.statusState == "working" || host.blocks[$0.blockId]?.statusState == "working"
        }

        Button {
            vm.selectWindow(
                hostId: host.id,
                sessionId: session.sessionId,
                windowId: window.windowId,
                enterCompactPane: true
            )
        } label: {
            HStack(spacing: 12) {
                VerticalStackedSessionGlyphs(
                    entries: stackEntries,
                    theme: theme,
                    statusColor: badge,
                    slotWidth: 34
                )

                HStack(spacing: 6) {
                    Text(tabTitle)
                        .font(.system(size: 16, weight: .regular))
                        .foregroundStyle(Color(rgb: theme.text))
                        .lineLimit(1)
                    if let sub = tabSubtitle, !sub.isEmpty {
                        Text(sub)
                            .font(.system(size: 14.5))
                            .foregroundStyle(Color(rgb: theme.textDim))
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                }

                Spacer(minLength: 4)

                if tabWorking {
                    SessionWorkingDots(color: Color(rgb: theme.working))
                }

                Image(systemName: "chevron.right")
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(Color(rgb: theme.textFaint))
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10.5)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button(L10n.tr("rename.tab", lang: lang)) {
                vm.renameTarget = .window(
                    hostId: host.id,
                    sessionId: session.sessionId,
                    windowId: window.windowId,
                    current: customLabel ?? ""
                )
            }
            Button(L10n.tr("tab.close", lang: lang), role: .destructive) {
                vm.closeWindow(hostId: host.id, sessionId: session.sessionId, windowId: window.windowId)
            }
        }
    }
}

func sessionHasWorkingPane(host: HostState, session: SessionState) -> Bool {
    if session.topStatusState == "working" { return true }
    return session.orderedPanes.contains { p in
        p.statusState == "working" || host.blocks[p.blockId]?.statusState == "working"
    }
}

/// Exact macOS Retty sidebar pulsing `"···"` indicator (`sidebar.rs:31-36 & 526-538`)
/// shown whenever any pane/tab in the session has an active working agent.
struct SessionWorkingDots: View {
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

func buildWindowStackEntries(
    host: HostState,
    panes: [OrderedPaneRef],
    focusedBlockId: String?
) -> [SessionStackEntry] {
    guard !panes.isEmpty else {
        return [SessionStackEntry(glyph: "terminal", statusPriority: 0, isActive: false, lastActivityMs: 0)]
    }
    return panes.map { p in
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

func buildSessionStackEntries(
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
    var useRightUtilityRail: Bool = false
    @Binding var filterBarExpanded: Bool
    @State private var collapsedSessions: Set<String> = []
    @FocusState private var filterFieldFocused: Bool

    init(
        vm: RettyViewModel,
        isCompact: Bool,
        useRightUtilityRail: Bool = false,
        filterBarExpanded: Binding<Bool> = .constant(false)
    ) {
        self.vm = vm
        self.isCompact = isCompact
        self.useRightUtilityRail = useRightUtilityRail
        self._filterBarExpanded = filterBarExpanded
    }

    private func toggleSessionCollapsed(_ key: String) {
        if collapsedSessions.contains(key) {
            collapsedSessions.remove(key)
        } else {
            collapsedSessions.insert(key)
        }
    }

    var body: some View {
        let theme = vm.theme
        let lang = vm.appLanguage
        let query = vm.sidebarFilter.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let waitingCount = vm.workspace.waitingItems.filter { $0.state == "blocked" || $0.state == "error" }.count
        let cardBg = theme.dark ? Color.white.opacity(0.06) : Color(rgb: theme.paneBg)
        let rowDividerColor = theme.dark ? Color.white.opacity(0.09) : Color.black.opacity(0.08)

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
                            metricsStyle: vm.hostMetricsStyle,
                            effectiveMetrics: vm.effectiveHostMetrics(for: host),
                            theme: theme,
                            onToggle: { vm.toggleHostCollapsed(host.id) },
                            onTapMetrics: { m in
                                vm.showToast("\(host.label) · \(m.formattedDetail(isZh: vm.appLanguage.resolvedCode == "zh-Hans"))")
                            },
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
                                VStack(alignment: .leading, spacing: 5) {
                                    Text(err)
                                        .font(.system(size: 11))
                                        .foregroundStyle(Color(rgb: theme.error))
                                        .lineLimit(4)
                                    if host.missingServer {
                                        Button {
                                            vm.installGuideHost = host
                                        } label: {
                                            Text(lang.resolvedCode == "zh-Hans" ? "安装指南 ↗" : "Install Guide ↗")
                                                .font(.system(size: 11, weight: .semibold))
                                                .foregroundStyle(Color(rgb: theme.accent))
                                                .padding(.horizontal, 8)
                                                .padding(.vertical, 3)
                                                .background(Capsule().fill(Color(rgb: theme.accent, alpha: 0.14)))
                                        }
                                        .buttonStyle(.plain)
                                    }
                                }
                                .listRowInsets(EdgeInsets(top: 0, leading: 34, bottom: 6, trailing: 14))
                                .listRowBackground(Color.clear)
                                .listRowSeparator(.hidden)
                            }
                            let cardBg = theme.dark ? Color.white.opacity(0.055) : Color.black.opacity(0.038)
                            let dividerColor = theme.dark ? Color.white.opacity(0.07) : Color(rgb: theme.borderSubtle, alpha: 0.7)
                            ForEach(Array(filteredSessions.enumerated()), id: \.element.sessionId) { sIdx, session in
                                let isSelected = vm.selectedHostId == host.id && vm.selectedSessionId == session.sessionId
                                if !isCompact && vm.verticalTabs {
                                    // Official Rex-style flat vertical tabs on iPad:
                                    // Text session header (+ / v) + grouped rounded card of flat tabs (zero staircase indent)
                                    let sessKey = "\(host.id)::\(session.sessionId)"
                                    let isSessCollapsed = collapsedSessions.contains(sessKey) && query.isEmpty
                                    FlatSessionSectionHeader(
                                        host: host,
                                        session: session,
                                        collapsed: isSessCollapsed,
                                        isCompact: false,
                                        theme: theme,
                                        lang: lang,
                                        onToggleCollapse: {
                                            withAnimation(.easeOut(duration: 0.16)) {
                                                toggleSessionCollapsed(sessKey)
                                            }
                                        },
                                        onNewTab: {
                                            vm.newTab(hostId: host.id, sessionId: session.sessionId, anchorBlockId: isSelected ? vm.focusedBlockId : nil)
                                        },
                                        onNewFloat: isSelected ? {
                                            vm.newFloatingPane(
                                                hostId: host.id,
                                                sessionId: session.sessionId,
                                                windowId: vm.activeWindow?.windowId,
                                                anchorBlockId: vm.focusedBlockId
                                            )
                                        } : nil,
                                        onRename: {
                                            vm.renameTarget = .session(hostId: host.id, sessionId: session.sessionId, current: session.label)
                                        },
                                        onClose: {
                                            vm.closeSession(hostId: host.id, sessionId: session.sessionId)
                                        }
                                    )
                                    .listRowInsets(EdgeInsets(top: 6, leading: 8, bottom: 2, trailing: 8))
                                    .listRowBackground(Color.clear)
                                    .listRowSeparator(.hidden)

                                    if !isSessCollapsed && !session.windows.isEmpty {
                                        SidebarVerticalTabsList(
                                            host: host,
                                            session: session,
                                            isSessionSelected: isSelected,
                                            vm: vm
                                        )
                                        .listRowInsets(EdgeInsets(top: 1, leading: 8, bottom: 6, trailing: 8))
                                        .listRowBackground(Color.clear)
                                        .listRowSeparator(.hidden)
                                    }
                                } else {
                                    let isFirst = sIdx == 0
                                    let isLast = sIdx == filteredSessions.count - 1
                                    let rowShape = UnevenRoundedRectangle(
                                        topLeadingRadius: isFirst ? 12 : 0,
                                        bottomLeadingRadius: isLast ? 12 : 0,
                                        bottomTrailingRadius: isLast ? 12 : 0,
                                        topTrailingRadius: isFirst ? 12 : 0,
                                        style: .continuous
                                    )
                                    VStack(spacing: 0) {
                                        SessionRow(
                                            host: host,
                                            session: session,
                                            focusedBlockId: vm.focusedBlockId,
                                            selected: isSelected,
                                            hasExpandedVerticalTabs: false,
                                            showVerticalActions: false,
                                            groupedCardBg: cardBg,
                                            theme: theme,
                                            lang: lang,
                                            onTap: {
                                                vm.openSession(hostId: host.id, sessionId: session.sessionId, enterCompactPane: isCompact)
                                            },
                                            onNewTab: {
                                                vm.newTab(hostId: host.id, sessionId: session.sessionId, anchorBlockId: vm.focusedBlockId)
                                            },
                                            onNewFloat: {
                                                vm.newFloatingPane(
                                                    hostId: host.id,
                                                    sessionId: session.sessionId,
                                                    windowId: vm.activeWindow?.windowId,
                                                    anchorBlockId: vm.focusedBlockId
                                                )
                                            },
                                            onRename: {
                                                vm.renameTarget = .session(hostId: host.id, sessionId: session.sessionId, current: session.label)
                                            },
                                            onClose: {
                                                vm.closeSession(hostId: host.id, sessionId: session.sessionId)
                                            }
                                        )
                                        if !isLast {
                                            Rectangle()
                                                .fill(dividerColor)
                                                .frame(height: 0.5)
                                                .padding(.leading, 46)
                                                .background(cardBg)
                                        }
                                    }
                                    .clipShape(rowShape)
                                    .listRowInsets(EdgeInsets(top: isFirst ? 2 : 0, leading: 8, bottom: isLast ? 6 : 0, trailing: 8))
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
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                .padding(.leading, 4)

                Spacer()

                // Eye (Waiting & Activity) — moved to iPhone Duo right rail when `useRightUtilityRail` is active
                if !useRightUtilityRail {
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
                }

                // ⌘ Command icon & Sidebar toggle
                if !isCompact {
                    if !useRightUtilityRail {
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

                    if vm.verticalTabs {
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                vm.setTabletPhoneMode(true)
                            }
                        } label: {
                            Image(systemName: "iphone")
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(Color(rgb: theme.text))
                                .frame(width: 34, height: 34)
                                .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .rettyGlassCircle()
                        .accessibilityLabel(L10n.tr("layout.phone_mode", lang: lang))
                    }

                    // Show / Hide Sidebar button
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
        // Floating Liquid Glass bottom bar (hidden by default on iPhone Duo right-rail layout until Filter is tapped)
        .safeAreaInset(edge: .bottom) {
            if !useRightUtilityRail || filterBarExpanded || !vm.sidebarFilter.isEmpty {
                HStack(spacing: 8) {
                    HStack(spacing: 7) {
                        RettyIcons.search(color: Color(rgb: theme.textDim), size: 14)
                        TextField(L10n.tr("common.filter", lang: lang), text: $vm.sidebarFilter)
                            .font(.system(size: 13.5))
                            .foregroundStyle(Color(rgb: theme.text))
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .focused($filterFieldFocused)
                        if !vm.sidebarFilter.isEmpty || (useRightUtilityRail && filterBarExpanded) {
                            Button {
                                vm.sidebarFilter = ""
                                filterBarExpanded = false
                                filterFieldFocused = false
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

                    if !useRightUtilityRail {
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
                }
                .padding(.horizontal, 10)
                .padding(.top, 6)
                .padding(.bottom, 10)
                .onAppear {
                    if useRightUtilityRail && filterBarExpanded {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                            filterFieldFocused = true
                        }
                    }
                }
            }
        }
        .onChange(of: filterBarExpanded) { expanded in
            if useRightUtilityRail {
                filterFieldFocused = expanded
            }
        }
    }
}

private struct HostHeaderRow: View {
    let host: HostState
    let collapsed: Bool
    let errorTimedOut: Bool
    let metricsStyle: String
    let effectiveMetrics: HostMetricsState?
    let theme: ThemePalette
    let onToggle: () -> Void
    let onTapMetrics: (HostMetricsState) -> Void
    let onNewSession: () -> Void
    let onReconnect: () -> Void
    let onEdit: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            Button(action: onToggle) {
                HStack(spacing: 8) {
                    ZStack {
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
                        .frame(width: 18, height: 18)
                    }
                    .frame(width: 28, height: 20)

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

                    if host.usingBackup && host.status == "online" {
                        Text(L10n.tr("host.backup_badge"))
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(Color(rgb: theme.working))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(RoundedRectangle(cornerRadius: 4).fill(Color(rgb: theme.working, alpha: 0.16)))
                    }

                    Spacer(minLength: 4)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if (host.status == "online" || !errorTimedOut), metricsStyle != "off", let m = effectiveMetrics {
                HostMetricsBadge(
                    metrics: m,
                    style: metricsStyle,
                    theme: theme,
                    compact: true,
                    onTap: { onTapMetrics(m) }
                )
                .opacity(host.status == "online" ? 1.0 : 0.55)
            }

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
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
    }
}

private struct SessionRow: View {
    let host: HostState
    let session: SessionState
    let focusedBlockId: String?
    let selected: Bool
    let hasExpandedVerticalTabs: Bool
    let showVerticalActions: Bool
    var groupedCardBg: Color = .clear
    let theme: ThemePalette
    let lang: AppLanguage
    let onTap: () -> Void
    let onNewTab: () -> Void
    let onNewFloat: () -> Void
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
        let rowBg: Color = {
            if selected && !hasExpandedVerticalTabs {
                return Color(rgb: theme.sidebarActive)
            } else if selected && hasExpandedVerticalTabs {
                return theme.dark ? Color.white.opacity(0.06) : Color.black.opacity(0.05)
            }
            return groupedCardBg
        }()

        HStack(spacing: 8) {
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
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if showVerticalActions {
                HStack(spacing: 2) {
                    Button(action: onNewFloat) {
                        RettyIcons.newFloat(color: Color(rgb: theme.textDim), size: 12.5)
                            .frame(width: 24, height: 24)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    Button(action: onNewTab) {
                        RettyIcons.plus(color: Color(rgb: theme.textDim), size: 13)
                            .frame(width: 24, height: 24)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            } else {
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
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7.5)
        .background(rowBg)
        .contextMenu {
            Button(L10n.tr("session.rename", lang: lang), action: onRename)
            Button(L10n.tr("session.close", lang: lang), role: .destructive, action: onClose)
        }
    }
}

/// Flat pill vertical tab list shown beneath a session text header on iPad Sidebar
/// (and Session Switcher popover) when Vertical Tabs is enabled — ungrouped, matching Desktop.
struct SidebarVerticalTabsList: View {
    let host: HostState
    let session: SessionState
    let isSessionSelected: Bool
    @ObservedObject var vm: RettyViewModel
    var enterCompactPane: Bool = false
    var onSelectTab: (() -> Void)? = nil

    var body: some View {
        let theme = vm.theme
        let lang = vm.appLanguage
        let activePillBg = theme.dark ? Color(rgb: theme.sidebarActive) : Color(rgb: theme.tabActiveBg)
        let activePillBorder = theme.dark ? Color.white.opacity(0.11) : Color(rgb: theme.borderSubtle, alpha: 0.9)
        let activeWinId = isSessionSelected ? (vm.activeWindow?.windowId ?? session.activeWindowId) : nil

        VStack(spacing: 3) {
            ForEach(Array(session.windows.enumerated()), id: \.element.windowId) { idx, win in
                let isTabSel = isSessionSelected && (win.windowId == activeWinId || (activeWinId == nil && idx == 0))
                let panesInWin = session.orderedPanes.filter { $0.windowId == win.windowId }
                let repPane: OrderedPaneRef? = {
                    if isTabSel {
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
                    ?? L10n.fmt("common.tab_index", lang: lang, idx + 1)
                let tabSubtitle: String? = {
                    if let br = repMeta?.gitBranch, !br.isEmpty {
                        if let pwd = repPane?.pwd, !pwd.isEmpty, !tabTitle.contains(pwd) {
                            return "\(br) · \(pwd)"
                        }
                        return br
                    }
                    if let pwd = repPane?.pwd, !pwd.isEmpty, !tabTitle.contains(pwd) {
                        return pwd
                    }
                    return nil
                }()
                let stackEntries = buildWindowStackEntries(
                    host: host,
                    panes: panesInWin,
                    focusedBlockId: repPane?.blockId ?? vm.focusedBlockId
                )
                let badge = panesInWin
                    .compactMap { statusBadgeColor(state: $0.statusState, unseen: $0.unseen, theme: theme) }
                    .first
                let tabWorking = panesInWin.contains {
                    $0.statusState == "working" || host.blocks[$0.blockId]?.statusState == "working"
                }

                HStack(spacing: 8) {
                    Button {
                        if !isSessionSelected {
                            vm.openSession(hostId: host.id, sessionId: session.sessionId, enterCompactPane: enterCompactPane)
                        }
                        vm.selectWindow(hostId: host.id, sessionId: session.sessionId, windowId: win.windowId)
                        onSelectTab?()
                    } label: {
                        HStack(spacing: 8) {
                            VerticalStackedSessionGlyphs(
                                entries: stackEntries,
                                theme: theme,
                                statusColor: badge,
                                slotWidth: 28
                            )
                            HStack(spacing: 5) {
                                Text(tabTitle)
                                    .font(.system(size: 13, weight: isTabSel ? .semibold : .regular))
                                    .foregroundStyle(isTabSel ? Color(rgb: theme.text) : Color(rgb: theme.textDim))
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                                if let sub = tabSubtitle, !sub.isEmpty {
                                    Text(sub)
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(Color(rgb: theme.textFaint))
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                }
                            }
                            Spacer(minLength: 2)
                            if tabWorking {
                                SessionWorkingDots(color: Color(rgb: theme.working))
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)

                    if isTabSel {
                        Button {
                            vm.closeWindow(hostId: host.id, sessionId: session.sessionId, windowId: win.windowId)
                        } label: {
                            RettyIcons.close(color: Color(rgb: theme.textFaint), size: 10)
                                .frame(width: 20, height: 20)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 10)
                .frame(height: 34)
                .background(
                    Capsule()
                        .fill(isTabSel ? activePillBg : Color.clear)
                        .overlay(
                            Capsule()
                                .stroke(isTabSel ? activePillBorder : Color.clear, lineWidth: 0.7)
                        )
                        .shadow(
                            color: isTabSel ? Color.black.opacity(theme.dark ? 0.22 : 0.06) : .clear,
                            radius: isTabSel ? 3 : 0,
                            y: isTabSel ? 1 : 0
                        )
                )
                .contextMenu {
                    Button(L10n.tr("rename.tab", lang: lang)) {
                        vm.renameTarget = .window(
                            hostId: host.id,
                            sessionId: session.sessionId,
                            windowId: win.windowId,
                            current: customLabel ?? ""
                        )
                    }
                    Button(L10n.tr("tab.close", lang: lang), role: .destructive) {
                        vm.closeWindow(hostId: host.id, sessionId: session.sessionId, windowId: win.windowId)
                    }
                }
            }
        }
    }
}
