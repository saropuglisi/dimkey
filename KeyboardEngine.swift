import Foundation
import IOKit
import Darwin

final class KeyboardEngine {
    static let shared = KeyboardEngine()

    private var clientInstance: NSObject?
    private var keyboardIDs: [UInt64] = []
    private var pwmService: io_service_t = 0
    private var ultraDimBrightness: Float?
    private var idleDimmingSuspended = false

    var onUltraDimFailure: (() -> Void)?

    private var brightnessBeforeUltraDim: (level: Float, automatic: Bool)?
    private var precisionTimer: DispatchSourceTimer?
    private var reversalWorkItem: DispatchWorkItem?
    private var controllerGeneration: UInt64 = 0
    private var targetPWM = 3
    private var adaptiveUpDuration = 0.58
    private var holdDirection: HoldDirection = .down

    private let getBrightnessSel = NSSelectorFromString("brightnessForKeyboard:")
    private let setBrightnessSel = NSSelectorFromString("setBrightness:forKeyboard:")
    private let setBrightnessFadeSel = NSSelectorFromString("setBrightness:fadeSpeed:commit:forKeyboard:")
    private let enableAutoSel = NSSelectorFromString("enableAutoBrightness:forKeyboard:")
    private let isAutoSel = NSSelectorFromString("isAutoBrightnessEnabledForKeyboard:")
    private let suspendIdleSel = NSSelectorFromString("suspendIdleDimming:forKeyboard:")
    private let copyIDsSel = NSSelectorFromString("copyKeyboardBacklightIDs")

    private let macOSMinimum: Float = 0.022
    private let transitionFadeSpeed: Int32 = 20_000
    private let levelChangeFadeSpeed: Int32 = 350
    private let holdFadeSpeed: Int32 = 500_000
    private let downPhaseDuration = 3.0
    private let baseUpDuration = 0.58
    private let minimumUpDuration = 0.15
    private let maximumUpDuration = 0.68

    private enum HoldDirection {
        case up
        case down
    }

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

    var canUseUltraDim: Bool {
        canControlBrightness
            && clientInstance?.responds(to: setBrightnessFadeSel) == true
            && readHighPeriod() != nil
    }

    var canControlAutoBrightness: Bool {
        guard let client = clientInstance, !keyboardIDs.isEmpty else { return false }
        return client.responds(to: isAutoSel) && client.responds(to: enableAutoSel)
    }

    init() {
        setupPWMService()
        setupClient()
    }

    deinit {
        cancelSubminimumController()
        if pwmService != 0 {
            IOObjectRelease(pwmService)
        }
    }

    private func setupClient() {
        let framework = "/System/Library/PrivateFrameworks/CoreBrightness.framework/Versions/A/CoreBrightness"
        // Keep CoreBrightness loaded for the life of the process.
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

        guard isAutoBrightnessEnabled() == enabled else { return false }
        if enabled {
            stop()
        }
        return true
    }

    func stop() {
        brightnessBeforeUltraDim = nil
        cancelSubminimumController()
        setIdleDimmingSuspended(false)
    }

    private func setIdleDimmingSuspended(_ suspended: Bool) {
        guard suspended != idleDimmingSuspended,
              let client = clientInstance, client.responds(to: suspendIdleSel) else { return }
        typealias SuspendIdleFunc = @convention(c) (AnyObject, Selector, Bool, UInt64) -> Bool
        let suspend = unsafeBitCast(client.method(for: suspendIdleSel), to: SuspendIdleFunc.self)
        var changed = false
        for id in keyboardIDs {
            if suspend(client, suspendIdleSel, suspended, id) {
                changed = true
            }
        }
        if changed {
            idleDimmingSuspended = suspended
        }
    }

    func isAutoBrightnessEnabled() -> Bool {
        guard let client = clientInstance else { return false }
        typealias GetAutoFunc = @convention(c) (AnyObject, Selector, UInt64) -> Bool

        for kbID in keyboardIDs {
            if client.responds(to: isAutoSel) {
                let methodIMP = client.method(for: isAutoSel)
                let fn = unsafeBitCast(methodIMP, to: GetAutoFunc.self)
                return fn(client, isAutoSel, kbID)
            }
        }
        return false
    }

    // Get current brightness (returns 0.0 ... 1.0)
    func getBrightness() -> Float {
        if let ultraDimBrightness {
            return ultraDimBrightness
        }

        guard let client = clientInstance else { return 0.0 }
        typealias GetBrightnessFunc = @convention(c) (AnyObject, Selector, UInt64) -> Float

        for kbID in keyboardIDs {
            if client.responds(to: getBrightnessSel) {
                let methodIMP = client.method(for: getBrightnessSel)
                let fn = unsafeBitCast(methodIMP, to: GetBrightnessFunc.self)
                let val = fn(client, getBrightnessSel, kbID)
                if val.isFinite, val >= 0 {
                    return min(val, 1)
                }
            }
        }
        return 0.0
    }

    @discardableResult
    func setBrightness(_ level: Float) -> Bool {
        guard canControlBrightness, !isLidClosed, level.isFinite else { return false }

        let clampedLevel = max(0, min(1, level))
        let isUltraDim = clampedLevel > 0 && clampedLevel <= 0.01
        guard !isUltraDim || canUseUltraDim else { return false }
        let wasAutomatic = isAutoBrightnessEnabled()
        let startingLevel = isUltraDim && brightnessBeforeUltraDim == nil ? getBrightness() : nil
        guard !wasAutomatic || setAutoBrightnessEnabled(false) else { return false }

        if isUltraDim {
            let step = max(1, min(10, Int((clampedLevel * 1_000).rounded())))
            if let startingLevel {
                brightnessBeforeUltraDim = (startingLevel, wasAutomatic)
            }
            return startSubminimumController(step: step)
        }

        guard setCoreBrightness(clampedLevel, fadeSpeed: levelChangeFadeSpeed) else {
            if wasAutomatic {
                setAutoBrightnessEnabled(true)
            }
            return false
        }
        stop()
        return true
    }

