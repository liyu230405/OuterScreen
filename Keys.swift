import AppKit
import Carbon.HIToolbox

/// Standard F-keys and the rescue shortcut work without Accessibility access.
/// The optional native-key tap receives only system-defined events, never typing.
final class Keys {
    enum Action: UInt32 {
        case restore = 1
        case darker, brighter, arrowDown, arrowUp
    }
    private var refs: [Action: EventHotKeyRef] = [:]
    private var handler: EventHandlerRef?
    private var tap: CFMachPort?
    var action: (Action) -> Void = { _ in }
    var native: Bool { tap.map { CGEvent.tapIsEnabled(tap: $0) } ?? false }
    var function: Bool { refs[.darker] != nil && refs[.brighter] != nil }
    var arrows: Bool { refs[.arrowDown] != nil && refs[.arrowUp] != nil }
    var rescue: Bool { refs[.restore] != nil }

    init() {
        var spec = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        InstallEventHandler(
            GetApplicationEventTarget(),
            { _, event, context in
                guard let event, let context else { return OSStatus(eventNotHandledErr) }
                var key = EventHotKeyID()
                let code = GetEventParameter(
                    event, EventParamName(kEventParamDirectObject), EventParamType(typeEventHotKeyID),
                    nil, MemoryLayout<EventHotKeyID>.size, nil, &key)
                guard code == noErr, key.signature == 0x4F55_5452, let command = Action(rawValue: key.id) else {
                    return OSStatus(eventNotHandledErr)
                }
                let keys = Unmanaged<Keys>.fromOpaque(context).takeUnretainedValue()
                DispatchQueue.main.async { keys.action(command) }
                return noErr
            }, 1, &spec, Unmanaged.passUnretained(self).toOpaque(), &handler)
    }

    private func bind(_ id: Action, _ on: Bool, _ key: Int, _ flags: Int = 0) {
        if !on, let ref = refs.removeValue(forKey: id) { UnregisterEventHotKey(ref) }
        guard on, handler != nil, refs[id] == nil else { return }
        let code = EventHotKeyID(signature: 0x4F55_5452, id: id.rawValue)
        var ref: EventHotKeyRef?
        if RegisterEventHotKey(UInt32(key), UInt32(flags), code, GetApplicationEventTarget(), 0, &ref) == noErr {
            refs[id] = ref
        }
    }

    func restore(_ enabled: Bool) { bind(.restore, enabled, kVK_ANSI_R, controlKey | optionKey | cmdKey) }

    static func media(_ data: Int) -> (Action, Bool)? {
        let code = data >> 16 & 0xffff
        let state = data >> 8 & 255
        guard (code == 2 || code == 3) && (state == 10 || state == 11) else { return nil }
        return (code == 2 ? .brighter : .darker, state == 10)
    }

    // Do not leave half a pair registered if another app owns one of the shortcuts.
    private func pair(_ on: Bool, _ a: Action, _ b: Action, _ down: Int, _ up: Int, _ mods: Int = 0) {
        bind(a, on, down, mods)
        bind(b, on, up, mods)
        if on && (refs[a] == nil || refs[b] == nil) {
            bind(a, false, down)
            bind(b, false, up)
        }
    }

    func brightness(_ on: Bool, arrows: Bool = false) {
        pair(arrows, .arrowDown, .arrowUp, kVK_DownArrow, kVK_UpArrow, controlKey | optionKey)
        pair(on, .darker, .brighter, kVK_F1, kVK_F2)
        guard on && AXIsProcessTrusted() else {
            if let tap {
                CFMachPortInvalidate(tap)
                self.tap = nil
            }
            return
        }
        guard tap == nil else { return }
        tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap, place: .headInsertEventTap, options: .defaultTap,
            eventsOfInterest: CGEventMask(NSEvent.EventTypeMask.systemDefined.rawValue),
            callback: { _, type, event, ctx in
                let pass = Unmanaged.passUnretained(event)
                guard let ctx else { return pass }
                let keys = Unmanaged<Keys>.fromOpaque(ctx).takeUnretainedValue()
                if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                    if let tap = keys.tap { CGEvent.tapEnable(tap: tap, enable: true) }
                    return pass
                }
                guard type.rawValue == NSEvent.EventType.systemDefined.rawValue,
                    let n = NSEvent(cgEvent: event), n.subtype.rawValue == 8,
                    n.modifierFlags.isDisjoint(with: [.control, .command, .option]),
                    let (command, down) = Keys.media(n.data1)
                else { return pass }
                if down { DispatchQueue.main.async { keys.action(command) } }
                return nil
            }, userInfo: Unmanaged.passUnretained(self).toOpaque())
        if let tap, let source = CFMachPortCreateRunLoopSource(nil, tap, 0) {
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
            CGEvent.tapEnable(tap: tap, enable: true)
        }
    }

    static func requestMediaKeys() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        if !AXIsProcessTrustedWithOptions(options),
            let link = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
        {
            NSWorkspace.shared.open(link)
        }
    }
    deinit {
        restore(false)
        brightness(false)
        if let handler { RemoveEventHandler(handler) }
    }
}
