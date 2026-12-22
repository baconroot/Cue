import AppKit
import SwiftUI

/// Borderless Spotlight-sized native NSTextField that:
/// 1. Deterministically takes focus every time the floating panel opens.
/// 2. Routes Up/Down/Tab/Return/Escape to picker navigation while respecting Chinese/Japanese IME composition.
struct SearchTextField: NSViewRepresentable {
    @Binding var text: String
    let placeholder: String
    let focusToken: Int
    let onMoveUp: () -> Void
    let onMoveDown: () -> Void
    let onTab: (_ shiftPressed: Bool) -> Void
    let onSubmit: (_ shiftPressed: Bool) -> Void
    let onCancel: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField(string: text)
        field.delegate = context.coordinator
        field.isBordered = false
        field.isBezeled = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 21, weight: .regular)
        field.textColor = .labelColor
        field.placeholderAttributedString = NSAttributedString(
            string: placeholder,
            attributes: [
                .foregroundColor: NSColor.tertiaryLabelColor,
                .font: NSFont.systemFont(ofSize: 21, weight: .regular)
            ]
        )
        field.lineBreakMode = .byTruncatingTail
        field.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.cell?.wraps = false
        return field
    }

    func updateNSView(_ nsView: NSTextField, context: Context) {
        context.coordinator.parent = self
        if nsView.stringValue != text {
            nsView.stringValue = text
        }

        if context.coordinator.lastFocusToken != focusToken {
            context.coordinator.lastFocusToken = focusToken
            focusField(nsView)
        }
    }

    private func focusField(_ nsView: NSTextField) {
        DispatchQueue.main.async {
            guard let window = nsView.window, window.isVisible else { return }
            window.makeFirstResponder(nsView)
            if let editor = window.fieldEditor(false, for: nsView) as? NSTextView {
                editor.selectedRange = NSRange(location: nsView.stringValue.utf16.count, length: 0)
            }
        }
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: SearchTextField
        var lastFocusToken: Int = -1

        init(parent: SearchTextField) {
            self.parent = parent
        }

        func controlTextDidChange(_ obj: Notification) {
            guard let field = obj.object as? NSTextField else { return }
            if parent.text != field.stringValue {
                parent.text = field.stringValue
            }
        }

        func control(
            _ control: NSControl,
            textView: NSTextView,
            doCommandBy commandSelector: Selector
        ) -> Bool {
            // Never hijack keys while an input method (e.g. Pinyin) is actively composing.
            guard !textView.hasMarkedText() else { return false }

            switch commandSelector {
            case #selector(NSResponder.moveUp(_:)):
                parent.onMoveUp()
                return true
            case #selector(NSResponder.moveDown(_:)):
                parent.onMoveDown()
                return true
            case #selector(NSResponder.insertTab(_:)):
                parent.onTab(false)
                return true
            case #selector(NSResponder.insertBacktab(_:)):
                parent.onTab(true)
                return true
            case #selector(NSResponder.insertNewline(_:)):
                let shift = NSApp.currentEvent?.modifierFlags.contains(.shift) == true
                parent.onSubmit(shift)
                return true
            case #selector(NSResponder.cancelOperation(_:)):
                parent.onCancel()
                return true
            default:
                return false
            }
        }
    }
}

