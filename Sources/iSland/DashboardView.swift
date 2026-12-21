import IslandCore
import SwiftUI

/// The window's content: every project on the left, grouped by what it needs; the chosen one on the right.
struct DashboardView: View {
    @ObservedObject var store: SessionStore
    @ObservedObject var model: DashboardModel
    let onCollapse: () -> Void
    let onSettings: () -> Void

    var body: some View {
        HStack(spacing: 0) {
            sidebar.frame(width: 270).background(Color.white.opacity(0.03))
            Rectangle().fill(Color.white.opacity(0.08)).frame(width: 1)
            VStack(spacing: 0) {
                // A question has seconds to be answered: it shows whichever project is selected.
                if let request = store.requests.first {
                    ApprovalCard(request: request, chat: store.displayName(forSession: request.sessionId) ?? request.project,
                                 inChat: store.sessions[request.sessionId]?.chatId != nil, queued: store.requests.count - 1,
                                 showsShortcuts: store.hotkeysActive) { store.answer(request.id, $0) }
                        .frame(maxWidth: 560)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 28).padding(.top, 30)
                }
                detail.frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .ignoresSafeArea()
        .environment(\.colorScheme, .dark)
    }

    // MARK: Sidebar

    private var recents: [RecentProject] {
        let live = Set(store.sessions.values.map(SessionStore.historyKey(for:)))
        let folders = Set(store.sessions.values.compactMap { s in s.cwd.map { "\(s.agent)|\($0)" } })
        return store.history.resumable(liveKeys: live, liveFolders: folders, limit: 12)
    }

    private var sidebar: some View {
        let ordered = store.ordered
        return VStack(spacing: 0) {
            HStack(spacing: 4) {
                Spacer() // the window's own buttons sit at the left
                iconButton("gearshape", L10n.t("Settings"), onSettings)
                iconButton("arrow.down.right.and.arrow.up.left", L10n.t("Back to the notch"), onCollapse)
            }
            .padding(.horizontal, 10)
            .frame(height: 44)
            ScrollView {
                VStack(alignment: .leading, spacing: 2) {
                    group(L10n.t("Needs you"), ordered.filter { $0.state == .needsAttention })
                    group(L10n.t("Working"), ordered.filter { $0.state == .working })
                    group(L10n.t("Idle"), ordered.filter { $0.state == .idle })
                    if ordered.isEmpty {
                        Text(L10n.t("No active agents")).font(.system(size: 12)).foregroundStyle(.secondary).padding(10)
                    }
                    if !recents.isEmpty {
                        heading(L10n.t("Were active"), recents.count)
                        ForEach(recents) { project in
                            row(.project(project.key), title: project.title ?? project.project, subtitle: project.project) {
                                Image(systemName: "clock.arrow.circlepath").font(.system(size: 11)).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 12)
            }
        }
    }

    @ViewBuilder private func group(_ title: String, _ sessions: [AgentSession]) -> some View {
        if !sessions.isEmpty {
            heading(title, sessions.count)
            ForEach(sessions) { session in
                row(.session(session.id), title: session.title ?? session.project, subtitle: session.project + " · " + L10n.detail(session.detail)) {
                    StatusGlyph(state: session.state, agent: session.agent)
                }
            }
        }
    }

    private func heading(_ title: String, _ count: Int) -> some View {
        Text("\(title)  \(count)")
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(Color.white.opacity(0.6))
            .padding(.horizontal, 8).padding(.top, 12).padding(.bottom, 3)
            .accessibilityAddTraits(.isHeader)
    }

    private func row<Glyph: View>(_ item: DashboardModel.Selection, title: String, subtitle: String, @ViewBuilder glyph: () -> Glyph) -> some View {
        let selected = model.selection == item
        return Button { model.selection = item } label: {
            HStack(spacing: 9) {
                glyph().frame(width: 18, height: 18)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.system(size: 13, weight: .medium)).foregroundStyle(Color.white).lineLimit(1)
                    Text(subtitle).font(.system(size: 11)).foregroundStyle(Color.white.opacity(0.65)).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8).padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(Color.white.opacity(selected ? 0.13 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func iconButton(_ symbol: String, _ help: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 12, weight: .medium)).foregroundStyle(Color.white.opacity(0.7))
                .frame(width: 28, height: 26).contentShape(Rectangle())
        }
        .buttonStyle(.plain).help(help).accessibilityLabel(help)
    }

    // MARK: Detail

    @ViewBuilder private var detail: some View {
        switch model.selection {
        case .session(let id):
            if let session = store.sessions[id] { sessionDetail(session) } else { empty }
        case .project(let key):
            if let project = store.history.items.first(where: { $0.key == key }) { projectDetail(project) } else { empty }
        case nil: empty
        }
    }

    private var empty: some View {
        Text(L10n.t("Choose a project")).font(.system(size: 14)).foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func projectDetail(_ project: RecentProject) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(project.title ?? project.project).font(.system(size: 20, weight: .semibold))
            if let cwd = project.cwd { Text(cwd).font(.system(size: 12)).foregroundStyle(.secondary).textSelection(.enabled) }
            Text(project.lastActive.formatted(.relative(presentation: .named))).font(.system(size: 12)).foregroundStyle(.secondary)
            Button(L10n.t("Go back to this project")) { store.resume(project) }.padding(.top, 6)
            Spacer()
        }
        .padding(.horizontal, 28).padding(.top, 50)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func sessionDetail(_ session: AgentSession) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(session.title ?? session.project).font(.system(size: 20, weight: .semibold)).lineLimit(2)
                    HStack(spacing: 7) {
                        StatusGlyph(state: session.state, agent: session.agent)
                        SessionDetail(session: session)
                        Text("· " + session.project).lineLimit(1)
                        if let model = model.digest?.model { Text("· " + model).lineLimit(1) }
                    }
                    .font(.system(size: 12)).foregroundStyle(Color.white.opacity(0.72))
                }
                Spacer(minLength: 8)
                Button(L10n.t(session.chatId == nil ? "Open app" : "Open in Claude")) { store.focus(session.id) }
            }
            .padding(.horizontal, 28).padding(.top, 30).padding(.bottom, 16)
            Rectangle().fill(Color.white.opacity(0.08)).frame(height: 1)
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    if let digest = model.digest, !digest.isEmpty { content(digest) }
                    else if session.agent != AgentKind.claude.rawValue || session.transcriptPath == nil {
                        Text(L10n.t("No details for this one: only its status is known.")).font(.system(size: 13)).foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: 760, alignment: .leading)
                .padding(.horizontal, 28).padding(.vertical, 22)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .id(session.id) // another chat starts from the top
        }
    }

