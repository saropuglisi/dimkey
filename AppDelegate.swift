import AppKit
import SwiftUI

class AppDelegate: NSObject, NSApplicationDelegate {

    private var statusItem: NSStatusItem!
    private var popover: NSPopover!
    private var mainWindow: NSWindow?
    private let controls = BrightnessControls()

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Keep the window accessible from the Dock if the menu bar item is hidden.
        NSApp.setActivationPolicy(.regular)
        configureMainMenu()

        let workspaceNotifications = NSWorkspace.shared.notificationCenter
        workspaceNotifications.addObserver(
            self, selector: #selector(workspaceWillSleep(_:)),
            name: NSWorkspace.willSleepNotification, object: nil
        )
        workspaceNotifications.addObserver(
            self, selector: #selector(workspaceDidWake(_:)),
            name: NSWorkspace.didWakeNotification, object: nil
        )

        // Setup Popover
        let popover = NSPopover()
        popover.contentSize = NSSize(width: 360, height: 500)
        popover.behavior = .transient
        popover.animates = true
        popover.contentViewController = NSHostingController(rootView: BrightnessView(controls: controls))
        self.popover = popover

        let mainWindow = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 360, height: 500),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        mainWindow.title = "DimKey"
        mainWindow.contentViewController = NSHostingController(rootView: BrightnessView(controls: controls))
        mainWindow.center()
        mainWindow.isReleasedWhenClosed = false
        mainWindow.makeKeyAndOrderFront(nil)
        self.mainWindow = mainWindow
        NSApp.activate(ignoringOtherApps: true)

        // Setup Status Item in Menu Bar
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

        if let button = statusItem.button {
            if let symbolImage = NSImage(
                systemSymbolName: "keyboard.badge.ellipsis",
                accessibilityDescription: "DimKey"
            ) ?? NSImage(
                systemSymbolName: "keyboard",
                accessibilityDescription: "DimKey"
            ) {
                let config = NSImage.SymbolConfiguration(pointSize: 14, weight: .medium)
                let configuredImage = symbolImage.withSymbolConfiguration(config)
                configuredImage?.isTemplate = true
                button.image = configuredImage
                button.imagePosition = .imageLeading
                button.title = " Dim"
            } else {
                button.title = "⌨︎ Dim"
            }

            button.setAccessibilityLabel("DimKey")
            button.target = self
            button.action = #selector(togglePopover(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }
    }

    private func configureMainMenu() {
        let mainMenu = NSMenu()
        let appItem = NSMenuItem()
        mainMenu.addItem(appItem)

        let appMenu = NSMenu(title: "DimKey")
        appMenu.addItem(withTitle: "About DimKey", action: #selector(NSApplication.orderFrontStandardAboutPanel(_:)), keyEquivalent: "")
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle: "Quit DimKey", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu

        let windowItem = NSMenuItem()
        mainMenu.addItem(windowItem)
        let windowMenu = NSMenu(title: "Window")
        windowMenu.addItem(withTitle: "Close Window", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        windowItem.submenu = windowMenu

        NSApp.mainMenu = mainMenu
        NSApp.windowsMenu = windowMenu
    }

    @objc func togglePopover(_ sender: AnyObject?) {
        guard let button = statusItem.button else { return }

        if popover.isShown {
            popover.performClose(sender)
        } else {
            showPopover(button)
        }
    }

    private func showPopover(_ button: NSStatusBarButton) {
        controls.refresh()
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        mainWindow?.makeKeyAndOrderFront(nil)
        return true
    }

    func applicationDidBecomeActive(_ notification: Notification) {
        controls.refresh()
    }

    func applicationDidChangeScreenParameters(_ notification: Notification) {
        controls.refresh()
    }

    @objc private func workspaceWillSleep(_ notification: Notification) {
        KeyboardEngine.shared.stop()
    }

    @objc private func workspaceDidWake(_ notification: Notification) {
        controls.refresh()
    }

    func applicationWillTerminate(_ notification: Notification) {
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        KeyboardEngine.shared.stop()
    }
}
