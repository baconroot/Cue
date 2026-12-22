import AppKit
import QuartzCore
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

/// Manages the lifecycle, positioning, Apple-style fluid open/close animations, focus handoff,
/// and outside-click dismissal of the FloatingPanel.
final class PanelController: NSObject, NSWindowDelegate {
    let panel: FloatingPanel
    private let visualEffectView: NSVisualEffectView
    private(set) var previousApplication: NSRunningApplication?
    var isPresentingSystemModal = false

    var onWillShow: (() -> Void)?
    var onDidHide: (() -> Void)?
    var onEscape: (() -> Void)?
    var onLocalKeyDown: ((NSEvent) -> NSEvent?)?

    private var globalClickMonitor: Any?
    private var localKeyMonitor: Any?
    private let panelWidth: CGFloat = 620
    private var currentHeight: CGFloat = 400
    private var isClosing = false
    private var animationGeneration: UInt64 = 0
    private var pendingHideContinuations: [CheckedContinuation<Void, Never>] = []

    /// Strong Apple ease-out curve for crisp, natural floating panel motion.
    private static let easeOutCurve = CAMediaTimingFunction(controlPoints: 0.23, 1.0, 0.32, 1.0)
    private static let hiddenScale: CGFloat = 0.965
    private static let verticalTravel: CGFloat = 8

    var isVisible: Bool {
        panel.isVisible && !isClosing
    }

    init<Content: View>(rootView: Content) {
        let initialFrame = NSRect(x: 0, y: 0, width: 620, height: 400)
        self.panel = FloatingPanel(contentRect: initialFrame)

        let cornerRadius: CGFloat = 16
        let container = NSView(frame: initialFrame)
        container.wantsLayer = true
        container.layer?.backgroundColor = NSColor.clear.cgColor
        container.autoresizingMask = [.width, .height]

        let visualEffect = NSVisualEffectView(frame: container.bounds)
        visualEffect.material = .popover
        visualEffect.blendingMode = .behindWindow
        visualEffect.state = .active
        visualEffect.maskImage = Self.roundedMaskImage(cornerRadius: cornerRadius)
        visualEffect.wantsLayer = true
        visualEffect.layer?.cornerRadius = cornerRadius
        visualEffect.layer?.cornerCurve = .circular
        visualEffect.layer?.masksToBounds = true
        visualEffect.autoresizingMask = [.width, .height]
        self.visualEffectView = visualEffect

        let hostingView = NSHostingView(rootView: rootView)
        hostingView.frame = visualEffect.bounds
        hostingView.autoresizingMask = [.width, .height]
        hostingView.wantsLayer = true
        hostingView.layer?.backgroundColor = NSColor.clear.cgColor
        hostingView.layer?.cornerRadius = cornerRadius
        hostingView.layer?.cornerCurve = .circular
        hostingView.layer?.masksToBounds = true

        visualEffect.addSubview(hostingView)
        container.addSubview(visualEffect)
        panel.contentView = container
        panel.invalidateShadow()

        super.init()

        panel.delegate = self
        panel.onEscape = { [weak self] in
            self?.onEscape?()
        }
    }

    isolated deinit {
        tearDownMonitors()
        resumePendingHideContinuations()
    }

    func toggle() {
        if isVisible {
            hide()
        } else {
            show()
        }
    }

    func show(prepare: (() -> Void)? = nil) {
        let wasClosing = isClosing
        let liveAlpha = panel.isVisible ? panel.alphaValue : 0
        let liveTransform = panel.isVisible
            ? (visualEffectView.layer?.presentation()?.transform ?? visualEffectView.layer?.transform ?? CATransform3DIdentity)
            : nil

        animationGeneration &+= 1
        let gen = animationGeneration
        isClosing = false
        resumePendingHideContinuations()

        capturePreviousApplication()
        if let prepare {
            prepare()
        } else {
            onWillShow?()
        }

        let targetFrame = targetFrameOnActiveScreen(height: currentHeight)
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion

        panel.ignoresMouseEvents = false

        if !wasClosing {
            var startFrame = targetFrame
            if !reduceMotion {
                startFrame.origin.y += Self.verticalTravel
            }
            panel.setFrame(startFrame, display: false, animate: false)
            panel.alphaValue = 0
        } else {
            // Reversing mid-close: keep current live alpha & vertical position, ensure target size matches.
            var startFrame = panel.frame
            startFrame.origin.x = targetFrame.origin.x
            startFrame.size = targetFrame.size
            panel.setFrame(startFrame, display: false, animate: false)
            panel.alphaValue = liveAlpha
        }

        panel.makeKeyAndOrderFront(nil)
        installMonitors()

        // Animate transform on the glass container layer (critically-damped Apple spring, zero overshoot).
        if let layer = visualEffectView.layer {
            layer.removeAnimation(forKey: "cuePanelTransform")
            if reduceMotion {
                layer.transform = CATransform3DIdentity
            } else {
                let fromTransform = liveTransform ?? Self.centeredScale(Self.hiddenScale, in: targetFrame.size)
                layer.transform = CATransform3DIdentity

                let spring = CASpringAnimation(keyPath: "transform")
                spring.fromValue = NSValue(caTransform3D: fromTransform)
                spring.toValue = NSValue(caTransform3D: CATransform3DIdentity)
                spring.mass = 1.0
                spring.stiffness = 600
                spring.damping = 46 // ~0.94 damping ratio: crisp Apple settle without distracting bounce
                spring.initialVelocity = 0
                spring.duration = min(spring.settlingDuration, 0.24)
                spring.fillMode = .backwards
                layer.add(spring, forKey: "cuePanelTransform")
            }
        }

        NSAnimationContext.runAnimationGroup({ context in
            context.duration = reduceMotion ? 0.14 : 0.19
            context.timingFunction = Self.easeOutCurve
            context.allowsImplicitAnimation = true
            panel.animator().alphaValue = 1.0
            if !reduceMotion {
                panel.animator().setFrame(targetFrame, display: true)
            }
        }, completionHandler: { [weak self] in
            let finalize: @MainActor () -> Void = {
                guard let self, self.animationGeneration == gen else { return }
                self.panel.alphaValue = 1.0
                self.visualEffectView.layer?.transform = CATransform3DIdentity
                self.panel.invalidateShadow()
            }
            if Thread.isMainThread {
                MainActor.assumeIsolated(finalize)
            } else {
                Task { @MainActor in finalize() }
            }
        })
    }