    @discardableResult
    private func setCoreBrightness(_ level: Float, fadeSpeed: Int32) -> Bool {
        guard let client = clientInstance else { return false }

        typealias SetBrightnessFadeFunc = @convention(c)
            (AnyObject, Selector, Float, Int32, Bool, UInt64) -> Bool
        typealias SetBrightnessFunc = @convention(c)
            (AnyObject, Selector, Float, UInt64) -> Bool

        var success = false
        for kbID in keyboardIDs {
            if client.responds(to: setBrightnessFadeSel) {
                let fn = unsafeBitCast(
                    client.method(for: setBrightnessFadeSel),
                    to: SetBrightnessFadeFunc.self
                )
                if fn(client, setBrightnessFadeSel, level, fadeSpeed, true, kbID) {
                    success = true
                    continue
                }
            }
            if fadeSpeed == levelChangeFadeSpeed, client.responds(to: setBrightnessSel) {
                let fn = unsafeBitCast(
                    client.method(for: setBrightnessSel),
                    to: SetBrightnessFunc.self
                )
                if fn(client, setBrightnessSel, level, kbID) {
                    success = true
                }
            }
        }

        return success
    }

    private func startSubminimumController(step: Int) -> Bool {
        cancelSubminimumController()
        let generation = controllerGeneration

        targetPWM = step + 2
        adaptiveUpDuration = baseUpDuration
        holdDirection = .down
        setIdleDimmingSuspended(true)

        // Reset the firmware's transition before entering the hidden PWM range.
        guard setCoreBrightness(macOSMinimum, fadeSpeed: levelChangeFadeSpeed),
              setCoreBrightness(0, fadeSpeed: levelChangeFadeSpeed) else {
            recoverFromUltraDimFailure()
            return false
        }

        ultraDimBrightness = Float(step) / 1_000
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            guard let self, self.controllerGeneration == generation else { return }
            self.beginPrecisionTransition(generation: generation)
        }
        return true
    }

    private func recoverFromUltraDimFailure() {
        let previous = brightnessBeforeUltraDim
        stop()
        guard let previous else { return }

        if previous.automatic, setAutoBrightnessEnabled(true) {
            return
        }
        if !isLidClosed {
            setCoreBrightness(min(1, previous.level), fadeSpeed: levelChangeFadeSpeed)
        }
    }

    private func failUltraDim() {
        recoverFromUltraDimFailure()
        onUltraDimFailure?()
    }

    private func beginPrecisionTransition(generation: UInt64) {
        guard controllerGeneration == generation else { return }

        guard setCoreBrightness(macOSMinimum, fadeSpeed: transitionFadeSpeed) else {
            failUltraDim()
            return
        }

        let timeout = DispatchTime.now() + 3
        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + 0.05, repeating: 0.05)
        timer.setEventHandler { [weak self] in
            guard let self, self.controllerGeneration == generation else { return }

            guard DispatchTime.now() < timeout else {
                self.failUltraDim()
                return
            }
            guard let highPeriod = self.readHighPeriod(), highPeriod >= self.targetPWM else {
                return
            }

            self.precisionTimer?.cancel()
            self.precisionTimer = nil
            self.adaptiveUpDuration = self.baseUpDuration
            guard self.setCoreBrightness(0, fadeSpeed: self.holdFadeSpeed) else {
                self.failUltraDim()
                return
            }
            self.holdDirection = .down
            self.scheduleReversal(generation: generation)
        }
        precisionTimer = timer
        timer.resume()
    }

    private func scheduleReversal(generation: UInt64) {
        guard controllerGeneration == generation else { return }

        let delay = holdDirection == .down
            ? downPhaseDuration
            : adaptiveUpDuration

        let workItem = DispatchWorkItem { [weak self] in
            guard let self, self.controllerGeneration == generation else { return }

            switch self.holdDirection {
            case .down:
                guard !self.isLidClosed, let highPeriod = self.readHighPeriod(),
                      self.setCoreBrightness(self.macOSMinimum, fadeSpeed: self.holdFadeSpeed) else {
                    self.failUltraDim()
                    return
                }
                self.correctUpDuration(from: highPeriod)
                self.holdDirection = .up
            case .up:
                guard self.setCoreBrightness(0, fadeSpeed: self.holdFadeSpeed) else {
                    self.failUltraDim()
                    return
                }
                self.holdDirection = .down
            }

            self.scheduleReversal(generation: generation)
        }

        reversalWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: workItem)
    }

    private func correctUpDuration(from highPeriod: Int) {
        let delta = highPeriod - targetPWM

        if delta > 0 {
            adaptiveUpDuration = max(
                minimumUpDuration,
                adaptiveUpDuration - Double(delta) * 0.08
            )
        } else if delta < 0 {
            adaptiveUpDuration = min(
                maximumUpDuration,
                adaptiveUpDuration + Double(-delta) * 0.06
            )
        }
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

    private func cancelSubminimumController() {
        controllerGeneration &+= 1
        ultraDimBrightness = nil
        precisionTimer?.setEventHandler {}
        precisionTimer?.cancel()
        precisionTimer = nil
        reversalWorkItem?.cancel()
        reversalWorkItem = nil
    }
}
