import AppKit
import Combine

struct PanelState: Equatable {
    var external = ""
    var mode = ""
    var blocked: String? = "正在读取屏幕状态…"
    var canAdjust = false
    var off = false
    var busy = false
    var lidOpen = true
    var auto = false
    var shortcut = false
    var warning: String?
    var heading: String { !lidOpen ? "已合盖" : off ? "内屏已关闭" : "内屏已开启" }
}

final class Controller: ObservableObject {
    @Published private(set) var state = PanelState()
    let brightness = Brightness()
    var onChange: ((PanelState) -> Void)?
    var closePopover: (() -> Void)?
    private var layout: Layout?
    private var policy = ConnectionPolicy()
    private var sleeping = false
    private var sessionActive = true
    private var watchdog: Timer?
    private var debounce: DispatchWorkItem?
    private var pending: DispatchWorkItem?
    private var auto = UserDefaults.standard.bool(forKey: "AutoOffOnConnect")
    private var retryAfter: TimeInterval = 0
    private var skipUntil: TimeInterval = 0
    private var clock: TimeInterval { ProcessInfo.processInfo.systemUptime }

    func start() {
        brightness.keys.action = { [weak self] key in
            guard let self else { return }
            switch key {
            case .restore: self.restoreManually()
            case .darker, .arrowDown: self.brightness.step(-5)
            case .brighter, .arrowUp: self.brightness.step(5)
            }
        }
        NotificationCenter.default.addObserver(
            self, selector: #selector(changed), name: NSApplication.didChangeScreenParametersNotification, object: nil)
        for name in [
            NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification, NSWorkspace.didWakeNotification,
            NSWorkspace.screensDidWakeNotification, NSWorkspace.sessionDidResignActiveNotification,
            NSWorkspace.sessionDidBecomeActiveNotification,
        ] {
            NSWorkspace.shared.notificationCenter.addObserver(
                self, selector: #selector(workspace(_:)), name: name, object: nil)
        }
        refresh()
    }

    @objc private func workspace(_ note: Notification) {
        switch note.name {
        case NSWorkspace.willSleepNotification, NSWorkspace.screensDidSleepNotification: sleeping = true
        case NSWorkspace.sessionDidResignActiveNotification: sessionActive = false
        case NSWorkspace.sessionDidBecomeActiveNotification: sessionActive = true
        default: sleeping = false
        }
        if sleeping || !sessionActive {
            brightness.connect(nil, externalOnly: false)
        } else {
            skipUntil = clock + 2.5
            changed()
        }
    }

    @objc private func changed() {
        debounce?.cancel()
        let item = DispatchWorkItem { [weak self] in self?.refresh() }
        debounce = item
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.28, execute: item)
    }

    private func watch(_ needed: Bool) {
        guard needed != (watchdog != nil) else { return }
        watchdog?.invalidate()
        watchdog = nil
        if needed {
            let timer = Timer(timeInterval: 1.5, repeats: true) { [weak self] _ in self?.refresh() }
            timer.tolerance = 0.2
            RunLoop.main.add(timer, forMode: .common)
            watchdog = timer
        }
    }

    private func update(_ desktop: Desktop) {
        var value = PanelState()
        value.lidOpen = desktop.lidOpen
        value.off = desktop.lidOpen && !desktop.panelActive && (layout != nil || desktop.internalID != nil)
        value.auto = auto
        value.blocked = value.off ? nil : desktop.offBlocker
        value.warning = state.warning
        brightness.keys.restore(value.off || layout != nil)
        value.shortcut = brightness.keys.rescue
        let target = desktop.ready.first
        value.canAdjust = target != nil
        brightness.connect(target, externalOnly: !desktop.panelActive)
        if let id = target ?? desktop.wired.first {
            let screen = NSScreen.screens.first {
                ($0.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value == id
            }
            value.external = screen?.localizedName ?? "外接显示器"
            if let mode = CGDisplayCopyDisplayMode(id) {
                value.mode = "\(mode.width) × \(mode.height)"
                if mode.refreshRate > 0 { value.mode += "  ·  \(Int(mode.refreshRate.rounded())) Hz" }
            }
        }
        if state != value {
            state = value
            onChange?(value)
        }
        watch(auto || layout != nil)
    }

    func refresh() {
        guard !sleeping, sessionActive, !state.busy else { return }
        do {
            let screen = try Desktop.read(saved: layout?.internalID)
            if layout != nil && screen.panelActive && screen.lidOpen {
                layout = nil
                if auto { policy.enableAuto() }
            }
            update(screen)
            if clock < skipUntil && !screen.wired.isEmpty { return }
            switch policy.evaluate(screen, managed: layout != nil, auto: auto, now: clock) {
            case .turnOff: turnOff()
            case .restore: if clock >= retryAfter { restore() }
            case .nothing: break
            }
        } catch {
            state.blocked = error.localizedDescription
            brightness.connect(nil, externalOnly: false)
            watch(true)
        }
    }

    func changeAuto(_ enabled: Bool) {
        auto = enabled
        UserDefaults.standard.set(enabled, forKey: "AutoOffOnConnect")
        if enabled { policy.enableAuto() }
        state.warning = nil
        refresh()
    }

    func toggle() {
        guard !state.busy else { return }
        if state.off { restoreManually() } else { turnOff() }
    }

    private func begin() {
        pending?.cancel()
        state.warning = nil
        state.busy = true
        closePopover?()
    }

    private func check(after delay: Double, _ callback: @escaping (Controller, Desktop?) -> Void) {
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            callback(self, try? Desktop.read(saved: self.layout?.internalID))
        }
        pending = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func turnOff() {
        guard !state.busy, !sleeping, sessionActive else { return }
        policy.manual()
        begin()
        brightness.keys.restore(true)
        do {
            layout = try Switcher.disable()
            check(after: 0.85) { controller, now in
                if let now, !now.panelActive, !now.panelOnline, !now.ready.isEmpty {
                    controller.finish()
                } else {
                    controller.restore(reason: "未能确认外屏正常工作，已请求恢复内屏。")
                }
            }
        } catch {
            brightness.keys.restore(false)
            finish(error.localizedDescription)
        }
    }

    private func restoreManually() {
        guard layout != nil || state.off else { return }
        policy.manual()
        restore()
    }

    private func restore(attempt: Int = 0, reason: String? = nil) {
        if attempt == 0 { begin() }
        var problem: String?
        do { try Switcher.restore(layout) } catch { problem = error.localizedDescription }
        check(after: 0.65) { controller, after in
            if let after, after.panelActive && after.panelOnline {
                controller.layout = nil
                controller.finish(reason)
            } else if attempt < 2 && after?.lidOpen != false {
                controller.restore(attempt: attempt + 1, reason: reason)
            } else {
                controller.retryAfter = controller.clock + 6
                controller.finish(problem ?? "内屏未恢复，请拔掉外屏或合盖后重新打开。")
            }
        }
    }

    private func finish(_ message: String? = nil) {
        state.warning = message
        state.busy = false
        refresh()
    }

    func stop() {
        pending?.cancel()
        debounce?.cancel()
        watchdog?.invalidate()
        brightness.connect(nil, externalOnly: false)
        brightness.keys.restore(false)
        if let layout { try? Switcher.restore(layout) }
        NotificationCenter.default.removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
    }
}
