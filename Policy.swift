import Foundation

/// Auto-switch only once per physical connection. Sleep, manual restoration
/// and display notifications caused by our own transaction are not new plugs.
struct ConnectionPolicy {
    enum Action: Equatable { case nothing, turnOff, restore }
    private var handled = false
    private var readySince: TimeInterval?
    private var lostSince: TimeInterval?
    private var unpluggedSince: TimeInterval?

    mutating func manual() {
        handled = true
        readySince = nil
        lostSince = nil
    }

    mutating func enableAuto() {
        handled = false
        readySince = nil
    }

    mutating func evaluate(_ screen: Desktop, managed: Bool, auto: Bool, now: TimeInterval) -> Action {
        if screen.wired.isEmpty {
            if unpluggedSince == nil { unpluggedSince = now }
            if now - (unpluggedSince ?? now) >= 1.2 {
                handled = false
                readySince = nil
            }
        } else {
            unpluggedSince = nil
        }
        if managed {
            readySince = nil
            if screen.lidOpen && !screen.panelActive && screen.ready.isEmpty {
                if screen.wired.isEmpty { return .restore }
                if lostSince == nil { lostSince = now }
                // Allow a short wake negotiation, but don't strand the user on a sleeping output.
                if now - (lostSince ?? now) >= 2.5 { return .restore }
            } else {
                lostSince = nil
            }
            return .nothing
        }
        lostSince = nil
        guard auto && !handled && screen.offBlocker == nil else {
            readySince = nil
            return .nothing
        }
        if readySince == nil { readySince = now }
        guard now - (readySince ?? now) >= 1.5 else { return .nothing }
        manual()
        return .turnOff
    }
}
