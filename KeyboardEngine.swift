import Foundation
import AppKit
import IOKit
import IOKit.hid

final class KeyboardEngine {
    static let shared = KeyboardEngine()

    private var clientInstance: NSObject?
    private var keyboardIDs: [UInt64] = []
    private var hidManager: IOHIDManager?
    private var hidDevice: IOHIDDevice?
    private var pwmService: io_service_t = 0
    private var lastRequestedBrightness: Float?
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

    private let hidMaximumRaw: UInt32 = 14_660

    private enum HoldDirection {
        case up
        case down
    }

    init() {
        setupClient()
        setupHIDDevice()
        setupPWMService()
    }

    deinit {
        cancelSubminimumController()
        if pwmService != 0 {
            IOObjectRelease(pwmService)
        }
        if let device = hidDevice {
            IOHIDDeviceClose(device, IOOptionBits(kIOHIDOptionsTypeNone))
        }
        if let manager = hidManager {
            IOHIDManagerClose(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        }
    }

    private func setupClient() {
        guard let bundle = Bundle(path: "/System/Library/PrivateFrameworks/CoreBrightness.framework"),
              bundle.load() else {
            print("[KeyboardEngine] Could not load CoreBrightness.framework")
            return
        }

        guard let kbcClass = NSClassFromString("KeyboardBrightnessClient") as? NSObject.Type else {
            print("[KeyboardEngine] KeyboardBrightnessClient class not found")
            return
        }

        let client = kbcClass.init()
        self.clientInstance = client
        refreshKeyboardIDs()
    }

    private func setupHIDDevice() {
        let manager = IOHIDManagerCreate(
            kCFAllocatorDefault,
            IOOptionBits(kIOHIDOptionsTypeNone)
        )
        let matching: [String: Any] = [
            kIOHIDVendorIDKey as String: 0x05ac,
            kIOHIDPrimaryUsagePageKey as String: 0xff00,
            kIOHIDPrimaryUsageKey as String: 0x0f
        ]

        IOHIDManagerSetDeviceMatching(manager, matching as CFDictionary)
        guard IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone)) == kIOReturnSuccess,
              let devices = IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice>,
              let device = devices.first,
              IOHIDDeviceOpen(device, IOOptionBits(kIOHIDOptionsTypeNone)) == kIOReturnSuccess else {
            IOHIDManagerClose(manager, IOOptionBits(kIOHIDOptionsTypeNone))
            print("[KeyboardEngine] Direct HID keyboard-backlight device unavailable; using CoreBrightness fallback")
            return
        }

