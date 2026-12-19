import AppKit

// Opt-in check of a running installation. Only minimize a window owned by
// the disposable target after checking the actual selection in the switcher.
@main enum WindowChoice {
    typealias AX = AXUIElement
    static func read(_ element: AX, _ key:String) -> AnyObject? {
        var raw: CFTypeRef?
        AXUIElementCopyAttributeValue(element,key as CFString,&raw)
        return raw
    }
    static func children(_ e:AX, _ key:String) -> [AX] { read(e,key) as? [AX] ?? [] }
    static func pause(_ seconds:Double) { RunLoop.current.run(until:Date(timeIntervalSinceNow:seconds)) }

    static func main() {
        if let argument = CommandLine.arguments.dropFirst().first {
            guard let count = Int(argument), (0...2).contains(count) else { exit(2) }
            fixture(count, interactive: CommandLine.arguments.contains("--interactive"))
            return
        }
        let id = "com.thezensuite.SwitchZen"
        let matches = NSRunningApplication.runningApplications(withBundleIdentifier: id)
        guard matches.count == 1, let app = matches.first,
              app.executableURL?.lastPathComponent == "SwitchZen" else {
            print("Run exactly one SwitchZen build before this check.")
            exit(2)
        }
        guard AXIsProcessTrusted(),
              let defaults = UserDefaults(suiteName:id),
              ["useCommandTab","hideMinimized","groupApps"].allSatisfy({ defaults.object(forKey:$0) as? Bool ?? true })
        else { print("Check Accessibility, grouping, Command-Tab and the minimized-window filter."); exit(2) }
        do { exit(try run(app)) } catch { print(error); exit(2) }
    }

    static func fixture(_ count:Int, interactive:Bool) {
        let app = NSApplication.shared
        app.setActivationPolicy(.regular)
        let area = NSScreen.main?.visibleFrame ?? NSRect(x:0, y:0, width:1000, height:700)
        let windows = (0..<count).map { offset in
            let index = offset + 1
            let x = area.midX + (count == 1 ? 12 : -340)
            let y = area.midY + (count == 1 ? -50 : 18 - CGFloat(offset) * 145)
            let frame = NSRect(x:x, y:y, width:310, height:100)
            let w = NSWindow(contentRect:frame, styleMask:[.titled,.resizable,.miniaturizable,.closable],
                             backing:.buffered, defer:false)
            w.title = "Window check \(index)"
            w.isReleasedWhenClosed = false
            if interactive && count == 1 {
                let button = NSButton(title:"Finish Fixtures", target:app, action:#selector(NSApplication.terminate(_:)))
                button.frame = NSRect(x:75, y:32, width:160, height:34)
                w.contentView?.addSubview(button)
            }
            w.makeKeyAndOrderFront(nil)
            return w
        }
        if count > 0 { app.activate(ignoringOtherApps:true) }
        DispatchQueue.main.asyncAfter(deadline:.now() + (interactive ? 600 : 20)) { app.terminate(nil) }
        withExtendedLifetime(windows) { app.run() }
    }

    static func launch(_ name:String, count:Int) throws -> Process {
        let p = Process()
        p.executableURL = URL(fileURLWithPath:"\(name).app/Contents/MacOS/\(name)")
        p.arguments = [String(count)]
        try p.run()
        return p
    }

    static func selectedTarget(_ app:NSRunningApplication) -> Bool {
        func matches(_ e:AX) -> Bool {
            if read(e,"AXRole") as? String == "AXButton" {
                return read(e,"AXSelected") as? Bool == true &&
                    ["AXDescription","AXTitle","AXValue"].contains { read(e,$0) as? String == "ZenTarget" }
            }
            return children(e,"AXChildren").contains(where:matches)
        }
        return children(AXUIElementCreateApplication(app.processIdentifier),"AXWindows").contains(where:matches)
    }

    static func command(_ down:Bool) {
        let event = CGEvent(keyboardEventSource:nil, virtualKey:55, keyDown:down)
        event?.type = .flagsChanged
        event?.flags = down ? .maskCommand : []
        event?.post(tap:.cghidEventTap)
        pause(0.04)
    }

    static func until(_ seconds: Double, _ ready: () -> Bool) -> Bool {
        let end = ProcessInfo.processInfo.systemUptime + seconds
        while !ready() {
            if ProcessInfo.processInfo.systemUptime >= end { return false }
            pause(0.035)
        }
        return true
    }

    static func desktopIdle() -> Bool {
        let events: [CGEventType] = [.keyDown, .leftMouseDown, .rightMouseDown, .scrollWheel, .mouseMoved]
        return NSEvent.modifierFlags.intersection([.shift, .command, .control, .option]).isEmpty
            && !CGEventSource.buttonState(.combinedSessionState, button: .left)
            && events.allSatisfy {
                CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0) > 1.5
            }
    }

