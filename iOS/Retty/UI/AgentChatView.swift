import PhotosUI
import SwiftUI
import UIKit
import UniformTypeIdentifiers

// MARK: - Per-Pane Agent Chat State Controller

struct PendingUserPrompt: Identifiable, Equatable {
    let id: UUID
    let text: String
    let turnCountBefore: Int
    let sentAt: Date
}

@MainActor
final class AgentChatStore: ObservableObject {
    @Published var snapshot: AgentConversationSnapshot? = nil
    @Published var availableSessions: [AgentSessionCandidate] = []
    @Published var selectedSessionId: String? = nil
    @Published var selectedSessionPath: String? = nil
    @Published var selectedAgentKind: String? = nil
    @Published var isLoading: Bool = false
    @Published var isRefreshing: Bool = false
    @Published var errorMessage: String? = nil
    @Published var draftText: String = ""
    @Published var isSending: Bool = false
    @Published var pendingPrompts: [PendingUserPrompt] = []
    @Published var expandedTurnIds: Set<String> = []
    @Published var inspectedStepGroup: AgentStepGroupData? = nil
    @Published var thumbImages: [String: UIImage] = [:]

    private var inFlightThumbs: Set<String> = []
    private var pollTask: Task<Void, Never>? = nil
    private var didAutoExpandLastTurnId: String? = nil
    private var burstUntil: Date = .distantPast

    deinit {
        pollTask?.cancel()
    }

