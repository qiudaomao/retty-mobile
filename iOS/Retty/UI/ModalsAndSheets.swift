import SwiftUI
import UIKit

struct JumpHopDraft: Identifiable, Equatable {
    let id = UUID()
    var host: String
    var password: String
    var hasSavedPassword: Bool = false
}

struct HostConfigSheet: View {
    let editing: HostState?
    @ObservedObject var vm: RettyViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var label: String = ""
    @State private var url: String = "ssh://"
    @State private var backupUrl: String = ""
    @State private var backend: String = "rex"
    @State private var jumpHops: [JumpHopDraft] = []
    @State private var sshPassword: String = ""
    @State private var sshPrivateKey: String = ""
    @State private var sshKeyPassphrase: String = ""
    @State private var derivedPublicKey: String? = nil
    @State private var derivedFingerprint: String? = nil
    @State private var copyKeyToHostOnSave: Bool = false
    @State private var isCopyingKey: Bool = false
    @State private var copyKeyFeedback: String? = nil
    @State private var copyKeySucceeded: Bool = false
    @State private var publicKeyCopiedBadge: Bool = false
    @State private var duplicateHostName: String? = nil

    private var isHttp: Bool {
        let u = url.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let b = backupUrl.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let primaryHttp = u.hasPrefix("http://") || u.hasPrefix("https://")
        let backupIsSsh = b.hasPrefix("ssh://")
        return primaryHttp && !backupIsSsh
    }

    private var hasPrivateKey: Bool {
        !sshPrivateKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    private func refreshDerivedPublicKey() {
        if let info = vm.deriveSshPublicKey(privateKeyPem: sshPrivateKey, passphrase: sshKeyPassphrase) {
            derivedPublicKey = info.publicKey
            derivedFingerprint = info.fingerprint
        } else {
            derivedPublicKey = nil
            derivedFingerprint = nil
        }
    }

    var body: some View {
        let lang = vm.appLanguage
        let theme = vm.theme
        NavigationStack {
            Form {
                Section(L10n.tr("host_form.backend", lang: lang)) {
                    Picker(L10n.tr("host_form.backend", lang: lang), selection: $backend) {
                        Text("Rex").tag("rex")
                        Text("herdr-core").tag("herdr-core")
                    }
                    .pickerStyle(.segmented)
                }

                Section {
                    TextField(L10n.tr("host_form.name_optional", lang: lang), text: $label)
                        .autocorrectionDisabled()
                    TextField(L10n.tr("host_form.url_placeholder", lang: lang), text: $url)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                    TextField(L10n.tr("host_form.backup_url_placeholder", lang: lang), text: $backupUrl)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                } header: {
                    Text(L10n.tr("host_form.host", lang: lang))
                } footer: {
                    Text(L10n.tr("host_form.backup_url_hint", lang: lang))
                }

                if !isHttp {
                    // Multi-line SSH Jump Hops section (matching macOS Retty desktop)
                    Section {
                        if jumpHops.isEmpty {
                            Text(L10n.tr("host_form.jump_hops_empty", lang: lang))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        } else {
                            ForEach(Array(jumpHops.enumerated()), id: \.element.id) { idx, _ in
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack(spacing: 8) {
                                        Text("\(idx + 1)")
                                            .font(.system(size: 11, weight: .semibold))
                                            .foregroundStyle(Color(rgb: theme.accent))
                                            .frame(width: 20, height: 20)
                                            .background(Circle().fill(Color(rgb: theme.accent).opacity(0.16)))

                                        TextField(
                                            L10n.tr("host_form.jump_host_placeholder", lang: lang),
                                            text: $jumpHops[idx].host
                                        )
                                        .textInputAutocapitalization(.never)
                                        .autocorrectionDisabled()

                                        Button {
                                            jumpHops.remove(at: idx)
                                        } label: {
                                            Image(systemName: "minus.circle.fill")
                                                .foregroundStyle(Color(rgb: theme.error))
                                        }
                                        .buttonStyle(.plain)
                                    }

                                    SecureField(
                                        jumpHops[idx].hasSavedPassword
                                            ? L10n.tr("host_form.jump_password_saved", lang: lang)
                                            : L10n.tr("host_form.jump_password_optional", lang: lang),
                                        text: $jumpHops[idx].password
                                    )
                                    .padding(.leading, 28)
                                }
                                .padding(.vertical, 2)
                            }
                        }

                        Button {
                            jumpHops.append(JumpHopDraft(host: "", password: "", hasSavedPassword: false))
                        } label: {
                            Label(L10n.tr("host_form.add_hop", lang: lang), systemImage: "plus.circle")
                        }
                    } header: {
                        Text(L10n.tr("host_form.jump_hops", lang: lang))
                    }

                    Section(L10n.tr("host_form.ssh_auth", lang: lang)) {
                        SecureField(
                            editing?.hasPassword == true
                                ? L10n.tr("host_form.ssh_password_saved", lang: lang)
                                : L10n.tr("host_form.ssh_password_optional", lang: lang),
                            text: $sshPassword
                        )

                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(L10n.tr("host_form.ssh_key_pem", lang: lang))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Button {
                                    if let gen = vm.generateSshKey(passphrase: sshKeyPassphrase.isEmpty ? nil : sshKeyPassphrase) {
                                        sshPrivateKey = gen.privateKeyPem
                                        derivedPublicKey = gen.publicKey
                                        derivedFingerprint = gen.fingerprint
                                        copyKeyToHostOnSave = true
                                        copyKeyFeedback = nil
                                        copyKeySucceeded = false
                                    }
                                } label: {
                                    Label(L10n.tr("host_form.generate_key", lang: lang), systemImage: "key.fill")
                                        .font(.caption.weight(.semibold))
                                }
                                .buttonStyle(.bordered)
                                .controlSize(.mini)
                            }

                            TextEditor(text: $sshPrivateKey)
                                .font(.system(size: 11, design: .monospaced))
                                .frame(minHeight: 88)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                                .onChange(of: sshPrivateKey) { _ in
                                    refreshDerivedPublicKey()
                                }
                        }

                        if hasPrivateKey {
                            SecureField(L10n.tr("host_form.key_passphrase", lang: lang), text: $sshKeyPassphrase)
                                .onChange(of: sshKeyPassphrase) { _ in
                                    refreshDerivedPublicKey()
                                }

                            if let pub = derivedPublicKey, let fp = derivedFingerprint {
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack {
                                        Text(fp)
                                            .font(.system(size: 10.5, design: .monospaced))
                                            .foregroundStyle(.secondary)
                                            .lineLimit(1)
                                            .truncationMode(.middle)
                                        Spacer()
                                        Button {
                                            UIPasteboard.general.string = pub
                                            publicKeyCopiedBadge = true
                                            DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
                                                publicKeyCopiedBadge = false
                                            }
                                        } label: {
                                            Text(
                                                publicKeyCopiedBadge
                                                    ? L10n.tr("host_form.public_key_copied", lang: lang)
                                                    : L10n.tr("host_form.copy_public_key", lang: lang)
                                            )
                                            .font(.caption2.weight(.medium))
                                        }
                                        .buttonStyle(.bordered)
                                        .controlSize(.mini)
                                    }
                                }
                            }

                            Toggle(isOn: $copyKeyToHostOnSave) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(L10n.tr("host_form.copy_key_to_host_toggle", lang: lang))
                                        .font(.subheadline)
                                    Text(L10n.tr("host_form.copy_key_to_host_sub", lang: lang))
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }

                            Button {
                                isCopyingKey = true
                                copyKeyFeedback = nil
                                copyKeySucceeded = false
                                let hopInputs = jumpHops
                                    .map { (host: $0.host.trimmingCharacters(in: .whitespacesAndNewlines), password: $0.password) }
                                    .filter { !$0.host.isEmpty }
                                vm.copyKeyToHostAndTrust(
                                    hostId: editing?.id,
                                    url: url,
                                    jumpHops: hopInputs,
                                    sshPassword: sshPassword.isEmpty ? nil : sshPassword,
                                    sshPrivateKeyPem: sshPrivateKey,
                                    sshKeyPassphrase: sshKeyPassphrase
                                ) { res in
                                    isCopyingKey = false
                                    switch res {
                                    case .success(let count):
                                        copyKeySucceeded = true
                                        copyKeyFeedback = L10n.fmt("host_form.key_trusted", lang: lang, count)
                                        // Already copied & trusted, no need to copy a second time on Save
                                        copyKeyToHostOnSave = false
                                    case .failure(let err):
                                        copyKeySucceeded = false
                                        copyKeyFeedback = err.localizedDescription
                                    }
                                }
                            } label: {
                                HStack(spacing: 8) {
                                    if isCopyingKey {
                                        ProgressView()
                                            .controlSize(.small)
                                        Text(L10n.tr("host_form.copying_key", lang: lang))
                                    } else {
                                        Image(systemName: "arrow.up.doc.on.clipboard")
                                        Text(L10n.tr("host_form.copy_key_now", lang: lang))
                                    }
                                }
                            }
                            .disabled(isCopyingKey || url.trimmingCharacters(in: .whitespacesAndNewlines).count <= 4)

                            if let fb = copyKeyFeedback {
                                HStack(spacing: 6) {
                                    Image(systemName: copyKeySucceeded ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                                        .foregroundStyle(copyKeySucceeded ? Color(rgb: theme.online) : Color(rgb: theme.error))
                                    Text(fb)
                                        .font(.caption)
                                        .foregroundStyle(copyKeySucceeded ? Color(rgb: theme.online) : Color(rgb: theme.error))
                                }
                            }
                        }
                    }
                }

                if let editing {
                    Section {
                        Button(L10n.tr("hosts.remove_host", lang: lang), role: .destructive) {
                            vm.removeHost(editing.id)
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(editing == nil ? L10n.tr("hosts.add_host", lang: lang) : L10n.tr("hosts.edit_host", lang: lang))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.tr("common.cancel", lang: lang)) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.tr("common.save", lang: lang)) {
                        let hopInputs = jumpHops
                            .map { (host: $0.host.trimmingCharacters(in: .whitespacesAndNewlines), password: $0.password) }
                            .filter { !$0.host.isEmpty }
                        if let dup = vm.findDuplicateHost(
                            editingId: editing?.id,
                            url: url,
                            backend: backend,
                            jumpHops: hopInputs.map(\.host)
                        ) {
                            duplicateHostName = dup.label
                            return
                        }
                        vm.saveHost(
                            editingId: editing?.id,
                            label: label,
                            url: url,
                            backupUrl: backupUrl,
                            backend: backend,
                            jumpHops: hopInputs,
                            sshPassword: sshPassword.isEmpty ? nil : sshPassword,
                            sshPrivateKeyPem: sshPrivateKey,
                            sshKeyPassphrase: sshKeyPassphrase,
                            copyKeyToHostAndTrustOnSave: copyKeyToHostOnSave
                        )
                        dismiss()
                    }
                    .disabled(url.trimmingCharacters(in: .whitespacesAndNewlines).count <= 4)
                }
            }
            .alert(
                L10n.tr("host_form.duplicate_title", lang: lang),
                isPresented: Binding(
                    get: { duplicateHostName != nil },
                    set: { if !$0 { duplicateHostName = nil } }
                )
            ) {
                Button(L10n.tr("common.cancel", lang: lang), role: .cancel) {
                    duplicateHostName = nil
                }
                Button(L10n.tr("host_form.add_anyway", lang: lang)) {
                    duplicateHostName = nil
                    let hopInputs = jumpHops
                        .map { (host: $0.host.trimmingCharacters(in: .whitespacesAndNewlines), password: $0.password) }
                        .filter { !$0.host.isEmpty }
                    vm.saveHost(
                        editingId: editing?.id,
                        label: label,
                        url: url,
                        backupUrl: backupUrl,
                        backend: backend,
                        jumpHops: hopInputs,
                        sshPassword: sshPassword.isEmpty ? nil : sshPassword,
                        sshPrivateKeyPem: sshPrivateKey,
                        sshKeyPassphrase: sshKeyPassphrase,
                        copyKeyToHostAndTrustOnSave: copyKeyToHostOnSave,
                        allowDuplicate: true
                    )
                    dismiss()
                }
            } message: {
                Text(L10n.fmt("host_form.duplicate_message", lang: lang, duplicateHostName ?? ""))
            }
            .onAppear {
                if let editing {
                    label = editing.label
                    url = editing.url
                    backupUrl = editing.backupUrl ?? ""
                    backend = editing.backend
                    if !editing.jumpHops.isEmpty {
                        jumpHops = editing.jumpHops.map {
                            JumpHopDraft(host: $0.host, password: "", hasSavedPassword: $0.hasPassword)
                        }
                    } else if let jh = editing.jumpHost, !jh.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        jumpHops = jh
                            .split(separator: ",")
                            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                            .filter { !$0.isEmpty }
                            .map { JumpHopDraft(host: $0, password: "", hasSavedPassword: false) }
                    } else {
                        jumpHops = []
                    }
                    sshPrivateKey = KeychainStore.shared.getKeyPem(hostId: editing.id, url: editing.url) ?? ""
                    sshKeyPassphrase = KeychainStore.shared.getPassphrase(hostId: editing.id, url: editing.url) ?? ""
                    refreshDerivedPublicKey()
                }
            }
        }
    }
}

