import SwiftUI
import AppKit
import ServiceManagement

struct BrightnessView: View {
    @ObservedObject var controls: BrightnessControls

    private var brightnessPercent: Double { controls.brightnessPercent }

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

            if let message = controls.brightnessError ?? controls.availabilityMessage {
                Text(message)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 8)
                    .accessibilityAddTraits(.updatesFrequently)
            }

            ScrollView {
                VStack(spacing: 13) {
                    if controls.canControlBrightness {
                        brightnessHero
                    }
                    brightnessSlider
                    ultraDimSection
                    standardSection
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 12)
            }

            Divider().opacity(0.55)
            footer
        }
        .frame(width: 360, height: 500)
        .background(.ultraThinMaterial)
        .onAppear(perform: controls.refresh)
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
            .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text("DimKey")
                    .font(.system(size: 14, weight: .semibold))

                Text("Keyboard backlight")
                    .font(.system(size: 11))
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
                .fill(Color.secondary)
                .frame(width: 6, height: 6)

            Text(statusLabel)
                .font(.system(size: 9, weight: .bold))
                .tracking(0.5)
        }
        .foregroundStyle(.secondary)
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(
            Capsule()
                .fill(Color.primary.opacity(0.06))
                .overlay(
                    Capsule()
                        .stroke(Color.primary.opacity(0.09), lineWidth: 0.5)
                )
        )
    }

    private var brightnessHero: some View {
        VStack(spacing: 4) {
            Text(percentLabel(brightnessPercent))
                .font(.system(size: 45, weight: .light, design: .rounded))
                .monospacedDigit()

            Text(levelDescription)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.secondary)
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
                    .accessibilityHidden(true)

                Slider(
                    value: Binding(
                        get: { percentToSlider(brightnessPercent) },
                        set: { sliderValue in
                            let percent = sliderToPercent(sliderValue)
                            if controls.canUseUltraDim || percent < 0.1 || percent > 1 {
                                controls.setBrightness(percent)
                            } else {
                                controls.setBrightness(percent < 0.6 ? 0 : 1.1)
                            }
                        }
                    ),
                    in: 0...1
                )
                .tint(accent)
                .accessibilityLabel("Keyboard brightness")
                .accessibilityValue(percentLabel(brightnessPercent))

                Image(systemName: "sun.max.fill")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .accessibilityHidden(true)
            }

            HStack {
                Button {
                    adjustBrightness(by: -0.1)
                } label: {
                    Label("0.1%", systemImage: "minus")
                }
                .accessibilityLabel("Decrease brightness by 0.1 percentage points")
                .disabled(brightnessPercent == 0)

                Spacer()

                Button("Off") {
                    controls.setBrightness(0)
                }
                .accessibilityLabel("Turn keyboard backlight off")
                .help("Turn the keyboard backlight off")
                .disabled(brightnessPercent == 0 && !controls.isAutoBrightnessOn)

                Spacer()

                Button {
                    adjustBrightness(by: 0.1)
                } label: {
                    Label("0.1%", systemImage: "plus")
                }
                .accessibilityLabel("Increase brightness by 0.1 percentage points")
                .disabled(brightnessPercent == 100)
            }
            .font(.system(size: 10, weight: .semibold))
            .controlSize(.small)
        }
        .disabled(!controls.canControlBrightness)
    }

    private var ultraDimSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader(
                title: "ULTRA-DIM RANGE",
                subtitle: "Below the macOS minimum"
            )

            HStack(spacing: 6) {
                ForEach(ultraDimLevels, id: \.self) { level in
                    Button {
                        controls.setBrightness(level)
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

                            Text(level.formatted(.number.precision(.fractionLength(1))))
                                .font(.system(size: 9, weight: isSelected(level) ? .bold : .medium))
                                .monospacedDigit()
                        }
                        .foregroundStyle(isSelected(level) ? .primary : .secondary)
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
                    .accessibilityLabel(percentLabel(level))
                    .accessibilityAddTraits(isSelected(level) ? [.isSelected] : [])
                    .help(percentLabel(level))
                }
            }
        }
        .padding(13)
        .background(cardBackground)
        .disabled(!controls.canUseUltraDim)
    }

    private var standardSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader(title: "QUICK LEVELS")

            HStack(spacing: 7) {
                ForEach(standardPresets, id: \.label) { preset in
                    Button {
                        controls.setBrightness(preset.value)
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
                    .accessibilityLabel(preset.label)
                    .accessibilityValue(percentLabel(preset.value))
                    .accessibilityAddTraits(isSelected(preset.value) ? [.isSelected] : [])
                }
            }
        }
        .padding(13)
        .background(cardBackground)
        .disabled(!controls.canControlBrightness)
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 12) {
                Toggle("Auto Brightness", isOn: Binding(
                    get: { controls.isAutoBrightnessOn },
                    set: controls.setAutoBrightness
                ))
                .disabled(!controls.canControlAutoBrightness)
                .help("Use macOS automatic keyboard brightness")

                Toggle("Launch at Login", isOn: Binding(
                    get: { controls.launchAtLogin },
                    set: controls.setLaunchAtLogin
                ))

                Spacer(minLength: 0)

                Button {
                    NSApplication.shared.terminate(nil)
                } label: {
                    Image(systemName: "power")
                }
                .accessibilityLabel("Quit DimKey")
                .help("Quit DimKey")
            }
            .toggleStyle(.checkbox)
            .controlSize(.small)
            .font(.system(size: 11))

            if let error = controls.launchAtLoginError ?? controls.launchAtLoginApproval {
                Text(error)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 11)
    }

    private func sectionHeader(title: String, subtitle: String? = nil) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.system(size: 9.5, weight: .bold))
                .tracking(0.8)
                .foregroundStyle(.secondary)
                .accessibilityAddTraits(.isHeader)

            if let subtitle {
                Text(subtitle)
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
            }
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
        if !controls.canControlBrightness { return "UNAVAILABLE" }
        if controls.isAutoBrightnessOn { return "AUTO" }
        if brightnessPercent == 0 { return "OFF" }
        if brightnessPercent <= 1 { return "ULTRA DIM" }
        return "STANDARD"
    }

    private var levelDescription: String {
        if controls.isAutoBrightnessOn { return "Controlled by macOS" }
        if brightnessPercent == 0 { return "Backlight off" }
        if brightnessPercent <= 1 { return "Selected ultra-dim level" }
        return "Keyboard brightness"
    }

    private func percentLabel(_ percent: Double) -> String {
        (percent / 100).formatted(.percent.precision(.fractionLength(1)))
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
        var percent = max(0, min(100, ((brightnessPercent + delta) * 10).rounded() / 10))
        if !controls.canUseUltraDim, percent > 0, percent <= 1 {
            percent = delta > 0 ? 1.1 : 0
        }
        controls.setBrightness(percent)
    }
}

