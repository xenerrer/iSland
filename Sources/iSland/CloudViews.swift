import AppKit
import IslandCore
import SwiftUI

/// Pinned cloud sessions: a click opens the conversation in the Claude app. Their state cannot be known (see `CloudSession`), and
/// the row says so.
struct CloudTile: View {
    let sessions: [CloudSession]
    @ObservedObject var hover: RowHover
    let onOpen: (CloudSession) -> Void
    let onRename: (CloudSession) -> Void
    let onRemove: (CloudSession) -> Void

    var body: some View {
        Group {
            if sessions.count > IslandLayout.cloudMaxRows { ScrollView(.vertical, showsIndicators: false) { rows } } else { rows }
        }
        .padding(.horizontal, 6)
        .padding(.top, IslandLayout.cloudTilePadding)
        .padding(.bottom, IslandLayout.cloudTilePadding)
        .frame(maxWidth: .infinity)
        .frame(height: IslandLayout.cloudTileHeight(count: sessions.count) ?? 0, alignment: .top)
        .bentoTile(.neutral)
    }

    private var rows: some View { VStack(spacing: 0) { ForEach(sessions) { row($0) } } }

    private func row(_ session: CloudSession) -> some View {
        let name = session.name ?? L10n.t("Cloud session")
        let key = "cloud:" + session.id
        return Button { onOpen(session) } label: {
            HStack(spacing: 8) {
                Image(systemName: "cloud.fill").font(.system(size: 11)).foregroundStyle(Color.white.opacity(0.75)).frame(width: 18)
                Text(name).font(.system(size: 12.5, weight: .medium)).foregroundStyle(Color.white).lineLimit(1)
                Spacer(minLength: 6)
                Text(L10n.t("No status")).font(.system(size: 11)).foregroundStyle(Color.white.opacity(0.65)).fixedSize()
            }
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity)
            .frame(height: IslandLayout.cloudRowHeight)
            .background(RoundedRectangle(cornerRadius: 9, style: .continuous).fill(Color.white.opacity(hover.sessionId == key ? 0.1 : 0)))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .background(HoverTracker { [hover] inside in hover.set(key, inside) })
        .contextMenu {
            Button(L10n.t("Rename…")) { onRename(session) }
            Button(L10n.t("Remove")) { onRemove(session) }
        }
        .help(L10n.t("Claude does not tell other apps the state of cloud sessions. Click to open it."))
        .accessibilityLabel(name + ", " + L10n.t("Cloud session") + ", " + L10n.t("No status"))
    }
}

/// The dialog where the link is pasted (and, later, the name changed).
@MainActor
enum CloudSessionDialog {
    /// nil when cancelled. A link that is not a cloud session keeps the dialog up and says why.
    static func ask(editing: CloudSession? = nil) -> CloudSession? {
        // Without a menu bar, an accessory app has nobody to handle ⌘V.
        if NSApp.mainMenu == nil { NSApp.mainMenu = DashboardWindow.makeMenu() }
        let link = NSTextField(frame: NSRect(x: 0, y: 32, width: 340, height: 24))
        link.placeholderString = "https://claude.ai/code/session_…"
        link.stringValue = editing?.url?.absoluteString ?? ""
        link.isEnabled = editing == nil
        link.usesSingleLineMode = true
        link.cell?.isScrollable = true
        let name = NSTextField(frame: NSRect(x: 0, y: 0, width: 340, height: 24))
        name.placeholderString = L10n.t("Name shown in the notch")
        name.stringValue = editing?.name ?? ""
        link.nextKeyView = name
        let fields = NSView(frame: NSRect(x: 0, y: 0, width: 340, height: 56))
        fields.addSubview(link)
        fields.addSubview(name)

        let alert = NSAlert()
        alert.messageText = L10n.t(editing == nil ? "Add a cloud session" : "Rename the cloud session")
        alert.informativeText = L10n.t("It becomes a shortcut in the notch. Claude does not tell other apps its name or state, so you choose the name.")
        alert.addButton(withTitle: L10n.t(editing == nil ? "Add" : "Save"))
        alert.addButton(withTitle: L10n.t("Cancel"))
        alert.accessoryView = fields
        alert.window.initialFirstResponder = editing == nil ? link : name
        alert.window.level = .floating
        NSApp.activate()
        while alert.runModal() == .alertFirstButtonReturn {
            if let made = CloudSession(link: link.stringValue, name: name.stringValue) { return made }
            alert.informativeText = L10n.t("That is not a cloud session link. Copy it from the address bar at claude.ai/code: it looks like https://claude.ai/code/session_…")
            NSSound.beep()
        }
        return nil
    }
}
