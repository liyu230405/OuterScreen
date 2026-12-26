import AppKit
import Darwin

func pause(_ seconds: Double) {
    RunLoop.current.run(until: Date().addingTimeInterval(seconds))
}
func log(_ message: String) {
    print(message)
    fflush(stdout)
}
func verify() throws {
    let before = try Desktop.read()
    log("before: " + before.description)
    guard before.offBlocker == nil, let builtin = before.internalID else {
        throw ScreenError(before.offBlocker ?? "未找到内屏")
    }
    let beforeMain = CGMainDisplayID()
    let beforePositions = Dictionary(uniqueKeysWithValues: before.online.map { ($0, CGDisplayBounds($0)) })
    // Only arm the post-process recovery check after preflight accepted dual display mode.
    if let path = ProcessInfo.processInfo.environment["OUTERSCREEN_EXERCISE_MARKER"] {
        try Data().write(to: URL(fileURLWithPath: path), options: .withoutOverwriting)
    }
    let layout = try Switcher.disable()
    var pass = false
    for _ in 1...6 {
        pause(0.5)
        guard let current = try? Desktop.read(saved: builtin) else {
            pass = false
            break
        }
        log("test: " + current.description)
        if current.ready.isEmpty {
            pass = false
            break
        }
        pass =
            !current.panelActive && !current.panelOnline && current.ready.contains(CGMainDisplayID())
            && !current.active.contains(builtin)
    }
    var restored: Desktop?
    for _ in 0..<4 {
        do { try Switcher.restore(layout) } catch { log(error.localizedDescription) }
        pause(0.65)
        if let after = try? Desktop.read() {
            log("restore: " + after.description)
            if after.panelActive && after.panelOnline {
                restored = after
                break
            }
        }
    }
    guard let after = restored else { throw ScreenError("需检查内屏恢复") }
    guard Set(before.active) == Set(after.active), CGMainDisplayID() == beforeMain,
        beforePositions.allSatisfy({ CGDisplayBounds($0.key) == $0.value })
    else { throw ScreenError("显示器排列不同") }
    guard pass else { throw ScreenError("内屏未完全停用或外屏未接管") }
    log("PASS: 内屏停用，外屏成为主屏，双屏、主屏和位置均已恢复")
}
do {
    if CommandLine.arguments.contains("--exercise") {
        try verify()
    } else if CommandLine.arguments.contains("--safety") {
        let state = try Desktop.read()
        log("guard: " + state.description)
        if !state.panelActive && state.lidOpen {
            try Switcher.restore()
            pause(1)
            let checked = try Desktop.read()
            log(checked.description)
            if !checked.panelActive { throw ScreenError("恢复后内屏仍未启用") }
        }
    } else {
        print(try Desktop.read().description)
    }
} catch {
    log(error.localizedDescription)
    exit(1)
}