struct WaitingAgentsSheet: View {
    @ObservedObject var vm: RettyViewModel
    let isCompact: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let theme = vm.theme
        let lang = vm.appLanguage
        NavigationStack {
            Group {
                if vm.workspace.waitingItems.isEmpty {
                    VStack(spacing: 8) {
                        RettyIcons.eye(color: Color(rgb: theme.textFaint), size: 28)
                        Text(L10n.tr("waiting.empty", lang: lang))
                            .font(.system(size: 13.5))
                            .foregroundStyle(Color(rgb: theme.textDim))
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVStack(spacing: 6) {
                            ForEach(vm.workspace.waitingItems) { item in
                                let col = statusBadgeColor(state: item.state, unseen: false, theme: theme) ?? Color(rgb: theme.accent)
                                Button {
                                    vm.jumpToWaitingItem(item, isCompact: isCompact)
                                    dismiss()
                                } label: {
                                    HStack(spacing: 10) {
                                        ProgramGlyphCard(glyph: item.glyph, theme: theme, size: 24, statusColor: col)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(item.statusTitle ?? item.title)
                                                .font(.system(size: 13, weight: .medium))
                                                .foregroundStyle(Color(rgb: theme.text))
                                                .lineLimit(1)
                                            Text("\(item.hostLabel) · \(item.sessionLabel)")
                                                .font(.system(size: 11))
                                                .foregroundStyle(Color(rgb: theme.textDim))
                                                .lineLimit(1)
                                            if let msg = item.statusMsg, !msg.isEmpty {
                                                Text(msg)
                                                    .font(.system(size: 11))
                                                    .foregroundStyle(Color(rgb: theme.textFaint))
                                                    .lineLimit(1)
                                            }
                                        }
                                        Spacer()
                                        Text(L10n.statusLabel(item.state, lang: lang))
                                            .font(.system(size: 10, weight: .bold))
                                            .foregroundStyle(col)
                                    }
                                    .padding(10)
                                    .background(
                                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                                            .fill(Color(rgb: theme.sidebarHover))
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(14)
                    }
                }
            }
            .background(Color(rgb: theme.sidebarBg).ignoresSafeArea())
            .navigationTitle(L10n.fmt("waiting.title_count", lang: lang, vm.workspace.waitingItems.count))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.tr("common.done", lang: lang)) { dismiss() }
                }
            }
        }
    }
}