/// Borderless native NSTextField for the prompt editor title:
/// - Deterministically claims focus inside non-activating NSPanel on quick-capture open.
/// - Respects IME composition before handling Return / Cmd+Return / Tab / Escape.
struct TitleTextField: NSViewRepresentable {
    @Binding var text: String
    let placeholder: String
    let focusToken: Int
    let onSubmit: (_ commandPressed: Bool) -> Void
    let onTab: () -> Void
    let onCancel: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeNSView(context: Context) -> NSTextField {
        let field = CommitAwareTitleField(string: text)
        field.delegate = context.coordinator
        field.onCommandReturn = { [weak coordinator = context.coordinator] in
            coordinator?.parent.onSubmit(true)
        }
        field.isBordered = false
        field.isBezeled = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 16, weight: .medium)
        field.textColor = .labelColor
        field.lineBreakMode = .byTruncatingTail
        field.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.cell?.wraps = false
        applyPlaceholder(placeholder, to: field)
        return field
    }

    func updateNSView(_ nsView: NSTextField, context: Context) {
        context.coordinator.parent = self
        if nsView.stringValue != text {
            nsView.stringValue = text
        }
        if context.coordinator.lastPlaceholder != placeholder {
            context.coordinator.lastPlaceholder = placeholder
            applyPlaceholder(placeholder, to: nsView)
        }

        if context.coordinator.lastFocusToken != focusToken {
            context.coordinator.lastFocusToken = focusToken
            focusField(nsView, retriesRemaining: 2)
        }
    }

    private func applyPlaceholder(_ placeholder: String, to field: NSTextField) {
        field.placeholderAttributedString = NSAttributedString(
            string: placeholder,
            attributes: [
                .foregroundColor: NSColor.tertiaryLabelColor,
                .font: NSFont.systemFont(ofSize: 16, weight: .regular)
            ]
        )
    }

    private func focusField(_ nsView: NSTextField, retriesRemaining: Int) {
        DispatchQueue.main.async {
            if let window = nsView.window, window.isVisible {
                window.makeFirstResponder(nsView)
                if let editor = window.fieldEditor(false, for: nsView) as? NSTextView {
                    editor.selectedRange = NSRange(location: nsView.stringValue.utf16.count, length: 0)
                }
            } else if retriesRemaining > 0 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) {
                    focusField(nsView, retriesRemaining: retriesRemaining - 1)
                }
            }
        }
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: TitleTextField
        var lastFocusToken: Int = -1
        var lastPlaceholder: String = ""

        init(parent: TitleTextField) {
            self.parent = parent
        }

        func controlTextDidChange(_ obj: Notification) {
            guard let field = obj.object as? NSTextField else { return }
            if parent.text != field.stringValue {
                parent.text = field.stringValue
            }
        }

        func control(
            _ control: NSControl,
            textView: NSTextView,
            doCommandBy commandSelector: Selector
        ) -> Bool {
            guard !textView.hasMarkedText() else { return false }

            switch commandSelector {
            case #selector(NSResponder.insertNewline(_:)):
                let command = NSApp.currentEvent?.modifierFlags.contains(.command) == true
                parent.onSubmit(command)
                return true
            case #selector(NSResponder.insertTab(_:)):
                parent.onTab()
                return true
            case #selector(NSResponder.cancelOperation(_:)):
                parent.onCancel()
                return true
            default:
                return false
            }
        }
    }
}

/// Compact IME-safe inline text field for creating or renaming a group right inside the chip bar.
struct InlineGroupTextField: NSViewRepresentable {
    @Binding var text: String
    let placeholder: String
    var selectAllOnFocus: Bool = false
    let onCommit: () -> Void
    let onCancel: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeNSView(context: Context) -> NSTextField {
        let field = NSTextField(string: text)
        field.delegate = context.coordinator
        field.isBordered = false
        field.isBezeled = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 12.5, weight: .medium)
        field.textColor = .labelColor
        field.placeholderAttributedString = NSAttributedString(
            string: placeholder,
            attributes: [
                .foregroundColor: NSColor.tertiaryLabelColor,
                .font: NSFont.systemFont(ofSize: 12.5, weight: .regular)
            ]
        )
        field.lineBreakMode = .byTruncatingTail
        field.usesSingleLineMode = true
        field.cell?.isScrollable = true
        field.cell?.wraps = false
        return field
    }

    func updateNSView(_ nsView: NSTextField, context: Context) {
        context.coordinator.parent = self
        if nsView.stringValue != text {
            nsView.stringValue = text
        }
        if !context.coordinator.didFocus {
            context.coordinator.didFocus = true
            focusField(nsView, retriesRemaining: 2)
        }
    }

    private func focusField(_ nsView: NSTextField, retriesRemaining: Int) {
        DispatchQueue.main.async {
            if let window = nsView.window, window.isVisible {
                window.makeFirstResponder(nsView)
                if let editor = window.fieldEditor(false, for: nsView) as? NSTextView {
                    if selectAllOnFocus {
                        editor.selectAll(nil)
                    } else {
                        editor.selectedRange = NSRange(location: nsView.stringValue.utf16.count, length: 0)
                    }
                }
            } else if retriesRemaining > 0 {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.03) {
                    focusField(nsView, retriesRemaining: retriesRemaining - 1)
                }
            }
        }
    }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var parent: InlineGroupTextField
        var didFocus = false

        init(parent: InlineGroupTextField) {
            self.parent = parent
        }

        func controlTextDidChange(_ obj: Notification) {
            guard let field = obj.object as? NSTextField else { return }
            if parent.text != field.stringValue {
                parent.text = field.stringValue
            }
        }

        func control(
            _ control: NSControl,
            textView: NSTextView,
            doCommandBy commandSelector: Selector
        ) -> Bool {
            guard !textView.hasMarkedText() else { return false }

            switch commandSelector {
            case #selector(NSResponder.insertNewline(_:)):
                parent.onCommit()
                return true
            case #selector(NSResponder.cancelOperation(_:)):
                parent.onCancel()
                return true
            default:
                return false
            }
        }
    }
}

