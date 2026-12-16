import SwiftUI

enum RettyActionCategory: String, CaseIterable, Identifiable {
    case tabsPanes
    case sessionsHosts
    case viewApp

    var id: String { rawValue }

    func title(lang: AppLanguage) -> String {
        switch self {
        case .tabsPanes: return L10n.tr("action.cat.tabs_panes", lang: lang)
        case .sessionsHosts: return L10n.tr("action.cat.sessions_hosts", lang: lang)
        case .viewApp: return L10n.tr("action.cat.view_app", lang: lang)
        }
    }
}

enum RettyAction: String, CaseIterable, Identifiable {
    // Tabs & Panes
    case newTab
    case newFloatingPane
    case toggleFloatPane
    case splitRight
    case splitDown
    case zoomPane
    case findInTerminal
    case copyCurrentPath
    case clearTerminal
    case closePane
    case closeTab
    case nextPane
    case prevPane
    case nextTab
    case prevTab

    // Sessions & Hosts
    case newSession
    case renameSession
    case renameTab
    case renamePane
    case addHost
    case reconnectAll

    // View & App
    case openActionMenu
    case showWaiting
    case toggleSidebar
    case fontIncrease
    case fontDecrease
    case fontReset
    case openSettings

    var id: String { rawValue }

    var category: RettyActionCategory {
        switch self {
        case .newTab, .newFloatingPane, .toggleFloatPane, .splitRight, .splitDown,
             .zoomPane, .findInTerminal, .copyCurrentPath, .clearTerminal,
             .closePane, .closeTab, .nextPane, .prevPane, .nextTab, .prevTab:
            return .tabsPanes
        case .newSession, .renameSession, .renameTab, .renamePane, .addHost, .reconnectAll:
            return .sessionsHosts
        case .openActionMenu, .showWaiting, .toggleSidebar, .fontIncrease, .fontDecrease, .fontReset, .openSettings:
            return .viewApp
        }
    }

    var l10nKey: String {
        switch self {
        case .openActionMenu: return "action.open_action_menu"
        case .newTab: return "action.new_tab"
        case .newFloatingPane: return "action.new_floating_pane"
        case .toggleFloatPane: return "action.toggle_float_pane"
        case .splitRight: return "action.split_right"
        case .splitDown: return "action.split_down"
        case .zoomPane: return "action.zoom_pane"
        case .findInTerminal: return "action.find_in_terminal"
        case .copyCurrentPath: return "action.copy_current_path"
        case .clearTerminal: return "action.clear_terminal"
        case .closePane: return "action.close_pane"
        case .closeTab: return "action.close_tab"
        case .nextPane: return "action.next_pane"
        case .prevPane: return "action.prev_pane"
        case .nextTab: return "action.next_tab"
        case .prevTab: return "action.prev_tab"
        case .newSession: return "action.new_session"
        case .renameSession: return "action.rename_session"
        case .renameTab: return "action.rename_tab"
        case .renamePane: return "action.rename_pane"
        case .addHost: return "action.add_host"
        case .reconnectAll: return "action.reconnect_all"
        case .showWaiting: return "action.show_waiting"
        case .toggleSidebar: return "action.toggle_sidebar"
        case .fontIncrease: return "action.font_increase"
        case .fontDecrease: return "action.font_decrease"
        case .fontReset: return "action.font_reset"
        case .openSettings: return "action.open_settings"
        }
    }

    func title(lang: AppLanguage) -> String {
        L10n.tr(l10nKey, lang: lang)
    }

    var englishTitle: String {
        L10n.tr(l10nKey, lang: .en)
    }

