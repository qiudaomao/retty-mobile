import SwiftUI
import UIKit

/// Represents a customizable hardware keyboard shortcut (e.g. `cmd+shift+p`).
struct ShortcutBinding: Codable, Equatable, Hashable {
    let key: String
    let cmd: Bool
    let shift: Bool
    let opt: Bool
    let ctrl: Bool

    init(key: String, cmd: Bool = false, shift: Bool = false, opt: Bool = false, ctrl: Bool = false) {
        self.key = key.lowercased()
        self.cmd = cmd
        self.shift = shift
        self.opt = opt
        self.ctrl = ctrl
    }

    var keycaps: [String] {
        var caps: [String] = []
        if ctrl { caps.append("⌃") }
        if opt { caps.append("⌥") }
        if shift { caps.append("⇧") }
        if cmd { caps.append("⌘") }
        caps.append(displayKey)
        return caps
    }

    var displayKey: String {
        switch key {
        case "=": return "+"
        case " ": return "Space"
        case "\r": return "↩"
        case "\t": return "⇥"
        case "\u{1B}": return "⎋"
        default: return key.uppercased()
        }
    }

    var searchText: String {
        var parts: [String] = []
        if ctrl { parts.append("ctrl control") }
        if opt { parts.append("opt alt option") }
        if shift { parts.append("shift") }
        if cmd { parts.append("cmd command") }
        parts.append(key)
        parts.append(displayKey.lowercased())
        return parts.joined(separator: " ")
    }

    var eventModifiers: EventModifiers {
        var m: EventModifiers = []
        if cmd { m.insert(.command) }
        if shift { m.insert(.shift) }
        if opt { m.insert(.option) }
        if ctrl { m.insert(.control) }
        return m
    }

    var keyEquivalent: KeyEquivalent? {
        guard key.count == 1, let ch = key.first else { return nil }
        return KeyEquivalent(ch)
    }

    /// Canonical string format compatible with macOS Retty (`cmd+shift+p`).
    var serialized: String {
        var parts: [String] = []
        if cmd { parts.append("cmd") }
        if ctrl { parts.append("ctrl") }
        if opt { parts.append("alt") }
        if shift { parts.append("shift") }
        parts.append(key)
        return parts.joined(separator: "+")
    }

    static func parse(_ raw: String) -> ShortcutBinding? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !trimmed.isEmpty else { return nil }
        let parts = trimmed.split(separator: "+").map(String.init)
        guard let last = parts.last, !last.isEmpty else { return nil }
        var cmd = false, shift = false, opt = false, ctrl = false
        for mod in parts.dropLast() {
            switch mod {
            case "cmd", "command", "meta": cmd = true
            case "shift": shift = true
            case "alt", "opt", "option": opt = true
            case "ctrl", "control": ctrl = true
            default: break
            }
        }
        guard cmd || opt || ctrl else { return nil }
        return ShortcutBinding(key: last, cmd: cmd, shift: shift, opt: opt, ctrl: ctrl)
    }

    static func fromUIKey(_ uiKey: UIKey) -> ShortcutBinding? {
        let flags = uiKey.modifierFlags
        let cmd = flags.contains(.command)
        let shift = flags.contains(.shift)
        let opt = flags.contains(.alternate)
        let ctrl = flags.contains(.control)
        guard cmd || opt || ctrl else { return nil }

        let base = uiKey.charactersIgnoringModifiers.lowercased()
        guard base.count == 1, let scalar = base.unicodeScalars.first, scalar.value >= 0x20 else {
            return nil
        }
        return ShortcutBinding(key: base, cmd: cmd, shift: shift, opt: opt, ctrl: ctrl)
    }
}

extension View {
    @ViewBuilder
    func optionalKeyboardShortcut(_ binding: ShortcutBinding?) -> some View {
        if let binding, let eq = binding.keyEquivalent {
            self.keyboardShortcut(eq, modifiers: binding.eventModifiers)
        } else {
            self
        }
    }
}

/// UIKit first-responder view that captures a single hardware keyboard shortcut press.
struct ShortcutCaptureRepresentable: UIViewRepresentable {
    let onCapture: (ShortcutBinding) -> Void
    let onCancel: () -> Void

    func makeUIView(context: Context) -> ShortcutCaptureUIView {
        let v = ShortcutCaptureUIView()
        v.onCapture = onCapture
        v.onCancel = onCancel
        DispatchQueue.main.async {
            v.becomeFirstResponder()
        }
        return v
    }

    func updateUIView(_ uiView: ShortcutCaptureUIView, context: Context) {
        uiView.onCapture = onCapture
        uiView.onCancel = onCancel
        if !uiView.isFirstResponder {
            DispatchQueue.main.async {
                uiView.becomeFirstResponder()
            }
        }
    }

    final class ShortcutCaptureUIView: UIView {
        var onCapture: ((ShortcutBinding) -> Void)?
        var onCancel: (() -> Void)?

        override var canBecomeFirstResponder: Bool { true }

