import Foundation
import AppKit
import CoreGraphics

final class EventInjector {
    static let shared = EventInjector()
    private init() {}

    func postTriggerStart(protocol proto: TriggerProtocol, key: TriggerKey) {
        switch proto {
        case .hold:
            postKeyState(key: key, down: true)
        case .toggle:
            postKeyTap(key: key)
        case .doubleTap:
            postDoubleTap(key: key)
        }
    }

    func postTriggerStop(protocol proto: TriggerProtocol, key: TriggerKey) {
        switch proto {
        case .hold:
            postKeyState(key: key, down: false)
        case .toggle:
            postKeyTap(key: key)
        case .doubleTap:
            postDoubleTap(key: key)
        }
    }

    func postKeyState(key: TriggerKey, down: Bool) {
        let src = CGEventSource(stateID: .hidSystemState)
        if key.isModifierOnly {
            guard let ev = CGEvent(keyboardEventSource: src, virtualKey: key.virtualKey, keyDown: down) else { return }
            ev.type = .flagsChanged
            ev.flags = down ? key.modifierFlags : []
            ev.post(tap: .cghidEventTap)
        } else {
            guard let ev = CGEvent(keyboardEventSource: src, virtualKey: key.virtualKey, keyDown: down) else { return }
            ev.flags = key.modifierFlags
            ev.post(tap: .cghidEventTap)
        }
    }

    func postKeyTap(key: TriggerKey) {
        postKeyState(key: key, down: true)
        usleep(35_000)
        postKeyState(key: key, down: false)
    }

    func postDoubleTap(key: TriggerKey) {
        postKeyTap(key: key)
        usleep(90_000)
        postKeyTap(key: key)
    }

    func postRawKeyTap(virtualKey: CGKeyCode, flags: CGEventFlags = []) {
        let src = CGEventSource(stateID: .hidSystemState)
        if let down = CGEvent(keyboardEventSource: src, virtualKey: virtualKey, keyDown: true) {
            down.flags = flags
            down.post(tap: .cghidEventTap)
        }
        if let up = CGEvent(keyboardEventSource: src, virtualKey: virtualKey, keyDown: false) {
            up.flags = flags
            up.post(tap: .cghidEventTap)
        }
    }

    static let syntheticEventTag: Int64 = 0x45505643 // "EPVC"

    // Standard macOS auxiliary media keys: 0 = Vol+, 1 = Vol-, 16 = Play/Pause
    func postMediaKey(_ keyType: Int32) {
        func send(down: Bool) {
            let flags = NSEvent.ModifierFlags(rawValue: down ? 0xa00 : 0xb00)
            let data1 = (Int(keyType) << 16) | ((down ? 0xa : 0xb) << 8)
            if let ev = NSEvent.otherEvent(
                with: .systemDefined,
                location: .zero,
                modifierFlags: flags,
                timestamp: 0,
                windowNumber: 0,
                context: nil,
                subtype: 8,
                data1: data1,
                data2: -1
            ), let cg = ev.cgEvent {
                cg.setIntegerValueField(.eventSourceUserData, value: Self.syntheticEventTag)
                cg.post(tap: .cghidEventTap)
            }
        }
        send(down: true)
        send(down: false)
    }
}