struct SessionPanesSheet: View {
    @ObservedObject var vm: RettyViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let theme = vm.theme
        let lang = vm.appLanguage
        NavigationStack {
            if let host = vm.activeHost, let session = vm.activeSession {
                let panes = session.orderedPanes
                let grouped = Dictionary(grouping: panes, by: { $0.windowId })

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 8) {
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(session.label)
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundStyle(Color(rgb: theme.text))
                                Text(L10n.fmt("session_panes.summary", lang: lang, host.label, session.windows.count, panes.count))
                                    .font(.system(size: 12))
                                    .foregroundStyle(Color(rgb: theme.textDim))
                            }
                            Spacer()
                            Button {
                                vm.newTab(hostId: host.id, sessionId: session.sessionId, anchorBlockId: vm.focusedBlockId)
                                dismiss()
                            } label: {
                                RettyIcons.plus(color: Color(rgb: theme.accent), size: 15)
                                    .frame(width: 32, height: 32)
                            }
                            .buttonStyle(.plain)

                            if let fid = vm.focusedBlockId {
                                Button {
                                    vm.splitPane(hostId: host.id, sessionId: session.sessionId, blockId: fid, direction: "horizontal")
                                    dismiss()
                                } label: {
                                    RettyIcons.splitRight(color: Color(rgb: theme.textDim), size: 15)
                                        .frame(width: 32, height: 32)
                                }
                                .buttonStyle(.plain)

                                Button {
                                    vm.splitPane(hostId: host.id, sessionId: session.sessionId, blockId: fid, direction: "vertical")
                                    dismiss()
                                } label: {
                                    RettyIcons.splitDown(color: Color(rgb: theme.textDim), size: 15)
                                        .frame(width: 32, height: 32)
                                }
                                .buttonStyle(.plain)
                            }
                        }

                        ForEach(Array(session.windows.enumerated()), id: \.element.windowId) { wIdx, win in
                            let winPanes = grouped[win.windowId] ?? []
                            Text(L10n.fmt("session_panes.tab_header", lang: lang, wIdx + 1, win.label ?? winPanes.first?.windowTitle ?? win.windowId))
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Color(rgb: theme.textDim))
                                .padding(.top, 6)

                            ForEach(winPanes) { p in
                                let isFocused = p.blockId == vm.focusedBlockId
                                let meta = host.blocks[p.blockId]
                                let badge = statusBadgeColor(state: p.statusState, unseen: p.unseen, theme: theme)
                                HStack(spacing: 8) {
                                    ProgramGlyphCard(glyph: meta?.glyph ?? "terminal", theme: theme, size: 20, statusColor: badge)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(p.paneTitle)
                                            .font(.system(size: 13, weight: isFocused ? .semibold : .regular))
                                            .foregroundStyle(Color(rgb: theme.text))
                                            .lineLimit(1)
                                        if let pwd = p.pwd, !pwd.isEmpty {
                                            Text(pwd)
                                                .font(.system(size: 11))
                                                .foregroundStyle(Color(rgb: theme.textFaint))
                                                .lineLimit(1)
                                        }
                                    }
                                    Spacer()
                                    Text("\(p.globalIndex + 1)/\(p.totalPanes)")
                                        .font(.system(size: 11))
                                        .foregroundStyle(Color(rgb: theme.textFaint))
                                    Button {
                                        vm.closePane(hostId: p.hostId, sessionId: p.sessionId, blockId: p.blockId)
                                    } label: {
                                        RettyIcons.close(color: Color(rgb: theme.textFaint), size: 12)
                                            .frame(width: 24, height: 24)
                                    }
                                    .buttonStyle(.plain)
                                }
                                .padding(.horizontal, 10)
                                .padding(.vertical, 8)
                                .background(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .fill(Color(rgb: isFocused ? theme.sidebarActive : theme.sidebarHover))
                                )
                                .contentShape(Rectangle())
                                .onTapGesture {
                                    vm.focusPane(
                                        hostId: p.hostId,
                                        sessionId: p.sessionId,
                                        windowId: p.windowId,
                                        blockId: p.blockId,
                                        enterCompactPane: true
                                    )
                                    dismiss()
                                }
                            }
                        }
                    }
                    .padding(16)
                }
                .background(Color(rgb: theme.sidebarBg).ignoresSafeArea())
                .navigationTitle(L10n.tr("session_panes.title", lang: lang))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(L10n.tr("common.done", lang: lang)) { dismiss() }
                    }
                }
            }
        }
    }
}

struct SettingsSheet: View {
    @ObservedObject var vm: RettyViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var fontSlider: Double = 13

    var body: some View {
        let theme = vm.theme
        let ws = vm.workspace
        let lang = vm.appLanguage
        let onlineCount = ws.hosts.filter { $0.status == "online" }.count

        NavigationStack {
            Form {
                // Hosts & Connections
                Section {
                    HStack {
                        Label {
                            Text(L10n.tr("settings.connected_hosts", lang: lang))
                        } icon: {
                            SettingsIconBadge(systemName: "network", color: .green)
                        }
                        Spacer()
                        Text(L10n.fmt("settings.online_count", lang: lang, onlineCount, ws.hosts.count))
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }

                    Button {
                        vm.reconnectAllOnForeground()
                        dismiss()
                    } label: {
                        Label {
                            Text(L10n.tr("settings.reconnect_all", lang: lang))
                                .foregroundStyle(.primary)
                        } icon: {
                            SettingsIconBadge(systemName: "arrow.clockwise", color: .teal)
                        }
                    }

                    Button {
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                            vm.openAddHostDialog()
                        }
                    } label: {
                        Label {
                            Text(L10n.tr("settings.add_new_host", lang: lang))
                                .foregroundStyle(.primary)
                        } icon: {
                            SettingsIconBadge(systemName: "plus", color: Color(rgb: theme.accent))
                        }
                    }

                    Toggle(isOn: $vm.iCloudSyncEnabled) {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(L10n.tr("settings.icloud_sync", lang: lang))
                                Text(L10n.tr("settings.icloud_sync_sub", lang: lang))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        } icon: {
                            SettingsIconBadge(systemName: "icloud.fill", color: .cyan)
                        }
                    }

                    if vm.iCloudSyncEnabled {
                        Button {
                            vm.syncWithICloud()
                        } label: {
                            HStack {
                                Label {
                                    Text(L10n.tr("settings.icloud_sync_now", lang: lang))
                                        .foregroundStyle(.primary)
                                } icon: {
                                    SettingsIconBadge(systemName: "arrow.triangle.2.circlepath.icloud", color: .blue)
                                }
                                Spacer()
                                if let dt = vm.lastICloudSync {
                                    Text(dt, style: .time)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                } header: {
                    Text(L10n.tr("settings.connections", lang: lang))
                }

                // Appearance, Language & Theme Palette
                Section {
                    Picker(L10n.tr("settings.appearance", lang: lang), selection: Binding(
                        get: { ws.appearance },
                        set: { vm.setAppearance($0, lightTheme: ws.lightTheme, darkTheme: ws.darkTheme) }
                    )) {
                        Text(L10n.tr("settings.appearance_system", lang: lang)).tag("auto")
                        Text(L10n.tr("settings.appearance_light", lang: lang)).tag("light")
                        Text(L10n.tr("settings.appearance_dark", lang: lang)).tag("dark")
                    }
                    .pickerStyle(.segmented)
                    .listRowInsets(EdgeInsets(top: 10, leading: 16, bottom: 10, trailing: 16))

                    Picker(selection: $vm.appLanguage) {
                        ForEach(AppLanguage.allCases) { option in
                            Text(option.displayName(in: lang)).tag(option)
                        }
                    } label: {
                        Label {
                            Text(L10n.tr("settings.language", lang: lang))
                        } icon: {
                            SettingsIconBadge(systemName: "globe", color: .purple)
                        }
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Text(L10n.tr("settings.theme", lang: lang))
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.secondary)

                        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
                            ForEach(ws.themes) { t in
                                let selected = (t.dark && ws.darkTheme == t.id) || (!t.dark && ws.lightTheme == t.id)
                                ThemePreviewCard(palette: t, selected: selected, accentRgb: theme.accent) {
                                    if t.dark {
                                        vm.setAppearance(ws.appearance, lightTheme: ws.lightTheme, darkTheme: t.id)
                                    } else {
                                        vm.setAppearance(ws.appearance, lightTheme: t.id, darkTheme: ws.darkTheme)
                                    }
                                }
                            }
                        }
                    }
                    .padding(.vertical, 6)

                    if UIApplication.shared.supportsAlternateIcons {
                        VStack(alignment: .leading, spacing: 10) {
                            Label {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(L10n.tr("settings.app_icon", lang: lang))
                                    Text(L10n.tr("settings.app_icon_sub", lang: lang))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            } icon: {
                                SettingsIconBadge(systemName: "app.dashed", color: .orange)
                            }

                            LazyVGrid(
                                columns: [
                                    GridItem(.flexible(), spacing: 10),
                                    GridItem(.flexible(), spacing: 10),
                                    GridItem(.flexible(), spacing: 10),
                                ],
                                spacing: 10
                            ) {
                                ForEach(AppIconOption.allCases) { option in
                                    AppIconPreviewCard(
                                        option: option,
                                        selected: vm.appIcon == option,
                                        accentRgb: theme.accent,
                                        theme: theme,
                                        lang: lang
                                    ) {
                                        vm.selectAppIcon(option)
                                    }
                                }
                            }
                        }
                        .padding(.vertical, 6)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(L10n.tr("settings.tab_layout", lang: lang))
                                Text(L10n.tr("settings.tab_layout_sub", lang: lang))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        } icon: {
                            SettingsIconBadge(systemName: "sidebar.squares.left", color: .indigo)
                        }

                        Picker(L10n.tr("settings.tab_layout", lang: lang), selection: $vm.verticalTabs) {
                            Text(L10n.tr("settings.tab_layout_horizontal", lang: lang)).tag(false)
                            Text(L10n.tr("settings.tab_layout_vertical", lang: lang)).tag(true)
                        }
                        .pickerStyle(.segmented)
                    }
                    .padding(.vertical, 4)

                    Toggle(isOn: $vm.paneIconCutout) {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(L10n.tr("settings.pane_cutout", lang: lang))
                                Text(L10n.tr("settings.pane_cutout_sub", lang: lang))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        } icon: {
                            SettingsIconBadge(systemName: "app.badge.fill", color: .cyan)
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(L10n.tr("settings.working_glow", lang: lang))
                                Text(L10n.tr("settings.working_glow_sub", lang: lang))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        } icon: {
                            SettingsIconBadge(systemName: "sparkles", color: .pink)
                        }

                        Picker(L10n.tr("settings.working_glow", lang: lang), selection: $vm.workingIconEffect) {
                            ForEach(WorkingIconEffect.allCases) { eff in
                                Text(eff.label(lang: lang)).tag(eff)
                            }
                        }
                        .pickerStyle(.segmented)
                    }
                    .padding(.vertical, 4)
                } header: {
                    Text(L10n.tr("settings.appearance", lang: lang))
                }

                // Terminal behavior & typography
                Section {
                    Toggle(isOn: $vm.smoothScrolling) {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(L10n.tr("settings.smooth_scrolling", lang: lang))
                                Text(L10n.tr("settings.smooth_scrolling_sub", lang: lang))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        } icon: {
                            SettingsIconBadge(systemName: "hand.draw.fill", color: .blue)
                        }
                    }

                    Toggle(isOn: $vm.copyOnSelect) {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(L10n.tr("settings.copy_on_select", lang: lang))
                                Text(L10n.tr("settings.copy_on_select_sub", lang: lang))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        } icon: {
                            SettingsIconBadge(systemName: "doc.on.doc.fill", color: .teal)
                        }
                    }