    var systemImage: String {
        switch self {
        case .openActionMenu: return "command"
        case .newTab: return "plus.square"
        case .newFloatingPane: return "macwindow.badge.plus"
        case .toggleFloatPane: return "uiwindow.split.2x1"
        case .splitRight: return "rectangle.split.2x1"
        case .splitDown: return "rectangle.split.1x2"
        case .zoomPane: return "arrow.up.left.and.arrow.down.right"
        case .findInTerminal: return "magnifyingglass"
        case .copyCurrentPath: return "doc.on.doc"
        case .clearTerminal: return "eraser"
        case .closePane: return "xmark.square"
        case .closeTab: return "xmark.rectangle"
        case .nextPane: return "arrow.right.square"
        case .prevPane: return "arrow.left.square"
        case .nextTab: return "chevron.right.square"
        case .prevTab: return "chevron.left.square"
        case .newSession: return "terminal"
        case .renameSession, .renameTab, .renamePane: return "pencil"
        case .addHost: return "network.badge.shield.half.filled"
        case .reconnectAll: return "arrow.clockwise"
        case .showWaiting: return "eye"
        case .toggleSidebar: return "sidebar.left"
        case .fontIncrease: return "plus.magnifyingglass"
        case .fontDecrease: return "minus.magnifyingglass"
        case .fontReset: return "textformat.size"
        case .openSettings: return "gearshape"
        }
    }

    /// Default macOS Retty shortcut binding (`AppAction::macos_default_shortcuts` in `retty-core`).
    var defaultShortcut: ShortcutBinding? {
        switch self {
        case .openActionMenu: return ShortcutBinding(key: "p", cmd: true, shift: true)
        case .newTab: return ShortcutBinding(key: "t", cmd: true)
        case .newFloatingPane: return ShortcutBinding(key: "f", cmd: true, shift: true)
        case .toggleFloatPane: return ShortcutBinding(key: "f", cmd: true, opt: true)
        case .splitRight: return ShortcutBinding(key: "d", cmd: true)
        case .splitDown: return ShortcutBinding(key: "d", cmd: true, shift: true)
        case .zoomPane: return ShortcutBinding(key: "z", cmd: true, shift: true)
        case .findInTerminal: return ShortcutBinding(key: "f", cmd: true)
        case .copyCurrentPath: return ShortcutBinding(key: "c", cmd: true, shift: true)
        case .clearTerminal: return ShortcutBinding(key: "k", cmd: true)
        case .closePane: return ShortcutBinding(key: "w", cmd: true)
        case .closeTab: return ShortcutBinding(key: "w", cmd: true, shift: true)
        case .nextPane: return ShortcutBinding(key: "]", cmd: true)
        case .prevPane: return ShortcutBinding(key: "[", cmd: true)
        case .nextTab: return ShortcutBinding(key: "]", cmd: true, shift: true)
        case .prevTab: return ShortcutBinding(key: "[", cmd: true, shift: true)
        case .newSession: return ShortcutBinding(key: "n", cmd: true)
        case .addHost: return ShortcutBinding(key: "h", cmd: true, shift: true)
        case .showWaiting: return ShortcutBinding(key: "a", cmd: true, shift: true)
        case .toggleSidebar: return ShortcutBinding(key: "b", cmd: true)
        case .fontIncrease: return ShortcutBinding(key: "=", cmd: true)
        case .fontDecrease: return ShortcutBinding(key: "-", cmd: true)
        case .fontReset: return ShortcutBinding(key: "0", cmd: true)
        case .openSettings: return ShortcutBinding(key: ",", cmd: true)
        case .renameSession, .renameTab, .renamePane, .reconnectAll: return nil
        }
    }
}

/// Spotlight-style macOS Retty Action Menu (`⌘⇧P` or `⌘` sidebar button) for iPad.
struct ActionMenuOverlay: View {
    @ObservedObject var vm: RettyViewModel

    @State private var query: String = ""
    @State private var selectedIndex: Int = 0
    @State private var editingShortcutFor: RettyAction? = nil
    @FocusState private var searchFocused: Bool

    private var menuActions: [RettyAction] {
        RettyAction.allCases.filter { $0 != .openActionMenu }
    }