    static func run(_ app:NSRunningApplication) throws -> Int32 {
        let fixtureID = "com.thezensuite.SwitchZen.test."
        guard ["ZenTarget", "ZenStart", "ZenEmpty"].allSatisfy({
            NSRunningApplication.runningApplications(withBundleIdentifier: fixtureID + $0).isEmpty
        }) else { print("Finish the interactive fixtures before running the automated check."); return 2 }
        guard until(12, desktopIdle) else { print("The desktop is in use."); return 2 }
        let original = NSWorkspace.shared.frontmostApplication
        let first = try launch("ZenTarget", count:2)
        defer { if first.isRunning { first.terminate() } }
        let second = try launch("ZenStart", count:1)
        defer {
            if let pid = NSWorkspace.shared.frontmostApplication?.processIdentifier,
               [first.processIdentifier,second.processIdentifier].contains(pid) { original?.activate(options:[]) }
            if second.isRunning { second.terminate() }
        }
        let root = AXUIElementCreateApplication(first.processIdentifier)
        let otherRoot = AXUIElementCreateApplication(second.processIdentifier)
        guard until(7, {
            children(root,"AXWindows").count == 2 && children(otherRoot,"AXWindows").count == 1
        }), let target = NSRunningApplication(processIdentifier:first.processIdentifier),
           let start = NSRunningApplication(processIdentifier:second.processIdentifier) else {
            print("The two fixture apps did not finish opening their windows.")
            return 2
        }
        // Give the inventory a full scan interval to observe both new apps.
        pause(1.8)
        guard desktopIdle(), target.isActive || target.activate(options:[]),
              until(1, { target.isActive }) else {
            print("Interrupted before ZenTarget was ready.")
            return 2
        }
        pause(0.65)
        let windows = children(root,"AXWindows")
        guard desktopIdle(), target.isActive, windows.count == 2,
              let picked = windows.first(where:{read($0,"AXMain") as? Bool == true}),
              let other = windows.first(where:{!CFEqual($0,picked)}),
              start.activate(options:[]), until(1, { start.isActive }) else {
            print("Interrupted before ZenStart took focus.")
            return 2
        }
        pause(0.3)
        guard start.isActive, desktopIdle(),
              children(AXUIElementCreateApplication(app.processIdentifier),"AXWindows").isEmpty else {
            print("The desktop or the switcher is in use. No keys sent.")
            return 2
        }
        var holding = true
        command(true)
        defer {
            if holding {
                for down in [true,false] {
                    CGEvent(keyboardEventSource:nil,virtualKey:53,keyDown:down)?.postToPid(app.processIdentifier)
                }
                pause(0.08)
                command(false)
            }
        }
        for down in [true,false] {
            let event = CGEvent(keyboardEventSource:nil,virtualKey:48,keyDown:down)
            event?.flags = .maskCommand
            event?.post(tap:.cghidEventTap)
        }
        // Observe selection readiness instead of relying on a fixed animation delay.
        for _ in 0..<30 {
            pause(0.025)
            if !start.isActive || !NSEvent.modifierFlags.contains(.command) || selectedTarget(app) { break }
        }
        guard start.isActive, selectedTarget(app), NSEvent.modifierFlags.contains(.command) else {
            print("Interrupted before the test app was selected.",
                  "front:",start.isActive,"panel:",!children(AXUIElementCreateApplication(app.processIdentifier),"AXWindows").isEmpty,
                  "command:",NSEvent.modifierFlags.contains(.command))
            return 2
        }
        guard AXUIElementSetAttributeValue(picked,kAXMinimizedAttribute as CFString,kCFBooleanTrue) == .success
        else { print("Could not minimize the fixture window."); return 2 }
        pause(0.18)
        guard read(picked,"AXMinimized") as? Bool == true, selectedTarget(app),
              NSEvent.modifierFlags.contains(.command) else {
            print("Interrupted while switching.")
            return 2
        }
        command(false)
        holding = false
        _ = until(2, { target.isActive && read(other,"AXMain") as? Bool == true })
        let minimized = read(picked,"AXMinimized") as? Bool == true
        let focused = target.isActive && read(other,"AXMain") as? Bool == true
        print("Kept minimized:",minimized,"focused sibling:",focused)
        return minimized && focused ? 0 : 1
    }
}