                    Toggle(isOn: $vm.autoSwitchAgentChat) {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(L10n.tr("settings.auto_switch_agent_chat", lang: lang))
                                Text(L10n.tr("settings.auto_switch_agent_chat_sub", lang: lang))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        } icon: {
                            SettingsIconBadge(systemName: "bubble.left.and.text.bubble.right.fill", color: .purple)
                        }
                    }

                    Toggle(isOn: $vm.chatFollowLatest) {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(L10n.tr("settings.chat_follow_latest", lang: lang))
                                Text(L10n.tr("settings.chat_follow_latest_sub", lang: lang))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        } icon: {
                            SettingsIconBadge(systemName: "arrow.down.to.line", color: .blue)
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(L10n.tr("settings.host_metrics_style", lang: lang))
                                Text(L10n.tr("settings.host_metrics_style_sub", lang: lang))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        } icon: {
                            SettingsIconBadge(systemName: "gauge.with.dots.needle.33percent", color: .green)
                        }
                        Picker(L10n.tr("settings.host_metrics_style", lang: lang), selection: $vm.hostMetricsStyle) {
                            Text(L10n.tr("settings.host_metrics_off", lang: lang)).tag("off")
                            Text(L10n.tr("settings.host_metrics_ring", lang: lang)).tag("ring")
                            Text(L10n.tr("settings.host_metrics_bars", lang: lang)).tag("bars")
                        }
                        .pickerStyle(.segmented)
                    }
                    .padding(.vertical, 2)

                    Toggle(isOn: $vm.terminalInputField) {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(L10n.tr("settings.terminal_input_field", lang: lang))
                                Text(L10n.tr("settings.terminal_input_field_sub", lang: lang))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        } icon: {
                            ZStack {
                                RoundedRectangle(cornerRadius: 7, style: .continuous)
                                    .fill(Color.orange.gradient)
                                    .frame(width: 28, height: 28)
                                RettyIcons.editNote(color: .white, size: 16)
                            }
                        }
                    }

                    Toggle(isOn: $vm.agentNotifications) {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(L10n.tr("settings.agent_notifications", lang: lang))
                                Text(L10n.tr("settings.agent_notifications_sub", lang: lang))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        } icon: {
                            SettingsIconBadge(systemName: "bell.badge.fill", color: .red)
                        }
                    }

                    if #available(iOS 16.2, *) {
                        Toggle(isOn: $vm.liveActivitiesEnabled) {
                            Label {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(L10n.tr("settings.live_activities", lang: lang))
                                    Text(L10n.tr("settings.live_activities_sub", lang: lang))
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                            } icon: {
                                SettingsIconBadge(systemName: "platter.filled.top.iphone", color: .cyan)
                            }
                        }

                        if vm.liveActivitiesEnabled {
                            VStack(alignment: .leading, spacing: 8) {
                                Text(L10n.tr("settings.live_activities_states", lang: lang))
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(.secondary)

                                VStack(spacing: 8) {
                                    HStack(spacing: 8) {
                                        liveActivityStatusChip(.working, lang: lang)
                                        liveActivityStatusChip(.blocked, lang: lang)
                                    }
                                    HStack(spacing: 8) {
                                        liveActivityStatusChip(.error, lang: lang)
                                        liveActivityStatusChip(.done, lang: lang)
                                    }
                                }

                                if vm.liveActivityStates.isEmpty {
                                    Text(L10n.tr("settings.live_activities_states_none", lang: lang))
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }

                    Toggle(isOn: $vm.fitWidthOnPhone) {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(L10n.tr("settings.fit_width", lang: lang))
                                Text(L10n.tr("settings.fit_width_sub", lang: lang))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        } icon: {
                            SettingsIconBadge(systemName: "arrow.left.and.right.square.fill", color: .indigo)
                        }
                    }

                    NavigationLink {
                        KeyboardShortcutsSettingsView(vm: vm)
                    } label: {
                        Label {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(L10n.tr("shortcuts.title", lang: lang))
                                Text(L10n.tr("shortcuts.settings_sub", lang: lang))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        } icon: {
                            SettingsIconBadge(systemName: "command", color: .gray)
                        }
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Label {
                                Text(L10n.tr("settings.font_size", lang: lang))
                            } icon: {
                                SettingsIconBadge(systemName: "textformat.size", color: .orange)
                            }
                            Spacer()
                            Text("\(Int(fontSlider)) pt")
                                .font(.subheadline.monospacedDigit().weight(.medium))
                                .foregroundStyle(.secondary)
                        }

                        // Live JetBrains Mono terminal preview
                        HStack(spacing: 6) {
                            Text("~/retty")
                                .foregroundStyle(Color(rgb: theme.accent))
                            Text("$")
                                .foregroundStyle(Color(rgb: theme.textDim))
                            Text("cargo run --release")
                                .foregroundStyle(Color(rgb: theme.text))
                            Spacer(minLength: 0)
                        }
                        .font(.custom("JetBrainsMono-Regular", size: CGFloat(fontSlider)))
                        .lineLimit(1)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color(rgb: theme.paneBg))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .stroke(Color(rgb: theme.border), lineWidth: 0.5)
                                )
                        )

                        HStack(spacing: 12) {
                            Text("A")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                            Slider(value: $fontSlider, in: 9...24, step: 1) { editing in
                                if !editing {
                                    vm.setFontSize(Float(fontSlider))
                                }
                            }
                            .tint(Color(rgb: theme.accent))
                            Text("A")
                                .font(.title3)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                } header: {
                    Text(L10n.tr("settings.terminal", lang: lang))
                } footer: {
                    Text(L10n.tr("settings.font_size_footer", lang: lang))
                }

                // Engine info
                Section {
                    HStack {
                        Text(L10n.tr("settings.version", lang: lang))
                        Spacer()
                        Text("0.1.6")
                            .foregroundStyle(.secondary)
                    }
                    NavigationLink {
                        RecentUpdatesView(theme: theme, lang: lang)
                    } label: {
                        HStack(spacing: 12) {
                            SettingsIconBadge(systemName: "sparkles.rectangle.stack", color: .indigo)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(L10n.tr("update.recent_updates", lang: lang))
                                    .foregroundStyle(.primary)
                                Text(L10n.tr("update.recent_updates_sub", lang: lang))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    HStack {
                        Text(L10n.tr("settings.terminal_engine", lang: lang))
                        Spacer()
                        Text("libghostty-vt + russh")
                            .font(.footnote.monospaced())
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text(L10n.tr("settings.about", lang: lang))
                }
            }
            .formStyle(.grouped)
            .navigationTitle(L10n.tr("settings.title", lang: lang))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.tr("common.done", lang: lang)) { dismiss() }
                        .fontWeight(.semibold)
                }
            }
            .onAppear {
                fontSlider = Double(ws.fontSize)
            }
        }
    }

    @ViewBuilder
    private func liveActivityStatusChip(_ status: LiveActivityStatus, lang: AppLanguage) -> some View {
        let isSelected = vm.liveActivityStates.contains(status)
        let tint: Color = {
            switch status {
            case .working: return .blue
            case .blocked: return .orange
            case .error: return .red
            case .done: return .green
            }
        }()

        Button {
            vm.toggleLiveActivityStatus(status)
        } label: {
            HStack(spacing: 6) {
                Image(systemName: status.icon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(isSelected ? tint : .secondary)
                Text(status.label(lang: lang))
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(isSelected ? .primary : .secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: 2)
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(isSelected ? tint : Color.secondary.opacity(0.5))
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .fill(isSelected ? tint.opacity(0.14) : Color(.tertiarySystemFill))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(isSelected ? tint.opacity(0.45) : Color.clear, lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

private struct RecentUpdatesView: View {
    let theme: ThemePalette
    let lang: AppLanguage

    @State private var entries: [ReleaseHistoryEntry] = []
    @State private var isLoading: Bool = false
    @State private var errorMessage: String? = nil

    private var isZh: Bool { lang.resolvedCode == "zh-Hans" }

    var body: some View {
        Group {
            if isLoading && entries.isEmpty {
                VStack(spacing: 12) {
                    ProgressView()
                    Text(L10n.tr("update.loading_releases", lang: lang))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if let errorMessage, entries.isEmpty {
                VStack(spacing: 12) {
                    Text(errorMessage)
                        .font(.footnote)
                        .foregroundStyle(.red)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                    Button(L10n.tr("common.refresh", lang: lang)) {
                        Task { await loadReleases() }
                    }
                    .buttonStyle(.borderedProminent)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 12) {
                        ForEach(Array(entries.enumerated()), id: \.element.id) { idx, entry in
                            let localized = ReleaseNotesService.selectLocalizedReleaseNotes(
                                entry.notes,
                                isZh: isZh
                            )
                            VStack(alignment: .leading, spacing: 8) {
                                HStack(spacing: 6) {
                                    Text(entry.tagName)
                                        .font(.system(size: 15, weight: .semibold))
                                        .foregroundStyle(Color(rgb: theme.text))
                                    if idx == 0 {
                                        Text(L10n.tr("update.badge_latest", lang: lang))
                                            .font(.system(size: 10.5, weight: .medium))
                                            .foregroundStyle(Color(rgb: theme.online))
                                            .padding(.horizontal, 7)
                                            .padding(.vertical, 2)
                                            .background(
                                                Capsule().fill(Color(rgb: theme.online).opacity(0.16))
                                            )
                                    }
                                    if !entry.publishedAt.isEmpty {
                                        Text(entry.publishedAt)
                                            .font(.caption2)
                                            .foregroundStyle(Color(rgb: theme.textFaint))
                                    }
                                    Spacer()
                                    if let url = URL(string: entry.htmlUrl), !entry.htmlUrl.isEmpty {
                                        Link("GitHub ↗", destination: url)
                                            .font(.caption)
                                    }
                                }
                                if !localized.isEmpty {
                                    AgentMarkdownView(
                                        markdown: localized,
                                        theme: theme,
                                        lang: lang,
                                        compact: true,
                                        onCopy: { UIPasteboard.general.string = $0 }
                                    )
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                }
                            }
                            .padding(14)
                            .background(
                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                    .fill(Color(rgb: theme.paneBg))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .stroke(Color(rgb: theme.borderSubtle), lineWidth: 1)
                                    )
                            )
                        }
                    }
                    .padding(16)
                }
            }
        }
        .background(Color(rgb: theme.sidebarBg).ignoresSafeArea())
        .navigationTitle(L10n.tr("update.recent_updates", lang: lang))
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Task { await loadReleases() }
                } label: {
                    if isLoading {
                        ProgressView()
                    } else {
                        Image(systemName: "arrow.clockwise")
                    }
                }
                .disabled(isLoading)
            }
        }
        .task {
            if entries.isEmpty {
                await loadReleases()
            }
        }
    }

    @MainActor
    private func loadReleases() async {
        guard !isLoading else { return }
        isLoading = true
        errorMessage = nil
        defer { isLoading = false }
        do {
            entries = try await ReleaseNotesService.fetchRecentReleases()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

private struct SettingsIconBadge: View {
    let systemName: String
    let color: Color

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(color.gradient)
                .frame(width: 28, height: 28)
            Image(systemName: systemName)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(.white)
        }
    }
}

private struct ThemePreviewCard: View {
    let palette: ThemePalette
    let selected: Bool
    let accentRgb: UInt32
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 6) {
                // Mini terminal chrome preview
                HStack(spacing: 4) {
                    Circle().fill(Color(rgb: palette.error)).frame(width: 5.5, height: 5.5)
                    Circle().fill(Color(rgb: palette.blocked)).frame(width: 5.5, height: 5.5)
                    Circle().fill(Color(rgb: palette.online)).frame(width: 5.5, height: 5.5)
                    Spacer()
                    if selected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(Color(rgb: accentRgb))
                    }
                }
                .padding(.horizontal, 8)
                .padding(.top, 7)

                // Mini code lines swatch
                VStack(alignment: .leading, spacing: 3.5) {
                    HStack(spacing: 4) {
                        Capsule().fill(Color(rgb: palette.accent)).frame(width: 18, height: 3.5)
                        Capsule().fill(Color(rgb: palette.text, alpha: 0.7)).frame(width: 34, height: 3.5)
                    }
                    HStack(spacing: 4) {
                        Capsule().fill(Color(rgb: palette.online, alpha: 0.8)).frame(width: 24, height: 3.5)
                        Capsule().fill(Color(rgb: palette.textDim, alpha: 0.5)).frame(width: 22, height: 3.5)
                    }
                }
                .padding(.horizontal, 8)

                // Theme name footer
                HStack(spacing: 4) {
                    Text(palette.name)
                        .font(.system(size: 12, weight: selected ? .semibold : .medium))
                        .foregroundStyle(Color(rgb: palette.text))
                        .lineLimit(1)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 6)
                .background(Color(rgb: palette.sidebarBg))
            }
            .background(Color(rgb: palette.paneBg))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(
                        selected ? Color(rgb: accentRgb) : Color(rgb: palette.border),
                        lineWidth: selected ? 2 : 0.75
                    )
            )
        }
        .buttonStyle(.plain)
    }
}

