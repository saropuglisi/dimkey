# DimKey

Control your MacBook keyboard backlight from the menu bar.

DimKey is a free, open-source macOS utility for working in low light. It provides a brightness slider, quick levels, fine adjustments, and an option to launch at login.

## Compatibility

DimKey is experimental. It targets **Apple Silicon MacBooks with a built-in backlit keyboard** and requires **macOS 14 Sonoma or later**. Availability depends on the Mac model and macOS version.

DimKey uses Apple's private CoreBrightness framework. A macOS update can change how it behaves.

## Build and run

Install the Xcode Command Line Tools if needed with `xcode-select --install`. In a native Apple Silicon Terminal, run:

```sh
git clone https://github.com/saropuglisi/dimkey.git
cd dimkey
./build.sh
open build/DimKey.app
```

DimKey uses only the macOS SDK. To keep it available between builds, move the app to Applications before enabling **Launch at Login**.

## Use DimKey

- Choose **Dim** in the menu bar. Use the slider or **−/+** controls to adjust standard brightness. **DimKey Min (0.1%)** is one special, selectable level below the standard macOS minimum; it is deliberately the only such level because the intermediate values are not visually distinct. Choose **Off** to turn the backlight off.
- Select **Auto Brightness** to return keyboard brightness control to macOS. A manual adjustment turns macOS keyboard auto brightness off. This system setting persists until you enable it again.

### Troubleshooting

- **MacBook lid is closed.** Open the lid to use the built-in keyboard backlight.
- **Swift reports a duplicate `SwiftBridging` module.** Reinstall the Command Line Tools or select a clean Xcode toolchain.
- **DimKey Min is unavailable.** Use the standard levels. The 0.1% level requires keyboard PWM feedback that is not exposed on every MacBook.
- **Brightness changes after sleep.** DimKey reads the current brightness when the Mac wakes. Select a level again if needed.
- **The menu bar item is hidden.** Look for the keyboard icon and **Dim** in the menu bar. DimKey does not appear in the Dock or the Cmd-Tab switcher.
- **Launch at Login needs approval.** Open **System Settings → General → Login Items** and check DimKey's entry. To uninstall, disable **Launch at Login**, quit DimKey, and move the app to the Trash.

## Contribute

[Open a compatibility report](https://github.com/saropuglisi/dimkey/issues/new?template=backlight.yml) with your Mac model, macOS version, DimKey version, and the selected brightness level. Include the expected and observed behavior. For build verification and hardware checks, see the [release guide](RELEASING.md).

## Privacy and license

DimKey runs on-device. It has no analytics, network requests, or third-party dependencies.

Released under the [MIT License](LICENSE).
