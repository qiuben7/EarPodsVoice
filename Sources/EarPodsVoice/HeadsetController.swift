import Foundation
import AppKit
import IOKit
import IOKit.hid
import CoreGraphics
import ApplicationServices
import MediaPlayer

// Claims macOS mediaremoted Now Playing focus while EarPodsVoice owns the headset,
// so headset Play/Pause (which bypasses CGEventTap via mediaremoted) never triggers background videos.
final class MediaRemoteSink {
    private var targetsInstalled = false
    private var active = false

    func activate() {
        let cc = MPRemoteCommandCenter.shared()
        if !targetsInstalled {
            targetsInstalled = true
            cc.playCommand.addTarget { _ in
                AppLog.write("MPRCC swallow play")
                return .success
            }
            cc.pauseCommand.addTarget { _ in
                AppLog.write("MPRCC swallow pause")
                return .success
            }
            cc.togglePlayPauseCommand.addTarget { _ in
                AppLog.write("MPRCC swallow togglePlayPause")
                return .success
            }
            cc.nextTrackCommand.addTarget { _ in
                AppLog.write("MPRCC swallow nextTrack")
                return .success
            }
            cc.previousTrackCommand.addTarget { _ in
                AppLog.write("MPRCC swallow previousTrack")
                return .success
            }
        }
        cc.playCommand.isEnabled = true
        cc.pauseCommand.isEnabled = true
        cc.togglePlayPauseCommand.isEnabled = true
        cc.nextTrackCommand.isEnabled = true
        cc.previousTrackCommand.isEnabled = true
        active = true
        claimNowPlaying()
    }

    func claimNowPlaying() {
        guard active else { return }
        let center = MPNowPlayingInfoCenter.default()
        center.nowPlayingInfo = [
            MPMediaItemPropertyTitle: "EarPodsVoice",
            MPMediaItemPropertyPlaybackDuration: 0,
            MPNowPlayingInfoPropertyPlaybackRate: 0.0
        ]
        // Brief playing -> paused transition makes mediaremoted switch Now Playing focus to us
        center.playbackState = .playing
        center.playbackState = .paused
    }

    func deactivate() {
        guard active else { return }
        active = false
        let cc = MPRemoteCommandCenter.shared()
        cc.playCommand.isEnabled = false
        cc.pauseCommand.isEnabled = false
        cc.togglePlayPauseCommand.isEnabled = false
        cc.nextTrackCommand.isEnabled = false
        cc.previousTrackCommand.isEnabled = false
        let center = MPNowPlayingInfoCenter.default()
        center.nowPlayingInfo = nil
        center.playbackState = .stopped
        AppLog.write("MPRCC deactivated")
    }
}

enum AppLog {
    static let logPath = "/tmp/EarPodsVoice.log"
    private static let lock = NSLock()

    static func write(_ message: String) {
        lock.lock()
        defer { lock.unlock() }
        let ts = ISO8601DateFormatter().string(from: Date())
        let line = "[\(ts)] \(message)\n"
        let url = URL(fileURLWithPath: logPath)
        if !FileManager.default.fileExists(atPath: logPath) {
            FileManager.default.createFile(atPath: logPath, contents: nil)
        }
        if let handle = try? FileHandle(forWritingTo: url) {
            handle.seekToEndOfFile()
            if let data = line.data(using: .utf8) {
                handle.write(data)
            }
            try? handle.close()
        }
    }
}

final class HeadsetController {
    static let kUsageVolumeUp: UInt32 = 0xE9
    static let kUsageVolumeDown: UInt32 = 0xEA
    static let kUsagePlayPause: UInt32 = 0xCD

    var config: AppConfig = AppConfig.load()
    var headsetConnected: Bool = false
    var headsetSeized: Bool = false
    var lastSeizeError: String? = nil
    var voiceActive: Bool = false
    var lastEventSummary: String = "Idle"
    var onStateChange: (() -> Void)?

    private var devices: [IOHIDDevice] = []
    private var manager: IOHIDManager?
    private var mediaKeyTap: CFMachPort?
    private var mediaKeyTapSource: CFRunLoopSource?
    private let mediaRemoteSink = MediaRemoteSink()
    private var centerIsDown: Bool = false
    private var centerHoldTimer: DispatchWorkItem?
    private var holdToggleArmed: Bool = false
    private var globalKeyMonitor: Any?

