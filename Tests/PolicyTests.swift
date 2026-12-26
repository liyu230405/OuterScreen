import Foundation

@main struct PolicyTests {
    static func make(
        awake: Bool = true, external: Bool = true, internalOn: Bool = true,
        open: Bool = true, mirror: Bool = false, supported: Bool = true, virtual: Bool = false
    ) -> Desktop {
        let monitors: [ScreenID] = (internalOn ? [1] : []) + (external ? [3] : [])
        return Desktop(
            lidOpen: open, internalID: 1, online: monitors, active: monitors,
            wired: external && !virtual ? [3] : [],
            ready: external && awake && !mirror && !virtual ? [3] : [],
            mirrored: mirror, apiAvailable: supported)
    }

    static func main() {
        var checks = 0
        func expect(_ ok: Bool, _ name: String) {
            precondition(ok, name)
            print("PASS " + name)
            checks += 1
        }
        let probe: [UInt8] = [0x6e, 0x88, 2, 0, 0x10, 0, 0, 100, 0, 25]
        func packet(_ bytes: [UInt8]) -> [UInt8] { bytes + [bytes.reduce(0x50, ^)] }
        let base = Level(value: 25, maximum: 100)
        expect(Level.decode(packet(probe)) == base, "解析模拟背光响应")
        expect(Level.decode(probe) == nil, "丢弃截断响应")
        expect(Level.decode(probe + [0]) == nil, "丢弃校验错误的响应")
        var wrong = probe
        wrong[4] = 0x12
        expect(Level.decode(packet(wrong)) == nil, "丢弃其他功能的响应")
        wrong = probe
        wrong[7] = 0
        expect(Level.decode(packet(wrong)) == nil, "拒绝零上限")
        wrong[7] = 20
        expect(Level.decode(packet(wrong)) == nil, "拒绝越界亮度")
        expect(base.adjusting(to: -1).value == 0 && base.adjusting(to: 108).value == 100, "亮度边界")
        let custom = Level(value: 0, maximum: 400).adjusting(to: 75)
        expect(custom.value == 300 && custom.percent == 75 && custom.packet == [0x84, 3, 0x10, 1, 44, 0x85], "16 位背光命令")
        expect(Keys.media(0x20a01)?.0 == .brighter && Keys.media(0x30a00)?.0 == .darker, "系统键与长按")
        expect(Keys.media(0x20b00)?.1 == false, "松开按键不重复调光")
        expect(Keys.media(0x00a00) == nil && Keys.media(0x10a00) == nil, "不拦截音量键")
        let full = make()
        let solo = make(internalOn: false)
        let absent = make(external: false)
        let unplug = make(external: false, internalOn: false)
        expect(full.offBlocker == nil, "正常双屏可以切换")
        expect(absent.offBlocker != nil, "没有外屏禁止关闭")
        expect(make(awake: false).offBlocker != nil, "外屏未唤醒禁止关闭")
        expect(make(virtual: true).offBlocker != nil, "仅虚拟显示器禁止关闭")
        expect(make(mirror: true).offBlocker != nil, "镜像禁止关闭")
        expect(make(open: false).offBlocker != nil, "合盖时不干预")
        expect(make(supported: false).offBlocker != nil, "接口缺失禁止切换")
        var p = ConnectionPolicy()
        expect(p.evaluate(full, managed: false, auto: false, now: 0) == .nothing, "默认不自动切换")
        expect(p.evaluate(full, managed: false, auto: true, now: 1) == .nothing, "等待连接稳定")
        expect(p.evaluate(full, managed: false, auto: true, now: 3) == .turnOff, "稳定接入后自动关闭")
        expect(p.evaluate(solo, managed: true, auto: true, now: 4) == .nothing, "不重复切换")
        expect(p.evaluate(unplug, managed: true, auto: false, now: 5) == .restore, "手动模式拔线也恢复")
        expect(
            p.evaluate(make(external: false, internalOn: false, open: false), managed: true, auto: true, now: 6) == .nothing,
            "合盖拔线交给系统")
        p.manual()
        expect(p.evaluate(full, managed: false, auto: true, now: 7) == .nothing, "手动恢复后保持双屏")
        expect(p.evaluate(full, managed: false, auto: true, now: 20) == .nothing, "连接未变时不抢回控制权")
        _ = p.evaluate(absent, managed: false, auto: true, now: 22)
        _ = p.evaluate(absent, managed: false, auto: true, now: 24)
        _ = p.evaluate(full, managed: false, auto: true, now: 25)
        expect(p.evaluate(full, managed: false, auto: true, now: 27) == .turnOff, "重新连接可触发自动模式")
        let dim = make(awake: false, internalOn: false)
        expect(p.evaluate(dim, managed: true, auto: false, now: 28) == .nothing, "短暂唤醒延迟")
        expect(p.evaluate(solo, managed: true, auto: false, now: 29) == .nothing, "正常唤醒保持外屏")
        _ = p.evaluate(dim, managed: true, auto: false, now: 31)
        expect(p.evaluate(dim, managed: true, auto: false, now: 34) == .restore, "外屏持续不可用时恢复内屏")
        print("通过 \(checks) 项不切屏测试")
    }
}