private struct AppIconPreviewCard: View {
    let option: AppIconOption
    let selected: Bool
    let accentRgb: UInt32
    let theme: ThemePalette
    let lang: AppLanguage
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(spacing: 8) {
                ZStack(alignment: .topTrailing) {
                    Image(option.previewAssetName)
                        .resizable()
                        .interpolation(.high)
                        .scaledToFit()
                        .frame(width: 56, height: 56)
                        .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 13, style: .continuous)
                                .stroke(Color.primary.opacity(0.12), lineWidth: 0.5)
                        )
                        .shadow(color: Color.black.opacity(0.14), radius: 4, x: 0, y: 2)

                    if selected {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 16))
                            .foregroundStyle(Color(rgb: accentRgb))
                            .background(Circle().fill(Color(UIColor.systemBackground)).padding(2))
                            .offset(x: 6, y: -6)
                    }
                }
                .padding(.top, 4)

                Text(option.label(lang: lang))
                    .font(.system(size: 11.5, weight: selected ? .semibold : .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .padding(.horizontal, 6)
            .background(Color(rgb: theme.paneBg).opacity(0.55))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .stroke(
                        selected ? Color(rgb: accentRgb) : Color(rgb: theme.border),
                        lineWidth: selected ? 2 : 0.75
                    )
            )
        }
        .buttonStyle(.plain)
    }
}