    func hide(animated: Bool = true, duration: TimeInterval = 0.135) {
        guard panel.isVisible else {
            resumePendingHideContinuations()
            return
        }
        if isClosing && animated {
            return
        }

        tearDownMonitors()
        animationGeneration &+= 1
        let gen = animationGeneration

        guard animated else {
            finishHideImmediately()
            return
        }

        isClosing = true
        panel.ignoresMouseEvents = true

        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        var endFrame = panel.frame
        if !reduceMotion {
            endFrame.origin.y += Self.verticalTravel * 0.85
        }

        if let layer = visualEffectView.layer, !reduceMotion {
            let fromTransform = layer.presentation()?.transform ?? layer.transform
            let toTransform = Self.centeredScale(Self.hiddenScale, in: endFrame.size)
            layer.removeAnimation(forKey: "cuePanelTransform")
            layer.transform = toTransform

            let scaleAnim = CABasicAnimation(keyPath: "transform")
            scaleAnim.fromValue = NSValue(caTransform3D: fromTransform)
            scaleAnim.toValue = NSValue(caTransform3D: toTransform)
            scaleAnim.duration = duration
            scaleAnim.timingFunction = Self.easeOutCurve
            layer.add(scaleAnim, forKey: "cuePanelTransform")
        }

        NSAnimationContext.runAnimationGroup({ context in
            context.duration = reduceMotion ? 0.11 : duration
            context.timingFunction = Self.easeOutCurve
            context.allowsImplicitAnimation = true
            panel.animator().alphaValue = 0.0
            if !reduceMotion {
                panel.animator().setFrame(endFrame, display: false)
            }
        }, completionHandler: { [weak self] in
            let finalize: @MainActor () -> Void = {
                guard let self, self.animationGeneration == gen else { return }
                self.finishHideImmediately()
            }
            if Thread.isMainThread {
                MainActor.assumeIsolated(finalize)
            } else {
                Task { @MainActor in finalize() }
            }
        })
    }

    /// Snappy animated dismiss that awaits `orderOut` completion before synthetic Cmd+V paste fires.
    func hideForPaste() async {
        guard panel.isVisible else { return }
        await withCheckedContinuation { continuation in
            pendingHideContinuations.append(continuation)
            if !isClosing {
                hide(animated: true, duration: 0.095)
            }
        }
    }

    private func finishHideImmediately() {
        isClosing = false
        panel.orderOut(nil)
        panel.ignoresMouseEvents = false
        panel.alphaValue = 1.0
        visualEffectView.layer?.removeAnimation(forKey: "cuePanelTransform")
        visualEffectView.layer?.transform = CATransform3DIdentity
        resumePendingHideContinuations()
        onDidHide?()
    }

    private func resumePendingHideContinuations() {
        guard !pendingHideContinuations.isEmpty else { return }
        let continuations = pendingHideContinuations
        pendingHideContinuations.removeAll()
        for continuation in continuations {
            continuation.resume()
        }
    }

    /// Updates panel height while keeping the top edge anchored (zero vertical jitter while typing/filtering).
    func updateHeight(_ targetHeight: CGFloat) {
        let clamped = min(max(targetHeight, 168), 520)
        guard abs(clamped - currentHeight) > 0.5 else { return }
        currentHeight = clamped

        guard panel.isVisible, !isClosing else { return }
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
        guard !isPresentingSystemModal, !isClosing else { return }
        hide()
    }

    private func capturePreviousApplication() {
        guard let frontmost = NSWorkspace.shared.frontmostApplication else { return }
        if frontmost.processIdentifier != ProcessInfo.processInfo.processIdentifier {
            previousApplication = frontmost
        }
    }

    private func targetFrameOnActiveScreen(height: CGFloat) -> NSRect {
        guard let screen = screenContainingMouse() else {
            return NSRect(x: 0, y: 0, width: panelWidth, height: height)
        }
        let visible = screen.visibleFrame

        let x = round(visible.midX - panelWidth / 2)
        // Spotlight optical anchor: top edge sits ~22% below top of usable screen.
        let topY = round(visible.maxY - visible.height * 0.22)
        let rawY = topY - height
        let y = max(visible.minY + 20, min(rawY, visible.maxY - height - 20))

        return NSRect(x: x, y: y, width: panelWidth, height: height)
    }

    /// Center-anchored scale transform that never mutates `layer.anchorPoint` (safe across resizes).
    private static func centeredScale(_ scale: CGFloat, in size: CGSize) -> CATransform3D {
        let cx = size.width / 2
        let cy = size.height / 2
        var t = CATransform3DIdentity
        t = CATransform3DTranslate(t, cx, cy, 0)
        t = CATransform3DScale(t, scale, scale, 1)
        t = CATransform3DTranslate(t, -cx, -cy, 0)
        return t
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
            guard let self, self.isVisible, !self.isPresentingSystemModal else { return }
            let screenPoint = NSEvent.mouseLocation
            if !self.panel.frame.contains(screenPoint) {
                self.hide()
            }
        }

        localKeyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            guard let self, self.isVisible else { return event }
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
