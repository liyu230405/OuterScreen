import AppKit
import CoreGraphics
import IOKit

typealias ScreenID = CGDirectDisplayID

struct ScreenError: LocalizedError {
    var message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

// Undocumented entry points are optional. Do not try a different operation if
// a macOS update makes them unavailable. No kernel extensions or system changes.
enum Symbols {
    typealias Enable = @convention(c) (CGDisplayConfigRef, ScreenID, Bool) -> CGError
    typealias List = @convention(c) (UInt32, UnsafeMutablePointer<ScreenID>, UnsafeMutablePointer<UInt32>) -> CGError
    typealias Info = @convention(c) (ScreenID) -> Unmanaged<CFDictionary>?
    private static let quartz = dlopen("/System/Library/Frameworks/CoreGraphics.framework/CoreGraphics", RTLD_LAZY)
    private static let core = dlopen("/System/Library/Frameworks/CoreDisplay.framework/CoreDisplay", RTLD_LAZY)
    static let enable: Enable? = quartz.flatMap { dlsym($0, "CGSConfigureDisplayEnabled") }.map {
        unsafeBitCast($0, to: Enable.self)
    }
    static let list: List? = quartz.flatMap { dlsym($0, "CGSGetDisplayList") }.map { unsafeBitCast($0, to: List.self) }
    static let info: Info? = core.flatMap { dlsym($0, "CoreDisplay_DisplayCreateInfoDictionary") }.map {
        unsafeBitCast($0, to: Info.self)
    }
}

func property(_ entry: io_object_t, _ key: String) -> AnyObject? {
    IORegistryEntryCreateCFProperty(entry, key as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue()
}

enum Hardware {
    static func openLid() -> Bool {
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("IOPMrootDomain"))
        guard service != 0 else { return false }
        defer { IOObjectRelease(service) }
        return (property(service, "AppleClamshellState") as? Bool) == false
    }

    // Require a hardware-backed external display path on this Apple silicon Mac.
    static func externalServices<T>(_ transform: (io_service_t) -> T?) -> [T] {
        var matched = [T]()
        var iter: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("DCPAVServiceProxy"), &iter) == KERN_SUCCESS
        else { return [] }
        defer { IOObjectRelease(iter) }
        while case let entry = IOIteratorNext(iter), entry != 0 {
            defer { IOObjectRelease(entry) }
            if property(entry, "Location") as? String == "External", let result = transform(entry) { matched.append(result) }
        }
        return matched
    }

    static func wired(_ id: ScreenID) -> Bool {
        guard CGDisplayIsBuiltin(id) == 0, CGDisplayVendorNumber(id) > 0,
            CGDisplayVendorNumber(id) != 0x756e_6b6e, CGDisplayModelNumber(id) != 0x7669_7274,
            let dict = Symbols.info?(id)?.takeRetainedValue() as? [String: Any]
        else { return false }
        return dict["kCGDisplayIsVirtualDevice"] as? Bool == false && dict["kCGDisplayIsAirPlay"] as? Bool == false
    }
}

struct Desktop {
    let lidOpen: Bool
    let internalID: ScreenID?
    let online: [ScreenID]
    let active: [ScreenID]
    let wired: [ScreenID]
    let ready: [ScreenID]
    let mirrored: Bool
    let apiAvailable: Bool

    var panelOnline: Bool { internalID.map(online.contains) ?? false }
    var panelActive: Bool { internalID.map(active.contains) ?? false }
    var offBlocker: String? {
        if !apiAvailable { return "系统显示接口不可用，已暂停切换。" }
        if !lidOpen { return "请先打开 MacBook 的上盖。" }
        if !panelOnline || !panelActive { return "内建屏幕当前未启用。" }
        if mirrored { return "请先在系统设置中将屏幕镜像改为扩展显示。" }
        if wired.isEmpty { return "请连接一台有线外接显示器。" }
        if ready.isEmpty { return "请先唤醒外接显示器。" }
        return nil
    }