struct RenameSheet: View {
    let target: RenameTarget
    @ObservedObject var vm: RettyViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var text: String = ""

    private var title: String {
        switch target {
        case .session: return L10n.tr("session.rename", lang: vm.appLanguage)
        case .window: return L10n.tr("rename.tab", lang: vm.appLanguage)
        case .block: return L10n.tr("rename.pane", lang: vm.appLanguage)
        }
    }

    private var initialValue: String {
        switch target {
        case .session(_, _, let c): return c
        case .window(_, _, _, let c): return c
        case .block(_, _, _, let c): return c
        }
    }

    var body: some View {
        let lang = vm.appLanguage
        NavigationStack {
            Form {
                TextField(L10n.tr("common.name", lang: lang), text: $text)
                    .autocorrectionDisabled()
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(L10n.tr("common.cancel", lang: lang)) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(L10n.tr("common.save", lang: lang)) {
                        vm.submitRename(target, newLabel: text)
                        dismiss()
                    }
                }
            }
            .onAppear { text = initialValue }
        }
    }
}

// MARK: - Full-Screen Zoomable Image Preview Modal (Desktop Parity)
struct ImagePreviewModalView: View {
    @ObservedObject var vm: RettyViewModel
    @Environment(\.dismiss) private var dismiss

    @State private var scale: CGFloat = 1.0
    @State private var lastScale: CGFloat = 1.0
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero
    @State private var dismissDragY: CGFloat = 0
    @State private var showChrome: Bool = true
    @State private var copiedTarget: Bool = false
    @State private var shareSheetItems: [Any]? = nil

    private var state: ImagePreviewState? { vm.imagePreview }

    var body: some View {
        let lang = vm.appLanguage
        let bgOpacity = max(0.35, 1.0 - Double(abs(dismissDragY)) / 420.0)

        ZStack {
            Color.black.opacity(bgOpacity).ignoresSafeArea()

            if let st = state {
                // Main image / loading / error stage
                GeometryReader { geo in
                    ZStack {
                        if st.isLoading {
                            VStack(spacing: 14) {
                                ProgressView()
                                    .progressViewStyle(.circular)
                                    .tint(.white)
                                    .scaleEffect(1.2)
                                Text(L10n.tr("preview.loading", lang: lang))
                                    .font(.system(size: 14, weight: .medium))
                                    .foregroundStyle(.white.opacity(0.85))
                                if !st.subtitle.isEmpty {
                                    Text(st.subtitle)
                                        .font(.system(size: 11.5, design: .monospaced))
                                        .foregroundStyle(.white.opacity(0.5))
                                        .lineLimit(2)
                                        .multilineTextAlignment(.center)
                                        .padding(.horizontal, 28)
                                }
                            }
                        } else if let img = st.image {
                            Image(uiImage: img)
                                .resizable()
                                .aspectRatio(contentMode: .fit)
                                .frame(maxWidth: geo.size.width, maxHeight: geo.size.height)
                                .scaleEffect(scale)
                                .offset(x: offset.width, y: offset.height + dismissDragY)
                                .gesture(
                                    MagnificationGesture()
                                        .onChanged { value in
                                            let next = min(max(lastScale * value, 1.0), 8.0)
                                            scale = next
                                            if next <= 1.01 {
                                                offset = .zero
                                                lastOffset = .zero
                                            }
                                        }
                                        .onEnded { _ in
                                            lastScale = scale
                                            if scale < 1.02 {
                                                withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                                                    scale = 1.0
                                                    lastScale = 1.0
                                                    offset = .zero
                                                    lastOffset = .zero
                                                }
                                            }
                                        }
                                )
                                .simultaneousGesture(
                                    DragGesture(minimumDistance: 8)
                                        .onChanged { value in
                                            if scale > 1.02 {
                                                offset = CGSize(
                                                    width: lastOffset.width + value.translation.width,
                                                    height: lastOffset.height + value.translation.height
                                                )
                                            } else if value.translation.height > 0 && abs(value.translation.height) > abs(value.translation.width) {
                                                dismissDragY = value.translation.height
                                            }
                                        }
                                        .onEnded { value in
                                            if scale > 1.02 {
                                                lastOffset = offset
                                            } else if dismissDragY > 120 || value.predictedEndTranslation.height > 220 {
                                                closePreview()
                                            } else {
                                                withAnimation(.spring(response: 0.25, dampingFraction: 0.85)) {
                                                    dismissDragY = 0
                                                }
                                            }
                                        }
                                )
                                .onTapGesture(count: 2) {
                                    withAnimation(.spring(response: 0.28, dampingFraction: 0.84)) {
                                        if scale > 1.05 {
                                            scale = 1.0
                                            lastScale = 1.0
                                            offset = .zero
                                            lastOffset = .zero
                                        } else {
                                            scale = 2.5
                                            lastScale = 2.5
                                        }
                                    }
                                }
                                .onTapGesture(count: 1) {
                                    withAnimation(.easeInOut(duration: 0.18)) {
                                        showChrome.toggle()
                                    }
                                }
                        } else {
                            VStack(spacing: 14) {
                                Image(systemName: "photo.badge.exclamationmark")
                                    .font(.system(size: 38, weight: .light))
                                    .foregroundStyle(.white.opacity(0.65))
                                Text(L10n.tr("preview.failed", lang: lang))
                                    .font(.system(size: 16, weight: .semibold))
                                    .foregroundStyle(.white)
                                if let err = st.errorMessage, !err.isEmpty {
                                    Text(err)
                                        .font(.system(size: 12.5))
                                        .foregroundStyle(.white.opacity(0.7))
                                        .multilineTextAlignment(.center)
                                        .padding(.horizontal, 30)
                                }
                                if !st.subtitle.isEmpty {
                                    Text(st.subtitle)
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(.white.opacity(0.45))
                                        .lineLimit(3)
                                        .multilineTextAlignment(.center)
                                        .padding(.horizontal, 28)
                                }
                                Button {
                                    vm.retryImagePreview()
                                } label: {
                                    Label(L10n.tr("preview.retry", lang: lang), systemImage: "arrow.clockwise")
                                        .font(.system(size: 14, weight: .semibold))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 18)
                                        .padding(.vertical, 9)
                                        .background(Capsule().fill(Color.white.opacity(0.18)))
                                }
                                .buttonStyle(.plain)
                                .padding(.top, 4)
                            }
                        }
                    }
                    .frame(width: geo.size.width, height: geo.size.height)
                }

                // Top & bottom frosted chrome overlays
                if showChrome {
                    VStack(spacing: 0) {
                        // Top bar
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(st.title)
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .lineLimit(1)
                                    .truncationMode(.middle)
                                let metaLine = formattedMetadata(for: st)
                                if !metaLine.isEmpty {
                                    Text(metaLine)
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(.white.opacity(0.7))
                                        .lineLimit(1)
                                        .truncationMode(.middle)
                                }
                            }
                            Spacer(minLength: 8)
                            Button {
                                closePreview()
                            } label: {
                                Image(systemName: "xmark")
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .frame(width: 34, height: 34)
                                    .background(Circle().fill(Color.white.opacity(0.16)))
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 12)
                        .background(
                            LinearGradient(
                                colors: [Color.black.opacity(0.78), Color.black.opacity(0.0)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                            .ignoresSafeArea(edges: .top)
                        )

                        Spacer()

                        // Bottom action pill bar
                        HStack(spacing: 14) {
                            if let img = st.image {
                                Button {
                                    presentShareSheet(image: img, rawData: st.rawData, filename: st.title)
                                } label: {
                                    Label(L10n.tr("preview.share", lang: lang), systemImage: "square.and.arrow.up")
                                        .font(.system(size: 13.5, weight: .medium))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 9)
                                        .background(Capsule().fill(Color.white.opacity(0.16)))
                                }
                                .buttonStyle(.plain)
                            }

                            if let target = st.copyableTarget, !target.isEmpty {
                                Button {
                                    UIPasteboard.general.string = target
                                    copiedTarget = true
                                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                                        copiedTarget = false
                                    }
                                } label: {
                                    Label(
                                        copiedTarget
                                            ? L10n.tr("preview.copied", lang: lang)
                                            : L10n.tr("preview.copy_path", lang: lang),
                                        systemImage: copiedTarget ? "checkmark" : "doc.on.doc"
                                    )
                                    .font(.system(size: 13.5, weight: .medium))
                                    .foregroundStyle(.white)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 9)
                                    .background(Capsule().fill(Color.white.opacity(0.16)))
                                }
                                .buttonStyle(.plain)
                            }

                            if let extUrl = st.externalUrl {
                                Button {
                                    UIApplication.shared.open(extUrl)
                                } label: {
                                    Label(L10n.tr("preview.open_browser", lang: lang), systemImage: "safari")
                                        .font(.system(size: 13.5, weight: .medium))
                                        .foregroundStyle(.white)
                                        .padding(.horizontal, 14)
                                        .padding(.vertical, 9)
                                        .background(Capsule().fill(Color.white.opacity(0.16)))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 18)
                        .padding(.bottom, 16)
                        .frame(maxWidth: .infinity)
                        .background(
                            LinearGradient(
                                colors: [Color.black.opacity(0.0), Color.black.opacity(0.78)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                            .ignoresSafeArea(edges: .bottom)
                        )
                    }
                    .transition(.opacity)
                }
            }
        }
        .statusBarHidden(!showChrome)
        .sheet(isPresented: Binding(
            get: { shareSheetItems != nil },
            set: { if !$0 { shareSheetItems = nil } }
        )) {
            if let items = shareSheetItems {
                ActivityShareView(activityItems: items)
            }
        }
    }

