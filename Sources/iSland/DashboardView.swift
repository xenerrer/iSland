import IslandCore
import SwiftUI

/// The window's content: a grid of tiles, one per section, with what is happening now on top. A click on a card goes to its chat in Claude.
struct DashboardView: View {
    @ObservedObject var store: SessionStore
    @ObservedObject var model: DashboardModel
    let onCollapse: () -> Void
    let onSettings: () -> Void

    private static let gap: CGFloat = 10

    var body: some View {
        VStack(spacing: 0) {
            bar
            // A question has seconds to be answered: it shows whatever is open.
            if let request = store.requests.first {
                ApprovalCard(request: request, chat: store.displayName(forSession: request.sessionId) ?? request.project,
                             inChat: store.sessions[request.sessionId]?.chatId != nil, queued: store.requests.count - 1,
                             showsShortcuts: store.hotkeysActive) { store.answer(request.id, $0) }
                    .frame(maxWidth: 560)
                    .padding(.horizontal, 16).padding(.bottom, 12)
            }
            if let id = model.selection { detail(id) } else { grid }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .ignoresSafeArea()
        .environment(\.colorScheme, .dark)
    }

    private var bar: some View {
        HStack(spacing: 6) {
            Color.clear.frame(width: 70, height: 1) // the window's own buttons
            if model.selection != nil {
                Button { model.selection = nil } label: {
                    Label(L10n.t("All projects"), systemImage: "chevron.left").font(.system(size: 13, weight: .medium)).padding(.vertical, 5).contentShape(Rectangle())
                }
                .buttonStyle(.plain).keyboardShortcut(.cancelAction)
            } else {
                HStack(spacing: 6) {
                    Image(systemName: "magnifyingglass").font(.system(size: 11)).foregroundStyle(Color.white.opacity(0.6))
                    TextField(L10n.t("Find a project"), text: $model.search).textFieldStyle(.plain).font(.system(size: 13))
                }
                .padding(.horizontal, 10).frame(width: 240, height: 28)
                .background(Capsule().fill(Color.white.opacity(0.08)))
            }
            Spacer()
            if model.guessing { Text(L10n.t("Sorting…")).font(.system(size: 11)).foregroundStyle(Color.white.opacity(0.6)) }
            iconButton("gearshape", L10n.t("Settings"), onSettings)
            iconButton("arrow.down.right.and.arrow.up.left", L10n.t("Back to the notch"), onCollapse)
        }
        .padding(.horizontal, 12)
        .frame(height: 50)
    }

    private func iconButton(_ symbol: String, _ help: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 12, weight: .medium)).foregroundStyle(Color.white.opacity(0.7))
                .frame(width: 28, height: 26).contentShape(Rectangle())
        }
        .buttonStyle(.plain).help(help).accessibilityLabel(help)
    }

    // MARK: Grid

    private func matches(_ group: CatalogGroup) -> Bool {
        let wanted = model.search.trimmingCharacters(in: .whitespaces)
        return wanted.isEmpty || ([group.name] + group.chats.map(\.title)).contains { $0.localizedStandardContains(wanted) }
    }

    /// Sections in columns of about equal height; the fullest one takes the whole width.
    private func arrange(_ groups: [CatalogGroup], columns: Int) -> (wide: CatalogSection?, columns: [[CatalogSection]]) {
        let counts = Dictionary(grouping: groups, by: \.section).mapValues(\.count)
        var order = CatalogSection.allCases.filter { counts[$0] != nil }
        let wide = order.max { counts[$0]! < counts[$1]! }.flatMap { counts[$0]! > 4 ? $0 : nil }
        order.removeAll { $0 == wide }
        var result = Array(repeating: [CatalogSection](), count: min(columns, max(1, order.count))), heights = Array(repeating: 0, count: result.count)
        for section in order.sorted(by: { counts[$0]! > counts[$1]! }) {
            let shortest = heights.indices.min { heights[$0] < heights[$1] }!
            result[shortest].append(section)
            heights[shortest] += min(counts[section]!, 5) + 1
        }
        return (wide, result)
    }

    private var grid: some View {
        GeometryReader { space in
            let inner = space.size.width - 32
            let groups = model.groups.filter(matches)
            let layout = arrange(groups, columns: inner > 1050 ? 3 : 2)
            ScrollView {
                VStack(spacing: Self.gap) {
                    if !store.sessions.isEmpty && model.search.isEmpty { nowTile }
                    if !model.waiting.isEmpty && model.search.isEmpty { waitingTile(columns: max(2, Int(inner / 300))) }
                    if let wide = layout.wide { sectionTile(wide, groups, columns: max(2, Int(inner / 300))) }
                    HStack(alignment: .top, spacing: Self.gap) {
                        ForEach(layout.columns.indices, id: \.self) { index in
                            VStack(spacing: Self.gap) { ForEach(layout.columns[index], id: \.self) { sectionTile($0, groups, columns: 1) } }
                                .frame(maxWidth: .infinity, alignment: .top)
                        }
                    }
                    if groups.isEmpty {
                        Text(L10n.t("Nothing found")).font(.system(size: 13)).foregroundStyle(.secondary).padding(40)
                    }
                }
                .padding(.horizontal, 16).padding(.bottom, 16)
            }
        }
    }

    private func grid<Content: View>(_ columns: Int, @ViewBuilder _ content: () -> Content) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8, alignment: .top), count: columns), spacing: 8, content: content)
    }

    private var nowTile: some View {
        let sessions = store.ordered.sorted { rank($0.state) < rank($1.state) }
        return VStack(alignment: .leading, spacing: 10) {
            tileTitle(L10n.t("Now"), "bolt.fill", sessions.count)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 210), spacing: 8, alignment: .top)], spacing: 8) {
                ForEach(sessions) { session in
                    Button { go(session.id) } label: {
                        VStack(alignment: .leading, spacing: 5) {
                            HStack(spacing: 7) {
                                StatusGlyph(state: session.state, agent: session.agent)
                                Text(stateName(session.state)).font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(session.state == .needsAttention ? Color(red: 1, green: 0.62, blue: 0.58) : Color.white.opacity(0.75))
                            }
                            Text(session.title ?? session.project).font(.system(size: 14, weight: .semibold)).lineLimit(2, reservesSpace: true)
                            SessionDetail(session: session).font(.system(size: 11)).foregroundStyle(Color.white.opacity(0.75)).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(session.state == .needsAttention ? Color(red: 0.8, green: 0.2, blue: 0.18).opacity(0.35) : Color.white.opacity(0.08)))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .contextMenu { detailsButton(session.id) }
                }
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .bentoTile(.agents)
    }

    /// Chats that ended on a question or on something only you can do, however long ago you left them.
    private func waitingTile(columns: Int) -> some View {
        let items = model.waiting
        let shown = model.showsAllWaiting ? items : Array(items.prefix(columns * 2))
        return VStack(alignment: .leading, spacing: 10) {
            tileTitle(L10n.t("Waiting for you"), "hand.raised.fill", items.count)
            grid(columns) {
                ForEach(shown, id: \.chat.id) { item in
                    HStack(alignment: .top, spacing: 6) {
                        Button { go(item.chat.id) } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack(spacing: 6) {
                                    Text(item.group.name).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                                    Spacer(minLength: 0)
                                    Text(ago(item.chat.modified)).font(.system(size: 11)).foregroundStyle(Color.white.opacity(0.72)).fixedSize()
                                }
                                Text(item.brief.text ?? item.chat.title).font(.system(size: 12)).foregroundStyle(Color.white.opacity(0.88))
                                    .lineLimit(3, reservesSpace: true)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        Button { model.markHandled(item.chat.id) } label: {
                            Image(systemName: "checkmark").font(.system(size: 11, weight: .semibold)).foregroundStyle(Color.white.opacity(0.75))
                                .frame(width: 24, height: 24).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain).help(L10n.t("Dealt with")).accessibilityLabel(L10n.t("Dealt with") + ": " + item.group.name)
                    }
                    .padding(.leading, 11).padding(.trailing, 6).padding(.vertical, 9)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.08)))
                    .contextMenu { detailsButton(item.chat.id) }
                }
            }
            if items.count > columns * 2 {
                Button(model.showsAllWaiting ? L10n.t("Show fewer") : L10n.n("Show all %d", items.count)) { model.showsAllWaiting.toggle() }
                    .buttonStyle(.plain).font(.system(size: 12, weight: .medium)).foregroundStyle(Color.white.opacity(0.8)).padding(.vertical, 3)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .bentoTile(.approval)
    }

    private func ago(_ date: Date) -> String { date.formatted(.relative(presentation: .named, unitsStyle: .narrow)) }

    private func rank(_ state: SessionState) -> Int { state == .needsAttention ? 0 : state == .working ? 1 : 2 }
    private func stateName(_ state: SessionState) -> String {
        L10n.t(state == .needsAttention ? "Needs you" : state == .working ? "Working" : "Idle now")
    }

    private func tileTitle(_ title: String, _ symbol: String, _ count: Int) -> some View {
        HStack(spacing: 7) {
            Image(systemName: symbol).font(.system(size: 12, weight: .semibold))
            Text(title).font(.system(size: 14, weight: .semibold))
            Text("\(count)").font(.system(size: 12, weight: .medium)).monospacedDigit().foregroundStyle(Color.white.opacity(0.7))
        }
        .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
    }

    private func sectionTile(_ section: CatalogSection, _ all: [CatalogGroup], columns: Int) -> some View {
        let groups = all.filter { $0.section == section }
        // The newest ones: a long section must not push the others out of sight. A search shows all it finds.
        let limit = columns > 1 ? columns * 3 : 5
        let whole = model.expanded.contains(section) || !model.search.isEmpty
        return VStack(alignment: .leading, spacing: 10) {
            tileTitle(section.title, section.symbol, groups.count)
            grid(columns) { ForEach(whole ? groups : Array(groups.prefix(limit))) { card($0) } }
            if groups.count > limit && model.search.isEmpty {
                Button(whole ? L10n.t("Show fewer") : L10n.n("Show all %d", groups.count)) {
                    if whole { model.expanded.remove(section) } else { model.expanded.insert(section) }
                }
                .buttonStyle(.plain).font(.system(size: 12, weight: .medium)).foregroundStyle(Color.white.opacity(0.8))
                .padding(.vertical, 3)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .bentoTile(.custom(section.color))
    }

    /// One project: its name, its newest chat, and the others behind the count.
    private func card(_ group: CatalogGroup) -> some View {
        let newest = group.chats[0]
        // Where it stands; until that is known, the chat's own title.
        let subtitle = model.briefs[newest.id]?.text ?? Catalog.shortTitle(newest.title, in: group.name)
        let live = group.chats.compactMap { store.sessions[$0.id]?.state }.min { rank($0) < rank($1) }
        return HStack(spacing: 8) {
            Button { go(newest.id) } label: {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        if let live { Circle().fill(live == .needsAttention ? Color.red : live == .working ? ClaudeSpinner.orange : Color.green).frame(width: 7, height: 7) }
                        Text(group.name).font(.system(size: 13, weight: .medium)).lineLimit(1)
                        Spacer(minLength: 0)
                        Text(ago(newest.modified)).font(.system(size: 11)).foregroundStyle(Color.white.opacity(0.72)).fixedSize()
                    }
                    Text(subtitle.isEmpty ? " " : subtitle).font(.system(size: 11)).foregroundStyle(Color.white.opacity(0.75)).lineLimit(2, reservesSpace: true)
                        .help(subtitle)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if group.chats.count > 1 {
                Menu("\(group.chats.count)") {
                    ForEach(group.chats.prefix(20)) { chat in Button(chat.title) { go(chat.id) } }
                }
                .menuStyle(.borderlessButton).fixedSize()
                .font(.system(size: 11)).help(L10n.t("Chats of this project"))
            }
        }
        .padding(.horizontal, 11).padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.white.opacity(0.07)))
        .contextMenu {
            detailsButton(newest.id)
            Menu(L10n.t("Move to")) {
                ForEach(CatalogSection.allCases, id: \.self) { section in
                    Button { model.move(group, to: section) } label: { Label(section.title, systemImage: section.symbol) }.disabled(section == group.section)
                }
            }
        }
    }

    // MARK: Detail

    @ViewBuilder private func detail(_ id: String) -> some View {
        if let session = store.sessions[id] {
            page(id, title: session.title ?? session.project, button: session.chatId == nil ? "Open app" : "Open in Claude", open: { store.focus(id) }) {
                StatusGlyph(state: session.state, agent: session.agent)
                SessionDetail(session: session)
                Text("· " + session.project).lineLimit(1)
            }
        } else if let chat = model.chat(id) {
            page(id, title: chat.title, button: chat.chatId == nil ? "Go back to this project" : "Open in Claude", open: { open(chat) }) {
                Text(chat.modified.formatted(.relative(presentation: .named)))
                if let folder = chat.folder { Text("· " + (folder as NSString).lastPathComponent).lineLimit(1).help(folder) }
            }
        } else {
            Text(L10n.t("Nothing found")).foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    /// A click goes straight to the chat.
    private func go(_ id: String) {
        if store.sessions[id] != nil { store.focus(id) } else if let chat = model.chat(id) { open(chat) }
    }

    private func detailsButton(_ id: String) -> some View {
        Button(L10n.t("See details")) { model.selection = id }
    }

    private func open(_ chat: CatalogChat) {
        store.resume(store.history.items.first { $0.key == chat.id }
            ?? RecentProject(agent: "claude", project: chat.title, cwd: chat.folder, title: chat.title, chatId: chat.chatId, lastActive: chat.modified))
    }

    private func page<Status: View>(_ id: String, title: String, button: String, open: @escaping () -> Void, @ViewBuilder status: () -> Status) -> some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(title).font(.system(size: 20, weight: .semibold)).lineLimit(2)
                    HStack(spacing: 7) {
                        status()
                        if let name = model.digest?.model { Text("· " + name).lineLimit(1) }
                    }
                    .font(.system(size: 12)).foregroundStyle(Color.white.opacity(0.72))
                }
                Spacer(minLength: 8)
                Button(L10n.t(button), action: open)
            }
            .padding(.horizontal, 28).padding(.top, 8).padding(.bottom, 16)
            Rectangle().fill(Color.white.opacity(0.08)).frame(height: 1)
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    if let digest = model.digest, !digest.isEmpty { content(digest) } else {
                        Text(L10n.t("No details for this one: only its status is known.")).font(.system(size: 13)).foregroundStyle(.secondary)
                    }
                }
                .frame(maxWidth: 760, alignment: .leading)
                .padding(.horizontal, 28).padding(.vertical, 22)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .id(id) // another chat starts from the top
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

