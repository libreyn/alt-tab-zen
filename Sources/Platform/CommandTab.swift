import AppKit
import Carbon.HIToolbox

// Do not modify system shortcuts. A session tap exists only while the user opts in.
// Only the Tab key code and modifier flags are inspected. Pass other events through.
final class CommandTab {
    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var captured = false
    var cycle: (Bool) -> Void = { _ in }
    var active: Bool { tap.map { CGEvent.tapIsEnabled(tap: $0) } ?? false }

    func update(enabled: Bool) {
        guard enabled else {
            if let source { CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes) }
            if let tap { CFMachPortInvalidate(tap) }
            tap = nil
            source = nil
            captured = false
            return
        }
        if let tap {
            if !active { CGEvent.tapEnable(tap: tap, enable: true) }
            return
        }
        let mask = (CGEventMask(1) << CGEventType.keyDown.rawValue)
            | (CGEventMask(1) << CGEventType.keyUp.rawValue)
        guard let port = CGEvent.tapCreate(tap: .cgSessionEventTap, place: .headInsertEventTap,
            options: .defaultTap, eventsOfInterest: mask, callback: { _, type, event, context in
                guard let context else { return Unmanaged.passUnretained(event) }
                let handler = Unmanaged<CommandTab>.fromOpaque(context).takeUnretainedValue()
                return handler.handle(type, event) ? nil : Unmanaged.passUnretained(event)
            }, userInfo: Unmanaged.passUnretained(self).toOpaque()) else { return }
        tap = port
        source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: port, enable: true)
    }

    private func handle(_ type: CGEventType, _ event: CGEvent) -> Bool {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            captured = false
            return false
        }
        guard event.getIntegerValueField(.keyboardEventKeycode) == Int64(kVK_Tab) else { return false }
        if type == .keyUp {
            defer { captured = false }
            return captured
        }
        let flags = event.flags
        guard flags.contains(.maskCommand), flags.intersection([.maskControl, .maskAlternate]).isEmpty
        else { return false }
        captured = true
        let backwards = flags.contains(.maskShift)
        DispatchQueue.main.async { [weak self] in self?.cycle(backwards) }
        return true
    }
}
