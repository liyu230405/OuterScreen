import AppIntents
import SwiftUI
import WidgetKit

// Include this file in both targets. The system opens the containing app to
// perform the intent. Only the app's existing serial queue communicates with DDC.
@available(macOS 26.0, *)
struct ExternalLightStep: AppIntent {
    static var title: LocalizedStringResource = "调节外屏亮度"
    static var supportedModes: IntentModes { .foreground(.immediate) }

    @Parameter(title: "调亮") var increase: Bool
    init() {}
    init(_ up: Bool) { increase = up }

    struct LightError: LocalizedError {
        var errorDescription: String? { "请打开外屏助手并检查外屏的 DDC/CI 连接。" }
    }

    @MainActor func perform() async throws -> some IntentResult {
        try await step()
        return .result()
    }

    @MainActor private func step() async throws {
        #if WIDGET_EXTENSION
            throw LightError()
        #else
            guard let light = (NSApp.delegate as? AppDelegate)?.controller.brightness else {
                throw LightError()
            }
            for _ in 0..<20 where light.level == nil && light.notice == nil {
                try await Task.sleep(for: .milliseconds(75))
            }
            guard light.level != nil else { throw LightError() }
            light.step(increase ? 5 : -5)
        #endif
    }
}

@available(macOS 26.0, *)
struct OpenLightPanel: AppIntent {
    static var title: LocalizedStringResource = "打开外屏亮度"
    static var supportedModes: IntentModes { .foreground(.immediate) }
    @MainActor func perform() async throws -> some IntentResult {
        #if !WIDGET_EXTENSION
            guard let host = NSApp.delegate as? AppDelegate else { throw ExternalLightStep.LightError() }
            host.show(centered: false)
        #endif
        return .result()
    }
}

#if WIDGET_EXTENSION
    struct LightPanel: ControlWidget {
        var body: some ControlWidgetConfiguration {
            StaticControlConfiguration(kind: "io.github.liyu230405.OuterScreen.panel") {
                ControlWidgetButton(action: OpenLightPanel()) {
                    Label("外屏亮度", systemImage: "sun.max.fill")
                }
            }.displayName("外屏亮度").description("打开外接显示器的亮度滑块")
        }
    }

    struct LightDown: ControlWidget {
        var body: some ControlWidgetConfiguration {
            StaticControlConfiguration(kind: "io.github.liyu230405.OuterScreen.dim") {
                ControlWidgetButton(action: ExternalLightStep(false)) {
                    Label("外屏调暗", systemImage: "sun.min")
                }
            }.displayName("外屏调暗").description("外屏亮度降低 5 个百分点")
        }
    }

    struct LightUp: ControlWidget {
        var body: some ControlWidgetConfiguration {
            StaticControlConfiguration(kind: "io.github.liyu230405.OuterScreen.brighten") {
                ControlWidgetButton(action: ExternalLightStep(true)) {
                    Label("外屏调亮", systemImage: "sun.max")
                }
            }.displayName("外屏调亮").description("外屏亮度提高 5 个百分点")
        }
    }

    @main struct ScreenControls: WidgetBundle {
        var body: some Widget {
            LightPanel()
            LightDown()
            LightUp()
        }
    }
#endif
