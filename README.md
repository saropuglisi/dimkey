# MacKeyboardBrightness

An open-source macOS utility that dims a MacBook keyboard backlight below
Apple's normal minimum.

macOS clamps static brightness values below its minimum. This app instead
tracks the keyboard controller's live PWM state and holds one of ten hidden
intermediate steps during the hardware fade between off and the standard
minimum.

## Features

- Ten sub-minimum levels from 0.1% to 1.0%
- Normal brightness control from 1.1% to 100%
- Fine 0.1% adjustments
- Automatic restoration of the selected logical level
- Menu bar control plus a normal app window
- No kernel extension, privileged helper, or administrator access

## Requirements

- Apple Silicon MacBook with a built-in backlit keyboard
- macOS 14 or newer
- Xcode Command Line Tools

The implementation uses Apple's private `CoreBrightness` framework and the
`kbd-backlight` IOKit service. Compatibility with future macOS versions is not
guaranteed.

## Build

```sh
git clone https://github.com/YOUR-USERNAME/MacKeyboardBrightness.git
cd MacKeyboardBrightness
chmod +x build.sh
./build.sh
open build/KbBrightnessBar.app
```

No third-party dependencies are required.

## How sub-minimum mode works

The built-in keyboard PWM period is exposed through IOKit. For levels 0.1%
through 1.0%, the app:

1. disables automatic keyboard brightness and idle dimming;
2. starts a controlled fade from off toward the macOS minimum;
3. observes the live PWM high period;
4. reverses the fade at the requested hidden PWM step;
5. maintains that step with a low-frequency adaptive hold cycle.

Small pulses or fluctuations can occur while the controller converges. This is
a property of the technique rather than a display animation.

## Safety and limitations

- Sub-minimum mode intentionally produces PWM modulation. Stop using it if the
  pulsing causes discomfort or visual sensitivity.
- Automatic keyboard brightness is disabled when a manual level is selected.
- Sleep, wake, power changes, or macOS brightness keys may override the state.
- The software is experimental and provided without warranty.

To return control to macOS, enable **macOS Auto Brightness** or quit the app and
adjust keyboard brightness using the system controls.

## Contributing

Reports from different Apple Silicon models are especially useful. Please
include the Mac model, macOS version, requested level, and observed behavior.
Do not include serial numbers or other personal device identifiers.

Pull requests should keep the project dependency-free and avoid privileged
components.

## License

[MIT](LICENSE)
