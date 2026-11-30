import Foundation
import IOKit
import Darwin

final class KeyboardEngine {
    static let shared = KeyboardEngine()

    private var clientInstance: NSObject?
    private var keyboardIDs: [UInt64] = []
    private var pwmService: io_service_t = 0
    private var dimKeyMinimumActive = false
    private var minimumTimer: DispatchSourceTimer?
    private var minimumGeneration: UInt64 = 0

    private let getBrightnessSel = NSSelectorFromString("brightnessForKeyboard:")
    private let setBrightnessSel = NSSelectorFromString("setBrightness:forKeyboard:")
    private let setBrightnessFadeSel = NSSelectorFromString("setBrightness:fadeSpeed:commit:forKeyboard:")
    private let enableAutoSel = NSSelectorFromString("enableAutoBrightness:forKeyboard:")
    private let isAutoSel = NSSelectorFromString("isAutoBrightnessEnabledForKeyboard:")
    private let copyIDsSel = NSSelectorFromString("copyKeyboardBacklightIDs")

    // CoreBrightness reports this as the first non-off keyboard backlight level.
    private let macOSMinimum: Float = 0.022
    private let dimKeyMinimum: Float = 0.001
    private let levelChangeFadeSpeed: Int32 = 350
    private let transitionFadeSpeed: Int32 = 20_000
    private let holdFadeSpeed: Int32 = 500_000

    var isLidClosed: Bool {
        let power = IOServiceGetMatchingService(
            kIOMainPortDefault,
            IOServiceMatching("IOPMrootDomain")
        )
        guard power != 0 else { return false }
        defer { IOObjectRelease(power) }

        let value = IORegistryEntryCreateCFProperty(
            power, "AppleClamshellState" as CFString, kCFAllocatorDefault, 0
        )?.takeRetainedValue() as? NSNumber
        return value?.boolValue == true
    }

    var canControlBrightness: Bool {
        guard let client = clientInstance, !keyboardIDs.isEmpty else { return false }
        return client.responds(to: getBrightnessSel)
            && (client.responds(to: setBrightnessFadeSel) || client.responds(to: setBrightnessSel))
    }

    var canControlAutoBrightness: Bool {
        guard let client = clientInstance, !keyboardIDs.isEmpty else { return false }
        return client.responds(to: isAutoSel) && client.responds(to: enableAutoSel)
    }

    var canUseDimKeyMinimum: Bool {
        canControlBrightness
            && clientInstance?.responds(to: setBrightnessFadeSel) == true
            && readHighPeriod() != nil
    }

    init() {
        setupPWMService()
        setupClient()
    }

    deinit {
        stopDimKeyMinimum()
        if pwmService != 0 {
            IOObjectRelease(pwmService)
        }
    }

    private func setupClient() {
        let framework = "/System/Library/PrivateFrameworks/CoreBrightness.framework/Versions/A/CoreBrightness"
        guard dlopen(framework, RTLD_LAZY | RTLD_LOCAL) != nil,
              let clientClass = NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type else {
            return
        }

        let client = clientClass.init()
        clientInstance = client
        if client.responds(to: copyIDsSel),
           let ids = client.perform(copyIDsSel)?.takeRetainedValue() as? [NSNumber] {
            keyboardIDs = ids.map { $0.uint64Value }
        }
        if keyboardIDs.isEmpty, pwmService != 0 {
            keyboardIDs = [1, 0]
        }
    }

    private func setupPWMService() {
        pwmService = IOServiceGetMatchingService(
            kIOMainPortDefault,
            IOServiceNameMatching("kbd-backlight")
        )
    }

    @discardableResult
    func setAutoBrightnessEnabled(_ enabled: Bool) -> Bool {
        guard canControlAutoBrightness, let client = clientInstance else { return false }
        typealias SetAutoFunc = @convention(c) (AnyObject, Selector, Bool, UInt64) -> Bool
        let setAuto = unsafeBitCast(client.method(for: enableAutoSel), to: SetAutoFunc.self)
        for id in keyboardIDs {
            _ = setAuto(client, enableAutoSel, enabled, id)
        }
        return isAutoBrightnessEnabled() == enabled
    }

    func stop() {
        stopDimKeyMinimum()
    }

    func isAutoBrightnessEnabled() -> Bool {
        guard let client = clientInstance else { return false }
        typealias GetAutoFunc = @convention(c) (AnyObject, Selector, UInt64) -> Bool

        for keyboardID in keyboardIDs where client.responds(to: isAutoSel) {
            let getAuto = unsafeBitCast(client.method(for: isAutoSel), to: GetAutoFunc.self)
            return getAuto(client, isAutoSel, keyboardID)
        }
        return false
    }

