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

    /// Parses comma-separated shortcuts (backward compatible with single-shortcut strings).
    static func parseList(_ raw: String) -> [ShortcutBinding] {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        var result: [ShortcutBinding] = []
        var seen = Set<ShortcutBinding>()
        for token in trimmed.split(separator: ",") {
            if let b = parse(String(token)), seen.insert(b).inserted {
                result.append(b)
            }
        }
        return result
    }

    static func serializeList(_ list: [ShortcutBinding]) -> String {
        var seen = Set<ShortcutBinding>()
        let unique = list.filter { seen.insert($0).inserted }
        return unique.map(\.serialized).joined(separator: ",")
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

/// Shared snapshot of currently bound shortcuts so `RettyTerminalUIView.pressesBegan`
/// lets bound `Ctrl`/`Alt` app shortcuts pass through to SwiftUI `.commands` cleanly.
final class ActiveShortcutRegistry {
    static let shared = ActiveShortcutRegistry()
    private var bindings: Set<ShortcutBinding> = []

    func update(_ set: Set<ShortcutBinding>) {
        bindings = set
    }

    func contains(_ uiKey: UIKey) -> Bool {
        guard let b = ShortcutBinding.fromUIKey(uiKey) else { return false }
        return bindings.contains(b)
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

/// Target for opening `ShortcutRecorderSheet`: `editingIndex == nil` adds a new shortcut,
/// while a non-nil index replaces or deletes that specific binding.
struct ShortcutEditTarget: Identifiable, Equatable {
    let action: RettyAction
    let editingIndex: Int?

    var id: String {
        "\(action.rawValue):\(editingIndex.map(String.init) ?? "add")"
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

/// Compact modal sheet for adding, replacing, removing, or resetting shortcuts for an action.
struct ShortcutRecorderSheet: View {
    let target: ShortcutEditTarget
    @ObservedObject var vm: RettyViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var recorded: ShortcutBinding?

    var body: some View {
        let theme = vm.theme
        let lang = vm.appLanguage
        let existing = vm.shortcuts(for: target.action)
        let current: ShortcutBinding? = {
            if let recorded { return recorded }
            if let idx = target.editingIndex, existing.indices.contains(idx) {
                return existing[idx]
            }
            return nil
        }()

        NavigationStack {
            VStack(spacing: 18) {
                VStack(spacing: 6) {
                    Image(systemName: target.action.systemImage)
                        .font(.system(size: 26, weight: .medium))
                        .foregroundStyle(Color(rgb: theme.accent))
                    Text(target.action.title(lang: lang))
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
                        Text(L10n.tr("shortcuts.waiting_input", lang: lang))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    ShortcutCaptureRepresentable(
                        onCapture: { binding in
                            recorded = binding
                            vm.setShortcut(binding, for: target.action, replacingIndex: target.editingIndex)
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

                HStack(spacing: 10) {
                    if let idx = target.editingIndex, existing.indices.contains(idx) {
                        Button(role: .destructive) {
                            vm.removeShortcut(at: idx, for: target.action)
                            dismiss()
                        } label: {
                            Text(L10n.tr("shortcuts.remove", lang: lang))
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    } else if !existing.isEmpty {
                        Button(role: .destructive) {
                            vm.clearShortcuts(for: target.action)
                            dismiss()
                        } label: {
                            Text(L10n.tr("shortcuts.clear", lang: lang))
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.bordered)
                    }

                    Button {
                        vm.resetShortcuts(for: target.action)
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
            .navigationTitle(
                target.editingIndex == nil
                    ? L10n.tr("shortcuts.add_title", lang: lang)
                    : L10n.tr("shortcuts.record_title", lang: lang)
            )
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.tr("common.cancel", lang: lang)) { dismiss() }
                }
            }
        }
    }
}

/// Reusable pill cluster rendering all shortcuts for an action (tap any pill to edit/remove, tap `+` to add).
struct ShortcutPillCluster: View {
    let bindings: [ShortcutBinding]
    let theme: ThemePalette
    let pillBg: Color
    let pillBorder: Color
    let onTapBinding: (Int) -> Void
    let onAddBinding: () -> Void

    var body: some View {
        HStack(spacing: 5) {
            ForEach(Array(bindings.enumerated()), id: \.offset) { idx, binding in
                Button {
                    onTapBinding(idx)
                } label: {
                    HStack(spacing: 2.5) {
                        ForEach(binding.keycaps, id: \.self) { cap in
                            Text(cap)
                                .font(.system(size: 11, weight: .medium, design: .rounded))
                                .foregroundStyle(Color(rgb: theme.textDim))
                                .frame(minWidth: 19, minHeight: 20)
                                .padding(.horizontal, 3.5)
                                .background(
                                    RoundedRectangle(cornerRadius: 5, style: .continuous)
                                        .fill(pillBg)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 5, style: .continuous)
                                                .stroke(pillBorder, lineWidth: 0.6)
                                        )
                                )
                        }
                    }
                }
                .buttonStyle(.plain)
            }

            Button(action: onAddBinding) {
                Image(systemName: "plus.circle")
                    .font(.system(size: 13))
                    .foregroundStyle(Color(rgb: theme.textFaint))
                    .frame(width: 22, height: 22)
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
        }
    }
}

/// Settings sub-screen listing all keyboard shortcuts with multi-shortcut add/edit/remove and Reset All.
struct KeyboardShortcutsSettingsView: View {
    @ObservedObject var vm: RettyViewModel
    @State private var editTarget: ShortcutEditTarget?

    var body: some View {
        let lang = vm.appLanguage
        let theme = vm.theme

        Form {
            ForEach(RettyActionCategory.allCases) { cat in
                let actions = RettyAction.allCases.filter { $0.category == cat }
                Section(cat.title(lang: lang)) {
                    ForEach(actions) { action in
                        let bindings = vm.shortcuts(for: action)
                        HStack(spacing: 10) {
                            Image(systemName: action.systemImage)
                                .font(.system(size: 14, weight: .medium))
                                .foregroundStyle(Color(rgb: theme.accent))
                                .frame(width: 22)
                            Text(action.title(lang: lang))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            Spacer(minLength: 8)

                            ShortcutPillCluster(
                                bindings: bindings,
                                theme: theme,
                                pillBg: Color.secondary.opacity(0.14),
                                pillBorder: Color.secondary.opacity(0.22),
                                onTapBinding: { idx in
                                    editTarget = ShortcutEditTarget(action: action, editingIndex: idx)
                                },
                                onAddBinding: {
                                    editTarget = ShortcutEditTarget(action: action, editingIndex: nil)
                                }
                            )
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
        .sheet(item: $editTarget) { target in
            ShortcutRecorderSheet(target: target, vm: vm)
                .presentationDetents([.height(300)])
        }
    }
}