    private func closePreview() {
        vm.imagePreview = nil
        dismiss()
    }

    private func formattedMetadata(for st: ImagePreviewState) -> String {
        var parts: [String] = []
        if let img = st.image {
            let w = Int(img.size.width * img.scale)
            let h = Int(img.size.height * img.scale)
            if w > 0 && h > 0 {
                parts.append("\(w) × \(h)")
            }
        }
        if let bytes = st.rawData?.count, bytes > 0 {
            let fmt = ByteCountFormatter()
            fmt.countStyle = .file
            parts.append(fmt.string(fromByteCount: Int64(bytes)))
        }
        if !st.subtitle.isEmpty && st.subtitle != st.title {
            parts.append(st.subtitle)
        }
        return parts.joined(separator: " · ")
    }

    private func presentShareSheet(image: UIImage, rawData: Data?, filename: String) {
        if let rawData, !rawData.isEmpty {
            let safeName = filename.replacingOccurrences(of: "/", with: "_")
            let tmpUrl = FileManager.default.temporaryDirectory.appendingPathComponent(safeName)
            if (try? rawData.write(to: tmpUrl, options: .atomic)) != nil {
                shareSheetItems = [tmpUrl]
                return
            }
        }
        shareSheetItems = [image]
    }
}

private struct ActivityShareView: UIViewControllerRepresentable {
    let activityItems: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: activityItems, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

private struct ServerInstallStatus: Codable, Equatable {
    let taskId: UInt64
    let hostId: String
    let running: Bool
    let succeeded: Bool?
    let exitCode: Int32?
    let log: String

    enum CodingKeys: String, CodingKey {
        case running, succeeded, log
        case taskId = "task_id"
        case hostId = "host_id"
        case exitCode = "exit_code"
    }
}

struct ServerInstallGuideSheet: View {
    let host: HostState
    @ObservedObject var vm: RettyViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var copiedKey: String? = nil
    @State private var installTaskId: UInt64? = nil
    @State private var installStatus: ServerInstallStatus? = nil
    @State private var installStartError: String? = nil
    @State private var pollTask: Task<Void, Never>? = nil

    private var isHerdr: Bool {
        host.backend.lowercased().contains("herdr")
    }

    private var serverName: String {
        isHerdr ? "herdr-core" : "Rex Server"
    }

    private var effectiveUrl: String {
        host.activeUrl ?? host.url
    }

    private var canSshInstall: Bool {
        effectiveUrl.lowercased().hasPrefix("ssh://")
    }

    private var hostNowOnline: Bool {
        vm.workspace.hosts.first(where: { $0.id == host.id })?.status == "online"
    }

    private var guideURLString: String {
        isHerdr ? "https://herdr.dev/" : "https://www.superlogical.com/rex/docs/installation"
    }

    private var unixCommand: String {
        isHerdr
            ? "curl -fsSL https://releases.herdr.dev/core/install.sh | sh"
            : "curl -fsSL https://pkgs.superlogical.com/rex/install.sh | sh && rex server install"
    }

    private var windowsCommand: String {
        isHerdr
            ? "irm https://releases.herdr.dev/core/install.ps1 | iex"
            : "winget source add --name rex --arg https://pkgs.superlogical.com/rex/winget --type Microsoft.Rest --explicit; winget install Superlogical.RexServer --source rex --installer-type msi; rex server install"
    }

    var body: some View {
        let theme = vm.theme
        let isZh = vm.appLanguage.resolvedCode == "zh-Hans"
        let isRunning = installStatus?.running == true
        let isSucceeded = installStatus?.succeeded == true
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(isHerdr
                             ? (isZh ? "目标主机未安装 herdr-core" : "herdr-core Is Not Installed")
                             : (isZh ? "目标主机未安装 Rex Server" : "Rex Server Is Not Installed"))
                            .font(.system(size: 18, weight: .semibold))
                            .foregroundStyle(Color(rgb: theme.text))

                        Text(effectiveUrl)
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(Color(rgb: theme.textDim))

                        Text(isZh
                             ? "已通过 SSH 连接至 \(host.label)，但未在该主机上找到 \(serverName)。你可以直接通过 SSH 一键安装，或参考官网指南手动安装后重新连接。"
                             : "SSH connected to \(host.label), but \(serverName) was not found on this host. Install it directly over SSH below, or follow the official guide and reconnect.")
                            .font(.system(size: 13.5))
                            .foregroundStyle(Color(rgb: theme.textDim))
                            .padding(.top, 2)
                    }

