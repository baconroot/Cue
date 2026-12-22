import AppKit
import ApplicationServices
import CueCore
import Foundation
import os

private let pasteLogger = Logger(subsystem: "com.cue.promptlauncher", category: "PasteEngine")

enum PasteOutcome: Equatable {
    case pasted
    case copiedOnly
    case copiedNeedsAccessibility
}

enum SelectionCaptureOutcome: Equatable {
    case captured(String)
    case noSelection
    case needsAccessibility
}

/// Inserts selected prompt text into the previously active application's input field
/// and captures currently selected text from any foreground application without polluting the clipboard.
final class PasteEngine {
    private enum ClipboardBackup {
        case empty
        case items([[NSPasteboard.PasteboardType: Data]])
        case skippedTooLarge
    }

    private var restoreTask: Task<Void, Never>?
    private static let maxItemBytes = 25 * 1024 * 1024 // 25 MB safety cap

    static var isAccessibilityTrusted: Bool {
        AXIsProcessTrusted()
    }

    static func requestAccessibilityPermission(openSettings: Bool = true) {
        let promptKey = "AXTrustedCheckOptionPrompt"
        let options = [promptKey: true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)

        if openSettings,
           let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    func currentClipboardText() -> String? {
        NSPasteboard.general.string(forType: .string)
    }

    func performInsert(
        text: String,
        targetApp: NSRunningApplication?,
        forceCopyOnly: Bool,
        settings: AppSettings,
        dismissPanel: @escaping () -> Void
    ) async -> PasteOutcome {
        // Cancel any pending restore from a rapid previous paste so it never races this one.
        restoreTask?.cancel()
        restoreTask = nil

        let pasteboard = NSPasteboard.general

        if forceCopyOnly || !settings.autoPaste {
            writeText(text, to: pasteboard)
            dismissPanel()
            return .copiedOnly
        }

        guard Self.isAccessibilityTrusted else {
            writeText(text, to: pasteboard)
            dismissPanel()
            return .copiedNeedsAccessibility
        }

        let backup: ClipboardBackup? = settings.restoreClipboard ? captureBackup(from: pasteboard) : nil
        let writtenChangeCount = writeText(text, to: pasteboard)

        dismissPanel()

        // If our app somehow became active (e.g. opened via menu bar or editor), hand focus back explicitly.
        if let targetApp,
           !targetApp.isTerminated,
           NSWorkspace.shared.frontmostApplication?.processIdentifier != targetApp.processIdentifier {
            targetApp.activate()
        }

        // Wait briefly for key window focus to settle in native, browser, and Electron apps.
        try? await Task.sleep(for: .milliseconds(50))

        let posted = synthesizeCommandKey(0x09) // kVK_ANSI_V
        if !posted {
            pasteLogger.error("CGEvent Cmd+V synthesis returned false; keeping text on clipboard")
            return .copiedOnly
        }

        if let backup {
            let delayMs = max(200, settings.restoreDelayMs)
            restoreTask = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(delayMs))
                guard !Task.isCancelled, let self else { return }
                let pb = NSPasteboard.general
                guard pb.changeCount == writtenChangeCount else {
                    pasteLogger.debug("Skipping clipboard restore because user modified clipboard")
                    return
                }
                self.restoreBackup(backup, to: pb)
            }
        }

