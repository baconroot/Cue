import Carbon.HIToolbox
import CueCore
import Foundation
import os

private let hotkeyLogger = Logger(subsystem: "com.cue.promptlauncher", category: "HotkeyManager")

enum HotkeyAction: UInt32, CaseIterable, Hashable {
    case togglePanel = 1
    case captureSelection = 2
}

extension HotkeyModifiers {
    var carbonFlags: UInt32 {
        var flags: UInt32 = 0
        if contains(.command) { flags |= UInt32(cmdKey) }
        if contains(.option)  { flags |= UInt32(optionKey) }
        if contains(.control) { flags |= UInt32(controlKey) }
        if contains(.shift)   { flags |= UInt32(shiftKey) }
        return flags
    }
}

/// Registers system-wide hotkeys via Carbon HIToolbox.
/// Advantages over NSEvent global monitors:
/// 1. Requires zero Accessibility or Input Monitoring permissions.
/// 2. Consumes the keystroke so Option+Space / Option+Shift+C won't type into the active field.
final class HotkeyManager {
    private struct Registration {
        var spec: HotkeySpec
        var ref: EventHotKeyRef?
        var handler: () -> Void
    }

    private var registrations: [HotkeyAction: Registration] = [:]
    private var eventHandlerRef: EventHandlerRef?

    private static let signature: OSType = 0x43554531 // "CUE1"

    init() {
        installEventHandler()
    }

    isolated deinit {
        unregisterAll()
        if let eventHandlerRef {
            RemoveEventHandler(eventHandlerRef)
        }
    }

    @discardableResult
    func register(
        _ spec: HotkeySpec,
        for action: HotkeyAction,
        handler: @escaping () -> Void
    ) -> Bool {
        unregisterRef(for: action)

        var registration = Registration(spec: spec, ref: nil, handler: handler)
        let ok = bindCarbonHotkey(spec, for: action, into: &registration)
        registrations[action] = registration
        return ok
    }

    func unregister(_ action: HotkeyAction) {
        unregisterRef(for: action)
        registrations.removeValue(forKey: action)
    }

    func unregisterAll() {
        for action in Array(registrations.keys) {
            unregisterRef(for: action)
        }
        registrations.removeAll()
    }

    /// Temporarily unregisters all Carbon hotkeys (e.g. while recording a new shortcut)
    /// while retaining their specs and handlers for `resumeAll()`.
    func suspendAll() {
        for action in Array(registrations.keys) {
            unregisterRef(for: action)
        }
    }

    /// Re-registers all suspended hotkeys and returns any actions that failed to register.
    @discardableResult
    func resumeAll() -> Set<HotkeyAction> {
        var failed: Set<HotkeyAction> = []
        for action in Array(registrations.keys) {
            guard var reg = registrations[action] else { continue }
            unregisterRef(for: action)
            if !bindCarbonHotkey(reg.spec, for: action, into: &reg) {
                failed.insert(action)
            }
            registrations[action] = reg
        }
        return failed
    }

    private func bindCarbonHotkey(
        _ spec: HotkeySpec,
        for action: HotkeyAction,
        into registration: inout Registration
    ) -> Bool {
        let hotKeyID = EventHotKeyID(signature: Self.signature, id: action.rawValue)
        var newRef: EventHotKeyRef?
        let status = RegisterEventHotKey(
            spec.keyCode,
            spec.modifiers.carbonFlags,
            hotKeyID,
            GetApplicationEventTarget(),
            0,
            &newRef
        )

        guard status == noErr, let newRef else {
            hotkeyLogger.error("Failed to register hotkey \(spec.displayString, privacy: .public) for action \(action.rawValue), status=\(status)")
            registration.ref = nil
            return false
        }

        registration.ref = newRef
        hotkeyLogger.info("Registered global hotkey \(spec.displayString, privacy: .public) for action \(action.rawValue)")
        return true
    }

    private func unregisterRef(for action: HotkeyAction) {
        if let ref = registrations[action]?.ref {
            UnregisterEventHotKey(ref)
            registrations[action]?.ref = nil
        }
    }

    private func installEventHandler() {
        var eventSpec = EventTypeSpec(
            eventClass: OSType(kEventClassKeyboard),
            eventKind: UInt32(kEventHotKeyPressed)
        )

        let userData = Unmanaged.passUnretained(self).toOpaque()
        var handlerRef: EventHandlerRef?

        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            { _, eventRef, userData in
                guard let userData, let eventRef else { return OSStatus(eventNotHandledErr) }

                var hotKeyID = EventHotKeyID()
                let paramStatus = GetEventParameter(
                    eventRef,
                    EventParamName(kEventParamDirectObject),
                    EventParamType(typeEventHotKeyID),
                    nil,
                    MemoryLayout<EventHotKeyID>.size,
                    nil,
                    &hotKeyID
                )

                guard paramStatus == noErr,
                      hotKeyID.signature == HotkeyManager.signature,
                      let action = HotkeyAction(rawValue: hotKeyID.id) else {
                    return OSStatus(eventNotHandledErr)
                }

                let manager = Unmanaged<HotkeyManager>.fromOpaque(userData).takeUnretainedValue()
                if Thread.isMainThread {
                    MainActor.assumeIsolated {
                        manager.registrations[action]?.handler()
                    }
                } else {
                    DispatchQueue.main.async {
                        manager.registrations[action]?.handler()
                    }
                }
                return noErr
            },
            1,
            &eventSpec,
            userData,
            &handlerRef
        )

        if status == noErr {
            self.eventHandlerRef = handlerRef
        } else {
            hotkeyLogger.error("Failed to install Carbon event handler, status=\(status)")
        }
    }
}
