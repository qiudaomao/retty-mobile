import SwiftUI

@main
struct RettyMobileApp: App {
    @StateObject private var vm = RettyViewModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RettyRootView(vm: vm)
                .onOpenURL { url in
                    vm.handleDeepLinkURL(url)
                }
        }
        .onChange(of: scenePhase) { phase in
            switch phase {
            case .active:
                vm.onForeground()
            case .background:
                vm.onBackground()
            default:
                break
            }
        }
        .commands {
            CommandGroup(after: .sidebar) {
                Button(L10n.tr("action.toggle_sidebar", lang: vm.appLanguage)) {
                    vm.runAction(.toggleSidebar)
                }
                .optionalKeyboardShortcut(vm.shortcut(for: .toggleSidebar))

                Button(L10n.tr("action.open_action_menu", lang: vm.appLanguage)) {
                    vm.toggleActionMenu()
                }
                .optionalKeyboardShortcut(vm.shortcut(for: .openActionMenu))

                Button(L10n.tr("action.show_waiting", lang: vm.appLanguage)) {
                    vm.runAction(.showWaiting)
                }
                .optionalKeyboardShortcut(vm.shortcut(for: .showWaiting))
            }

            CommandGroup(replacing: .appSettings) {
                Button(L10n.tr("action.open_settings", lang: vm.appLanguage)) {
                    vm.runAction(.openSettings)
                }
                .optionalKeyboardShortcut(vm.shortcut(for: .openSettings))
            }

            CommandGroup(replacing: .newItem) {
                Button(L10n.tr("action.new_tab", lang: vm.appLanguage)) {
                    vm.runAction(.newTab)
                }
                .optionalKeyboardShortcut(vm.shortcut(for: .newTab))

                Button(L10n.tr("action.new_session", lang: vm.appLanguage)) {
                    vm.runAction(.newSession)
                }
                .optionalKeyboardShortcut(vm.shortcut(for: .newSession))

                Button(L10n.tr("action.new_floating_pane", lang: vm.appLanguage)) {
                    vm.runAction(.newFloatingPane)
                }
                .optionalKeyboardShortcut(vm.shortcut(for: .newFloatingPane))

                Button(L10n.tr("action.add_host", lang: vm.appLanguage)) {
                    vm.runAction(.addHost)
                }
                .optionalKeyboardShortcut(vm.shortcut(for: .addHost))

                Divider()

                Button(L10n.tr("action.split_right", lang: vm.appLanguage)) {
                    vm.runAction(.splitRight)
                }
                .optionalKeyboardShortcut(vm.shortcut(for: .splitRight))

                Button(L10n.tr("action.split_down", lang: vm.appLanguage)) {
                    vm.runAction(.splitDown)
                }
                .optionalKeyboardShortcut(vm.shortcut(for: .splitDown))

                Button(L10n.tr("action.toggle_float_pane", lang: vm.appLanguage)) {
                    vm.runAction(.toggleFloatPane)
                }
                .optionalKeyboardShortcut(vm.shortcut(for: .toggleFloatPane))

                Button(L10n.tr("action.zoom_pane", lang: vm.appLanguage)) {
                    vm.runAction(.zoomPane)
                }
                .optionalKeyboardShortcut(vm.shortcut(for: .zoomPane))

                Divider()

                Button(L10n.tr("action.close_pane", lang: vm.appLanguage)) {
                    vm.runAction(.closePane)
                }
                .optionalKeyboardShortcut(vm.shortcut(for: .closePane))

                Button(L10n.tr("action.close_tab", lang: vm.appLanguage)) {
                    vm.runAction(.closeTab)
                }
                .optionalKeyboardShortcut(vm.shortcut(for: .closeTab))
            }

            CommandMenu(L10n.tr("action.cat.tabs_panes", lang: vm.appLanguage)) {
                Button(L10n.tr("action.find_in_terminal", lang: vm.appLanguage)) {
                    vm.runAction(.findInTerminal)
                }
                .optionalKeyboardShortcut(vm.shortcut(for: .findInTerminal))

                Button(L10n.tr("action.clear_terminal", lang: vm.appLanguage)) {
                    vm.runAction(.clearTerminal)
                }
                .optionalKeyboardShortcut(vm.shortcut(for: .clearTerminal))

                Button(L10n.tr("action.copy_current_path", lang: vm.appLanguage)) {
                    vm.runAction(.copyCurrentPath)
                }
                .optionalKeyboardShortcut(vm.shortcut(for: .copyCurrentPath))

                Divider()

                Button(L10n.tr("action.next_pane", lang: vm.appLanguage)) {
                    vm.runAction(.nextPane)
                }
                .optionalKeyboardShortcut(vm.shortcut(for: .nextPane))

                Button(L10n.tr("action.prev_pane", lang: vm.appLanguage)) {
                    vm.runAction(.prevPane)
                }
                .optionalKeyboardShortcut(vm.shortcut(for: .prevPane))

                Button(L10n.tr("action.next_tab", lang: vm.appLanguage)) {
                    vm.runAction(.nextTab)
                }
                .optionalKeyboardShortcut(vm.shortcut(for: .nextTab))

                Button(L10n.tr("action.prev_tab", lang: vm.appLanguage)) {
                    vm.runAction(.prevTab)
                }
                .optionalKeyboardShortcut(vm.shortcut(for: .prevTab))

                Divider()

                ForEach(1...9, id: \.self) { num in
                    Button(L10n.fmt("common.tab_index", lang: vm.appLanguage, num)) {
                        vm.selectTabNumber(num)
                    }
                    .keyboardShortcut(KeyEquivalent(Character("\(num)")), modifiers: .command)
                }

                Divider()

                Button(L10n.tr("action.font_increase", lang: vm.appLanguage)) {
                    vm.runAction(.fontIncrease)
                }
                .optionalKeyboardShortcut(vm.shortcut(for: .fontIncrease))

                Button(L10n.tr("action.font_decrease", lang: vm.appLanguage)) {
                    vm.runAction(.fontDecrease)
                }
                .optionalKeyboardShortcut(vm.shortcut(for: .fontDecrease))

                Button(L10n.tr("action.font_reset", lang: vm.appLanguage)) {
                    vm.runAction(.fontReset)
                }
                .optionalKeyboardShortcut(vm.shortcut(for: .fontReset))

                // Register any additional (2nd, 3rd, ...) custom shortcuts & unbound-default actions
                let extraPairs: [(id: String, action: RettyAction, binding: ShortcutBinding)] = RettyAction.allCases.flatMap { act in
                    let list = vm.shortcuts(for: act)
                    let primaryRenderedInMenu: Bool = {
                        switch act {
                        case .renameSession, .renameTab, .renamePane, .reconnectAll: return false
                        default: return true
                        }
                    }()
                    let slice = primaryRenderedInMenu ? Array(list.dropFirst()) : list
                    return slice.enumerated().map { idx, b in
                        (id: "\(act.rawValue):\(idx):\(b.serialized)", action: act, binding: b)
                    }
                }
                if !extraPairs.isEmpty {
                    Divider()
                    ForEach(extraPairs, id: \.id) { entry in
                        Button(entry.action.title(lang: vm.appLanguage)) {
                            vm.runAction(entry.action)
                        }
                        .optionalKeyboardShortcut(entry.binding)
                    }
                }
            }
        }
    }
}

