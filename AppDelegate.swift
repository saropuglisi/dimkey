import AppKit
import SwiftUI

class AppDelegate: NSObject, NSApplicationDelegate {

    private var statusItem: NSStatusItem!
    private var popover: NSPopover!
    private var mainWindow: NSWindow?
    private var eventMonitor: Any?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Keep a normal test window visible in the Dock and Mission Control.
        NSApp.setActivationPolicy(.regular)

        // Setup Popover
        let popover = NSPopover()
        popover.contentSize = NSSize(width: 320, height: 340)
        popover.behavior = .transient
        popover.animates = true
        popover.contentViewController = NSHostingController(rootView: BrightnessView())
        self.popover = popover

        let mainWindow = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 320, height: 420),
            styleMask: [.titled, .closable, .miniaturizable],
            backing: .buffered,
            defer: false
        )
        mainWindow.title = "Keyboard Dimmer"
        mainWindow.contentViewController = NSHostingController(rootView: BrightnessView())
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
                accessibilityDescription: "Keyboard Dimmer"
            ) ?? NSImage(
                systemSymbolName: "keyboard",
                accessibilityDescription: "Keyboard Dimmer"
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

            button.target = self
            button.action = #selector(togglePopover(_:))
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        }

        print("[KbBrightnessBar] App launched successfully in Menu Bar!")
    }

    @objc func togglePopover(_ sender: AnyObject?) {
        guard let button = statusItem.button else { return }

        if popover.isShown {
            closePopover(sender)
        } else {
            showPopover(button)
        }
    }

    private func showPopover(_ button: NSStatusBarButton) {
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        popover.contentViewController?.view.window?.makeKey()

        eventMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] event in
            self?.closePopover(event)
        }
    }

    private func closePopover(_ sender: Any?) {
        if popover.isShown {
            popover.performClose(sender)
            if let monitor = eventMonitor {
                NSEvent.removeMonitor(monitor)
                eventMonitor = nil
            }
        }
    }
}
