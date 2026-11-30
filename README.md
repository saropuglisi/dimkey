# DimKey

Dim your MacBook keyboard backlight below the macOS minimum.

DimKey is a free, open-source macOS utility for working in low light. It adds ten ultra-dim presets below the lowest standard setting, alongside a brightness slider, fine adjustments, and an option to launch at login.

## Compatibility

DimKey is experimental. It targets **Apple Silicon MacBooks with a built-in backlit keyboard** and requires **macOS 14 Sonoma or later**. Availability depends on the Mac model and macOS version. Ultra-dim relies on keyboard PWM feedback, which DimKey may be unable to read on some systems.

DimKey uses Apple's private CoreBrightness framework and the `kbd-backlight` IOKit service. A macOS update can change how either one behaves.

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

- Open DimKey from the Dock or choose **Dim** in the menu bar. Use the slider or **−/+** controls to adjust brightness. Choose **Off** to turn the backlight off.
- Choose **0.1–1.0** under **Ultra-Dim Range**. Allow a few seconds for the backlight to settle. These percentages identify presets. They are estimates of brightness, and the visible effect varies by keyboard.
- Select **Auto Brightness** to return keyboard brightness control to macOS. A manual adjustment turns macOS keyboard auto brightness off. This system setting persists until you enable it again.

Ultra-dim holds a point in the keyboard's hardware fade using PWM feedback. The keyboard can pulse briefly or fluctuate at the lowest settings. If the pulsing bothers you, switch to a standard level or turn the backlight off.

### Troubleshooting

- **MacBook lid is closed.** Open the lid to use the built-in keyboard backlight.
- **Swift reports a duplicate `SwiftBridging` module.** Reinstall the Command Line Tools or select a clean Xcode toolchain.
- **Ultra-dim is unavailable.** Try the standard levels. If those also fail on your Apple Silicon MacBook, report your model and macOS version.
- **Brightness changes after sleep.** DimKey stops ultra-dim when the Mac sleeps and reads the current brightness when it wakes. Select a preset again to resume ultra-dim.
- **The menu bar item is hidden.** Look for the keyboard icon and **Dim**, or click DimKey in the Dock to reopen its window.
- **Launch at Login needs approval.** Open **System Settings → General → Login Items** and check DimKey's entry. To uninstall, disable **Launch at Login**, quit DimKey, and move the app to the Trash.

## Contribute

[Open a compatibility report](https://github.com/saropuglisi/dimkey/issues/new?template=backlight.yml) with your Mac model, macOS version, DimKey version, and the selected brightness level. Include the expected and observed behavior. For build verification and hardware checks, see the [release guide](RELEASING.md).

## Privacy and license

DimKey runs on-device. It has no analytics, network requests, or third-party dependencies.

Released under the [MIT License](LICENSE).