final class BrightnessControls: ObservableObject {
    @Published private var isLidClosed = false
    @Published private(set) var brightnessPercent = 0.0
    @Published private(set) var isAutoBrightnessOn = false
    @Published private(set) var launchAtLogin = false
    @Published private(set) var brightnessError: String?
    @Published private(set) var launchAtLoginError: String?
    @Published private(set) var launchAtLoginApproval: String?

    private let engine = KeyboardEngine.shared

    var canControlBrightness: Bool { !isLidClosed && engine.canControlBrightness }
    var canUseUltraDim: Bool { !isLidClosed && engine.canUseUltraDim }
    var canControlAutoBrightness: Bool { !isLidClosed && engine.canControlAutoBrightness }

    var availabilityMessage: String? {
        if isLidClosed {
            return "Open your MacBook to control its built-in keyboard backlight."
        }
        if !canControlBrightness {
            return "DimKey couldn’t find a supported built-in keyboard backlight."
        }
        if !canUseUltraDim {
            return "Ultra-dim is unavailable on this Mac. Standard levels are still available."
        }
        return nil
    }

    init() {
        engine.onUltraDimFailure = { [weak self] in
            guard let self else { return }
            self.refreshBrightness()
            if !self.isLidClosed {
                self.brightnessError = "DimKey couldn’t hold that ultra-dim level. Try another level."
            }
        }
    }

    func refresh() {
        refreshBrightness()
        refreshLaunchAtLogin()
    }

    func setBrightness(_ percent: Double) {
        if engine.setBrightness(Float(percent / 100)) {
            brightnessPercent = percent
            isAutoBrightnessOn = engine.isAutoBrightnessEnabled()
            brightnessError = nil
        } else {
            refreshBrightness()
            if !isLidClosed {
                brightnessError = "DimKey couldn’t set that brightness level."
            }
        }
    }

    func setAutoBrightness(_ enabled: Bool) {
        let success = engine.setAutoBrightnessEnabled(enabled)
        refreshBrightness()
        brightnessError = success ? nil : "DimKey couldn’t change automatic brightness."
    }

    private func refreshBrightness() {
        let lidClosed = engine.isLidClosed
        if lidClosed != isLidClosed {
            isLidClosed = lidClosed
            brightnessError = nil
        }
        if lidClosed {
            engine.stop()
        }

        let level = Double(engine.getBrightness())
        brightnessPercent = (max(0, min(1, level)) * 1_000).rounded() / 10
        isAutoBrightnessOn = engine.isAutoBrightnessEnabled()
    }

    private func refreshLaunchAtLogin() {
        let status = SMAppService.mainApp.status
        launchAtLogin = status == .enabled || status == .requiresApproval
        launchAtLoginApproval = status == .requiresApproval
            ? "Allow DimKey in System Settings → General → Login Items."
            : nil
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchAtLoginError = nil
        } catch {
            launchAtLoginError = "Couldn’t change Launch at Login. Check System Settings → General → Login Items."
        }

        refreshLaunchAtLogin()
    }
}

private struct StandardPresetButtonStyle: ButtonStyle {
    let selected: Bool
    let accent: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(selected ? .primary : .secondary)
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
