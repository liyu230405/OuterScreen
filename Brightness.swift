import AppKit
import Combine

/// Main queue owns the UI. One serial queue owns the monitor bus. A generation
/// invalidates stale reads when the target changes or the user moves the slider.
final class Brightness: ObservableObject {
    @Published private(set) var level: Level?
    @Published private(set) var notice: String?
    @Published private(set) var arrows = false
    @Published private(set) var native = false
    @Published private(set) var function = false
    @Published var shortcuts = UserDefaults.standard.object(forKey: "UseBrightnessKeys") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(shortcuts, forKey: "UseBrightnessKeys")
            updateKeys()
        }
    }
    let keys = Keys()
    private let bus = DispatchQueue(label: "local.OuterScreen.DDC", qos: .userInitiated)
    private var screen: ScreenID?
    private var externalOnly = false
    private var revision = 0
    private var port: DDC?
    private var flush: DispatchWorkItem?
    private var verify: DispatchWorkItem?

    func connect(_ id: ScreenID?, externalOnly: Bool) {
        if id != screen || self.externalOnly != externalOnly {
            self.externalOnly = externalOnly
            revision += 1
            flush?.cancel()
            flush = nil
            verify?.cancel()
            verify = nil
            screen = id
            level = nil
            notice = nil
            port = nil
            reload()
        }
        updateKeys()
    }

    private func updateKeys() {
        let available = shortcuts && level != nil
        keys.brightness(available && externalOnly, arrows: available)
        if arrows != keys.arrows { arrows = keys.arrows }
        if native != keys.native { native = keys.native }
        if function != keys.function { function = keys.function }
    }

    func reload(attempt: Int = 0) {
        updateKeys()
        guard let screen, flush == nil, verify == nil else { return }
        revision += 1
        let request = revision
        bus.async {
            let port = DDC(screen)
            let actual = port?.read()
            DispatchQueue.main.async {
                guard self.revision == request else { return }
                if actual == nil && attempt < 2 {
                    DispatchQueue.main.asyncAfter(deadline: .now() + (attempt == 0 ? 0.65 : 1.5)) {
                        if self.revision == request { self.reload(attempt: attempt + 1) }
                    }
                    return
                }
                self.port = port
                self.level = actual
                self.notice = actual == nil ? "请检查显示器的 DDC/CI 设置后重试。" : nil
                self.updateKeys()
            }
        }
    }

    func step(_ delta: Int) {
        guard let level else { return }
        adjust(level.percent + delta)
    }

    func adjust(_ percent: Int) {
        guard let level, let port else { return }
        let next = level.adjusting(to: percent)
        guard next != level else { return }
        self.level = next
        revision += 1
        notice = nil
        verify?.cancel()
        if flush == nil {
            // Coalesce a continuous drag into at most 20 monitor writes per second.
            let work = DispatchWorkItem { [weak self] in
                guard let self, let target = self.level else { return }
                self.flush = nil
                self.bus.async { _ = port.set(target) }
            }
            flush = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.05, execute: work)
        }
        let request = revision
        let check = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.bus.async {
                let actual = port.read()
                DispatchQueue.main.async {
                    guard self.revision == request else { return }
                    self.verify = nil
                    guard let actual else {
                        self.reload()
                        return
                    }
                    self.level = actual
                    self.notice = actual == next ? nil : "显示器未接受此亮度，已同步实际值。"
                    self.updateKeys()
                }
            }
        }
        verify = check
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.29, execute: check)
    }
}