        return .pasted
    }

    /// Captures the currently selected text from the active foreground application.
    /// Uses silent Cmd+C + immediate clipboard restore (preserving multi-paragraph web/Electron selections),
    /// with Accessibility `kAXSelectedTextAttribute` as fallback.
    func captureSelectedText() async -> SelectionCaptureOutcome {
        guard Self.isAccessibilityTrusted else {
            return .needsAccessibility
        }

        // Prevent a delayed paste restore from racing with capture.
        restoreTask?.cancel()
        restoreTask = nil

        let pasteboard = NSPasteboard.general
        let backup = captureBackup(from: pasteboard)
        let initialChangeCount = pasteboard.changeCount

        // Wait briefly for the user to release the capture hotkey's modifier keys so they don't bleed into Cmd+C.
        await waitForPhysicalModifiersRelease(maxWaitMs: 260)

        var capturedText: String?
        var clipboardChanged = false

        if synthesizeCommandKey(0x08) { // kVK_ANSI_C
            let pollStepMs = 15
            var waited = 0
            while waited < 260 {
                try? await Task.sleep(for: .milliseconds(pollStepMs))
                waited += pollStepMs
                if pasteboard.changeCount != initialChangeCount {
                    clipboardChanged = true
                    if let text = pasteboard.string(forType: .string),
                       !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        capturedText = text
                        break
                    }
                }
            }
        }

        if clipboardChanged {
            restoreBackup(backup, to: pasteboard)
        }

        if let capturedText {
            return .captured(capturedText)
        }

        if let axText = readSelectedTextViaAccessibility() {
            return .captured(axText)
        }

        return .noSelection
    }

    @discardableResult
    private func writeText(_ text: String, to pasteboard: NSPasteboard) -> Int {
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        return pasteboard.changeCount
    }

    private func captureBackup(from pasteboard: NSPasteboard) -> ClipboardBackup {
        guard let pbItems = pasteboard.pasteboardItems, !pbItems.isEmpty else {
            return .empty
        }

        var capturedItems: [[NSPasteboard.PasteboardType: Data]] = []
        var totalBytes = 0

        for item in pbItems {
            var typeMap: [NSPasteboard.PasteboardType: Data] = [:]
            for type in item.types {
                // Skip dynamic file promise / transient markers that don't round-trip cleanly.
                if type.rawValue.hasPrefix("com.apple.pasteboard.promised") {
                    continue
                }
                if let data = item.data(forType: type) {
                    totalBytes += data.count
                    if totalBytes > Self.maxItemBytes {
                        return .skippedTooLarge
                    }
                    typeMap[type] = data
                }
            }
            if !typeMap.isEmpty {
                capturedItems.append(typeMap)
            }
        }

        return capturedItems.isEmpty ? .empty : .items(capturedItems)
    }

    private func restoreBackup(_ backup: ClipboardBackup, to pasteboard: NSPasteboard) {
        switch backup {
        case .empty:
            pasteboard.clearContents()
        case .items(let items):
            pasteboard.clearContents()
            let newItems: [NSPasteboardItem] = items.map { typeMap in
                let item = NSPasteboardItem()
                for (type, data) in typeMap {
                    item.setData(data, forType: type)
                }
                return item
            }
            pasteboard.writeObjects(newItems)
        case .skippedTooLarge:
            break
        }
    }

    private func waitForPhysicalModifiersRelease(maxWaitMs: Int) async {
        let tracked: NSEvent.ModifierFlags = [.option, .shift, .control, .command]
        let stepMs = 12
        var waited = 0
        while waited < maxWaitMs {
            if NSEvent.modifierFlags.intersection(tracked).isEmpty {
                return
            }
            try? await Task.sleep(for: .milliseconds(stepMs))
            waited += stepMs
        }
    }

    private func synthesizeCommandKey(_ virtualKey: CGKeyCode) -> Bool {
        // Use .privateState so physically held modifier keys don't bleed into Cmd+C / Cmd+V.
        guard let source = CGEventSource(stateID: .privateState),
              let keyDown = CGEvent(keyboardEventSource: source, virtualKey: virtualKey, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: virtualKey, keyDown: false) else {
            return false
        }

        keyDown.flags = .maskCommand
        keyUp.flags = .maskCommand
        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)
        return true
    }

    private func readSelectedTextViaAccessibility() -> String? {
        let systemWide = AXUIElementCreateSystemWide()
        var focusedRef: CFTypeRef?
        let focusStatus = AXUIElementCopyAttributeValue(
            systemWide,
            kAXFocusedUIElementAttribute as CFString,
            &focusedRef
        )
        guard focusStatus == .success, let focusedRef,
              CFGetTypeID(focusedRef) == AXUIElementGetTypeID() else {
            return nil
        }

        let element = unsafeDowncast(focusedRef as AnyObject, to: AXUIElement.self)

        var selectedRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(
            element,
            kAXSelectedTextAttribute as CFString,
            &selectedRef
        ) == .success,
           let text = selectedRef as? String,
           !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return text
        }

        var rangeRef: CFTypeRef?
        if AXUIElementCopyAttributeValue(
            element,
            kAXSelectedTextRangeAttribute as CFString,
            &rangeRef
        ) == .success, let rangeRef {
            var rangeTextRef: CFTypeRef?
            if AXUIElementCopyParameterizedAttributeValue(
                element,
                kAXStringForRangeParameterizedAttribute as CFString,
                rangeRef,
                &rangeTextRef
            ) == .success,
               let text = rangeTextRef as? String,
               !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return text
            }
        }

        return nil
    }
}