        override func pressesBegan(_ presses: Set<UIPress>, with event: UIPressesEvent?) {
            for press in presses {
                guard let key = press.key else { continue }
                if key.keyCode == .keyboardEscape && key.modifierFlags.intersection([.command, .control, .alternate]).isEmpty {
                    onCancel?()
                    return
                }
                if let binding = ShortcutBinding.fromUIKey(key) {
                    onCapture?(binding)
                    return
                }
            }
            super.pressesBegan(presses, with: event)
        }
    }
}

/// Compact modal sheet for recording, clearing, or resetting a keyboard shortcut for an action.
struct ShortcutRecorderSheet: View {
    let action: RettyAction
    @ObservedObject var vm: RettyViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var recorded: ShortcutBinding?

    var body: some View {
        let theme = vm.theme
        let lang = vm.appLanguage
        let current = recorded ?? vm.shortcut(for: action)

        NavigationStack {
            VStack(spacing: 18) {
                VStack(spacing: 6) {
                    Image(systemName: action.systemImage)
                        .font(.system(size: 26, weight: .medium))
                        .foregroundStyle(Color(rgb: theme.accent))
                    Text(action.title(lang: lang))
                        .font(.headline)
                    Text(L10n.tr("shortcuts.press_keys_hint", lang: lang))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }

                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color(rgb: theme.paneBg))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .stroke(Color(rgb: theme.accent, alpha: 0.7), lineWidth: 1.5)
                        )

                    if let current {
                        HStack(spacing: 6) {
                            ForEach(current.keycaps, id: \.self) { cap in
                                Text(cap)
                                    .font(.system(size: 18, weight: .semibold, design: .rounded))
                                    .foregroundStyle(Color(rgb: theme.text))
                                    .frame(minWidth: 34, minHeight: 34)
                                    .padding(.horizontal, 8)
                                    .background(
                                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                                            .fill(Color(rgb: theme.sidebarHover))
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                                    .stroke(Color(rgb: theme.border), lineWidth: 0.8)
                                            )
                                    )
                            }
                        }
                    } else {
                        Text(L10n.tr("shortcuts.none", lang: lang))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    ShortcutCaptureRepresentable(
                        onCapture: { binding in
                            recorded = binding
                            vm.setShortcut(binding, for: action)
                            dismiss()
                        },
                        onCancel: {
                            dismiss()
                        }
                    )
                    .frame(width: 1, height: 1)
                    .opacity(0.01)
                }
                .frame(height: 72)

                HStack(spacing: 12) {
                    Button(role: .destructive) {
                        vm.setShortcut(nil, for: action)
                        dismiss()
                    } label: {
                        Text(L10n.tr("shortcuts.clear", lang: lang))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)

                    Button {
                        vm.resetShortcut(for: action)
                        dismiss()
                    } label: {
                        Text(L10n.tr("shortcuts.use_default", lang: lang))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }

                Spacer()
            }
            .padding(20)
            .navigationTitle(L10n.tr("shortcuts.record_title", lang: lang))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.tr("common.cancel", lang: lang)) { dismiss() }
                }
            }
        }
    }
}

/// Settings sub-screen listing all keyboard shortcuts with tap-to-rebind and Reset All.
struct KeyboardShortcutsSettingsView: View {
    @ObservedObject var vm: RettyViewModel
    @State private var editingAction: RettyAction?

    var body: some View {
        let lang = vm.appLanguage
        let theme = vm.theme

        Form {
            ForEach(RettyActionCategory.allCases) { cat in
                let actions = RettyAction.allCases.filter { $0.category == cat }
                Section(cat.title(lang: lang)) {
                    ForEach(actions) { action in
                        Button {
                            editingAction = action
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: action.systemImage)
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundStyle(Color(rgb: theme.accent))
                                    .frame(width: 22)
                                Text(action.title(lang: lang))
                                    .foregroundStyle(.primary)
                                Spacer()
                                if let binding = vm.shortcut(for: action) {
                                    HStack(spacing: 3) {
                                        ForEach(binding.keycaps, id: \.self) { cap in
                                            Text(cap)
                                                .font(.system(size: 11.5, weight: .medium, design: .rounded))
                                                .foregroundStyle(.secondary)
                                                .frame(minWidth: 20, minHeight: 20)
                                                .padding(.horizontal, 4)
                                                .background(
                                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                                        .fill(Color.secondary.opacity(0.14))
                                                )
                                        }
                                    }
                                } else {
                                    Text(L10n.tr("shortcuts.none", lang: lang))
                                        .font(.caption)
                                        .foregroundStyle(.tertiary)
                                }
                            }
                        }
                    }
                }
            }

            Section {
                Button(role: .destructive) {
                    vm.resetAllShortcuts()
                } label: {
                    Text(L10n.tr("shortcuts.reset_all", lang: lang))
                }
            }
        }
        .navigationTitle(L10n.tr("shortcuts.title", lang: lang))
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editingAction) { action in
            ShortcutRecorderSheet(action: action, vm: vm)
                .presentationDetents([.height(290)])
        }
    }
}