                    if let startErr = installStartError, !startErr.isEmpty {
                        Text(startErr)
                            .font(.system(size: 12.5))
                            .foregroundStyle(Color(rgb: theme.error))
                            .padding(10)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 8).fill(Color(rgb: theme.error, alpha: 0.12)))
                    }

                    if let st = installStatus {
                        installTerminalLogCard(status: st, isZh: isZh, theme: theme)
                    } else {
                        commandCard(
                            title: "Linux / macOS",
                            command: unixCommand,
                            key: "unix",
                            isZh: isZh,
                            theme: theme
                        )

                        commandCard(
                            title: "Windows (PowerShell)",
                            command: windowsCommand,
                            key: "win",
                            isZh: isZh,
                            theme: theme
                        )
                    }

                    VStack(spacing: 10) {
                        if canSshInstall && !isRunning && !isSucceeded {
                            Button {
                                startSshInstall()
                            } label: {
                                HStack(spacing: 6) {
                                    Image(systemName: "terminal")
                                        .font(.system(size: 13, weight: .semibold))
                                    Text(installStatus != nil
                                         ? (isZh ? "重试 SSH 安装" : "Retry over SSH")
                                         : (isZh ? "通过 SSH 一键安装" : "Install over SSH"))
                                }
                                .font(.system(size: 15, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                                .background(RoundedRectangle(cornerRadius: 10).fill(Color(rgb: theme.accent)))
                            }
                            .buttonStyle(.plain)
                        } else if isRunning {
                            Button {
                                cancelSshInstall()
                            } label: {
                                Text(isZh ? "取消安装" : "Cancel Install")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(Color(rgb: theme.error))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 11)
                                    .background(RoundedRectangle(cornerRadius: 10).fill(Color(rgb: theme.error, alpha: 0.14)))
                            }
                            .buttonStyle(.plain)
                        } else if isSucceeded && hostNowOnline {
                            Button {
                                dismiss()
                            } label: {
                                Text(isZh ? "完成" : "Done")
                                    .font(.system(size: 15, weight: .semibold))
                                    .foregroundStyle(.white)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                                    .background(RoundedRectangle(cornerRadius: 10).fill(Color(rgb: theme.accent)))
                            }
                            .buttonStyle(.plain)
                        }

                        Button {
                            if let url = URL(string: guideURLString) {
                                UIApplication.shared.open(url)
                            }
                        } label: {
                            HStack(spacing: 6) {
                                Text(isZh ? "打开官网安装指南" : "Open Official Install Guide")
                                Image(systemName: "arrow.up.right")
                                    .font(.system(size: 12, weight: .semibold))
                            }
                            .font(.system(size: 15, weight: .medium))
                            .foregroundStyle(canSshInstall ? Color(rgb: theme.text) : .white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(
                                RoundedRectangle(cornerRadius: 10)
                                    .fill(Color(rgb: canSshInstall ? theme.sidebarHover : theme.accent))
                            )
                        }
                        .buttonStyle(.plain)

                        if !isRunning && !hostNowOnline {
                            Button {
                                vm.reconnectHost(host.id)
                                dismiss()
                            } label: {
                                Text(isZh ? "重新连接" : "Reconnect")
                                    .font(.system(size: 15, weight: .medium))
                                    .foregroundStyle(Color(rgb: theme.text))
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 11)
                                    .background(
                                        RoundedRectangle(cornerRadius: 10)
                                            .fill(Color(rgb: theme.sidebarHover))
                                    )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.top, 4)
                }
                .padding(18)
            }
            .background(Color(rgb: theme.paneBg).ignoresSafeArea())
            .navigationTitle(isZh ? "安装指南" : "Install Guide")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(isZh ? "关闭" : "Close") {
                        cancelSshInstall()
                        dismiss()
                    }
                }
            }
            .onDisappear {
                pollTask?.cancel()
                pollTask = nil
                if installStatus?.running == true, let tid = installTaskId {
                    _ = RettyBridge.shared.dispatch(["type": "cancel_server_install", "task_id": tid])
                }
            }
        }
    }

    private func startSshInstall() {
        installStartError = nil
        let raw = RettyBridge.shared.dispatch(["type": "start_server_install", "host_id": host.id])
        guard let data = raw.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            installStartError = "Failed to start SSH installer"
            return
        }
        guard (obj["ok"] as? Bool) == true,
              let valStr = obj["value"] as? String,
              let tid = UInt64(valStr) else {
            installStartError = (obj["error"] as? String) ?? "Failed to start SSH installer"
            return
        }
        installTaskId = tid
        pollInstallStatus(taskId: tid)
        pollTask?.cancel()
        pollTask = Task {
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 200_000_000)
                if Task.isCancelled { break }
                let stillRunning = await MainActor.run { () -> Bool in
                    self.pollInstallStatus(taskId: tid)
                    return self.installStatus?.running ?? false
                }
                if !stillRunning { break }
            }
        }
    }

    private func pollInstallStatus(taskId: UInt64) {
        let raw = RettyBridge.shared.dispatch(["type": "get_server_install_status", "task_id": taskId])
        guard let data = raw.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              (obj["ok"] as? Bool) == true,
              let jsonStr = obj["value"] as? String,
              let innerData = jsonStr.data(using: .utf8),
              let decoded = try? JSONDecoder().decode(ServerInstallStatus.self, from: innerData) else {
            return
        }
        installStatus = decoded
    }

    private func cancelSshInstall() {
        pollTask?.cancel()
        pollTask = nil
        if let tid = installTaskId {
            _ = RettyBridge.shared.dispatch(["type": "cancel_server_install", "task_id": tid])
            pollInstallStatus(taskId: tid)
        }
    }

    @ViewBuilder
    private func installTerminalLogCard(
        status: ServerInstallStatus,
        isZh: Bool,
        theme: ThemePalette
    ) -> some View {
        let statusColor: UInt32 = {
            if status.running { return theme.blocked }
            if status.succeeded == true { return theme.online }
            return theme.error
        }()
        let statusLabel: String = {
            if status.running { return isZh ? "正在通过 SSH 安装…" : "Installing over SSH…" }
            if status.succeeded == true {
                return hostNowOnline
                    ? (isZh ? "安装成功并已连接 ✓" : "Installed & Connected ✓")
                    : (isZh ? "安装完成 · 正在重连…" : "Installed · Reconnecting…")
            }
            if let code = status.exitCode {
                return isZh ? "安装失败（退出码 \(code)）" : "Install failed (exit \(code))"
            }
            return isZh ? "安装已中止" : "Install stopped"
        }()
        let isCopied = copiedKey == "log"

        VStack(spacing: 0) {
            HStack(spacing: 8) {
                Circle()
                    .fill(Color(rgb: statusColor))
                    .frame(width: 8, height: 8)
                Text(statusLabel)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color(rgb: statusColor))
                Spacer()
                Button {
                    UIPasteboard.general.string = status.log
                    copiedKey = "log"
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                        if copiedKey == "log" { copiedKey = nil }
                    }
                } label: {
                    Text(isCopied ? (isZh ? "已复制 ✓" : "Copied ✓") : (isZh ? "复制日志" : "Copy Log"))
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(Color(rgb: isCopied ? theme.online : 0xC8CDD6))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color(rgb: 0x252A34)))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color(rgb: 0x171A21))

            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(status.log.isEmpty ? " " : status.log)
                            .font(.system(size: 11.5, design: .monospaced))
                            .foregroundStyle(Color(rgb: 0xD7DCE4))
                            .textSelection(.enabled)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Color.clear
                            .frame(height: 1)
                            .id("install-log-bottom")
                    }
                    .padding(10)
                }
                .frame(height: 220)
                .background(Color(rgb: 0x0F1116))
                .onChange(of: status.log.count) { _ in
                    proxy.scrollTo("install-log-bottom", anchor: .bottom)
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(Color(rgb: 0x2B303B), lineWidth: 1)
        )
    }

    @ViewBuilder
    private func commandCard(
        title: String,
        command: String,
        key: String,
        isZh: Bool,
        theme: ThemePalette
    ) -> some View {
        let isCopied = copiedKey == key
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color(rgb: theme.textDim))
                Spacer()
                Button {
                    UIPasteboard.general.string = command
                    copiedKey = key
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    DispatchQueue.main.asyncAfter(deadline: .now() + 2.0) {
                        if copiedKey == key { copiedKey = nil }
                    }
                } label: {
                    Text(isCopied ? (isZh ? "已复制 ✓" : "Copied ✓") : (isZh ? "复制" : "Copy"))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(Color(rgb: isCopied ? theme.online : theme.accent))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Capsule().fill(Color(rgb: theme.sidebarHover)))
                }
                .buttonStyle(.plain)
            }

            Text(command)
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(Color(rgb: theme.text))
                .textSelection(.enabled)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(Color(rgb: theme.sidebarBg))
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(Color(rgb: theme.borderSubtle), lineWidth: 1)
                )
        )
    }
}