extension CatalogSection {
    var title: String {
        switch self {
        case .clients: L10n.t("Clients")
        case .projects: L10n.t("My projects")
        case .video: L10n.t("Video and content")
        case .design: L10n.t("Design")
        case .web: L10n.t("Websites")
        case .code: L10n.t("Apps and automation")
        case .study: L10n.t("Study")
        case .admin: L10n.t("Documents and money")
        case .personal: L10n.t("Personal")
        case .other: L10n.t("Other")
        }
    }

    var symbol: String {
        switch self {
        case .clients: "person.2.fill"
        case .projects: "lightbulb.fill"
        case .video: "play.rectangle.fill"
        case .design: "paintbrush.pointed.fill"
        case .web: "globe"
        case .code: "hammer.fill"
        case .study: "book.fill"
        case .admin: "doc.text.fill"
        case .personal: "heart.fill"
        case .other: "tray.fill"
        }
    }

    var color: Color {
        switch self {
        case .clients: Color(red: 0.28, green: 0.56, blue: 1.00)
        case .projects: Color(red: 1.00, green: 0.72, blue: 0.25)
        case .video: Color(red: 1.00, green: 0.36, blue: 0.36)
        case .design: Color(red: 0.95, green: 0.40, blue: 0.75)
        case .web: Color(red: 0.20, green: 0.75, blue: 0.80)
        case .code: Color(red: 0.35, green: 0.80, blue: 0.50)
        case .study: Color(red: 0.62, green: 0.45, blue: 1.00)
        case .admin: Color(red: 0.62, green: 0.68, blue: 0.78)
        case .personal: Color(red: 1.00, green: 0.52, blue: 0.40)
        case .other: Color(red: 0.55, green: 0.55, blue: 0.58)
        }
    }
}