        hidManager = manager
        hidDevice = device
        print("[KeyboardEngine] Direct HID keyboard-backlight control enabled")
    }

    private func setupPWMService() {
        pwmService = IOServiceGetMatchingService(
            kIOMainPortDefault,
            IOServiceNameMatching("kbd-backlight")
        )

        if pwmService == 0 {
            print("[KeyboardEngine] kbd-backlight PWM telemetry unavailable")
        } else {
            print("[KeyboardEngine] kbd-backlight PWM telemetry enabled")
        }
    }

    func refreshKeyboardIDs() {
        guard let client = clientInstance else { return }
        if client.responds(to: copyIDsSel) {
            if let idsUnmanaged = client.perform(copyIDsSel)?.takeUnretainedValue() as? [NSNumber] {
                self.keyboardIDs = idsUnmanaged.map { $0.uint64Value }
                print("[KeyboardEngine] Found Keyboard IDs: \(self.keyboardIDs)")
            }
        }
        if keyboardIDs.isEmpty {
            keyboardIDs = [1, 0]
        }
    }

    // Disable macOS automatic ambient backlight override so fine manual values persist
    func setAutoBrightnessEnabled(_ enabled: Bool) {
        guard let client = clientInstance else { return }
        typealias SetAutoFunc = @convention(c) (AnyObject, Selector, Bool, UInt64) -> Bool
        typealias SuspendIdleFunc = @convention(c) (AnyObject, Selector, Bool, UInt64) -> Bool

        for kbID in keyboardIDs {
            if client.responds(to: enableAutoSel) {
                let methodIMP = client.method(for: enableAutoSel)
                let fn = unsafeBitCast(methodIMP, to: SetAutoFunc.self)
                _ = fn(client, enableAutoSel, enabled, kbID)
            }
            if client.responds(to: suspendIdleSel) {
                let methodIMP = client.method(for: suspendIdleSel)
                let fn = unsafeBitCast(methodIMP, to: SuspendIdleFunc.self)
                _ = fn(client, suspendIdleSel, !enabled, kbID)
            }
        }

        if enabled {
            cancelSubminimumController()
            lastRequestedBrightness = nil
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
        if let lastRequestedBrightness {
            return lastRequestedBrightness
        }

        guard let client = clientInstance else { return 0.0 }
        typealias GetBrightnessFunc = @convention(c) (AnyObject, Selector, UInt64) -> Float

        for kbID in keyboardIDs {
            if client.responds(to: getBrightnessSel) {
                let methodIMP = client.method(for: getBrightnessSel)
                let fn = unsafeBitCast(methodIMP, to: GetBrightnessFunc.self)
                let val = fn(client, getBrightnessSel, kbID)
                if val >= 0 {
                    return val
                }
            }
        }
        return 0.0
    }

    // Set brightness (level between 0.0000 and 1.0000)
    @discardableResult
    func setBrightness(_ level: Float, disableAuto: Bool = true) -> Bool {
        guard clientInstance != nil else { return false }

        if disableAuto {
            setAutoBrightnessEnabled(false)
        }

        let clampedLevel = max(0.0, min(1.0, level))

        // Static values below the macOS minimum are clamped by the firmware.
        // For 0.1%...1.0%, hold a real intermediate PWM step inside the
        // hardware fade between off and the macOS minimum.
        if clampedLevel > 0, clampedLevel <= 0.01, pwmService != 0 {
            let step = max(1, min(10, Int((clampedLevel * 1_000).rounded())))
            lastRequestedBrightness = Float(step) / 1_000
            startSubminimumController(step: step)
            return true
        }

        cancelSubminimumController()

        let coreBrightnessSuccess: Bool
        if clampedLevel <= 0 {
            // Prime the minimum before switching off. This leaves the PWM
            // controller in the same known state used by the sub-minimum path.
            _ = setCoreBrightness(macOSMinimum, fadeSpeed: levelChangeFadeSpeed)
            coreBrightnessSuccess = setCoreBrightness(0, fadeSpeed: levelChangeFadeSpeed)
        } else {
            coreBrightnessSuccess = setCoreBrightness(
                clampedLevel,
                fadeSpeed: levelChangeFadeSpeed
            )
        }

        if coreBrightnessSuccess {
            lastRequestedBrightness = clampedLevel
        }

        return coreBrightnessSuccess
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
                }
            } else if client.responds(to: setBrightnessSel) {
                let fn = unsafeBitCast(
                    client.method(for: setBrightnessSel),
                    to: SetBrightnessFunc.self
                )
                if fn(client, setBrightnessSel, level, kbID) {
                    success = true
                }
            }
        }

        print(String(
            format: "[KeyboardEngine] CoreBrightness %.5f fade=%d success=%@",
            level,
            fadeSpeed,
            String(success)
        ))
        return success
    }

    private func startSubminimumController(step: Int) {
        cancelSubminimumController()
        controllerGeneration &+= 1
        let generation = controllerGeneration

        targetPWM = step + 2
        adaptiveUpDuration = baseUpDuration
        holdDirection = .down

        // Reset the firmware's transition state before entering the hidden PWM
        // range.
        _ = setCoreBrightness(macOSMinimum, fadeSpeed: levelChangeFadeSpeed)
        _ = setCoreBrightness(0, fadeSpeed: levelChangeFadeSpeed)

        print("[KeyboardEngine] Sub-minimum step \(step), target PWM \(targetPWM)")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { [weak self] in
            guard let self, self.controllerGeneration == generation else { return }
            self.beginPrecisionTransition(generation: generation)
        }
    }

    private func beginPrecisionTransition(generation: UInt64) {
        guard controllerGeneration == generation else { return }

        _ = setCoreBrightness(macOSMinimum, fadeSpeed: transitionFadeSpeed)

        let timer = DispatchSource.makeTimerSource(queue: .main)
        timer.schedule(deadline: .now() + 0.05, repeating: 0.05)
        timer.setEventHandler { [weak self, weak timer] in
            guard let self,
                  self.controllerGeneration == generation else {
                timer?.cancel()
                return
            }

            guard let highPeriod = self.readHighPeriod() else { return }
            print("[KeyboardEngine] Precision PWM \(highPeriod)/\(self.targetPWM)")
            guard highPeriod >= self.targetPWM else { return }

            timer?.cancel()
            self.precisionTimer = nil
            self.adaptiveUpDuration = self.baseUpDuration
            _ = self.setCoreBrightness(0, fadeSpeed: self.holdFadeSpeed)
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
                self.correctUpDurationFromPWM()
                _ = self.setCoreBrightness(
                    self.macOSMinimum,
                    fadeSpeed: self.holdFadeSpeed
                )
                self.holdDirection = .up
            case .up:
                _ = self.setCoreBrightness(0, fadeSpeed: self.holdFadeSpeed)
                self.holdDirection = .down
            }

            self.scheduleReversal(generation: generation)
        }

        reversalWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: workItem)
    }

    private func correctUpDurationFromPWM() {
        guard let highPeriod = readHighPeriod() else { return }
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

        print(String(
            format: "[KeyboardEngine] Hold PWM %d/%d, up %.3fs",
            highPeriod,
            targetPWM,
            adaptiveUpDuration
        ))
    }

    private func readHighPeriod() -> Int? {
        guard pwmService != 0,
              let value = IORegistryEntryCreateCFProperty(
                pwmService,
                "high-period" as CFString,
                kCFAllocatorDefault,
                0
              )?.takeRetainedValue() as? NSNumber else {
            return nil
        }
        return value.intValue
    }

    private func cancelSubminimumController() {
        controllerGeneration &+= 1
        precisionTimer?.setEventHandler {}
        precisionTimer?.cancel()
        precisionTimer = nil
        reversalWorkItem?.cancel()
        reversalWorkItem = nil
    }

    // Kept as a diagnostic fallback for machines without kbd-backlight
    // telemetry. Static HID values are not used for the sub-minimum controller.
    private func setDirectHIDBrightness(_ level: Float) -> Bool {
        guard let device = hidDevice else { return false }

        let rawLevel: UInt32
        if level <= 0 {
            rawLevel = 0
        } else {
            // Do not clamp to the descriptor's declared minimum (100).
            // Examples: 0.1% -> 15, 0.5% -> 73, 1.0% -> 147.
            rawLevel = max(
                1,
                UInt32((min(1, level) * Float(hidMaximumRaw)).rounded())
            )
        }

        // Apple requires the report ID both as an argument and as byte 0.
        // Bytes 1...8 contain two little-endian UInt32 fields:
        // target luminance and transition duration (0 = immediate).
        var report = [UInt8](repeating: 0, count: 9)
        report[0] = 1
        withUnsafeBytes(of: rawLevel.littleEndian) {
            report.replaceSubrange(1..<5, with: $0)
        }

        let result = report.withUnsafeMutableBytes { bytes in
            IOHIDDeviceSetReport(
                device,
                kIOHIDReportTypeFeature,
                1,
                bytes.baseAddress!.assumingMemoryBound(to: UInt8.self),
                bytes.count
            )
        }

        if result != kIOReturnSuccess {
            print(String(format: "[KeyboardEngine] HID report failed: 0x%08x", result))
            return false
        }

        print(String(
            format: "[KeyboardEngine] HID brightness %.4f -> raw %u",
            level,
            rawLevel
        ))
        return true
    }
}
