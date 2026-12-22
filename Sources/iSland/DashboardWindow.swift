import AppKit
import Combine
import IslandCore
import SwiftUI

/// The island as an ordinary window: it grows out of the notch, and minimising or closing it puts it back there.
@MainActor
final class DashboardWindow: NSObject, NSWindowDelegate {
    /// Minimising goes to the notch, not to the Dock.
    private final class Window: NSWindow {
        var onCollapse: () -> Void = {}
        override func miniaturize(_ sender: Any?) { onCollapse() }
        override func performMiniaturize(_ sender: Any?) { onCollapse() }
    }

    private static let frameKey = "dashboardFrame"
    private let store: SessionStore
    private let model: DashboardModel
    private var window: Window?
    private var collapsing = false
    var onSettings: () -> Void = {}
    /// Where the notch is, in screen coordinates: the window comes out of it and goes back into it.
    var notchFrame: () -> NSRect = { .zero }

    init(store: SessionStore) {
        self.store = store
        model = DashboardModel(store: store)
    }

    var isOpen: Bool { window?.isVisible == true && !collapsing }

    func show() {
        if isOpen { NSApp.activate(); window?.makeKeyAndOrderFront(nil); return }
        let window = self.window ?? make()
        self.window = window
        collapsing = false
        let target = savedFrame()
        // A real app while the window is up: Dock, app switcher and a menu bar with the usual shortcuts.
        if NSApp.mainMenu == nil { NSApp.mainMenu = Self.makeMenu() }
        NSApp.setActivationPolicy(.regular)
        model.start()
        store.expanded = false
        let reduce = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        window.setFrame(reduce ? target : notchFrame(), display: true)
        window.alphaValue = reduce ? 1 : 0.2
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        guard !reduce else { return }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.32
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.2, 0.9, 0.25, 1)
            window.animator().setFrame(target, display: true)
            window.animator().alphaValue = 1
        }
        IslandLog.write("window", "opened")
    }

    func collapse() {
        guard let window, window.isVisible, !collapsing else { return }
        if window.styleMask.contains(.fullScreen) { closingFromFullScreen = true; window.toggleFullScreen(nil); return } // `windowDidExitFullScreen` finishes it
        collapsing = true
        let frame = window.frame
        UserDefaults.standard.set(NSStringFromRect(frame), forKey: Self.frameKey)
        let finish = { [weak self] in
            window.orderOut(nil)
            window.alphaValue = 1
            self?.collapsing = false
            self?.model.stop()
            self?.store.dashboardInFront = false
            NSApp.setActivationPolicy(.accessory)
            IslandLog.write("window", "back to the notch")
        }
        if NSWorkspace.shared.accessibilityDisplayShouldReduceMotion { finish(); return }
        NSAnimationContext.runAnimationGroup { context in
            context.duration = 0.24
            context.timingFunction = CAMediaTimingFunction(controlPoints: 0.5, 0, 0.8, 0.4)
            window.animator().setFrame(notchFrame(), display: true)
            window.animator().alphaValue = 0
        } completionHandler: { MainActor.assumeIsolated { finish() } }
    }

    private func make() -> Window {
        let window = Window(contentRect: NSRect(x: 0, y: 0, width: 980, height: 640),
                            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView], backing: .buffered, defer: false)
        window.title = "iSland"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isReleasedWhenClosed = false
        window.contentMinSize = NSSize(width: 720, height: 440)
        window.appearance = NSAppearance(named: .darkAqua)
        window.backgroundColor = NSColor(red: 0.075, green: 0.075, blue: 0.09, alpha: 1)
        window.collectionBehavior = [.fullScreenPrimary]
        window.delegate = self
        window.onCollapse = { [weak self] in self?.collapse() }
        let host = NSHostingView(rootView: DashboardView(store: store, model: model, onCollapse: { [weak self] in self?.collapse() },
                                                         onSettings: { [weak self] in self?.onSettings() }))
        host.sizingOptions = [] // the window decides, so it can shrink all the way into the notch
        window.contentView = host
        return window
    }

    private func savedFrame() -> NSRect {
        if let text = UserDefaults.standard.string(forKey: Self.frameKey) {
            let frame = NSRectFromString(text)
            // Only where it can still be reached: the display it was on may be gone.
            if frame.width >= 720, frame.height >= 440, NSScreen.screens.contains(where: { $0.visibleFrame.intersection(frame).width > 200 }) { return frame }
        }
        let notch = notchFrame()
        let area = (NSScreen.screens.first { $0.frame.intersects(notch) } ?? NSScreen.main)?.visibleFrame ?? NSRect(x: 0, y: 0, width: 1200, height: 800)
        let size = NSSize(width: min(980, area.width - 80), height: min(640, area.height - 80))
        return NSRect(x: area.midX - size.width / 2, y: area.maxY - size.height - 24, width: size.width, height: size.height)
    }

    // MARK: NSWindowDelegate

    private var closingFromFullScreen = false
    func windowShouldClose(_ sender: NSWindow) -> Bool {
        collapse()
        return false
    }
    func windowDidExitFullScreen(_ notification: Notification) {
        if closingFromFullScreen { closingFromFullScreen = false; collapse() }
    }
    func windowDidBecomeKey(_ notification: Notification) { store.dashboardInFront = true }
    func windowDidResignKey(_ notification: Notification) { store.dashboardInFront = false }

    private static func makeMenu() -> NSMenu {
        let main = NSMenu()
        func add(_ title: String, _ items: [(String, Selector, String)]) {
            let menu = NSMenu(title: title)
            for (name, action, key) in items { menu.addItem(withTitle: name, action: action, keyEquivalent: key) }
            let item = NSMenuItem()
            item.submenu = menu
            main.addItem(item)
        }
        add("iSland", [(L10n.t("Hide iSland"), #selector(NSApplication.hide(_:)), "h"), (L10n.t("Quit iSland"), #selector(NSApplication.terminate(_:)), "q")])
        add(L10n.isPortuguese ? L10n.t("Edit menu") : "Edit", [(L10n.t("Copy"), #selector(NSText.copy(_:)), "c"), (L10n.t("Select all"), #selector(NSText.selectAll(_:)), "a")])
        add(L10n.t("Window"), [(L10n.t("Back to the notch"), #selector(NSWindow.performMiniaturize(_:)), "m"), (L10n.t("Close"), #selector(NSWindow.performClose(_:)), "w")])
        return main
    }
}

/// The catalog of projects, which chat is open, and what its transcript says. Files are read off the main thread, only while
/// the window is up; a transcript only for the open chat, and only when it changed.
@MainActor
final class DashboardModel: ObservableObject {
    /// The open chat's id; nil shows the grid.
    @Published var selection: String? { didSet { if selection != oldValue { digest = nil; seen = nil; path = nil; refresh() } } }
    @Published private(set) var digest: TranscriptDigest?
    @Published private(set) var groups: [CatalogGroup] = []
    @Published private(set) var guessing = false
    @Published var search = ""
    /// Sections showing every project instead of the newest few.
    @Published var expanded: Set<CatalogSection> = []

    private let store: SessionStore
    private let index = DesktopChatIndex()
    private var memory = CatalogMemory()
    private var chats: [CatalogChat] = []
    private var timer: Timer?
    private var ticks = 0
    private var path: String?
    private var seen: (path: String, size: Int, modified: Date)?
    private var reading = false
    private var guessTask: Task<Void, Never>?
    private var previewing = false

    init(store: SessionStore) { self.store = store }

    func start() {
        memory = CatalogMemory.load(from: IslandPaths.catalogURL)
        selection = nil
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in MainActor.assumeIsolated { self?.tick() } }
        timer?.tolerance = 0.5
        ticks = 0
        loadChats()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        guessTask?.cancel()
        guessTask = nil
        guessing = false
        digest = nil // nothing of a conversation stays in memory once the window is gone
        seen = nil
    }

    private func tick() {
        ticks += 1
        if ticks % 20 == 0 { loadChats() } // names and new chats, twice a minute
        refresh()
    }

    // MARK: Catalog

    private func loadChats() {
        let index = index
        let recents = store.history.items.filter { $0.chatId == nil }
        Task.detached(priority: .userInitiated) { [weak self] in
            var chats = index.recentChats(limit: 90).map {
                CatalogChat(id: $0.chat.cliSessionId, title: $0.chat.title ?? $0.folder.map { ($0 as NSString).lastPathComponent } ?? "chat",
                            folder: $0.folder, chatId: $0.chat.localId, modified: $0.modified)
            }
            chats += recents.map { CatalogChat(id: $0.key, title: $0.title ?? $0.project, folder: $0.cwd, chatId: nil, modified: $0.lastActive) }
            await self?.loaded(chats)
        }
    }

    private func loaded(_ found: [CatalogChat]) {
        guard timer != nil else { return }
        chats = found
        rebuild()
        guess()
    }

    private func rebuild() {
        let next = Catalog.build(chats, memory: memory)
        if next != groups { groups = next }
    }

    /// What folders and names could not settle goes to the on-device model, one by one; each answer is remembered.
    private func guess() {
        guard guessTask == nil, !previewing, SectionGuesser.isAvailable else { return }
        let pending = Catalog.needsGuess(groups, memory: memory)
        guard !pending.isEmpty else { return }
        guessing = true
        guessTask = Task { [weak self] in
            for group in pending {
                guard let section = await SectionGuesser.guess(group), !Task.isCancelled, let self else { break }
                self.memory.guessed[group.id] = section
                self.memory.save(to: IslandPaths.catalogURL)
                self.rebuild()
            }
            guard !Task.isCancelled else { return }
            self?.guessing = false
            self?.guessTask = nil
        }
    }

    /// Your correction: it wins over every guess, from now on.
    func move(_ group: CatalogGroup, to section: CatalogSection) {
        memory.chosen[group.id] = section
        if !previewing { memory.save(to: IslandPaths.catalogURL) }
        rebuild()
    }

    func chat(_ id: String) -> CatalogChat? { chats.first { $0.id == id } }

    // MARK: The open chat

    func refresh() {
        guard timer != nil, !reading, let id = selection else { return }
        if path == nil { path = store.sessions[id]?.transcriptPath ?? TranscriptFile.find(session: id) }
        guard let path, let info = try? FileManager.default.attributesOfItem(atPath: path),
              let size = info[.size] as? Int, let modified = info[.modificationDate] as? Date else { return }
        if let seen, seen == (path, size, modified) { return }
        reading = true
        Task.detached(priority: .userInitiated) { [weak self] in
            let result = TranscriptDigest.read(atPath: path)
            await self?.finished(result, for: id, seen: (path, size, modified))
        }
    }

    private func finished(_ result: TranscriptDigest?, for wanted: String, seen: (String, Int, Date)) {
        reading = false
        guard timer != nil else { return }
        guard wanted == selection else { refresh(); return }
        self.seen = seen
        if digest != result { digest = result }
    }

    /// Demos and snapshots.
    func preview(chats: [CatalogChat], guesses: [String: CatalogSection], digest: TranscriptDigest? = nil) {
        previewing = true
        self.chats = chats
        memory.guessed = guesses
        rebuild()
        self.digest = digest
    }
}
