import SwiftUI
import AppKit
import ServiceManagement

struct BrightnessView: View {
    @State private var brightnessPercent = 0.5
    @State private var isAutoBrightnessOn = false
    @State private var launchAtLogin = false
    @State private var launchAtLoginError: String?

    private let accent = Color(red: 0.20, green: 0.72, blue: 1.0)
    private let ultraDimLevels = Array(1...10).map { Double($0) / 10.0 }
    private let standardPresets: [(label: String, icon: String, value: Double)] = [
        ("Night", "moon.fill", 3),
        ("Low", "sun.min.fill", 10),
        ("Medium", "sun.max.fill", 35),
        ("Full", "sun.max.circle.fill", 100)
    ]

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider().opacity(0.55)

            ScrollView {
                VStack(spacing: 18) {
                    brightnessHero
                    brightnessSlider
                    ultraDimSection
                    standardSection
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 16)
            }
            .scrollIndicators(.hidden)

            Divider().opacity(0.55)
            footer
        }
        .frame(width: 360, height: 500)
        .background(.ultraThinMaterial)
        .onAppear(perform: readCurrentHardware)
    }

    private var header: some View {
        HStack(spacing: 11) {
            ZStack {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 0.06, green: 0.12, blue: 0.26),
                                Color(red: 0.03, green: 0.06, blue: 0.14)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )

                Image(systemName: "keyboard.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(accent)
                    .shadow(color: accent.opacity(0.55), radius: 5)
            }
            .frame(width: 36, height: 36)

            VStack(alignment: .leading, spacing: 2) {
                Text("DimKey")
                    .font(.system(size: 14, weight: .semibold))

                Text("Precision backlight control")
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
            }

            Spacer()

            statusBadge
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private var statusBadge: some View {
        HStack(spacing: 5) {
            Circle()
                .fill(statusColor)
                .frame(width: 6, height: 6)
                .shadow(color: statusColor.opacity(0.8), radius: 3)

            Text(statusLabel)
                .font(.system(size: 9, weight: .bold))
                .tracking(0.5)
        }
        .foregroundStyle(statusColor)
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(
            Capsule()
                .fill(statusColor.opacity(0.11))
                .overlay(
                    Capsule()
                        .stroke(statusColor.opacity(0.20), lineWidth: 0.5)
                )
        )
    }

    private var brightnessHero: some View {
        VStack(spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 2) {
                Text(displayValue)
                    .font(.system(size: 45, weight: .light, design: .rounded))
                    .monospacedDigit()

                Text("%")
                    .font(.system(size: 18, weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
            }

            Text(levelDescription)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(brightnessPercent <= 1 && brightnessPercent > 0 ? accent : .secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
    }

    private var brightnessSlider: some View {
        VStack(spacing: 8) {
            HStack(spacing: 10) {
                Image(systemName: "moon.fill")
                    .font(.system(size: 11))
                    .foregroundStyle(.secondary)

                Slider(
                    value: Binding(
                        get: { percentToSlider(brightnessPercent) },
                        set: { sliderValue in
                            let percent = sliderToPercent(sliderValue)
                            brightnessPercent = percent
                            updateHardware(percent)
                        }
                    ),
                    in: 0...1
                )
                .tint(accent)

                Image(systemName: "sun.max.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(accent)
            }

            HStack {
                Button {
                    adjustBrightness(by: -0.1)
                } label: {
                    Label("0.1", systemImage: "minus")
                }

                Spacer()

                Text("Fine adjustment")
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(.tertiary)

                Spacer()

                Button {
                    adjustBrightness(by: 0.1)
                } label: {
                    Label("0.1", systemImage: "plus")
                }
            }
            .font(.system(size: 10, weight: .semibold))
            .buttonStyle(CompactControlButtonStyle())
        }
    }

    private var ultraDimSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader(
                title: "ULTRA-DIM RANGE",
                subtitle: "Hidden PWM levels below the macOS minimum"
            )

            HStack(spacing: 6) {
                ForEach(ultraDimLevels, id: \.self) { level in
                    Button {
                        setBrightness(level)
                    } label: {
                        VStack(spacing: 5) {
                            Capsule()
                                .fill(
                                    ultraDimFill(for: level)
                                )
                                .frame(width: 18, height: 4 + level * 0.8)
                                .shadow(
                                    color: isSelected(level) ? accent.opacity(0.7) : .clear,
                                    radius: 4
                                )

                            Text(String(format: "%.1f", level))
                                .font(.system(size: 9, weight: isSelected(level) ? .bold : .medium))
                                .monospacedDigit()
                        }
                        .foregroundStyle(isSelected(level) ? accent : .secondary)
                        .frame(maxWidth: .infinity)
                        .frame(height: 45)
                        .background(
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(isSelected(level) ? accent.opacity(0.12) : Color.primary.opacity(0.045))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .stroke(
                                            isSelected(level) ? accent.opacity(0.32) : Color.primary.opacity(0.06),
                                            lineWidth: 0.5
                                        )
                                )
                        )
                    }
                    .buttonStyle(.plain)
                    .help(String(format: "%.1f%% brightness", level))
                }
            }
        }
        .padding(13)
        .background(cardBackground)
    }

    private var standardSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader(
                title: "QUICK LEVELS",
                subtitle: "Standard macOS brightness range"
            )

            HStack(spacing: 7) {
                ForEach(standardPresets, id: \.label) { preset in
                    Button {
                        setBrightness(preset.value)
                    } label: {
                        VStack(spacing: 6) {
                            Image(systemName: preset.icon)
                                .font(.system(size: 13, weight: .medium))

                            Text(preset.label)
                                .font(.system(size: 9.5, weight: .medium))
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 47)
                    }
                    .buttonStyle(StandardPresetButtonStyle(
                        selected: abs(brightnessPercent - preset.value) < 0.05,
                        accent: accent
                    ))
                }
            }
        }
        .padding(13)
        .background(cardBackground)
    }

    private var footer: some View {
        HStack {
            Toggle(
                isOn: Binding(
                    get: { isAutoBrightnessOn },
                    set: { enabled in
                        isAutoBrightnessOn = enabled
                        KeyboardEngine.shared.setAutoBrightnessEnabled(enabled)
                        if !enabled {
                            updateHardware(brightnessPercent)
                        }
                    }
                )
            ) {
                Label("macOS Auto Brightness", systemImage: "sensor.fill")
                    .font(.system(size: 10.5, weight: .medium))
            }
            .toggleStyle(.checkbox)

            Toggle(
                isOn: Binding(
                    get: { launchAtLogin },
                    set: updateLaunchAtLogin
                )
            ) {
                Label("Launch at Login", systemImage: "arrow.clockwise.circle")
                    .font(.system(size: 10.5, weight: .medium))
            }
            .toggleStyle(.checkbox)
            .help(launchAtLoginError ?? "Open DimKey automatically when you log in")

            Spacer()

            Button {
                NSApplication.shared.terminate(nil)
            } label: {
                Image(systemName: "power")
                    .font(.system(size: 11, weight: .semibold))
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help("Quit DimKey")
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
    }

    private func sectionHeader(title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 9.5, weight: .bold))
                .tracking(0.8)
                .foregroundStyle(.secondary)

            Text(subtitle)
                .font(.system(size: 9.5))
                .foregroundStyle(.tertiary)
        }
    }

    private var cardBackground: some View {
        RoundedRectangle(cornerRadius: 13, style: .continuous)
            .fill(Color.primary.opacity(0.045))
            .overlay(
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .stroke(Color.primary.opacity(0.075), lineWidth: 0.5)
            )
    }

    private var statusLabel: String {
        if brightnessPercent == 0 { return "OFF" }
        if brightnessPercent <= 1 { return "ULTRA DIM" }
        return "STANDARD"
    }

    private var statusColor: Color {
        if brightnessPercent == 0 { return .secondary }
        if brightnessPercent <= 1 { return accent }
        return .green
    }

    private var levelDescription: String {
        if brightnessPercent == 0 { return "Keyboard backlight is off" }
        if brightnessPercent <= 1 { return "Sub-minimum PWM hold active" }
        if brightnessPercent <= 10 { return "Low light mode" }
        return "Standard backlight level"
    }

    private var displayValue: String {
        brightnessPercent < 10
            ? String(format: "%.1f", brightnessPercent)
            : String(format: "%.0f", brightnessPercent)
    }

    private func ultraDimFill(for level: Double) -> LinearGradient {
        LinearGradient(
            colors: isSelected(level)
                ? [accent.opacity(0.65), accent]
                : [Color.secondary.opacity(0.25), Color.secondary.opacity(0.5)],
            startPoint: .leading,
            endPoint: .trailing
        )
    }

    private func isSelected(_ value: Double) -> Bool {
        abs(brightnessPercent - value) < 0.05
    }

    private func percentToSlider(_ percent: Double) -> Double {
        guard percent > 0 else { return 0 }
        return pow(percent / 100, 0.25)
    }

    private func sliderToPercent(_ sliderValue: Double) -> Double {
        guard sliderValue > 0 else { return 0 }
        return (pow(sliderValue, 4) * 1_000).rounded() / 10
    }

    private func adjustBrightness(by delta: Double) {
        setBrightness(
            max(0, min(100, ((brightnessPercent + delta) * 10).rounded() / 10))
        )
    }

    private func setBrightness(_ percent: Double) {
        brightnessPercent = percent
        updateHardware(percent)
    }

    private func updateHardware(_ percent: Double) {
        isAutoBrightnessOn = false
        KeyboardEngine.shared.setBrightness(Float(percent / 100), disableAuto: true)
    }

    private func readCurrentHardware() {
        let rawPercent = Double(KeyboardEngine.shared.getBrightness() * 100)
        brightnessPercent = (rawPercent * 10).rounded() / 10
        isAutoBrightnessOn = KeyboardEngine.shared.isAutoBrightnessEnabled()
        refreshLaunchAtLogin()
    }

    private func refreshLaunchAtLogin() {
        launchAtLogin = SMAppService.mainApp.status == .enabled
    }

    private func updateLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchAtLoginError = nil
        } catch {
            launchAtLoginError = error.localizedDescription
        }

        refreshLaunchAtLogin()
    }
}

private struct CompactControlButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .labelStyle(.titleAndIcon)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(
                Capsule()
                    .fill(Color.primary.opacity(configuration.isPressed ? 0.12 : 0.06))
            )
            .foregroundStyle(.secondary)
    }
}

private struct StandardPresetButtonStyle: ButtonStyle {
    let selected: Bool
    let accent: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(selected ? accent : .secondary)
            .background(
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .fill(
                        selected
                            ? accent.opacity(configuration.isPressed ? 0.18 : 0.12)
                            : Color.primary.opacity(configuration.isPressed ? 0.10 : 0.045)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .stroke(
                                selected ? accent.opacity(0.30) : Color.primary.opacity(0.06),
                                lineWidth: 0.5
                            )
                    )
            )
    }
}
