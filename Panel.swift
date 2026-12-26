import SwiftUI

struct ControlPanel: View {
    @ObservedObject var controller: Controller
    private var s: PanelState { controller.state }

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 11) {
                Image(systemName: s.external.isEmpty ? "macbook" : "display")
                    .font(.system(size: 20, weight: .medium)).foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(
                        LinearGradient(colors: [.cyan, .blue], startPoint: .topLeading, endPoint: .bottomTrailing),
                        in: RoundedRectangle(cornerRadius: 11))
                VStack(alignment: .leading, spacing: 3) {
                    Text(s.external.isEmpty ? "MacBook" : s.external).font(.system(size: 16, weight: .semibold)).lineLimit(1)
                    Text(s.mode.isEmpty ? s.heading : s.mode).font(.system(size: 12)).foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    NSApp.terminate(nil)
                } label: {
                    Image(systemName: "power").font(.system(size: 14, weight: .medium)).frame(width: 24, height: 24)
                }.buttonStyle(.plain).foregroundStyle(.secondary)
                    .help(s.off ? "退出并恢复内屏" : "退出外屏助手").accessibilityLabel("退出外屏助手")
            }
            if s.canAdjust {
                BrightnessControls(brightness: controller.brightness, only: s.off || !s.lidOpen)
                Divider()
            }
            HStack(spacing: 8) {
                Image(systemName: "macbook").foregroundStyle(.secondary)
                Text(s.busy ? "正在切换…" : s.heading).fontWeight(.medium)
                Spacer()
                Button(s.off ? "恢复内屏" : "只用外接屏") { controller.toggle() }
                    .disabled(s.busy || s.blocked != nil).buttonStyle(.borderedProminent)
            }
            if let note = s.warning ?? s.blocked {
                Text(note).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    .font(.system(size: 12)).frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack {
                Text("接入外屏时自动关闭内屏")
                Spacer()
                Toggle("自动关闭内屏", isOn: Binding(get: { s.auto }, set: controller.changeAuto))
                    .labelsHidden().toggleStyle(.switch).controlSize(.small).disabled(s.busy)
            }
            if s.off && s.shortcut {
                HStack {
                    Text("断开外屏时自动恢复")
                    Spacer()
                    Text("⌃ ⌥ ⌘ R  恢复")
                }
                .font(.system(size: 11)).foregroundStyle(.secondary)
            }
        }.padding(18).frame(width: 326).fixedSize(horizontal: false, vertical: true)
    }
}

struct BrightnessControls: View {
    @ObservedObject var brightness: Brightness
    let only: Bool
    var body: some View {
        VStack(spacing: 9) {
            HStack {
                Label("外屏亮度", systemImage: "sun.max.fill").labelStyle(.titleAndIcon)
                Spacer()
                if let level = brightness.level {
                    Text("\(level.percent)%").monospacedDigit().fontWeight(.semibold)
                } else if brightness.notice != nil {
                    Button("重试") { brightness.reload() }.controlSize(.small)
                } else {
                    Text("读取中…").foregroundStyle(.secondary)
                }
            }
            Slider(
                value: Binding(
                    get: { Double(brightness.level?.percent ?? 0) },
                    set: { brightness.adjust(Int($0.rounded())) }), in: 0...100
            )
            .accessibilityLabel("外屏硬件亮度").disabled(brightness.level == nil)
            if let notice = brightness.notice {
                Text(notice).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            if brightness.level != nil {
                HStack {
                    Toggle("外屏快捷键", isOn: $brightness.shortcuts).toggleStyle(.checkbox)
                    Spacer()
                    if brightness.shortcuts {
                        Text(brightness.arrows ? "⌃ ⌥ ↓  /  ↑" : "组合键被占用").foregroundStyle(.secondary)
                    }
                }.font(.system(size: 12))
                if brightness.shortcuts && only {
                    HStack {
                        Text(brightness.function ? "普通 F1 / F2" : "F1 / F2 被占用").foregroundStyle(.secondary)
                        Spacer()
                        if brightness.native {
                            Label("系统亮度键已启用", systemImage: "checkmark").foregroundStyle(.secondary)
                        } else {
                            Button("授权系统亮度键…", action: Keys.requestMediaKeys).buttonStyle(.link)
                                .help("使用键盘上的系统亮度键需要“辅助功能”权限。")
                        }
                    }.font(.system(size: 12))
                }
            }
        }
    }
}
