<p align="center"><img src="docs/icon.png" width="104" alt="OuterScreen"></p>
<h1 align="center">OuterScreen</h1>
<p align="center">Use an external monitor with your MacBook open and adjust its backlight from the menu bar.</p>
<p align="center"><strong><a href="https://github.com/liyu230405/OuterScreen/releases/download/v1.2.0/OuterScreen-1.2.0-arm64.dmg">Download DMG · Apple silicon</a></strong> · <a href="README.md">简体中文</a> · <a href="#build">Build</a> · <a href="#recovery">Recovery</a> · <a href="LICENSE">MIT</a></p>

<p align="center">
  <img src="docs/panel.png" width="310" alt="Light mode preview with example values">
  <img src="docs/panel-dark.png" width="310" alt="Dark mode preview with example values">
</p>

OuterScreen removes the built-in display from the active desktop while the lid stays open. Keep using the keyboard, trackpad and Touch ID without losing the pointer or windows on a dark panel. You can also adjust a wired monitor's hardware brightness over DDC/CI.

## Install

[Download OuterScreen 1.2.0](https://github.com/liyu230405/OuterScreen/releases/download/v1.2.0/OuterScreen-1.2.0-arm64.dmg) for Apple silicon MacBooks running macOS 14 or later. Drag 外屏助手 to Applications, eject the disk image, then launch it from Applications. Look for the sun in the menu bar. No Xcode required.

The app is ad hoc signed and has no Apple notarization. macOS may block the first launch. Check the [release checksum and first-launch instructions](https://github.com/liyu230405/OuterScreen/releases/tag/v1.2.0) before opening it.

## Build

Use an Apple silicon MacBook running macOS 14 or later and Xcode developer tools with Swift. The app has a Simplified Chinese interface. The build was verified on macOS 26.5.2 with Xcode 26.6. Earlier deployment targets remain untested.

```sh
git clone https://github.com/liyu230405/OuterScreen.git
cd OuterScreen
./build.command
open ./外屏助手.app
```

The build uses local ad hoc signing and has no third-party dependencies. It refuses to overwrite an existing app. To build into another directory, run `./build.command ./build`.

## Use

Start with the lid open and a working wired monitor in extended mode. Click the menu bar sun and choose **只用外接屏** to use only the external display. Switching can briefly interrupt video or rearrange windows.

| Action | Control |
| --- | --- |
| Restore the laptop display | **恢复内屏** or Control + Option + Command + R when registered |
| Change monitor brightness | Drag **外屏亮度** or scroll over the menu bar icon |
| Adjust brightness by five percentage points | Control + Option + ↓ / ↑ in either layout |
| Use standard F1 / F2 or system brightness keys | External-only mode, with **外屏快捷键** enabled |
| Automatically disable the internal screen on connection | **接入外屏时自动关闭内屏**, off by default |

Manual restoration pauses automatic switching until the next connection. Disconnecting the monitor or quitting normally also triggers an attempt to restore the internal display.

**Keyboard permissions.** Some keyboards send media events instead of ordinary F1 and F2. For media keys, choose **授权系统亮度键…** and allow the app in Accessibility settings. This permission is optional. The slider and arrow shortcuts work without it. The app filters system media events for brightness changes, does not collect typed text, makes no network requests and adds no login items.

## Recovery

If the monitor loses its picture, press **Control + Option + Command + R**. If necessary, disconnect the monitor, wait a few seconds, then close and reopen the lid. Sign out or restart if needed. Display layout changes are scoped to the app process. Hardware brightness persists on the monitor.

## Compatibility

- Only a verified, awake, wired external display in extended mode can trigger a switch. The app targets one monitor at a time.
- If the slider is unavailable, enable DDC/CI on the monitor and try a direct connection. Reopen the panel to read the current brightness. Some adapters and picture modes block DDC.
- The app uses undocumented display APIs that may change with macOS updates. It cannot enable the system brightness slider for DDC-only monitors.
- The experimental macOS 26 controls are optional. With full Xcode 26, run `BUILD_CONTROLS=1 ./build.command ./build-controls`. The extension builds, but availability in Control Center has not been verified.

## Tests

Run `./Tests/check.command` for 30 simulated checks and a read-only display query. The normal suite does not switch screens. The optional `./Tests/check.command --exercise` actually disables the built-in panel for about three seconds and attempts to restore it. Quit the app and verify both screens are working independently before running this test.

For compatibility reports, include your macOS version, chip family, monitor model and connection type in an [issue](https://github.com/liyu230405/OuterScreen/issues). Remove serial numbers and personal paths.

## References

The display transaction uses [Core Graphics configuration scope](https://developer.apple.com/documentation/coregraphics/cgconfigureoption). See [ClamOpen](https://github.com/yutianqi/ClamOpen) for background on the private display switch, [MonitorControl](https://github.com/MonitorControl/MonitorControl/blob/main/MonitorControl/Support/Arm64DDC.swift) for Apple silicon monitor communication, and [BetterDisplay's DDC guide](https://betterdisplay.pro/guide/technical-reference/ddc/) for monitor settings.

Released under the [MIT License](LICENSE).
