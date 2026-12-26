import AppKit
import Combine
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    let controller = Controller()
    var item: NSStatusItem!
    let popover = NSPopover()
    var window: NSWindow?
    private var status: AnyCancellable?
    private var wheel: Any?
    private var remainder: CGFloat = 0
    var isOpen: Bool { popover.isShown || window?.isVisible == true }
    func applicationDidFinishLaunching(_ notification: Notification) {
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        item.button?.target = self
        item.button?.action = #selector(clicked)
        popover.behavior = .transient
        popover.animates = false
        popover.contentViewController = NSHostingController(rootView: ControlPanel(controller: controller))
        controller.onChange = { [weak self] state in self?.render(state) }
        controller.closePopover = { [weak self] in self?.hide() }
        render(controller.state)
        let light = controller.brightness
        status = light.$level.sink { [weak self] level in
            guard let self else { return }
            self.item.length = level == nil ? NSStatusItem.squareLength : NSStatusItem.variableLength
            self.item.button?.title = level.map { " \($0.percent)%" } ?? ""
            self.item.button?.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        }
        // Only receive scroll events already routed to this application's own menu item.
        wheel = NSEvent.addLocalMonitorForEvents(matching: .scrollWheel) { [weak self] event in
            guard let self, let button = self.item.button, event.window === button.window,
                button.bounds.contains(button.convert(event.locationInWindow, from: nil)), light.level != nil
            else { return event }
            if !event.momentumPhase.isEmpty { return nil }
            if event.phase == .began { self.remainder = 0 }
            let scale: CGFloat = event.hasPreciseScrollingDeltas ? 5 : 1
            self.remainder += event.scrollingDeltaY / scale
            let delta = Int(self.remainder)
            self.remainder -= CGFloat(delta)
            if delta != 0 { light.step(max(-5, min(5, delta))) }
            return nil
        }
        controller.start()
        if CommandLine.arguments.contains("--external-only"), !controller.state.off,
            controller.state.blocked == nil
        {
            controller.toggle()
        }
    }
    func render(_ state: PanelState) {
        let desc = "外屏助手 · " + state.heading + "。滚动调亮度，点按打开面板。"
        let name = state.external.isEmpty ? "macbook" : "sun.max.fill"
        let symbol =
            NSImage(systemSymbolName: name, accessibilityDescription: desc)
            ?? NSImage(systemSymbolName: "display", accessibilityDescription: desc)
        symbol?.isTemplate = true
        item.button?.image = symbol
        item.button?.toolTip = desc
        item.button?.setAccessibilityLabel(desc)
    }
    func hide() {
        popover.performClose(nil)
        window?.orderOut(nil)
    }
    func show(centered: Bool) {
        controller.refresh()
        controller.brightness.reload()
        NSApp.activate(ignoringOtherApps: true)
        if !centered, let button = item.button, button.window?.isVisible == true {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
            return
        }
        if window == nil {
            let host = NSHostingController(rootView: ControlPanel(controller: controller))
            let panel = NSWindow(contentViewController: host)
            panel.styleMask = [.titled, .closable]
            panel.title = "显示器控制"
            panel.isMovableByWindowBackground = true
            panel.isReleasedWhenClosed = false
            panel.level = .floating
            window = panel
        }
        window?.center()
        window?.makeKeyAndOrderFront(nil)
    }
    @objc func clicked() {
        if isOpen { hide() } else { show(centered: false) }
    }
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if popover.isShown { popover.performClose(nil) }
        show(centered: true)
        return true
    }
    func applicationWillTerminate(_ notification: Notification) {
        if let wheel { NSEvent.removeMonitor(wheel) }
        controller.stop()
    }
}
if CommandLine.arguments.contains("--status") {
    do {
        print(try Desktop.read().description)
        exit(0)
    } catch {
        print(error.localizedDescription)
        exit(1)
    }
}
let app = NSApplication.shared
let delegate = AppDelegate()
app.setActivationPolicy(.accessory)
app.delegate = delegate
app.run()
