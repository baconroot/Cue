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

/// Inserts selected prompt text into the previously active application's input field
/// via full clipboard snapshot + focus restoration + isolated CGEvent Cmd+V + delayed clipboard restore.
final class PasteEngine {
    private struct ClipboardSnapshot {
        let items: [[NSPasteboard.PasteboardType: Data]]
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

        let snapshot = settings.restoreClipboard ? captureSnapshot(from: pasteboard) : nil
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

        let posted = synthesizeCommandV()
        if !posted {
            pasteLogger.error("CGEvent Cmd+V synthesis returned false; keeping text on clipboard")
            return .copiedOnly
        }

        if let snapshot {
            let delayMs = max(200, settings.restoreDelayMs)
            restoreTask = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(delayMs))
                guard !Task.isCancelled, let self else { return }
                let pb = NSPasteboard.general
                guard pb.changeCount == writtenChangeCount else {
                    pasteLogger.debug("Skipping clipboard restore because user modified clipboard")
                    return
                }
                self.restoreSnapshot(snapshot, to: pb)
            }
        }

        return .pasted
    }

    @discardableResult
    private func writeText(_ text: String, to pasteboard: NSPasteboard) -> Int {
        pasteboard.clearContents()
        pasteboard.setString(text, forType: .string)
        return pasteboard.changeCount
    }

    private func captureSnapshot(from pasteboard: NSPasteboard) -> ClipboardSnapshot? {
        guard let pbItems = pasteboard.pasteboardItems, !pbItems.isEmpty else {
            return nil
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
                        return nil
                    }
                    typeMap[type] = data
                }
            }
            if !typeMap.isEmpty {
                capturedItems.append(typeMap)
            }
        }

        return capturedItems.isEmpty ? nil : ClipboardSnapshot(items: capturedItems)
    }

    private func restoreSnapshot(_ snapshot: ClipboardSnapshot, to pasteboard: NSPasteboard) {
        pasteboard.clearContents()
        let newItems: [NSPasteboardItem] = snapshot.items.map { typeMap in
            let item = NSPasteboardItem()
            for (type, data) in typeMap {
                item.setData(data, forType: type)
            }
            return item
        }
        pasteboard.writeObjects(newItems)
    }

    private func synthesizeCommandV() -> Bool {
        // Use .privateState so physically held modifier keys (like Option from hotkey) don't bleed into Cmd+V.
        guard let source = CGEventSource(stateID: .privateState),
              let keyDown = CGEvent(keyboardEventSource: source, virtualKey: 0x09, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: 0x09, keyDown: false) else {
            return false
        }

        keyDown.flags = .maskCommand
        keyUp.flags = .maskCommand
        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)
        return true
    }
}