struct RettyRootView: View {
    @ObservedObject var vm: RettyViewModel
    @Environment(\.colorScheme) private var colorScheme
    @State private var started = false
    @State private var rootSize: CGSize = UIScreen.main.bounds.size

    var body: some View {
        // Use the wide iPad workspace on iPads and unfolded iPhone Duo (951x669 / 669x951 pt),
        // while keeping standard iPhones (even landscape 956x440 pt) and folded iPhone Duo
        // (466x678 / 678x466 pt) in compact Phone mode.
        let isNaturallyCompact = rootSize.width < 600 || rootSize.height < 550
        let usePhoneLayout = isNaturallyCompact || vm.tabletPhoneMode

        ZStack {
            if usePhoneLayout {
                NavigationStack(path: $vm.compactNavPath) {
                    PhoneSessionsView(vm: vm)
                        .navigationDestination(for: SessionNavTarget.self) { target in
                            PhonePanePagerView(
                                vm: vm,
                                hostId: target.hostId,
                                sessionId: target.sessionId
                            )
                        }
                }
            } else {
                TabletWorkspaceView(vm: vm)
            }

            if vm.actionMenuOpen {
                ActionMenuOverlay(vm: vm)
                    .transition(.opacity)
                    .zIndex(100)
            }

            if let toast = vm.toastMessage {
                VStack {
                    Spacer()
                    Text(toast)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(Color(rgb: vm.theme.text))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(
                            Capsule()
                                .fill(.ultraThinMaterial)
                                .overlay(
                                    Capsule()
                                        .stroke(Color.primary.opacity(0.12), lineWidth: 0.75)
                                )
                        )
                        .shadow(color: .black.opacity(0.22), radius: 10, y: 4)
                        .padding(.horizontal, 24)
                        .padding(.bottom, 28)
                }
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .allowsHitTesting(false)
                .zIndex(200)
            }
        }
        .background(
            GeometryReader { geo in
                Color.clear
                    .onAppear {
                        rootSize = geo.size
                        let nowCompact = geo.size.width < 600 || geo.size.height < 550
                        vm.isWideScreen = !nowCompact
                        vm.setFormFactorCompact(nowCompact)
                    }
                    .onChange(of: geo.size) { newSize in
                        let wasCompact = rootSize.width < 600 || rootSize.height < 550
                        let nowCompact = newSize.width < 600 || newSize.height < 550
                        rootSize = newSize
                        vm.isWideScreen = !nowCompact
                        if wasCompact != nowCompact {
                            vm.setFormFactorCompact(nowCompact)
                            if nowCompact,
                               vm.compactNavPath.isEmpty,
                               let hId = vm.selectedHostId,
                               let sId = vm.selectedSessionId {
                                vm.compactNavPath = [SessionNavTarget(hostId: hId, sessionId: sId)]
                            }
                        }
                    }
            }
            .ignoresSafeArea()
        )
        .preferredColorScheme(
            vm.workspace.appearance == "auto"
                ? nil
                : (vm.theme.dark ? .dark : .light)
        )
        .environment(\.locale, vm.appLanguage.locale)
        .sheet(isPresented: $vm.hostDialogOpen) {
            HostConfigSheet(editing: vm.editingHost, vm: vm)
        }
        .sheet(item: $vm.installGuideHost) { host in
            ServerInstallGuideSheet(host: host, vm: vm)
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $vm.waitingSheetOpen) {
            WaitingAgentsSheet(vm: vm, isCompact: usePhoneLayout)
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $vm.sessionPanesSheetOpen) {
            SessionPanesSheet(vm: vm)
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $vm.settingsSheetOpen) {
            SettingsSheet(vm: vm)
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
        .sheet(item: $vm.renameTarget) { target in
            RenameSheet(target: target, vm: vm)
                .presentationDetents([.fraction(0.3)])
        }
        .fullScreenCover(item: $vm.imagePreview) { _ in
            ImagePreviewModalView(vm: vm)
        }
        .onAppear {
            if !started {
                started = true
                vm.start(systemDark: colorScheme == .dark)
            }
        }
        .onChange(of: colorScheme) { newScheme in
            vm.updateSystemDark(newScheme == .dark)
        }
    }
}