    func getBrightness() -> Float {
        if dimKeyMinimumActive {
            return dimKeyMinimum
        }
        guard let client = clientInstance else { return 0 }
        typealias GetBrightnessFunc = @convention(c) (AnyObject, Selector, UInt64) -> Float

        for keyboardID in keyboardIDs where client.responds(to: getBrightnessSel) {
            let getBrightness = unsafeBitCast(client.method(for: getBrightnessSel), to: GetBrightnessFunc.self)
            let value = getBrightness(client, getBrightnessSel, keyboardID)
            if value.isFinite, value >= 0 {
                return min(value, 1)
            }
        }
        return 0
    }

    @discardableResult
    func setBrightness(_ level: Float) -> Bool {
        guard canControlBrightness, !isLidClosed, level.isFinite else { return false }

        let requestedLevel = max(0, min(1, level))
        let isDimKeyMinimum = abs(requestedLevel - dimKeyMinimum) < 0.00001
        guard !isDimKeyMinimum || canUseDimKeyMinimum else { return false }
        let wasAutomatic = isAutoBrightnessEnabled()
        guard !wasAutomatic || setAutoBrightnessEnabled(false) else { return false }

        if isDimKeyMinimum {
            return startDimKeyMinimum()
        }

        let standardLevel = requestedLevel == 0 ? 0 : max(macOSMinimum, requestedLevel)

        guard setCoreBrightness(standardLevel) else {
            if wasAutomatic {
                _ = setAutoBrightnessEnabled(true)
            }
            return false
        }
        stopDimKeyMinimum()
        return true
    }

    @discardableResult
    private func setCoreBrightness(_ level: Float, fadeSpeed: Int32? = nil) -> Bool {
        guard let client = clientInstance else { return false }

        typealias SetBrightnessFadeFunc = @convention(c)
            (AnyObject, Selector, Float, Int32, Bool, UInt64) -> Bool
        typealias SetBrightnessFunc = @convention(c) (AnyObject, Selector, Float, UInt64) -> Bool

        var success = false
        for keyboardID in keyboardIDs {
            if client.responds(to: setBrightnessFadeSel) {
                let setBrightness = unsafeBitCast(
                    client.method(for: setBrightnessFadeSel),
                    to: SetBrightnessFadeFunc.self
                )
                if setBrightness(client, setBrightnessFadeSel, level, fadeSpeed ?? levelChangeFadeSpeed, true, keyboardID) {
                    success = true
                    continue
                }
            }
            if client.responds(to: setBrightnessSel) {
                let setBrightness = unsafeBitCast(
                    client.method(for: setBrightnessSel),
                    to: SetBrightnessFunc.self
                )
                if setBrightness(client, setBrightnessSel, level, keyboardID) {
                    success = true
                }
            }
        }
        return success
    }

    @discardableResult
    private func startDimKeyMinimum() -> Bool {
        stopDimKeyMinimum()
        let generation = minimumGeneration

        guard setCoreBrightness(macOSMinimum), setCoreBrightness(0) else {
            return false
        }

        dimKeyMinimumActive = true
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            self?.beginDimKeyMinimum(generation: generation)
        }
        return true
    }

    private func beginDimKeyMinimum(generation: UInt64) {
        guard generation == minimumGeneration,
              setCoreBrightness(macOSMinimum, fadeSpeed: transitionFadeSpeed) else {
            stopDimKeyMinimum()
            return
        }

        let timeout = DispatchTime.now() + 3
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + 0.05, repeating: 0.05)
        timer.setEventHandler { [weak self] in
            guard let self, generation == self.minimumGeneration else { return }
            guard DispatchTime.now() < timeout else {
                self.stopDimKeyMinimum()
                return
            }
            guard let highPeriod = self.readHighPeriod(), highPeriod >= 3 else { return }

            self.minimumTimer?.cancel()
            self.minimumTimer = nil
            guard self.setCoreBrightness(0, fadeSpeed: self.holdFadeSpeed) else {
                self.stopDimKeyMinimum()
                return
            }
        }
        minimumTimer = timer
        timer.resume()
    }

    private func stopDimKeyMinimum() {
        minimumGeneration &+= 1
        dimKeyMinimumActive = false
        minimumTimer?.setEventHandler {}
        minimumTimer?.cancel()
        minimumTimer = nil
    }

    private func readHighPeriod() -> Int? {
        guard pwmService != 0,
              let value = IORegistryEntryCreateCFProperty(
                pwmService,
                "high-period" as CFString,
                kCFAllocatorDefault,
                0
              )?.takeRetainedValue() as? NSNumber,
              let ticks = UInt32(exactly: value.doubleValue) else {
            return nil
        }
        return Int(ticks)
    }
}