    @ViewBuilder private func content(_ digest: TranscriptDigest) -> some View {
        if let prompt = digest.lastPrompt {
            section(L10n.t("What you asked"), digest.lastPromptAt) {
                Text(prompt).font(.system(size: 13)).lineLimit(12).textSelection(.enabled)
            }
        }
        if digest.toolCalls > 0 {
            HStack(spacing: 26) {
                stat("\(digest.toolCalls)", L10n.t("actions"))
                stat("\(digest.filesChanged.count)", L10n.t("files changed"))
                if digest.failures > 0 { stat("\(digest.failures)", L10n.t("with errors")) }
            }
        }
        if let reply = digest.lastReply {
            section(L10n.t("Last answer"), digest.lastReplyAt) {
                Text(Self.markdown(reply)).font(.system(size: 13)).lineSpacing(3).textSelection(.enabled)
            }
        }
        if !digest.filesChanged.isEmpty {
            section(L10n.t("Files changed"), nil) {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(digest.filesChanged.suffix(12), id: \.self) { path in
                        Text((path as NSString).lastPathComponent).font(.system(size: 12, design: .monospaced)).help(path)
                    }
                }
            }
        }
        let steps = digest.steps.filter { $0.kind != .prompt }.reversed()
        if !steps.isEmpty {
            section(L10n.t("Step by step, newest first"), nil) {
                LazyVStack(alignment: .leading, spacing: 7) { ForEach(Array(steps)) { step($0) } }
            }
        }
    }

    private func step(_ step: TranscriptDigest.Step) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 9) {
            Text(step.at?.formatted(date: .omitted, time: .shortened) ?? "").font(.system(size: 11)).monospacedDigit()
                .foregroundStyle(Color.white.opacity(0.55)).frame(width: 42, alignment: .leading)
            if step.kind == .tool {
                Text(step.tool).font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundStyle(step.failed ? Color(red: 1, green: 0.5, blue: 0.45) : Color.white.opacity(0.9)).lineLimit(1).fixedSize()
                Text(step.failed ? L10n.t("error") + " · " + step.text : step.text).font(.system(size: 12)).foregroundStyle(Color.white.opacity(0.72)).lineLimit(1)
            } else {
                Text(Self.markdown(step.text)).font(.system(size: 12)).lineLimit(2)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func stat(_ value: String, _ label: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            Text(value).font(.system(size: 17, weight: .semibold, design: .rounded)).monospacedDigit()
            Text(label).font(.system(size: 12)).foregroundStyle(Color.white.opacity(0.68))
        }
    }

    private func section<Content: View>(_ title: String, _ at: Date?, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Text(title).font(.system(size: 12, weight: .semibold))
                if let at { Text(at.formatted(date: .omitted, time: .shortened)).font(.system(size: 11)) }
            }
            .foregroundStyle(Color.white.opacity(0.6))
            content()
        }
    }

    /// Bold, code and links only; headings and lists stay as typed. Links are shown, never followed: the text is the agent's.
    static func markdown(_ text: String) -> AttributedString {
        var result = (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(text)
        result.link = nil
        return result
    }
}