/// Native multi-line NSTextView tailored for prompt editing:
/// - Disables smart quotes / smart dashes so code and JSON stay literal.
/// - Supports Cmd+Return to save immediately.
struct PromptContentEditor: NSViewRepresentable {
    @Binding var text: String
    let placeholder: String
    var focusToken: Int = 0
    let onCommitShortcut: () -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = NSScrollView()
        scrollView.hasVerticalScroller = true
        scrollView.hasHorizontalScroller = false
        scrollView.autohidesScrollers = true
        scrollView.drawsBackground = false
        scrollView.borderType = .noBorder

        let textView = CommitAwareTextView()
        textView.delegate = context.coordinator
        textView.onCommitShortcut = { [weak coordinator = context.coordinator] in
            coordinator?.parent.onCommitShortcut()
        }
        textView.string = text
        textView.isRichText = false
        textView.allowsUndo = true
        textView.isEditable = true
        textView.isSelectable = true
        textView.drawsBackground = false
        textView.font = .systemFont(ofSize: 14.5, weight: .regular)
        textView.textColor = .labelColor
        textView.insertionPointColor = .labelColor
        textView.textContainerInset = NSSize(width: 10, height: 11)
        textView.isAutomaticQuoteSubstitutionEnabled = false
        textView.isAutomaticDashSubstitutionEnabled = false
        textView.isAutomaticTextReplacementEnabled = false
        textView.isAutomaticSpellingCorrectionEnabled = false
        textView.isVerticallyResizable = true
        textView.isHorizontallyResizable = false
        textView.autoresizingMask = [.width]
        textView.textContainer?.widthTracksTextView = true
        textView.placeholderText = placeholder

        scrollView.documentView = textView
        if !text.isEmpty {
            textView.scrollToBeginningOfDocument(nil)
        }
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let textView = scrollView.documentView as? CommitAwareTextView else { return }
        if textView.string != text {
            textView.string = text
            textView.needsDisplay = true
        }
        if context.coordinator.lastFocusToken != focusToken {
            context.coordinator.lastFocusToken = focusToken
            if focusToken > 0 {
                DispatchQueue.main.async {
                    guard let window = textView.window, window.isVisible else { return }
                    window.makeFirstResponder(textView)
                    textView.selectedRange = NSRange(location: textView.string.utf16.count, length: 0)
                }
            }
        }
    }

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: PromptContentEditor
        var lastFocusToken: Int = 0

        init(parent: PromptContentEditor) {
            self.parent = parent
        }

        func textDidChange(_ notification: Notification) {
            guard let textView = notification.object as? NSTextView else { return }
            if parent.text != textView.string {
                parent.text = textView.string
            }
            textView.needsDisplay = true
        }
    }
}

private final class CommitAwareTitleField: NSTextField {
    var onCommandReturn: (() -> Void)?

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if flags == .command, event.keyCode == 36 { // Cmd + Return
            onCommandReturn?()
            return true
        }
        return super.performKeyEquivalent(with: event)
    }
}

private final class CommitAwareTextView: NSTextView {
    var onCommitShortcut: (() -> Void)?
    var placeholderText: String = ""

    override func keyDown(with event: NSEvent) {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if flags == .command, event.keyCode == 36 { // Cmd + Return
            onCommitShortcut?()
            return
        }
        super.keyDown(with: event)
    }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        guard string.isEmpty, !placeholderText.isEmpty else { return }
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font ?? NSFont.systemFont(ofSize: 14.5),
            .foregroundColor: NSColor.tertiaryLabelColor
        ]
        let rect = NSRect(
            x: textContainerInset.width + 5,
            y: textContainerInset.height,
            width: bounds.width - (textContainerInset.width * 2) - 10,
            height: 44
        )
        (placeholderText as NSString).draw(in: rect, withAttributes: attrs)
    }
}
