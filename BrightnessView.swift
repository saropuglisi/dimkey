import SwiftUI
import AppKit

struct BrightnessView: View {
    @State private var brightnessPercent: Double = 0.5
    @State private var isAutoBrightnessOn: Bool = false

    // Quick presets
    let presets: [(name: String, icon: String, value: Double)] = [
        ("Minimo 0.1%", "moon.stars.fill", 0.1),
        ("Micro 0.5%", "moon.fill", 0.5),
        ("Soffusa 1.0%", "lamp.table.fill", 1.0),
        ("Notte 3.0%", "lightbulb.fill", 3.0),
        ("Eco 10.0%", "sun.min.fill", 10.0),
        ("Spento 0%", "power", 0.0)
    ]

    var body: some View {
        VStack(spacing: 14) {
            // Header
            HStack {
                Image(systemName: "keyboard.fill")
                    .font(.system(size: 16, weight: .bold))
                    .foregroundColor(.blue)

                Text("Luminosità Tastiera")
                    .font(.system(size: 13, weight: .semibold))

                Spacer()

                Text(formattedPercentage)
                    .font(.system(size: 13, weight: .bold, design: .monospaced))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Color.blue.opacity(0.15)))
                    .foregroundColor(.blue)
            }

            Divider()

            // Ultra-Fine Slider
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Image(systemName: "moon.fill")
                        .font(.caption)
                        .foregroundColor(.secondary)

                    Slider(value: Binding(
                        get: {
                            percentToSlider(brightnessPercent)
                        },
                        set: { newSliderVal in
                            let actualPercent = sliderToPercent(newSliderVal)
                            brightnessPercent = actualPercent
                            updateHardware(actualPercent)
                        }
                    ), in: 0.0...1.0)
                    .accentColor(.blue)

                    Image(systemName: "sun.max.fill")
                        .font(.caption)
                        .foregroundColor(.secondary)
                }

                HStack {
                    Text("0%")
                        .font(.system(size: 9))
                        .foregroundColor(.secondary)
                    Spacer()
                    Text("Minimo Vero (0.1% - 1.0%)")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundColor(.blue)
                    Spacer()
                    Text("100%")
                        .font(.system(size: 9))
                        .foregroundColor(.secondary)
                }
            }

            // Step Adjustments (-/+ 0.1%, 0.5%, 1.0%)
            VStack(spacing: 4) {
                HStack(spacing: 6) {
                    Button(action: { adjustBrightness(by: -0.1) }) {
                        Text("-0.1%")
                            .font(.system(size: 10, weight: .medium))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button(action: { adjustBrightness(by: -0.5) }) {
                        Text("-0.5%")
                            .font(.system(size: 10, weight: .medium))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button(action: { adjustBrightness(by: +0.5) }) {
                        Text("+0.5%")
                            .font(.system(size: 10, weight: .medium))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button(action: { adjustBrightness(by: +0.1) }) {
                        Text("+0.1%")
                            .font(.system(size: 10, weight: .medium))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }

            Divider()

            // Presets
            VStack(alignment: .leading, spacing: 6) {
                Text("PRESET MINIMO VERO")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundColor(.secondary)

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                    ForEach(presets, id: \.name) { preset in
                        Button(action: {
                            setPreset(preset.value)
                        }) {
                            HStack(spacing: 5) {
                                Image(systemName: preset.icon)
                                    .font(.system(size: 10))
                                Text(preset.name)
                                    .font(.system(size: 10, weight: .medium))
                                    .lineLimit(1)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 4)
                            .padding(.horizontal, 6)
                            .background(
                                RoundedRectangle(cornerRadius: 5)
                                    .fill(abs(brightnessPercent - preset.value) < 0.05 ? Color.blue.opacity(0.2) : Color.primary.opacity(0.05))
                            )
                        }
                        .buttonStyle(.plain)
                    }
                }
            }

            Divider()

            // Auto Brightness Toggle & Exit
            HStack {
                Toggle(isOn: Binding(
                    get: { isAutoBrightnessOn },
                    set: { val in
                        isAutoBrightnessOn = val
                        KeyboardEngine.shared.setAutoBrightnessEnabled(val)
                        if !val {
                            updateHardware(brightnessPercent)
                        }
                    }
                )) {
                    Text("Auto-Luminosità macOS")
                        .font(.system(size: 10))
                }
                .toggleStyle(.checkbox)

                Spacer()

                Button(action: {
                    NSApplication.shared.terminate(nil)
                }) {
                    Text("Esci")
                        .font(.system(size: 10))
                        .foregroundColor(.secondary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .frame(width: 310)
        .onAppear {
            readCurrentHardware()
        }
    }

    private var formattedPercentage: String {
        if brightnessPercent == 0 {
            return "0.0% (Spento)"
        } else if brightnessPercent < 10.0 {
            return String(format: "%.1f%%", brightnessPercent)
        } else {
            return String(format: "%.0f%%", brightnessPercent)
        }
    }

    // Power curve s^4 for ultra-fine micro scale at bottom
    private func percentToSlider(_ percent: Double) -> Double {
        guard percent > 0 else { return 0.0 }
        let norm = percent / 100.0
        return pow(norm, 0.25) // 4th root
    }

    private func sliderToPercent(_ sliderVal: Double) -> Double {
        guard sliderVal > 0 else { return 0.0 }
        let norm = pow(sliderVal, 4.0)
        let rawPercent = norm * 100.0
        return (rawPercent * 10).rounded() / 10.0
    }

    private func adjustBrightness(by delta: Double) {
        let newPercent = max(0.0, min(100.0, ((brightnessPercent + delta) * 10).rounded() / 10.0))
        brightnessPercent = newPercent
        updateHardware(newPercent)
    }

    private func setPreset(_ value: Double) {
        brightnessPercent = value
        updateHardware(value)
    }

    private func updateHardware(_ percent: Double) {
        isAutoBrightnessOn = false
        let hardwareVal = Float(percent / 100.0)
        KeyboardEngine.shared.setBrightness(hardwareVal, disableAuto: true)
    }

    private func readCurrentHardware() {
        let hwVal = KeyboardEngine.shared.getBrightness()
        let rawPercent = Double(hwVal * 100.0)
        brightnessPercent = (rawPercent * 10).rounded() / 10.0
        isAutoBrightnessOn = KeyboardEngine.shared.isAutoBrightnessEnabled()
    }
}
