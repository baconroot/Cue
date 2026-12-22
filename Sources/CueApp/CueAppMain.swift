import AppKit
import SwiftUI

@main
struct CueEntry {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }
}

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var appModel: AppModel?
    private var panelController: PanelController?
    private var statusItem: NSStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Pure menu-bar accessory app: no Dock icon, never switches fullscreen Spaces.
        NSApp.setActivationPolicy(.accessory)
        setupMainMenu()

        let model = AppModel()
        let rootView = CueRootView(model: model)
        let controller = PanelController(rootView: rootView)
        model.bindPanelController(controller)

        self.appModel = model
        self.panelController = controller

        setupMenuBarItem()
    }

    func applicationWillTerminate(_ notification: Notification) {
        appModel?.hotkeyManager.unregisterAll()
    }

    /// Standard hidden Edit menu so Cmd+C/V/X/A/Z work inside NSTextField & NSTextView
    /// even when running as a menu-bar-only accessory app.
    private func setupMainMenu() {
        let mainMenu = NSMenu()

        let appMenuItem = NSMenuItem()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "退出 Cue", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appMenuItem.submenu = appMenu
        mainMenu.addItem(appMenuItem)

        let editMenuItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editMenuItem.submenu = editMenu
        mainMenu.addItem(editMenuItem)

        NSApp.mainMenu = mainMenu
    }

    private func setupMenuBarItem() {
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = item.button {
            let image = Self.makeMenuBarIcon()
            image.isTemplate = true
            image.accessibilityDescription = "Cue"
            button.image = image
            button.toolTip = "Cue Prompt 启动器"
            button.action = #selector(statusItemClicked(_:))
            button.target = self
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        self.statusItem = item
    }

    /// Vector template menu-bar glyph mirroring the Cue app icon:
    /// straight sticky note + frosted top tape + curved bottom-right peel + cutout opening quotes “”.
    private static func makeMenuBarIcon() -> NSImage {
        NSImage(size: NSSize(width: 18, height: 18), flipped: false) { rect in
            guard let cg = NSGraphicsContext.current?.cgContext else { return false }

            cg.saveGState()
            cg.translateBy(x: rect.minX, y: rect.minY)
            cg.scaleBy(x: rect.width / 18.0, y: rect.height / 18.0)

            let left: CGFloat = 1.9
            let right: CGFloat = 16.1
            let bottom: CGFloat = 1.5
            let top: CGFloat = 15.2
            let cornerRadius: CGFloat = 1.05
            let curlStartX: CGFloat = 10.3
            let curlEndY: CGFloat = 7.3

            // 1. Translucent top tape tab
            let tapeW: CGFloat = 5.6
            let tapeH: CGFloat = 1.7
            let tapeRect = CGRect(
                x: (left + right - tapeW) / 2.0,
                y: top - 0.1,
                width: tapeW,
                height: tapeH
            )
            let tapePath = CGPath(roundedRect: tapeRect, cornerWidth: 0.4, cornerHeight: 0.4, transform: nil)
            cg.saveGState()
            cg.setFillColor(CGColor(gray: 0.0, alpha: 0.60))
            cg.addPath(tapePath)
            cg.fillPath()
            cg.restoreGState()

            // 2. Main sticky note silhouette with curved bottom-right peel
            let notePath = CGMutablePath()
            notePath.move(to: CGPoint(x: left + cornerRadius, y: top))
            notePath.addLine(to: CGPoint(x: right - cornerRadius, y: top))
            notePath.addQuadCurve(to: CGPoint(x: right, y: top - cornerRadius), control: CGPoint(x: right, y: top))
            notePath.addLine(to: CGPoint(x: right, y: curlEndY))
            notePath.addCurve(
                to: CGPoint(x: curlStartX, y: bottom),
                control1: CGPoint(x: right - 0.7, y: bottom + 2.4),
                control2: CGPoint(x: curlStartX + 2.4, y: bottom + 0.35)
            )
            notePath.addLine(to: CGPoint(x: left + cornerRadius, y: bottom))
            notePath.addQuadCurve(to: CGPoint(x: left, y: bottom + cornerRadius), control: CGPoint(x: left, y: bottom))
            notePath.addLine(to: CGPoint(x: left, y: top - cornerRadius))
            notePath.addQuadCurve(to: CGPoint(x: left + cornerRadius, y: top), control: CGPoint(x: left, y: top))
            notePath.closeSubpath()

            cg.saveGState()
            cg.setFillColor(CGColor(gray: 0.0, alpha: 1.0))
            cg.addPath(notePath)
            cg.fillPath()
            cg.restoreGState()

            // 3. Curled corner underside (semi-translucent paper fold)
            let flapCorner = CGPoint(x: curlStartX + 1.0, y: curlEndY - 1.0)
            let flapPath = CGMutablePath()
            flapPath.move(to: CGPoint(x: right, y: curlEndY))
            flapPath.addQuadCurve(to: flapCorner, control: CGPoint(x: right - 2.3, y: curlEndY - 0.45))
            flapPath.addQuadCurve(to: CGPoint(x: curlStartX, y: bottom), control: CGPoint(x: curlStartX + 0.55, y: bottom + 2.3))
            flapPath.addCurve(
                to: CGPoint(x: right, y: curlEndY),
                control1: CGPoint(x: curlStartX + 2.4, y: bottom + 0.35),
                control2: CGPoint(x: right - 0.7, y: bottom + 2.4)
            )
            flapPath.closeSubpath()

            cg.saveGState()
            cg.setBlendMode(.copy)
            cg.setFillColor(CGColor(gray: 0.0, alpha: 0.42))
            cg.addPath(flapPath)
            cg.fillPath()
            cg.restoreGState()

            // 4. Cutout opening double quotes “ (separate destinationOut fills avoid winding-rule holes)
            func punchQuote(cx: CGFloat, cy: CGFloat) {
                let rBulb: CGFloat = 1.58
                let bulbCenter = CGPoint(x: cx, y: cy - 1.05)

                cg.saveGState()
                cg.setBlendMode(.destinationOut)
                cg.setFillColor(CGColor(gray: 0.0, alpha: 1.0))
                cg.fillEllipse(in: CGRect(
                    x: bulbCenter.x - rBulb,
                    y: bulbCenter.y - rBulb,
                    width: rBulb * 2,
                    height: rBulb * 2
                ))
                cg.restoreGState()

                let horn = CGMutablePath()
                horn.move(to: CGPoint(x: bulbCenter.x - rBulb + 0.02, y: bulbCenter.y - 0.05))
                horn.addCurve(
                    to: CGPoint(x: cx + 1.12, y: cy + 2.98),
                    control1: CGPoint(x: bulbCenter.x - rBulb - 0.14, y: cy + 1.42),
                    control2: CGPoint(x: cx - 0.44, y: cy + 2.60)
                )
                horn.addLine(to: CGPoint(x: cx + 1.58, y: cy + 2.12))
                horn.addCurve(
                    to: CGPoint(x: bulbCenter.x + 0.44, y: bulbCenter.y + 0.30),
                    control1: CGPoint(x: cx + 0.44, y: cy + 1.68),
                    control2: CGPoint(x: cx - 0.05, y: cy + 0.92)
                )
                horn.closeSubpath()

                cg.saveGState()
                cg.setBlendMode(.destinationOut)
                cg.setFillColor(CGColor(gray: 0.0, alpha: 1.0))
                cg.addPath(horn)
                cg.fillPath()
                cg.restoreGState()
            }

            let quoteY: CGFloat = 9.55
            punchQuote(cx: 6.3, cy: quoteY)
            punchQuote(cx: 11.0, cy: quoteY)

            cg.restoreGState()
            return true
        }
    }

    @objc private func statusItemClicked(_ sender: NSStatusBarButton) {
        guard let event = NSApp.currentEvent else {
            appModel?.togglePanel()
            return
        }

        if event.type == .rightMouseUp || event.modifierFlags.contains(.control) {
            showStatusMenu(from: sender)
        } else {
            appModel?.togglePanel()
        }
    }

    private func showStatusMenu(from button: NSStatusBarButton) {
        let menu = NSMenu()
        let hotkeyLabel = appModel?.settings.hotkey.displayString ?? "⌥ Space"
        let captureLabel = appModel?.settings.captureHotkey.displayString ?? "⌥⇧C"

        let openItem = NSMenuItem(title: "打开 Cue（\(hotkeyLabel)）", action: #selector(menuOpenPicker), keyEquivalent: "")
        openItem.target = self
        menu.addItem(openItem)

        let captureItem = NSMenuItem(title: "收藏选中文字（\(captureLabel)）", action: #selector(menuCaptureSelection), keyEquivalent: "")
        captureItem.target = self
        menu.addItem(captureItem)

        let newItem = NSMenuItem(title: "新建 Prompt…", action: #selector(menuNewPrompt), keyEquivalent: "")
        newItem.target = self
        menu.addItem(newItem)

        let settingsItem = NSMenuItem(title: "设置…", action: #selector(menuOpenSettings), keyEquivalent: "")
        settingsItem.target = self
        menu.addItem(settingsItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "退出 Cue", action: #selector(menuQuit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem?.menu = menu
        button.performClick(nil)
        statusItem?.menu = nil
    }

    @objc private func menuOpenPicker() {
        appModel?.showPanel(in: .picker)
    }

    @objc private func menuCaptureSelection() {
        appModel?.captureSelectedTextAndOpenEditor()
    }

    @objc private func menuNewPrompt() {
        appModel?.showPanel(
            in: .editor(EditorDraft(editingID: nil, title: "", content: "", isPinned: false))
        )
    }

    @objc private func menuOpenSettings() {
        appModel?.showPanel(in: .settings)
    }

    @objc private func menuQuit() {
        NSApp.terminate(nil)
    }
}
