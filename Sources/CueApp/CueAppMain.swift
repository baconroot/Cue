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
            let symbolConfig = NSImage.SymbolConfiguration(pointSize: 13, weight: .medium)
            if let image = NSImage(
                systemSymbolName: "text.insert",
                accessibilityDescription: "Cue"
            )?.withSymbolConfiguration(symbolConfig) {
                image.isTemplate = true
                button.image = image
            } else {
                button.title = "C"
            }
            button.toolTip = "Cue Prompt 启动器"
            button.action = #selector(statusItemClicked(_:))
            button.target = self
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
        self.statusItem = item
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
