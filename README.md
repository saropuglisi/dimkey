<p align="center">
  <img src="Resources/AppIcon.png" width="144" alt="DimKey app icon">
</p>

<h1 align="center">DimKey</h1>

<p align="center">
  Dim your MacBook keyboard backlight below the macOS minimum.
</p>

<p align="center">
  <a href="https://github.com/saropuglisi/dimkey/releases">
    <img alt="GitHub release" src="https://img.shields.io/github/v/release/saropuglisi/dimkey?display_name=tag&sort=semver">
  </a>
  <img alt="macOS 14+" src="https://img.shields.io/badge/macOS-14%2B-111827?logo=apple">
  <img alt="Apple Silicon" src="https://img.shields.io/badge/Apple%20Silicon-required-2563eb">
  <img alt="Swift" src="https://img.shields.io/badge/Swift-5-f05138?logo=swift&logoColor=white">
  <a href="LICENSE">
    <img alt="MIT License" src="https://img.shields.io/badge/license-MIT-22c55e">
  </a>
</p>

DimKey is a free, open-source menu bar utility for controlling the built-in
MacBook keyboard backlight with much finer precision than macOS provides.
It exposes ten ultra-dim levels between **0.1% and 1.0%**, below Apple's normal
minimum.

## Why DimKey?

macOS jumps from its lowest keyboard brightness directly to off. That lowest
setting can still be distracting in a dark room.

DimKey holds intermediate hardware PWM states during the transition between
off and the standard macOS minimum. The result is a keyboard backlight that can
be almost imperceptible while remaining usable.

## Features

- Ten sub-minimum keyboard brightness levels from 0.1% to 1.0%
- Full control of the standard 1.1%–100% range
- Fine 0.1% adjustments
- Native SwiftUI interface and menu bar control
- Optional launch at login using the native macOS service
- Live PWM feedback with adaptive stabilization
- Light and dark mode support
- No kernel extension
- No administrator privileges
- No analytics, tracking, network requests, or third-party dependencies

## Requirements

| Requirement | Supported |
| --- | --- |
| Mac | Apple Silicon MacBook with a built-in backlit keyboard |
| macOS | macOS 14 Sonoma or newer |
| Architecture | arm64 |
| External keyboards | Not currently supported |
| Intel Macs | Not currently supported |

DimKey uses Apple's private `CoreBrightness` framework and the
`kbd-backlight` IOKit service. Future macOS updates may require adjustments.

## Install from source

Install the Xcode Command Line Tools if needed:

```sh
xcode-select --install
```

Then build DimKey:

```sh
git clone git@github.com:saropuglisi/dimkey.git
cd dimkey
./build.sh
open build/DimKey.app
```

No package manager or external dependency is required.

## Usage

1. Launch `DimKey.app`.
2. Click **Dim** in the menu bar.
3. Select one of the ten values under **Ultra-Dim Range**.
4. Allow a few seconds for the PWM controller to stabilize.

The keyboard may pulse briefly while entering an ultra-dim state. Subtle
fluctuation can continue at very low levels because DimKey maintains an
intermediate point inside a hardware fade.

To return control to macOS, enable **macOS Auto Brightness**, quit DimKey, or
use the system keyboard-brightness controls.

## How it works

Static brightness values below the macOS minimum are clamped by the keyboard
firmware. DimKey takes a different approach:

1. automatic keyboard brightness and idle dimming are suspended;
2. a controlled fade begins between off and the normal minimum;
3. DimKey reads the live `high-period` value from the keyboard PWM service;
4. the fade reverses at the selected hidden PWM step;
5. an adaptive cycle keeps the backlight near that target.

The ten ultra-dim controls map to PWM targets `3…12` on a total period of
`960`. Everything runs in user space.

## Safety and limitations

- Ultra-dim mode intentionally uses PWM modulation. Stop using it if visible
  pulsing causes discomfort or sensitivity.
- Sleep, wake, power changes, ambient-light adjustments, and macOS brightness
  keys can override the current state.
- This project relies on undocumented macOS APIs.
- DimKey is experimental software and is provided without warranty.

## Troubleshooting

### The ultra-dim level does not engage

- Confirm that the Mac has Apple Silicon and a built-in backlit keyboard.
- Disable **macOS Auto Brightness**.
- Select the level again and wait several seconds.
- Quit other apps that control keyboard brightness.

### The menu bar item is missing

Look for the keyboard symbol followed by **Dim**. On MacBooks with a notch,
macOS may hide menu bar items when there is not enough space. The normal DimKey
window remains available from the Dock.

### The brightness changes after sleep

Open DimKey and select the desired level again. Automatic wake restoration is
planned for a future release.

## Contributing

Reports from different Apple Silicon MacBook models are especially valuable.
When opening an issue, include:

- Mac model, without the serial number
- macOS version
- selected DimKey level
- expected and observed behavior

Pull requests are welcome. Please keep the project dependency-free, avoid
privileged components, and verify both standard and ultra-dim behavior.

## Privacy

DimKey works entirely on-device. It does not collect data, connect to a server,
or include telemetry.

## License

DimKey is available under the [MIT License](LICENSE).

---

<p align="center">
  If DimKey makes late-night work easier, consider starring the repository.
</p>