    func enqueueOptimisticPrompt(_ text: String) {
        let countBefore = snapshot?.turns.count ?? 0
        pendingPrompts.append(
            PendingUserPrompt(
                id: UUID(),
                text: text,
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
                    ? 500_000_000
                    : (isActiveRun() ? 850_000_000 : 3_000_000_000)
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
    }

    func refresh(
        hostId: String,
        blockId: String,
        agentHint: String?,
        forceReload: Bool,
        initial: Bool
    ) async {
        if initial {
            isLoading = true
        } else {
            isRefreshing = true
        }
        defer {
            isLoading = false
            isRefreshing = false
        }

        do {
            let snap = try await RettyBridge.shared.fetchAgentChatSnapshot(
                hostId: hostId,
                blockId: blockId,
                sessionId: selectedSessionId,
                sessionPath: selectedSessionPath,
                agentKind: selectedAgentKind ?? agentHint,
                forceReload: forceReload
            )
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
            if selectedSessionPath == nil {
                selectedSessionId = snap.sessionId
                selectedSessionPath = snap.sessionPath
                selectedAgentKind = snap.agent
            }
            if snapshot != snap {
                snapshot = snap
            }
            // Reconcile optimistic sent prompts once the real turn appears in the transcript
            if !pendingPrompts.isEmpty {
                let now = Date()
                let recentTexts = Set(
                    snap.turns.suffix(4).map { $0.userText.trimmingCharacters(in: .whitespacesAndNewlines) }
                )
                pendingPrompts.removeAll { p in
                    snap.turns.count > p.turnCountBefore
                        || recentTexts.contains(p.text)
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

    func selectSession(
        _ cand: AgentSessionCandidate,
        hostId: String,
        blockId: String
    ) {
        selectedSessionId = cand.id
        selectedSessionPath = cand.path
        selectedAgentKind = cand.agent
        didAutoExpandLastTurnId = nil
        expandedTurnIds.removeAll()
        snapshot = nil
        errorMessage = nil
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
        guard thumbImages[image.path] == nil, !inFlightThumbs.contains(image.path) else { return }
        inFlightThumbs.insert(image.path)
        Task { [weak self] in
            let img = await RettyBridge.shared.fetchAgentThumbnail(
                hostId: hostId,
                blockId: blockId,
                rawPath: image.path,
                maxDim: 260
            )
            guard let self else { return }
            self.inFlightThumbs.remove(image.path)
            if let img {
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
    let onSwitchToTerminal: () -> Void
    let onOpenImagePath: (String) -> Void
    let onToast: (String) -> Void

    @StateObject private var store = AgentChatStore()
    @FocusState private var composerFocused: Bool
    @State private var photoPickerItem: PhotosPickerItem? = nil
    @State private var showPhotoPicker: Bool = false
    @State private var showFileImporter: Bool = false
    @State private var showScrollToBottom: Bool = false
    @State private var tasksExpandedOverride: Bool? = nil

    private var isWorking: Bool {
        (blockMeta?.statusState ?? pane.statusState) == "working"
    }

    private var isBlocked: Bool {
        (blockMeta?.statusState ?? pane.statusState) == "blocked"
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
            chatTopBar

            if isBlocked {
                blockedAlertBanner
            }

            ZStack(alignment: .bottomTrailing) {
                chatBodyContent

                if showScrollToBottom {
                    Button {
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
                    .padding(.trailing, 14)
                    .padding(.bottom, 12)
                    .transition(.opacity.combined(with: .scale(scale: 0.85)))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)

            if let tasks = store.snapshot?.tasks, !tasks.isEmpty {
                tasksChecklistCard(tasks)
            }

            chatComposerBar
        }
        .background(Color(rgb: theme.paneBg))
        .onAppear {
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
        .onDisappear {
            store.stopPolling()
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
                composerFocused = false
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
        .photosPicker(isPresented: $showPhotoPicker, selection: $photoPickerItem, matching: .images)
        .onChange(of: photoPickerItem) { item in
            guard let item else { return }
            photoPickerItem = nil
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), !data.isEmpty {
                    let ext = item.supportedContentTypes.first?.preferredFilenameExtension ?? "jpg"
                    let name = "photo_\(Int(Date().timeIntervalSince1970)).\(ext)"
                    RettyBridge.shared.attachFile(
                        hostId: pane.hostId,
                        sessionId: pane.sessionId,
                        blockId: pane.blockId,
                        name: name,
                        data: data
                    )
                    onToast(L10n.tr("chat.attachment_sent", lang: lang))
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
                RettyBridge.shared.attachFile(
                    hostId: pane.hostId,
                    sessionId: pane.sessionId,
                    blockId: pane.blockId,
                    name: url.lastPathComponent,
                    data: data
                )
                onToast(L10n.tr("chat.attachment_sent", lang: lang))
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
                ScrollView(.vertical, showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 5) {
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
                }
                .frame(maxHeight: 152)
            }
        }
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

    // MARK: - Top Context & Session Switcher Bar

    private var chatTopBar: some View {
        HStack(spacing: 8) {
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
                Divider()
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
                HStack(spacing: 7) {
                    ProgramGlyphCard(
                        glyph: activeAgentGlyph,
                        theme: theme,
                        size: 20,
                        statusColor: isWorking ? Color(rgb: theme.working) : nil,
                        ringColor: Color(rgb: theme.paneHeaderBg)
                    )
                    VStack(alignment: .leading, spacing: 1) {
                        HStack(spacing: 4) {
                            Text(store.snapshot?.title ?? activeAgentName)
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(Color(rgb: theme.text))
                                .lineLimit(1)
                            Image(systemName: "chevron.down")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(Color(rgb: theme.textDim))
                        }
                        HStack(spacing: 5) {
                            if let model = store.snapshot?.model, !model.isEmpty {
                                Text(model)
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(Color(rgb: theme.textDim))
                                    .lineLimit(1)
                            } else if let cwd = store.snapshot?.cwd ?? pane.pwd {
                                Text((cwd as NSString).lastPathComponent)
                                    .font(.system(size: 10.5))
                                    .foregroundStyle(Color(rgb: theme.textDim))
                                    .lineLimit(1)
                            }
                            if store.isRefreshing {
                                ProgressView()
                                    .scaleEffect(0.55)
                                    .frame(width: 10, height: 10)
                            }
                        }
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Spacer(minLength: 4)

            Button {
                onSwitchToTerminal()
            } label: {
                HStack(spacing: 4) {
                    Image(systemName: "terminal")
                        .font(.system(size: 11.5, weight: .semibold))
                    Text(L10n.tr("common.terminal", lang: lang))
                        .font(.system(size: 12, weight: .medium))
                }
                .foregroundStyle(Color(rgb: theme.text))
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(
                    Capsule()
                        .fill(theme.dark ? Color.white.opacity(0.08) : Color.black.opacity(0.06))
                )
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Color(rgb: theme.paneHeaderBg))
        .overlay(
            Rectangle()
                .fill(Color(rgb: theme.borderSubtle))
                .frame(height: 0.6),
            alignment: .bottom
        )
    }

    // MARK: - Blocked / Permission Prompt Banner (Live VT Preview + 1-Tap Quick Actions)

    private var blockedAlertBanner: some View {
        let tailLines = store.snapshot?.liveTailLines ?? []
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.system(size: 13.5))
                    .foregroundStyle(Color(rgb: theme.blocked))

                VStack(alignment: .leading, spacing: 1) {
                    Text(blockMeta?.statusTitle ?? L10n.tr("chat.waiting_approval", lang: lang))
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color(rgb: theme.text))
                        .lineLimit(1)
                    if let msg = blockMeta?.statusMsg, !msg.isEmpty {
                        Text(msg)
                            .font(.system(size: 11.5))
                            .foregroundStyle(Color(rgb: theme.textDim))
                            .lineLimit(2)
                    }
                }

                Spacer(minLength: 4)

                Button {
                    onSwitchToTerminal()
                } label: {
                    Text(L10n.tr("chat.open_terminal", lang: lang))
                        .font(.system(size: 11.5, weight: .semibold))
                        .foregroundStyle(Color(rgb: theme.text))
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(
                            Capsule()
                                .fill(theme.dark ? Color.white.opacity(0.10) : Color.black.opacity(0.07))
                        )
                }
                .buttonStyle(.plain)
            }

            if !tailLines.isEmpty {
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

            HStack(spacing: 8) {
                quickActionPill(
                    title: L10n.tr("chat.quick_confirm", lang: lang),
                    systemImage: "return",
                    tint: Color(rgb: theme.online),
                    filled: true
                ) {
                    sendQuickInput("enter")
                }

                quickActionPill(
                    title: L10n.tr("chat.quick_yes", lang: lang),
                    systemImage: "checkmark",
                    tint: Color(rgb: theme.accent),
                    filled: false
                ) {
                    sendQuickInput("yes")
                }

                quickActionPill(
                    title: L10n.tr("chat.quick_no", lang: lang),
                    systemImage: "xmark",
                    tint: Color(rgb: theme.error),
                    filled: false
                ) {
                    sendQuickInput("no")
                }

                quickActionPill(
                    title: "Esc",
                    systemImage: nil,
                    tint: Color(rgb: theme.textDim),
                    filled: false
                ) {
                    sendQuickInput("esc")
                }

                Spacer(minLength: 0)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 9)
        .background(Color(rgb: theme.blocked).opacity(theme.dark ? 0.14 : 0.10))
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
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 20) {
                            ForEach(snap.turns) { turn in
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
                                        Text(pending.text)
                                            .font(.system(size: 15))
                                            .foregroundStyle(Color(rgb: theme.text))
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
                                        Text(L10n.tr("chat.thinking", lang: lang))
                                            .font(.system(size: 13.5))
                                            .foregroundStyle(Color(rgb: theme.textDim))
                                    }
                                }
                                .id(pending.id)
                            }

                            // Live VT activity preview card while agent is working (bridges gap between JSONL flushes)
                            if isWorking && !snap.liveTailLines.isEmpty {
                                Button {
                                    onSwitchToTerminal()
                                } label: {
                                    VStack(alignment: .leading, spacing: 5) {
                                        HStack(spacing: 6) {
                                            ProgressView()
                                                .scaleEffect(0.62)
                                                .frame(width: 12, height: 12)
                                            Text(L10n.tr("chat.live_terminal_activity", lang: lang))
                                                .font(.system(size: 11.5, weight: .semibold))
                                                .foregroundStyle(Color(rgb: theme.working))
                                            Spacer()
                                            Image(systemName: "terminal")
                                                .font(.system(size: 10.5))
                                                .foregroundStyle(Color(rgb: theme.textFaint))
                                        }
                                        ForEach(Array(snap.liveTailLines.suffix(3).enumerated()), id: \.offset) { _, line in
                                            Text(line)
                                                .font(.custom("JetBrainsMono-Regular", size: 11))
                                                .foregroundStyle(Color(rgb: theme.textDim))
                                                .lineLimit(1)
                                        }
                                    }
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 9)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(
                                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                                            .fill(Color(rgb: theme.paneHeaderBg))
                                            .overlay(
                                                RoundedRectangle(cornerRadius: 12, style: .continuous)
                                                    .stroke(Color(rgb: theme.working).opacity(0.28), lineWidth: 0.8)
                                            )
                                    )
                                }
                                .buttonStyle(.plain)
                                .id("agent_live_activity")
                            }

                            Color.clear
                                .frame(height: 4)
                                .id("agent_chat_bottom")
                                .onAppear { showScrollToBottom = false }
                                .onDisappear { showScrollToBottom = true }
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 14)
                        .padding(.bottom, 18)
                    }
                    .scrollDismissesKeyboard(.interactively)
                    .onAppear {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) {
                            proxy.scrollTo("agent_chat_bottom", anchor: .bottom)
                        }
                    }
                    .onChange(of: liveScrollSignature(snap)) { _ in
                        if !showScrollToBottom {
                            withAnimation(.easeOut(duration: 0.2)) {
                                proxy.scrollTo("agent_chat_bottom", anchor: .bottom)
                            }
                        }
                    }
                    .onChange(of: store.pendingPrompts.count) { _ in
                        withAnimation(.easeOut(duration: 0.2)) {
                            proxy.scrollTo("agent_chat_bottom", anchor: .bottom)
                        }
                    }
                    .onReceive(NotificationCenter.default.publisher(for: .rettyAgentChatScrollBottom)) { note in
                        if (note.object as? String) == pane.id {
                            withAnimation(.easeOut(duration: 0.22)) {
                                proxy.scrollTo("agent_chat_bottom", anchor: .bottom)
                            }
                        }
                    }
                }
            }
        }
    }

    private func liveScrollSignature(_ snap: AgentConversationSnapshot) -> String {
        let last = snap.turns.last
        let tCount = snap.turns.count
        let tlCount = last?.timeline.count ?? 0
        let rLen = last?.finalResponse?.count ?? 0
        let tail = snap.liveTailLines.last ?? ""
        return "\(tCount):\(tlCount):\(rLen):\(tail)"
    }

    // MARK: - Bottom Composer Pill

    private var chatComposerBar: some View {
        let trimmed = store.draftText.trimmingCharacters(in: .whitespacesAndNewlines)
        let canSend = !trimmed.isEmpty && !store.isSending

        return HStack(alignment: .bottom, spacing: 8) {
            Menu {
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
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(Color(rgb: theme.text))
                    .frame(width: 36, height: 36)
                    .background(
                        Circle()
                            .fill(theme.dark ? Color.white.opacity(0.08) : Color.black.opacity(0.05))
                    )
            }
            .buttonStyle(.plain)

            TextField(composerPlaceholder, text: $store.draftText, axis: .vertical)
                .font(.system(size: 15.5))
                .foregroundStyle(Color(rgb: theme.text))
                .lineLimit(1...5)
                .focused($composerFocused)
                .padding(.vertical, 8)
                .padding(.horizontal, 4)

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
                        .font(.system(size: 14.5, weight: .medium))
                        .foregroundStyle(Color(rgb: theme.textDim))
                        .frame(width: 34, height: 34)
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
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Color(rgb: theme.accent)))
                }
                .buttonStyle(.plain)
            } else if isWorking {
                Button {
                    interruptAgent()
                } label: {
                    Image(systemName: "stop.fill")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Color(rgb: theme.error)))
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L10n.tr("chat.stop_agent", lang: lang))
            } else {
                Image(systemName: "arrow.up")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color(rgb: theme.textFaint))
                    .frame(width: 34, height: 34)
                    .background(
                        Circle()
                            .fill(theme.dark ? Color.white.opacity(0.07) : Color.black.opacity(0.05))
                    )
            }
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(Color(rgb: theme.paneHeaderBg))
                .overlay(
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .stroke(Color(rgb: theme.border), lineWidth: 0.8)
                )
                .shadow(color: .black.opacity(theme.dark ? 0.25 : 0.07), radius: 10, y: 2)
        )
        .padding(.horizontal, 12)
        .padding(.top, 6)
        .padding(.bottom, 8)
    }

    private func submitPrompt() {
        let text = store.draftText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !store.isSending else { return }
        store.draftText = ""
        store.isSending = true
        store.enqueueOptimisticPrompt(text)
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
        Task {
            do {
                try await RettyBridge.shared.sendAgentChatPrompt(
                    hostId: pane.hostId,
                    sessionId: pane.sessionId,
                    blockId: pane.blockId,
                    text: text
                )
                try? await Task.sleep(nanoseconds: 450_000_000)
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
                VStack(alignment: .leading, spacing: 6) {
                    AgentMarkdownView(
                        markdown: reply,
                        theme: theme,
                        lang: lang,
                        onCopy: onCopyText
                    )
                    .padding(.top, 2)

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

    var id: Int {
        switch self {
        case .heading(let id, _, _): return id
        case .paragraph(let id, _): return id
        case .bullet(let id, _, _): return id
        case .quote(let id, _): return id
        case .divider(let id): return id
        case .table(let id, _): return id
        case .code(let id, _, _): return id
        }
    }
}

private struct AgentMarkdownView: View {
    let markdown: String
    let theme: ThemePalette
    let lang: AppLanguage
    let onCopy: (String) -> Void

    var body: some View {
        let blocks = parseBlocks(markdown)
        VStack(alignment: .leading, spacing: 10) {
            ForEach(blocks) { block in
                switch block {
                case .heading(_, let level, let text):
                    inlineMarkdownText(text)
                        .font(.system(
                            size: level == 1 ? 19 : (level == 2 ? 17 : (level == 3 ? 15.5 : 14.5)),
                            weight: .bold
                        ))
                        .foregroundStyle(Color(rgb: theme.text))
                        .padding(.top, level <= 2 ? 4 : 2)
                        .textSelection(.enabled)

                case .paragraph(_, let text):
                    inlineMarkdownText(text)
                        .font(.system(size: 15.5))
                        .foregroundStyle(Color(rgb: theme.text))
                        .lineSpacing(3)
                        .textSelection(.enabled)

                case .bullet(_, let marker, let text):
                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                        Text(marker)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(Color(rgb: theme.textDim))
                        inlineMarkdownText(text)
                            .font(.system(size: 15))
                            .foregroundStyle(Color(rgb: theme.text))
                            .lineSpacing(2.5)
                            .textSelection(.enabled)
                    }
                    .padding(.leading, 4)

                case .quote(_, let text):
                    HStack(spacing: 10) {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(Color(rgb: theme.accent).opacity(0.65))
                            .frame(width: 3)
                        inlineMarkdownText(text)
                            .font(.system(size: 14.5))
                            .foregroundStyle(Color(rgb: theme.textDim))
                            .textSelection(.enabled)
                    }
                    .padding(.vertical, 2)

                case .divider:
                    Rectangle()
                        .fill(Color(rgb: theme.borderSubtle))
                        .frame(height: 0.8)
                        .padding(.vertical, 4)

                case .table(_, let tableData):
                    markdownTableView(tableData)

                case .code(_, let language, let content):
                    VStack(alignment: .leading, spacing: 0) {
                        HStack {
                            Text(language.isEmpty ? "code" : language)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(Color(rgb: theme.textFaint))
                            Spacer()
                            Button {
                                onCopy(content)
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "doc.on.doc")
                                        .font(.system(size: 11))
                                    Text(L10n.tr("common.copy", lang: lang))
                                        .font(.system(size: 11, weight: .medium))
                                }
                                .foregroundStyle(Color(rgb: theme.textDim))
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(
                            theme.dark ? Color.white.opacity(0.05) : Color.black.opacity(0.04)
                        )

                        ScrollView(.horizontal, showsIndicators: false) {
                            Text(content)
                                .font(.custom("JetBrainsMono-Regular", size: 12.5))
                                .foregroundStyle(Color(rgb: theme.text))
                                .textSelection(.enabled)
                                .padding(12)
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