    var axTrusted: Bool { AXIsProcessTrusted() }
    var postEventGranted: Bool { CGPreflightPostEventAccess() }
    var accessibilityGranted: Bool { axTrusted || postEventGranted }
    var hidGranted: Bool { IOHIDCheckAccess(kIOHIDRequestTypeListenEvent) == kIOHIDAccessTypeGranted }
    var permissionsReady: Bool { accessibilityGranted && hidGranted }

    private func notifyChange() {
        DispatchQueue.main.async { [weak self] in
            self?.onStateChange?()
        }
    }

    func start() {
        AppLog.write("START pid=\(ProcessInfo.processInfo.processIdentifier) bundle=\(Bundle.main.bundlePath) ax=\(axTrusted) postEvent=\(postEventGranted) hid=\(hidGranted) enabled=\(config.enabled) center=\(config.centerAction.rawValue)")
        openHIDManager()
        installMediaKeyTapIfNeeded()

        if globalKeyMonitor == nil {
            globalKeyMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.keyDown]) { [weak self] ev in
                guard let self = self, self.voiceActive else { return }
                // Resync if user cancels or submits via physical Esc (53) or Return (36)
                if ev.keyCode == 53 || ev.keyCode == 36 {
                    self.voiceActive = false
                    if self.config.triggerProtocol == .hold {
                        // Ensure synthetic held modifier (e.g. Fn) is cleanly released
                        EventInjector.shared.postKeyState(key: self.config.triggerKey, down: false)
                    }
                    AppLog.write("RESYNC external keyCode=\(ev.keyCode)")
                    self.lastEventSummary = "Ended via keyboard"
                    self.notifyChange()
                }
            }
        }
        notifyChange()
    }

    private func openHIDManager() {
        if let old = manager {
            IOHIDManagerUnscheduleFromRunLoop(old, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
            IOHIDManagerClose(old, IOOptionBits(kIOHIDOptionsTypeNone))
            manager = nil
        }
        devices.removeAll()
        headsetConnected = false
        headsetSeized = false

        let mgr = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        self.manager = mgr

        // Match ONLY the 3.5mm wired headset HID device (never touch keyboard or mouse)
        let matchDict: [String: Any] = [
            kIOHIDTransportKey as String: "Audio",
            kIOHIDProductKey as String: "Headset"
        ]
        IOHIDManagerSetDeviceMatching(mgr, matchDict as CFDictionary)

        let ctx = Unmanaged.passUnretained(self).toOpaque()
        let matchCb: IOHIDDeviceCallback = { context, _, _, device in
            guard let context = context else { return }
            Unmanaged<HeadsetController>.fromOpaque(context).takeUnretainedValue().onDeviceMatched(device)
        }
        let removeCb: IOHIDDeviceCallback = { context, _, _, device in
            guard let context = context else { return }
            Unmanaged<HeadsetController>.fromOpaque(context).takeUnretainedValue().onDeviceRemoved(device)
        }

        IOHIDManagerRegisterDeviceMatchingCallback(mgr, matchCb, ctx)
        IOHIDManagerRegisterDeviceRemovalCallback(mgr, removeCb, ctx)
        IOHIDManagerScheduleWithRunLoop(mgr, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
        let openRet = IOHIDManagerOpen(mgr, IOOptionBits(kIOHIDOptionsTypeNone))
        AppLog.write("IOHIDManagerOpen ret=0x\(String(UInt32(bitPattern: openRet), radix: 16))")
    }

    func requestPermissions() {
        requestAccessibilityPermission()
        requestInputMonitoringPermission()
    }

    func requestAccessibilityPermission() {
        let opts = [kAXTrustedCheckOptionPrompt.takeUnretainedValue() as String: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(opts)
        _ = CGRequestPostEventAccess()
        notifyChange()
    }

    func requestInputMonitoringPermission() {
        _ = CGRequestListenEventAccess()
        _ = IOHIDRequestAccess(kIOHIDRequestTypeListenEvent)
        notifyChange()
    }

    private func onDeviceMatched(_ device: IOHIDDevice) {
        let product = IOHIDDeviceGetProperty(device, kIOHIDProductKey as CFString) as? String ?? ""
        let transport = IOHIDDeviceGetProperty(device, kIOHIDTransportKey as CFString) as? String ?? ""
        AppLog.write("MATCH product=\(product) transport=\(transport)")
        guard product == "Headset" && transport == "Audio" else { return }

        if !devices.contains(where: { $0 === device }) {
            devices.append(device)
        }
        headsetConnected = true
        if config.enabled {
            seizeDevice(device)
            syncMediaRemoteSink()
        }
        notifyChange()
    }

    private func onDeviceRemoved(_ device: IOHIDDevice) {
        let product = IOHIDDeviceGetProperty(device, kIOHIDProductKey as CFString) as? String ?? ""
        let transport = IOHIDDeviceGetProperty(device, kIOHIDTransportKey as CFString) as? String ?? ""
        guard product == "Headset" && transport == "Audio" else { return }

        AppLog.write("REMOVED product=\(product)")
        stopVoice(reason: "Headset unplugged")
        devices.removeAll { $0 === device }
        headsetConnected = !devices.isEmpty
        headsetSeized = headsetConnected && config.enabled
        syncMediaRemoteSink()
        notifyChange()
    }

    private func seizeDevice(_ device: IOHIDDevice) {
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        let inputCb: IOHIDValueCallback = { context, _, _, value in
            guard let context = context else { return }
            let me = Unmanaged<HeadsetController>.fromOpaque(context).takeUnretainedValue()
            let elem = IOHIDValueGetElement(value)
            let page = IOHIDElementGetUsagePage(elem)
            let usage = IOHIDElementGetUsage(elem)
            let intVal = IOHIDValueGetIntegerValue(value)
            me.handleInput(usagePage: page, usage: usage, pressed: intVal != 0)
        }

        let ret = IOHIDDeviceOpen(device, IOOptionBits(kIOHIDOptionsTypeSeizeDevice))
        let hex = String(UInt32(bitPattern: ret), radix: 16)
        AppLog.write("SEIZE ret=0x\(hex) ok=\(ret == kIOReturnSuccess)")
        if ret == kIOReturnSuccess {
            IOHIDDeviceRegisterInputValueCallback(device, inputCb, ctx)
            IOHIDDeviceScheduleWithRunLoop(device, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
            headsetSeized = true
            lastSeizeError = nil
        } else {
            headsetSeized = false
            if ret == kIOReturnExclusiveAccess {
                lastSeizeError = L10n.t("被占用（请停掉 InShell 旧插件）", "Busy (close old plugin)")
            } else if ret == kIOReturnNotPermitted {
                lastSeizeError = L10n.t("权限不足（请重开输入监控并重启）", "Not permitted (Input Monitoring)")
            } else {
                lastSeizeError = "0x\(hex)"
            }
        }
    }

    private func unseizeAll() {
        stopVoice(reason: "Paused")
        for dev in devices {
            IOHIDDeviceUnscheduleFromRunLoop(dev, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
            IOHIDDeviceClose(dev, IOOptionBits(kIOHIDOptionsTypeNone))
        }
        headsetSeized = false
    }

    private func installMediaKeyTapIfNeeded() {
        guard mediaKeyTap == nil else { return }
        guard accessibilityGranted else {
            AppLog.write("MEDIA_TAP skip (ax=false)")
            return
        }
        let mask: CGEventMask = 1 << 14 // NX_SYSDEFINED (media keys)
        let ctx = Unmanaged.passUnretained(self).toOpaque()
        let callback: CGEventTapCallBack = { _, type, event, refcon in
            guard let refcon = refcon else { return Unmanaged.passUnretained(event) }
            let me = Unmanaged<HeadsetController>.fromOpaque(refcon).takeUnretainedValue()
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                if let tap = me.mediaKeyTap {
                    CGEvent.tapEnable(tap: tap, enable: true)
                    AppLog.write("MEDIA_TAP re-enabled")
                }
                return Unmanaged.passUnretained(event)
            }
            guard type.rawValue == 14 else {
                return Unmanaged.passUnretained(event)
            }
            // Let EarPodsVoice's own intentional media keys pass through
            if event.getIntegerValueField(.eventSourceUserData) == EventInjector.syntheticEventTag {
                return Unmanaged.passUnretained(event)
            }
            guard me.config.enabled && me.headsetConnected else {
                return Unmanaged.passUnretained(event)
            }
            guard let nsEvent = NSEvent(cgEvent: event), nsEvent.subtype.rawValue == 8 else {
                return Unmanaged.passUnretained(event)
            }
            let keyCode = (nsEvent.data1 & 0xFFFF0000) >> 16
            let shouldSwallow: Bool
            switch keyCode {
            case 16: // Play / Pause
                shouldSwallow = (me.config.centerAction != .passthrough)
            case 0:  // Volume +
                shouldSwallow = (me.config.volUpAction != .volume)
            case 1:  // Volume -
                shouldSwallow = (me.config.volDownAction != .volume)
            default:
                shouldSwallow = false
            }
            if shouldSwallow {
                AppLog.write("MEDIA_TAP swallow keyCode=\(keyCode)")
                return nil
            }
            return Unmanaged.passUnretained(event)
        }

        guard let tap = CGEvent.tapCreate(
            tap: .cghidEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: callback,
            userInfo: ctx
        ) else {
            AppLog.write("MEDIA_TAP create FAILED")
            return
        }
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        self.mediaKeyTap = tap
        self.mediaKeyTapSource = source
        AppLog.write("MEDIA_TAP installed ok=true")
    }

    private func teardownMediaKeyTap() {
        if let tap = mediaKeyTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
            mediaKeyTap = nil
        }
        if let src = mediaKeyTapSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), src, .commonModes)
            mediaKeyTapSource = nil
        }
    }

    private func syncMediaRemoteSink() {
        if config.enabled && headsetConnected && config.centerAction != .passthrough {
            mediaRemoteSink.activate()
        } else {
            mediaRemoteSink.deactivate()
        }
    }

    func applyEnabledState() {
        AppLog.write("APPLY_ENABLED enabled=\(config.enabled) devices=\(devices.count) hid=\(hidGranted) ax=\(accessibilityGranted)")
        installMediaKeyTapIfNeeded()
        if config.enabled {
            if devices.isEmpty {
                openHIDManager()
            } else {
                for dev in devices { seizeDevice(dev) }
            }
        } else {
            unseizeAll()
        }
        syncMediaRemoteSink()
        notifyChange()
    }

    private func startVoice() {
        guard !voiceActive else { return }
        voiceActive = true
        EventInjector.shared.postTriggerStart(protocol: config.triggerProtocol, key: config.triggerKey)
        lastEventSummary = "Recording..."
        notifyChange()
    }

    private func stopVoice(reason: String) {
        centerHoldTimer?.cancel()
        centerHoldTimer = nil
        holdToggleArmed = false
        if voiceActive {
            voiceActive = false
            EventInjector.shared.postTriggerStop(protocol: config.triggerProtocol, key: config.triggerKey)
            lastEventSummary = reason
            notifyChange()
        }
    }

    private func handleInput(usagePage: UInt32, usage: UInt32, pressed: Bool) {
        AppLog.write("INPUT page=0x\(String(usagePage, radix: 16)) usage=0x\(String(usage, radix: 16)) pressed=\(pressed) enabled=\(config.enabled)")
        guard config.enabled, usagePage == 0x0C else { return }
        switch usage {
        case Self.kUsagePlayPause:
            if pressed && config.centerAction != .passthrough {
                mediaRemoteSink.claimNowPlaying()
            }
            handleCenter(pressed: pressed)
        case Self.kUsageVolumeUp:
            if pressed { handleVolUp() }
        case Self.kUsageVolumeDown:
            if pressed { handleVolDown() }
        default:
            break
        }
    }

    private func handleCenter(pressed: Bool) {
        switch config.centerAction {
        case .passthrough:
            if pressed && !centerIsDown {
                centerIsDown = true
                EventInjector.shared.postMediaKey(16)
                lastEventSummary = "Play / Pause"
                notifyChange()
            } else if !pressed {
                centerIsDown = false
            }

        case .tapToggle:
            // Trigger on release (+60ms) so the 3.5mm TRRS mic line is no longer shorted to ground
            if pressed {
                centerIsDown = true
            } else if centerIsDown {
                centerIsDown = false
                if voiceActive {
                    stopVoice(reason: "Stopped via Center")
                } else {
                    DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(60)) { [weak self] in
                        self?.startVoice()
                    }
                }
            }

        case .holdToggle:
            if pressed {
                guard !centerIsDown else { return }
                centerIsDown = true
                if voiceActive { return }
                holdToggleArmed = false
                let item = DispatchWorkItem { [weak self] in
                    guard let self = self, self.centerIsDown else { return }
                    self.holdToggleArmed = true
                    self.lastEventSummary = "Release to record..."
                    self.notifyChange()
                }
                centerHoldTimer?.cancel()
                centerHoldTimer = item
                DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(config.holdMs), execute: item)
            } else if centerIsDown {
                centerIsDown = false
                centerHoldTimer?.cancel()
                centerHoldTimer = nil
                if voiceActive {
                    stopVoice(reason: "Stopped via Center")
                } else if holdToggleArmed {
                    holdToggleArmed = false
                    DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(60)) { [weak self] in
                        self?.startVoice()
                    }
                } else {
                    EventInjector.shared.postMediaKey(16)
                    lastEventSummary = "Play / Pause"
                    notifyChange()
                }
            }

        case .holdVoice:
            if pressed {
                guard !centerIsDown else { return }
                centerIsDown = true
                let item = DispatchWorkItem { [weak self] in
                    guard let self = self, self.centerIsDown else { return }
                    self.startVoice()
                }
                centerHoldTimer?.cancel()
                centerHoldTimer = item
                DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(config.holdMs), execute: item)
            } else if centerIsDown {
                centerIsDown = false
                centerHoldTimer?.cancel()
                centerHoldTimer = nil
                if voiceActive {
                    stopVoice(reason: "Stopped")
                } else {
                    EventInjector.shared.postMediaKey(16)
                    lastEventSummary = "Play / Pause"
                    notifyChange()
                }
            }
        }
    }

    private func handleVolUp() {
        switch config.volUpAction {
        case .send:
            if voiceActive {
                stopVoice(reason: "Stopped — review & press + to send")
            } else {
                EventInjector.shared.postRawKeyTap(virtualKey: 36) // Return
                lastEventSummary = "Sent (Return)"
                notifyChange()
            }
        case .sendDirect:
            if voiceActive {
                stopVoice(reason: "Stopping & sending...")
                DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(config.sendDelayMs)) {
                    EventInjector.shared.postRawKeyTap(virtualKey: 36)
                }
            } else {
                EventInjector.shared.postRawKeyTap(virtualKey: 36)
                lastEventSummary = "Sent (Return)"
                notifyChange()
            }
        case .volume:
            EventInjector.shared.postMediaKey(0)
            lastEventSummary = "Volume +"
            notifyChange()
        }
    }

    private func handleVolDown() {
        switch config.volDownAction {
        case .cancelClear:
            if voiceActive {
                EventInjector.shared.postRawKeyTap(virtualKey: 53) // Esc
                stopVoice(reason: "Cancelled")
            } else {
                EventInjector.shared.postRawKeyTap(virtualKey: 0, flags: .maskCommand) // Cmd+A
                DispatchQueue.main.asyncAfter(deadline: .now() + .milliseconds(50)) {
                    EventInjector.shared.postRawKeyTap(virtualKey: 51) // Delete
                }
                lastEventSummary = "Cleared input"
                notifyChange()
            }
        case .esc:
            EventInjector.shared.postRawKeyTap(virtualKey: 53)
            if voiceActive {
                stopVoice(reason: "Cancelled (Esc)")
            } else {
                lastEventSummary = "Esc"
                notifyChange()
            }
        case .volume:
            EventInjector.shared.postMediaKey(1)
            lastEventSummary = "Volume -"
            notifyChange()
        }
    }

    func runTestTrigger() {
        let proto = config.triggerProtocol
        let key = config.triggerKey
        lastEventSummary = "Testing trigger (2s)..."
        notifyChange()
        DispatchQueue.global(qos: .userInitiated).async {
            EventInjector.shared.postTriggerStart(protocol: proto, key: key)
            Thread.sleep(forTimeInterval: 2.0)
            EventInjector.shared.postTriggerStop(protocol: proto, key: key)
            DispatchQueue.main.async {
                self.lastEventSummary = "Test complete"
                self.notifyChange()
            }
        }
    }

    func shutdown() {
        stopVoice(reason: "Quit")
        // Defensively release held modifier key on exit so macOS/Gemini never sees a stuck Fn key
        if config.triggerProtocol == .hold && config.triggerKey.isModifierOnly && postEventGranted {
            EventInjector.shared.postKeyState(key: config.triggerKey, down: false)
        }
        mediaRemoteSink.deactivate()
        teardownMediaKeyTap()
        unseizeAll()
        if let mgr = manager {
            IOHIDManagerUnscheduleFromRunLoop(mgr, CFRunLoopGetMain(), CFRunLoopMode.defaultMode.rawValue)
            IOHIDManagerClose(mgr, IOOptionBits(kIOHIDOptionsTypeNone))
            manager = nil
        }
        if let mon = globalKeyMonitor {
            NSEvent.removeMonitor(mon)
            globalKeyMonitor = nil
        }
    }
}