    private var filteredActions: [RettyAction] {
        let lang = vm.appLanguage
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return menuActions }
        let tokens = q.split(whereSeparator: \.isWhitespace).map(String.init)
        return menuActions.filter { action in
            let sc = vm.shortcut(for: action)
            let hay = [
                action.title(lang: lang),
                action.englishTitle,
                action.category.title(lang: lang),
                sc?.searchText ?? "",
                sc?.keycaps.joined() ?? "",
            ].joined(separator: " ").lowercased()
            return tokens.allSatisfy { hay.contains($0) }
        }
    }

    var body: some View {
        let theme = vm.theme
        let lang = vm.appLanguage
        let items = filteredActions
        let clampedIndex = items.isEmpty ? 0 : min(max(selectedIndex, 0), items.count - 1)

        ZStack(alignment: .top) {
            Color.black.opacity(0.36)
                .ignoresSafeArea()
                .onTapGesture {
                    vm.actionMenuOpen = false
                }

            VStack(spacing: 0) {
                // Search bar header
                HStack(spacing: 10) {
                    RettyIcons.search(color: Color(rgb: theme.textDim), size: 15)

                    TextField(L10n.tr("action.search_placeholder", lang: lang), text: $query)
                        .font(.system(size: 14.5))
                        .foregroundStyle(Color(rgb: theme.text))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .focused($searchFocused)
                        .onSubmit {
                            if items.indices.contains(clampedIndex) {
                                runAndClose(items[clampedIndex])
                            }
                        }

                    if !query.isEmpty {
                        Button {
                            query = ""
                            selectedIndex = 0
                        } label: {
                            RettyIcons.close(color: Color(rgb: theme.textDim), size: 11)
                                .frame(width: 22, height: 22)
                                .background(Circle().fill(Color(rgb: theme.sidebarHover)))
                        }
                        .buttonStyle(.plain)
                    }

                    Button {
                        vm.actionMenuOpen = false
                    } label: {
                        Text("ESC")
                            .font(.system(size: 10, weight: .semibold, design: .monospaced))
                            .foregroundStyle(Color(rgb: theme.textFaint))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .background(
                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                    .fill(Color(rgb: theme.sidebarHover))
                            )
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 14)
                .frame(height: 48)

                Rectangle()
                    .fill(Color(rgb: theme.borderSubtle))
                    .frame(height: 0.75)

                if items.isEmpty {
                    VStack(spacing: 8) {
                        Text(L10n.tr("action.empty", lang: lang))
                            .font(.system(size: 13.5))
                            .foregroundStyle(Color(rgb: theme.textDim))
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 36)
                } else {
                    ScrollViewReader { proxy in
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: 2) {
                                ForEach(Array(items.enumerated()), id: \.element.id) { idx, action in
                                    let showHeader = idx == 0 || items[idx - 1].category != action.category
                                    if showHeader {
                                        Text(action.category.title(lang: lang).uppercased())
                                            .font(.system(size: 10.5, weight: .semibold))
                                            .foregroundStyle(Color(rgb: theme.textFaint))
                                            .padding(.horizontal, 12)
                                            .padding(.top, idx == 0 ? 8 : 12)
                                            .padding(.bottom, 3)
                                    }

                                    let isHighlighted = idx == clampedIndex
                                    let binding = vm.shortcut(for: action)
                                    HStack(spacing: 8) {
                                        Button {
                                            runAndClose(action)
                                        } label: {
                                            HStack(spacing: 10) {
                                                Image(systemName: action.systemImage)
                                                    .font(.system(size: 13.5, weight: .medium))
                                                    .foregroundStyle(isHighlighted ? Color(rgb: theme.accent) : Color(rgb: theme.textDim))
                                                    .frame(width: 22)

                                                Text(action.title(lang: lang))
                                                    .font(.system(size: 13.5, weight: isHighlighted ? .semibold : .regular))
                                                    .foregroundStyle(Color(rgb: theme.text))
                                                    .lineLimit(1)

                                                Spacer(minLength: 8)
                                            }
                                            .contentShape(Rectangle())
                                        }
                                        .buttonStyle(.plain)

                                        // Tap shortcut badge (or pencil) to rebind shortcut
                                        Button {
                                            editingShortcutFor = action
                                        } label: {
                                            if let binding {
                                                HStack(spacing: 3) {
                                                    ForEach(binding.keycaps, id: \.self) { cap in
                                                        Text(cap)
                                                            .font(.system(size: 11, weight: .medium, design: .rounded))
                                                            .foregroundStyle(Color(rgb: theme.textDim))
                                                            .frame(minWidth: 20, minHeight: 20)
                                                            .padding(.horizontal, 4)
                                                            .background(
                                                                RoundedRectangle(cornerRadius: 5, style: .continuous)
                                                                    .fill(Color(rgb: theme.paneBg))
                                                                    .overlay(
                                                                        RoundedRectangle(cornerRadius: 5, style: .continuous)
                                                                            .stroke(Color(rgb: theme.border), lineWidth: 0.6)
                                                                    )
                                                            )
                                                    }
                                                }
                                            } else {
                                                Image(systemName: "plus.circle")
                                                    .font(.system(size: 13))
                                                    .foregroundStyle(Color(rgb: theme.textFaint))
                                                    .frame(width: 24, height: 22)
                                            }
                                        }
                                        .buttonStyle(.plain)
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(
                                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                                            .fill(isHighlighted ? Color(rgb: theme.sidebarActive) : Color.clear)
                                    )
                                    .id(action.id)
                                }
                            }
                            .padding(.horizontal, 6)
                            .padding(.bottom, 8)
                        }
                        .onChange(of: clampedIndex) { newIdx in
                            if items.indices.contains(newIdx) {
                                withAnimation(.easeOut(duration: 0.12)) {
                                    proxy.scrollTo(items[newIdx].id, anchor: .center)
                                }
                            }
                        }
                    }
                }
            }
            .frame(maxWidth: 560)
            .frame(maxHeight: 500)
            .background(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color(rgb: theme.sidebarBg))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(Color(rgb: theme.border), lineWidth: 0.8)
                    )
                    .shadow(color: .black.opacity(theme.dark ? 0.45 : 0.18), radius: 24, x: 0, y: 12)
            )
            .padding(.horizontal, 24)
            .padding(.top, 56)
            .modifier(ActionMenuKeyNavModifier(
                itemCount: items.count,
                selectedIndex: $selectedIndex,
                onConfirm: {
                    if items.indices.contains(clampedIndex) {
                        runAndClose(items[clampedIndex])
                    }
                },
                onEscape: {
                    vm.actionMenuOpen = false
                }
            ))
        }
        .onAppear {
            selectedIndex = 0
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05) {
                searchFocused = true
            }
        }
        .onChange(of: query) { _ in
            selectedIndex = 0
        }
        .sheet(item: $editingShortcutFor) { action in
            ShortcutRecorderSheet(action: action, vm: vm)
                .presentationDetents([.height(290)])
        }
    }

    private func runAndClose(_ action: RettyAction) {
        vm.actionMenuOpen = false
        vm.runAction(action)
    }
}

private struct ActionMenuKeyNavModifier: ViewModifier {
    let itemCount: Int
    @Binding var selectedIndex: Int
    let onConfirm: () -> Void
    let onEscape: () -> Void

    func body(content: Content) -> some View {
        if #available(iOS 17.0, *) {
            content
                .onKeyPress(.upArrow) {
                    if itemCount > 0 {
                        selectedIndex = (selectedIndex - 1 + itemCount) % itemCount
                    }
                    return .handled
                }
                .onKeyPress(.downArrow) {
                    if itemCount > 0 {
                        selectedIndex = (selectedIndex + 1) % itemCount
                    }
                    return .handled
                }
                .onKeyPress(.return) {
                    onConfirm()
                    return .handled
                }
                .onKeyPress(.escape) {
                    onEscape()
                    return .handled
                }
        } else {
            content
        }
    }
}