    static func read(saved: ScreenID? = nil) throws -> Desktop {
        var ids = [ScreenID](repeating: 0, count: 64)
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(64, &ids, &count) == .success, count <= 64 else { throw ScreenError("无法读取在线屏幕，请稍后重试。") }
        let online = Array(ids.prefix(Int(count)))
        guard CGGetActiveDisplayList(64, &ids, &count) == .success, count <= 64 else { throw ScreenError("无法读取活动屏幕，请稍后重试。") }
        let active = Array(ids.prefix(Int(count)))
        var builtin = online.first { CGDisplayIsBuiltin($0) != 0 }
        if builtin == nil, let list = Symbols.list, list(64, &ids, &count) == .success, count <= 64 {
            builtin = ids.prefix(Int(count)).first { $0 != 0 && CGDisplayIsBuiltin($0) != 0 }
        }
        let external = Hardware.externalServices({ _ in true }).isEmpty ? [] : online.filter(Hardware.wired)
        let awake = external.filter {
            active.contains($0) && CGDisplayIsAsleep($0) == 0 && CGDisplayIsOnline($0) != 0
                && CGDisplayIsInMirrorSet($0) == 0
        }
        return Desktop(
            lidOpen: Hardware.openLid(), internalID: builtin ?? saved,
            online: online, active: active, wired: external, ready: awake,
            mirrored: online.contains { CGDisplayIsInMirrorSet($0) != 0 },
            apiAvailable: Symbols.enable != nil && Symbols.list != nil && Symbols.info != nil)
    }

    var description: String {
        let modes = online.map { id -> String in
            let rect = CGDisplayBounds(id)
            return
                "\(id)\(CGDisplayIsMain(id) == 1 ? "*" : "")=\(Int(rect.width))×\(Int(rect.height))@(\(Int(rect.minX)),\(Int(rect.minY)))"
        }.joined(separator: " ")
        return
            "内屏 ID \(internalID.map(String.init) ?? "未知")，开盖 \(lidOpen)，在线 \(online)，活动 \(active)，有线 \(wired)，可用 \(ready)，接口 \(apiAvailable)，\(modes)"
    }
}

struct Layout {
    let internalID: ScreenID
    let positions: [ScreenID: CGPoint]
    init(_ state: Desktop, _ id: ScreenID) {
        internalID = id
        positions = Dictionary(uniqueKeysWithValues: state.online.map { ($0, CGDisplayBounds($0).origin) })
    }
}

enum Switcher {
    static func disable() throws -> Layout {
        // Refresh just before the transaction, never trust the state of an open menu.
        let state = try Desktop.read()
        if let reason = state.offBlocker { throw ScreenError(reason) }
        guard let id = state.internalID, CGDisplayIsBuiltin(id) != 0 else { throw ScreenError("无法确认内建屏幕。") }
        let layout = Layout(state, id)
        try commit(id, enabled: false)
        return layout
    }

    static func restore(_ layout: Layout? = nil, fallbackID: ScreenID? = nil) throws {
        let state = try Desktop.read(saved: layout?.internalID ?? fallbackID)
        if state.panelOnline && state.panelActive { return }
        guard let id = state.internalID, id > 0, !state.wired.contains(id) else { throw ScreenError("未找到内建屏幕，请尝试合盖后重新打开。") }
        guard state.lidOpen else { throw ScreenError("请打开 MacBook 上盖后重试。") }
        // Keep the former main screen and arrangement only for the same set of displays.
        var positions: [ScreenID: CGPoint] = [:]
        if let layout, id == layout.internalID, !state.mirrored,
            Set(layout.positions.keys) == Set(state.online + [id])
        {
            positions = layout.positions
        }
        do { try commit(id, enabled: true, positions: positions) } catch {
            guard !positions.isEmpty else { throw error }
            try commit(id, enabled: true)
        }
    }

    private static func commit(_ id: ScreenID, enabled: Bool, positions: [ScreenID: CGPoint] = [:]) throws {
        guard let setter = Symbols.enable else { throw ScreenError("此系统不支持切换内建屏幕。") }
        var ref: CGDisplayConfigRef?
        let begin = CGBeginDisplayConfiguration(&ref)
        guard begin == .success, let ref else { throw ScreenError("无法开始切换（\(begin.rawValue)）。") }
        var completed = false
        defer { if !completed { CGCancelDisplayConfiguration(ref) } }
        let result = setter(ref, id, enabled)
        guard result == .success else { throw ScreenError("系统拒绝切换屏幕（\(result.rawValue)）。") }
        for (screen, point) in positions.sorted(by: { $0.value == .zero && $1.value != .zero }) {
            let err = CGConfigureDisplayOrigin(ref, screen, Int32(point.x), Int32(point.y))
            guard err == .success else { throw ScreenError("系统未能恢复原排列（\(err.rawValue)）。") }
        }
        completed = true
        // Lifetime limited to our process, never write permanent display preferences.
        let status = CGCompleteDisplayConfiguration(ref, CGConfigureOption(rawValue: 0))
        guard status == .success else { throw ScreenError("切换未完成（\(status.rawValue)），请退出全屏模式后重试。") }
    }
}
