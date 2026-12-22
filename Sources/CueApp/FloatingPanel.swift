import AppKit
import SwiftUI

/// Spotlight-like floating panel that receives keyboard input without activating the host app,
/// floats cleanly above fullscreen spaces, and never steals desktop focus from the user's workflow.
final class FloatingPanel: NSPanel {
    var onEscape: (() -> Void)?

    init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.nonactivatingPanel, .borderless, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )

        isFloatingPanel = true
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        isMovableByWindowBackground = true
        hidesOnDeactivate = false
        animationBehavior = .none
    }

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func cancelOperation(_ sender: Any?) {
        onEscape?()
    }
}

/// Manages the lifecycle, positioning, focus handoff, and outside-click dismissal of the FloatingPanel.
final class PanelController: NSObject, NSWindowDelegate {
    let panel: FloatingPanel
    private(set) var previousApplication: NSRunningApplication?
    var isPresentingSystemModal = false

    var onWillShow: (() -> Void)?
    var onDidHide: (() -> Void)?
    var onEscape: (() -> Void)?
    var onLocalKeyDown: ((NSEvent) -> NSEvent?)?

    private var globalClickMonitor: Any?
    private var localKeyMonitor: Any?
    private let panelWidth: CGFloat = 540
    private var currentHeight: CGFloat = 340

    var isVisible: Bool {
        panel.isVisible
    }

    init<Content: View>(rootView: Content) {
        let initialFrame = NSRect(x: 0, y: 0, width: 540, height: 340)
        self.panel = FloatingPanel(contentRect: initialFrame)
        super.init()

        panel.delegate = self
        panel.onEscape = { [weak self] in
            self?.onEscape?()
        }

        let cornerRadius: CGFloat = 14
        let visualEffect = NSVisualEffectView(frame: initialFrame)
        visualEffect.material = .popover
        visualEffect.blendingMode = .behindWindow
        visualEffect.state = .active
        visualEffect.maskImage = Self.roundedMaskImage(cornerRadius: cornerRadius)
        visualEffect.wantsLayer = true
        visualEffect.layer?.cornerRadius = cornerRadius
        visualEffect.layer?.cornerCurve = .circular
        visualEffect.layer?.masksToBounds = true
        visualEffect.autoresizingMask = [.width, .height]

        let hostingView = NSHostingView(rootView: rootView)
        hostingView.frame = visualEffect.bounds
        hostingView.autoresizingMask = [.width, .height]
        hostingView.wantsLayer = true
        hostingView.layer?.backgroundColor = NSColor.clear.cgColor
        hostingView.layer?.cornerRadius = cornerRadius
        hostingView.layer?.cornerCurve = .circular
        hostingView.layer?.masksToBounds = true

        visualEffect.addSubview(hostingView)
        panel.contentView = visualEffect
        panel.invalidateShadow()
    }

    isolated deinit {
        tearDownMonitors()
    }

    func toggle() {
        if panel.isVisible {
            hide()
        } else {
            show()
        }
    }

    func show(prepare: (() -> Void)? = nil) {
        capturePreviousApplication()
        if let prepare {
            prepare()
        } else {
            onWillShow?()
        }

        positionOnActiveScreen(height: currentHeight)
        panel.makeKeyAndOrderFront(nil)
        installMonitors()
    }

    func hide() {
        guard panel.isVisible else { return }
        tearDownMonitors()
        panel.orderOut(nil)
        onDidHide?()
    }

    /// Updates panel height while keeping the top edge anchored (zero vertical jitter while typing/filtering).
    func updateHeight(_ targetHeight: CGFloat) {
        let clamped = min(max(targetHeight, 128), 480)
        guard abs(clamped - currentHeight) > 0.5 else { return }
        currentHeight = clamped

        guard panel.isVisible else { return }
        var frame = panel.frame
        let topY = frame.maxY
        frame.size.width = panelWidth
        frame.size.height = clamped
        frame.origin.y = topY - clamped

        if let screen = screenContainingMouse() {
            let minY = screen.visibleFrame.minY + 16
            if frame.origin.y < minY {
                frame.origin.y = minY
            }
        }

        panel.setFrame(frame, display: true, animate: false)
        panel.invalidateShadow()
    }

    func windowDidResignKey(_ notification: Notification) {
        guard !isPresentingSystemModal else { return }
        hide()
    }

    private func capturePreviousApplication() {
        guard let frontmost = NSWorkspace.shared.frontmostApplication else { return }
        if frontmost.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            previousApplication = frontmost
        }
    }

    private func positionOnActiveScreen(height: CGFloat) {
        guard let screen = screenContainingMouse() else { return }
        let visible = screen.visibleFrame

        let x = round(visible.midX - panelWidth / 2)
        // Spotlight optical anchor: top edge sits ~22% below top of usable screen.
        let topY = round(visible.maxY - visible.height * 0.22)
        let rawY = topY - height
        let y = max(visible.minY + 20, min(rawY, visible.maxY - height - 20))

        panel.setFrame(NSRect(x: x, y: y, width: panelWidth, height: height), display: true, animate: false)
        panel.invalidateShadow()
    }

    /// Stretchable rounded mask so NSVisualEffectView's WindowServer backdrop never bleeds square corners.
    private static func roundedMaskImage(cornerRadius: CGFloat) -> NSImage {
        let edge = cornerRadius * 2 + 2
        let image = NSImage(size: NSSize(width: edge, height: edge), flipped: false) { rect in
            NSColor.black.setFill()
            NSBezierPath(roundedRect: rect, xRadius: cornerRadius, yRadius: cornerRadius).fill()
            return true
        }
        image.capInsets = NSEdgeInsets(
            top: cornerRadius,
            left: cornerRadius,
            bottom: cornerRadius,
            right: cornerRadius
        )
        image.resizingMode = .stretch
        return image
    }

    private func screenContainingMouse() -> NSScreen? {
        let mouseLocation = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(mouseLocation, $0.frame, false) }
            ?? NSScreen.main
            ?? NSScreen.screens.first
    }

    private func installMonitors() {
        tearDownMonitors()

        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.leftMouseDown, .rightMouseDown]
        ) { [weak self] _ in
            guard let self, self.panel.isVisible, !self.isPresentingSystemModal else { return }
            let screenPoint = NSEvent.mouseLocation
            if !self.panel.frame.contains(screenPoint) {
                self.hide()
            }
        }

        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.panel.isVisible else { return event }
            return self.onLocalKeyDown?(event) ?? event
        }
    }

    private func tearDownMonitors() {
        if let globalClickMonitor {
            NSEvent.removeMonitor(globalClickMonitor)
            self.globalClickMonitor = nil
        }
        if let localKeyMonitor {
            NSEvent.removeMonitor(localKeyMonitor)
            self.localKeyMonitor = nil
        }
    }
}
