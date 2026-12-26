<p align="center">
  <img src="docs/icon.png" width="104" alt="OuterScreen">
</p>
<h1 align="center">OuterScreen · 外屏助手</h1>
<p align="center">开盖只用外接屏，在菜单栏直接调显示器背光。</p>
<p align="center"><strong><a href="https://github.com/liyu230405/OuterScreen/releases/download/v1.2.0/OuterScreen-1.2.0-arm64.dmg">下载 DMG · Apple 芯片</a></strong> · <a href="README.en.md">English</a> · <a href="#构建和运行">构建和运行</a> · <a href="#遇到问题">遇到问题</a> · <a href="LICENSE">MIT</a></p>

<p align="center">
  <img src="docs/panel.png" width="310" alt="浅色模式下的亮度滑块和内屏开关">
  <img src="docs/panel-dark.png" width="310" alt="深色模式下的亮度滑块和内屏开关">
</p>
<p align="center"><sub>使用示例数据渲染的 SwiftUI 面板</sub></p>

OuterScreen 是一款为 Apple 芯片 MacBook 编写的菜单栏工具。开着上盖，照常使用键盘、触控板和 Touch ID，桌面只保留有线外接屏。内屏停用后，鼠标和窗口也不会移入内屏。

- **切换屏幕**。手动切换，或在外屏稳定连接后自动停用内屏。自动模式默认关闭。
- **调节背光**。通过 DDC/CI 读写显示器的硬件亮度。可以拖动滑块、在菜单栏太阳图标上滚动，或使用快捷键。
- **恢复内屏**。手动恢复会暂停本次连接的自动切换。拔下外屏或正常退出时，应用会尝试恢复内屏。

## 直接安装

[下载 OuterScreen 1.2.0 安装包](https://github.com/liyu230405/OuterScreen/releases/download/v1.2.0/OuterScreen-1.2.0-arm64.dmg)，打开 DMG，将「外屏助手」拖入「应用程序」。推出磁盘映像后，从「应用程序」打开它，在菜单栏找太阳图标。适用于 Apple 芯片 MacBook，需 macOS 14 或更新系统，无需 Xcode。

应用使用本地临时签名，未经 Apple 公证，首次启动可能被 macOS 拦截。请先查看 [Release 中的校验值与首次打开说明](https://github.com/liyu230405/OuterScreen/releases/tag/v1.2.0)。

## 构建和运行

需要 Apple 芯片 MacBook、macOS 14 或更新系统，以及带 Swift 编译器的 Xcode 开发工具。界面为简体中文。已在 macOS 26.5.2 和 Xcode 26.6 上构建验证，早期系统尚未实测。

```sh
git clone https://github.com/liyu230405/OuterScreen.git
cd OuterScreen
./build.command
open ./外屏助手.app
```

也可以下载 [源码 ZIP](https://github.com/liyu230405/OuterScreen/archive/refs/heads/main.zip)，解压后在目录中执行最后两行。构建脚本使用本地临时签名，无第三方包依赖。目标位置已有同名应用时，脚本会停止。可以用 `./build.command ./build` 指定另一个输出目录。

首次使用时，打开上盖，将一台有线显示器设为扩展显示，确认它能正常显示。点菜单栏太阳图标，选「只用外接屏」。切换时屏幕可能闪烁，窗口位置可能变化。先熟悉下方的恢复快捷键，再考虑开启自动切换。

## 快捷键

| 操作 | 按键 | 使用条件 |
| --- | --- | --- |
| 调暗或调亮外屏，每次 5 个百分点 | ⌃ Control + ⌥ Option + ↓ / ↑ | 双屏或仅外屏，启用「外屏快捷键」 |
| 调暗或调亮外屏 | 普通 F1 / F2 | 仅用外屏，键盘发送标准功能键 |
| 调暗或调亮外屏 | 系统亮度键 ☀︎ | 仅用外屏，需可选的「辅助功能」授权 |
| 恢复内屏 | ⌃ Control + ⌥ Option + ⌘ Command + R | 应用运行中，内屏已停用，快捷键注册成功 |

有的键盘在 F1/F2 位置发送系统亮度信号。若普通 F 键无效，可用方向键组合，或点「授权系统亮度键…」后在系统设置中允许当前应用。面板会显示授权及快捷键占用状态。滑块和方向键组合不需要辅助功能权限。

## 遇到问题

**外屏突然没有画面**<br>
先按 ⌃⌥⌘R。若未恢复，拔下外屏，等待数秒，再合上并重新打开上盖。必要时重新登录或重启。程序使用进程级显示配置，不写入永久桌面排列。

**亮度不可用**<br>
在显示器菜单中打开 DDC/CI，尝试绕过扩展坞直连，然后重新打开面板。某些转接器和显示模式不支持背光读写。应用只控制面板所示的一台外屏。外屏会保留最后一次写入的亮度。

**控制中心亮度条是灰色的**<br>
系统原生亮度条无法控制只支持 DDC/CI 的显示器。请使用菜单栏滑块。仓库包含可选的 macOS 26 控件，实验版本的扩展可以编译，但尚未验证能在控制中心加载。使用完整 Xcode 26 执行 `BUILD_CONTROLS=1 ./build.command ./build-controls` 可单独构建实验版本。

## 技术说明与隐私

- [显示切换](Display.swift)只在确认有活动的有线外屏、内屏已开启且未使用镜像时执行。[连接策略](Policy.swift)处理插拔和手动恢复。
- [硬件调光](DDC.swift)通过显示管线匹配外屏，只读写 VCP `0x10`。[调光队列](Brightness.swift)合并连续操作，结束后读回实际亮度。
- [快捷键](Keys.swift)使用 Carbon 注册组合键。可选的事件过滤器只订阅系统媒体事件，处理亮度加减。应用不采集文字输入，不联网，也不添加登录项。
- 部分显示接口未公开，系统更新可能影响兼容性。AirPlay、虚拟屏幕及无法确认的有线连接不能用作关闭内屏的依据。

## 测试与贡献

```sh
./Tests/check.command
```

默认执行 30 项模拟检查并只读查询屏幕状态，不切换屏幕。实机切换测试需单独运行 `./Tests/check.command --exercise`。请先退出应用并确认双屏独立显示。该测试会停用内屏约三秒，然后尝试恢复。

欢迎提交 [Issue](https://github.com/liyu230405/OuterScreen/issues) 或 Pull Request。报告兼容性问题时，请说明 macOS 版本、芯片系列、显示器型号和连接方式，去除序列号与个人路径。

[MIT 许可证](LICENSE) · [技术参考](README.en.md#references)
