import Carbon.HIToolbox
import CueCore
import Foundation
import os

private let hotkeyLogger = Logger(subsystem: "com.cue.promptlauncher", category: "HotkeyManager")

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

/// Registers a single system-wide hotkey via Carbon HIToolbox.
/// Advantages over NSEvent global monitors:
/// 1. Requires zero Accessibility or Input Monitoring permissions.
/// 2. Consumes the keystroke so Option+Space doesn't type a non-breaking space into the active field.
final class HotkeyManager {
    private var hotKeyRef: EventHotKeyRef?
    private var eventHandlerRef: EventHandlerRef?
    private var onTrigger: (() -> Void)?
    private(set) var currentSpec: HotkeySpec?

    private static let signature: OSType = 0x43554531 // "CUE1"
    private static let hotKeyIdentifier: UInt32 = 1

    init() {
        installEventHandler()
    }

    isolated deinit {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
        }
        if let eventHandlerRef {
            RemoveEventHandler(eventHandlerRef)
        }
    }

    @discardableResult
    func register(_ spec: HotkeySpec, handler: @escaping () -> Void) -> Bool {
        unregister()
        self.onTrigger = handler

        let hotKeyID = EventHotKeyID(signature: Self.signature, id: Self.hotKeyIdentifier)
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
            hotkeyLogger.error("Failed to register hotkey \(spec.displayString, privacy: .public), status=\(status)")
            return false
        }

        self.hotKeyRef = newRef
        self.currentSpec = spec
        hotkeyLogger.info("Registered global hotkey: \(spec.displayString, privacy: .public)")
        return true
    }

    func unregister() {
        if let hotKeyRef {
            UnregisterEventHotKey(hotKeyRef)
            self.hotKeyRef = nil
        }
    }

    func suspend() {
        unregister()
    }

    @discardableResult
    func resume() -> Bool {
        guard let currentSpec, let onTrigger else { return false }
        return register(currentSpec, handler: onTrigger)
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
                      hotKeyID.id == HotkeyManager.hotKeyIdentifier else {
                    return OSStatus(eventNotHandledErr)
                }

                let manager = Unmanaged<HotkeyManager>.fromOpaque(userData).takeUnretainedValue()
                if Thread.isMainThread {
                    MainActor.assumeIsolated {
                        manager.onTrigger?()
                    }
                } else {
                    DispatchQueue.main.async {
                        manager.onTrigger?()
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
