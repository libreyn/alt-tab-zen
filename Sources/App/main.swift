import ZenCompatibility
import AppKit
import Carbon.HIToolbox
import DeckCore
import SwiftUI
import ZenSystem
import ZenUI

private func hotKeyHandler(_: EventHandlerCallRef?, event: EventRef?, context: UnsafeMutableRawPointer?) -> OSStatus {
    guard let context else { return OSStatus(eventNotHandledErr) }
    guard let id = ZenShortcut.pressedID(event, signature: 0x41545A31) else {
        return OSStatus(eventNotHandledErr)
    }
    Unmanaged<Controller>.fromOpaque(context).takeUnretainedValue().cycle(backwards: id == 2)
    return noErr
}

final class Controller: NSObject, NSApplicationDelegate, NSWindowDelegate {
    @MainActor lazy var services = ZenServices()
    var settingsWindow: NSWindow?
    let deck = Deck()
    let panel = ZenPanel()
    let inventory = Inventory()
    let commandTab = CommandTab()
    var useCommandTab: Bool {
        get { UserDefaults.standard.object(forKey: "useCommandTab") as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: "useCommandTab") }
    }
    var shortcutsPaused = false
    private var fullscreenPID: pid_t?
    var lastTapAttempt = Date.distantPast
    let queue = DispatchQueue(label: "com.thezensuite.AltTabZen.inventory", qos: .userInitiated)
    var snapshot = [Entry]()
    private var snapshotContext: ScanContext?
    private var pendingSelection: (pid: pid_t?, currentOnly: Bool, backwards: Bool)?
    private var context: ScanContext {
        ScanContext(trusted: ZenPermissions.live.isTrusted,
                    locate: UserDefaults.standard.bool(forKey: "currentScreen"),
                    visibleOnly: UserDefaults.standard.bool(forKey: "visibleSpacesOnly"))
    }
    var scanning = false
    var release: Timer?
    var status: NSStatusItem!
    var keys = [ZenShortcut]()
    var monitor: Any?
    var lastScan = Date.distantPast
    let smoke = CommandLine.arguments.contains("--smoke")

    func applicationDidFinishLaunching(_ notification: Notification) {
        if !smoke { services.start() }
        panel.acceptsMouseMovedEvents = true
        panel.delegate = self
        deck.choose = { [weak self] in self?.finish($0) }
        deck.permissions = { [weak self] in self?.permissions() }
        deck.settings = { [weak self] in self?.openSettings() }
        status = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        ZenStatusMenu.configure(status, product: "AltTabZen", fallback: "macwindow.on.rectangle",
                                target: self, action: #selector(statusClick))
        commandTab.cycle = { [weak self] backwards in
            self?.cycle(backwards: backwards, modifier: .command)
        }
        registerKeys()
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .mouseMoved]) { [weak self] event in
            guard let self, self.panel.isKeyWindow else { return event }
            if event.type == .mouseMoved {
                if event.window === self.panel { self.deck.hover(at: event.locationInWindow) }
                return event
            }
            if ZenStatusMenu.isSettingsShortcut(event) { self.openSettings(); return nil }
            switch event.keyCode {
            case 53: self.dismiss()
            case 36, 76: self.finish(self.deck.selected)
            case 123 where self.deck.held: self.deck.move(-1)
            case 124 where self.deck.held: self.deck.move(1)
            case 125: self.deck.move(1)
            case 126: self.deck.move(-1)
            case 48: self.deck.move(event.modifierFlags.contains(.shift) ? -1 : 1)
            case 49 where self.deck.held && !self.deck.commandHeld: self.stopHolding()
            case 44 where self.deck.held: self.stopHolding()
            case 46 where event.modifierFlags.contains(.command):
                let item = self.deck.selected
                self.dismiss()
                item?.toggleMinimize()
                self.lastScan = .distantPast
            default: return self.deck.held ? nil : event
            }
            return nil
        }
        refresh()
        Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in self?.refresh() }
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(changed),
            name: NSWorkspace.didActivateApplicationNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(changed),
            name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
        offerSetup()
        if smoke {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                self.cycle(backwards: false)
                self.stopHolding()
                let start = self.deck.index
                self.cycle(backwards: true)
                self.cycle(backwards: false)
                precondition(self.deck.index == start)
                self.deck.query = "AltTabZen_Test_No_Such_Item_9321"
                precondition(self.deck.selected == nil)
                self.deck.query = ""
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                    let ok = self.keys.count == 2 && self.panel.isVisible && self.panel.isKeyWindow
                        && self.deck.selected != nil
                    print("cmdTab=\(self.commandTab.active) hotkeys=\(self.keys.count) visible=\(self.panel.isVisible) key=\(self.panel.isKeyWindow) entries=\(self.deck.results.count) raw=\(self.deck.entries.count) AX=\(self.deck.trusted)")
                    self.dismiss()
                    exit(ok ? 0 : 1)
                }
            }
        }
    }

    @objc func changed() {
        lastScan = .distantPast
        refresh()
    }

    static func shouldInterceptCommandTab(paused: Bool, trusted: Bool, enabled: Bool) -> Bool {
        enabled && !paused && trusted
    }

    private func updateShortcuts(front: NSRunningApplication?, trusted: Bool) {
        let paused = front.flatMap { app in
            appRules[app.deckID]?.pauses(fullscreen: trusted && fullscreenPID == app.processIdentifier)
        } ?? false
        if paused != shortcutsPaused {
            shortcutsPaused = paused
            if paused {
                keys.removeAll()
            } else {
                bindKeys()
                lastTapAttempt = .distantPast
            }
        }
        if !Self.shouldInterceptCommandTab(paused: paused, trusted: trusted, enabled: useCommandTab) {
            commandTab.update(enabled: false)
        } else if !commandTab.active && Date().timeIntervalSince(lastTapAttempt) > 5 {
            lastTapAttempt = Date()
            commandTab.update(enabled: true)
        }
    }

    func refresh() {
        if panel.isVisible && deck.trusted != ZenPermissions.live.isTrusted {
            dismiss()
            snapshot.removeAll()
            snapshotContext = nil
        }
        guard !panel.isVisible || pendingSelection != nil else { return }
        let front = NSWorkspace.shared.frontmostApplication
        let scan = context
        let trusted = scan.trusted
        updateShortcuts(front: front, trusted: trusted)
        guard !scanning else { return }
        let apps = NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && !$0.isTerminated && $0 != .current
        }
        let full = Date().timeIntervalSince(lastScan) >= 1.5 || snapshotContext?.supports(scan) != true
        if full { lastScan = Date() }
        scanning = true
        queue.async { [self] in
            let focusChanged = front.map { inventory.observe($0, trusted: trusted) } ?? false
            let fullscreen = front != nil && inventory.focusedFullscreen
            DispatchQueue.main.async {
                if self.context.trusted == trusted, front?.processIdentifier == NSWorkspace.shared.frontmostApplication?.processIdentifier {
                    self.fullscreenPID = fullscreen ? front?.processIdentifier : nil
                    self.updateShortcuts(front: front, trusted: trusted)
                }
            }
            let list = (full || focusChanged)
                ? inventory.scan(apps, trusted: trusted, locate: scan.locate, visibleOnly: scan.visibleOnly) : nil
            DispatchQueue.main.async {
                self.scanning = false
                guard scan.supports(self.context) else {
                    self.lastScan = .distantPast
                    self.refresh()
                    return
                }
                if let list {
                    self.snapshot = list
                    self.snapshotContext = scan
                    if self.panel.isVisible, let request = self.pendingSelection {
                        self.pendingSelection = nil
                        self.deck.entries = list.filter {
                            !$0.app.isTerminated && (!request.currentOnly || $0.pid == request.pid)
                        }
                        let rows = self.deck.results
                        self.deck.select(self.deck.held ? Selection.start(
                            active: rows.firstIndex { $0.pid == request.pid },
                            backwards: request.backwards, count: rows.count) : 0)
                        self.installPalette()
                    }
                }
                if !self.panel.isVisible { self.deck.trusted = trusted }
            }
        }
    }

    func registerKeys() {
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        guard InstallEventHandler(GetApplicationEventTarget(), hotKeyHandler, 1, &type,
            Unmanaged.passUnretained(self).toOpaque(), nil) == noErr else { return }
        bindKeys()
    }

    private func bindKeys() {
        for id: UInt32 in [1, 2] {
            let mods = UInt32(controlKey | optionKey) | (id == 2 ? UInt32(shiftKey) : 0)
            if let key = ZenShortcut(keyCode: kVK_Tab, modifiers: mods, signature: 0x41545A31, id: id) {
                keys.append(key)
            }
        }
    }

    @MainActor @objc func statusClick() {
        if ZenStatusMenu.isSecondaryClick(NSApp.currentEvent) {
            dismiss()
            let menu = NSMenu()
            populateStatusMenu(menu)
            ZenStatusMenu.present(menu, on: status)
        } else if panel.isVisible {
            dismiss()
        } else {
            search()
        }
    }

    @MainActor @objc func permissions() {
        dismiss()
        ZenAccessibility.openSettings()
    }
    @objc func search() { show(held: false) }
    @objc func current() { show(held: false, currentOnly: true) }

    func cycle(backwards: Bool, modifier: NSEvent.ModifierFlags = .option) {
        guard !shortcutsPaused else { return }
        if panel.isVisible { deck.move(backwards ? -1 : 1) }
        else { show(held: true, backwards: backwards, modifier: modifier) }
    }

    func show(held: Bool, backwards: Bool = false, currentOnly: Bool = false,
              modifier: NSEvent.ModifierFlags = .option) {
        let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier
        let requested = context
        pendingSelection = nil
        if snapshotContext?.supports(requested) != true {
            if requested.trusted { pendingSelection = (pid, currentOnly, backwards) }
            lastScan = .distantPast
            refresh()
        }
        deck.trusted = requested.trusted
        // An untrusted invocation must never use old window handles, even when
        // an in-flight scan completed while the previous panel was open.
        let candidates: [Entry]
        if !requested.trusted {
            let apps = NSWorkspace.shared.runningApplications.filter {
                $0.activationPolicy == .regular && !$0.isTerminated && $0 != .current
            }
            var seen = Set<pid_t>()
            candidates = (snapshot.map(\.app) + apps).filter {
                apps.contains($0) && seen.insert($0.processIdentifier).inserted
            }.map { Entry(app: $0, window: nil, title: "", minimized: false) }
        } else {
            candidates = pendingSelection == nil ? snapshot : []
        }
        let screen = NSScreen.screens.first { $0.frame.contains(NSEvent.mouseLocation) } ?? NSScreen.main
        deck.filters = preferences
        if UserDefaults.standard.bool(forKey: "currentScreen") {
            deck.filters.screen = screen?.accessibilityFrame
        }
        if currentOnly { deck.filters.groupApps = false }
        deck.entries = candidates.filter { !$0.app.isTerminated && (!currentOnly || $0.pid == pid) }
        deck.query = ""
        deck.commandHeld = modifier == .command
        deck.held = held
        let rows = deck.results
        deck.select(held ? Selection.start(active: rows.firstIndex { $0.pid == pid },
                                             backwards: backwards, count: rows.count) : 0)
        displayFrame = screen?.visibleFrame ?? .zero
        installPalette()
        panel.makeKeyAndOrderFront(nil)
        if held {
            release = Timer.scheduledTimer(withTimeInterval: 0.025, repeats: true) { [weak self] _ in
                guard let self, !NSEvent.modifierFlags.contains(modifier) else { return }
                self.finish(self.deck.selected)
            }
        }
    }

    private var displayFrame = NSRect.zero

    private func installPalette() {
        let layout = StripLayout(count: deck.results.count, screenWidth: displayFrame.width, searching: !deck.held, iconSize: iconSize)
        deck.layout = layout
        let host = NSHostingView(rootView: Palette(deck: deck, layout: layout))
        host.sizingOptions = []
        let frame = NSRect(x: floor(displayFrame.midX - layout.size.width / 2),
                           y: floor(displayFrame.midY - layout.size.height / 2),
                           width: layout.size.width, height: layout.size.height)
        panel.setFrame(frame, display: false)
        panel.contentView = host
        panel.invalidateShadow()
    }

    func stopHolding() {
        release?.invalidate()
        release = nil
        deck.held = false
        installPalette()
    }
    func dismiss() {
        pendingSelection = nil
        release?.invalidate()
        release = nil
        panel.orderOut(nil)
        panel.contentView = nil
        deck.entries = []
        deck.query = ""
    }
    func windowDidResignKey(_ notification: Notification) {
        if panel.isVisible { dismiss() }
    }
    func finish(_ entry: Entry?) {
        let filters = deck.filters
        let query = deck.query
        let entries = deck.entries
        let trusted = deck.trusted && ZenPermissions.live.isTrusted
        dismiss()
        lastScan = .distantPast
        guard let entry else { return }
        // Never redirect to another process, even if it shares a bundle ID.
        let siblings = entries.filter { candidate in
            guard filters.groupApps, candidate.pid == entry.pid,
                  let a = entry.window, let b = candidate.window else { return false }
            return !CFEqual(a, b)
        }
        let visible = trusted && filters.visibleSpacesOnly ? VisibleWindows() : nil
        let target = filters.focusTarget(entry, siblings: siblings, query: query, trusted: trusted) {
            $0.checkedForFocus(filters: filters, query: query, visible: visible)
        }
        target?.focus()
    }
}

if Bundle.main.bundleIdentifier == BundleMigration.current, !CommandLine.arguments.contains("--smoke") {
    // Do not start two sets of hotkeys or two writers during a manual upgrade.
    if NSRunningApplication.runningApplications(withBundleIdentifier: BundleMigration.previous)
        .contains(where: { !$0.isTerminated }) {
        NSLog("Quit the earlier version of AltTabZen before opening this version.")
        exit(1)
    }
    BundleMigration.run()
}
let app = NSApplication.shared
let controller = Controller()
app.setActivationPolicy(.accessory)
app.delegate = controller
app.run()
