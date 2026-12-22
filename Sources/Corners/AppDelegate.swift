import AppKit
import ServiceManagement
import SwiftUI

/// Corners runs in the background with no Dock or menu bar icon. Opening the app again while it's
/// running shows its settings.
@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private let settings = Settings()
    private var screenCorners: [Overlay] = []  // [screen 0: TL TR BL BR, screen 1: …]
    private var spaceCorners: [UInt64: [Overlay]] = [:]  // full-screen space: [TL, TR]
    private var settingsWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        if Bundle.main.bundlePath.hasPrefix("/Applications/"), settings.once("loginConfigured") {
            try? SMAppService.mainApp.register()  // on by default; after this it's the user's choice
        }
        NSApp.mainMenu = makeMainMenu()
        settings.onChange = { [weak self] in self?.apply() }
        NotificationCenter.default.addObserver(self, selector: #selector(screensChanged),
                                               name: NSApplication.didChangeScreenParametersNotification, object: nil)
        NSWorkspace.shared.notificationCenter.addObserver(self, selector: #selector(updateFullScreenCorners),
                                                          name: NSWorkspace.activeSpaceDidChangeNotification, object: nil)
        apply()
        if settings.once("welcomed") { showSettings() }  // nothing else would tell the user it's running
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows: Bool) -> Bool {
        showSettings()
        return false
    }

    // MARK: Corners

    /// Radius for each screen. Matching: its own hardware corners, else the built-in panel's (so an
    /// external monitor looks like the laptop), else the manual radius.
    private func radii(for screens: [NSScreen]) -> [CGFloat] {
        let manual = CGFloat(settings.radius)
        guard settings.matchDisplay else { return screens.map { _ in manual } }
        let hardware = screens.map(\.hardwareCornerRadius)
        let fallback = hardware.max().flatMap { $0 > 0 ? $0 : nil } ?? manual
        return hardware.map { $0 > 0 ? $0 : fallback }
    }

    /// Syncs every corner window with the current settings and screens, reusing existing windows.
    @objc private func apply() {
        let screens = NSScreen.screens, radii = radii(for: screens)
        if settings.matchDisplay, let r = radii.first, settings.displayRadius != r { settings.displayRadius = r }
        while screenCorners.count > screens.count * 4 { screenCorners.removeLast().close() }
        while screenCorners.count < screens.count * 4 {
            screenCorners.append(Overlay(corner: Overlay.allCorners[screenCorners.count % 4], home: .aboveSpaces))
        }
        for (i, overlay) in screenCorners.enumerated() {
            update(overlay, in: screens[i / 4].frame, radius: radii[i / 4])
        }
        updateFullScreenCorners()
    }

    /// Below the notch, a full-screen app has square top corners. Each full-screen space gets its own
    /// pair of windows, so they slide with the app when the user swipes between spaces.
    @objc private func updateFullScreenCorners() {
        let screens = NSScreen.screens, radii = radii(for: screens)
        let spaces = settings.enabled && settings.fullScreen ? Spaces.fullScreen() : [:]
        var current: Set<UInt64> = []
        for (screen, radius) in zip(screens, radii) {
            guard let area = screen.fullScreenArea else { continue }
            for space in spaces[screen.uuid] ?? (screen == screens.first ? spaces["Main"] : nil) ?? [] {
                current.insert(space)
                let pair = spaceCorners[space] ?? Overlay.topCorners.map { Overlay(corner: $0, home: .fullScreen(space)) }
                spaceCorners[space] = pair
                pair.forEach { update($0, in: area, radius: radius) }
            }
        }
        for (space, pair) in spaceCorners where !current.contains(space) {
            pair.forEach { $0.close() }
            spaceCorners[space] = nil
        }
    }

    private func update(_ overlay: Overlay, in area: NSRect, radius: CGFloat) {
        let sharing: NSWindow.SharingType = settings.inScreenshots ? .readOnly : .none
        if overlay.sharingType != sharing { overlay.sharingType = sharing }
        if settings.enabled, radius > 0, settings.corners.contains(overlay.corner) {
            overlay.show(in: area, radius: radius)
        } else {
            overlay.orderOut(nil)
        }
    }

    /// Displays settle in several steps; coalesce bursts into a single rebuild.
    @objc private func screensChanged() {
        NSObject.cancelPreviousPerformRequests(withTarget: self, selector: #selector(apply), object: nil)
        perform(#selector(apply), with: nil, afterDelay: 0.2)
    }

    // MARK: Settings window

    private func showSettings() {
        let window = settingsWindow ?? makeSettingsWindow()
        settingsWindow = window
        NSApp.activate()
        window.makeKeyAndOrderFront(nil)
        window.orderFrontRegardless()
    }

    private func makeSettingsWindow() -> NSWindow {
        let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(settings: settings)))
        window.title = "Corners"
        window.styleMask = [.titled, .closable]
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]  // also over a full-screen app
        window.isReleasedWhenClosed = false
        window.delegate = self
        window.center()
        return window
    }

    func windowWillClose(_ notification: Notification) {
        settingsWindow = nil  // built again next time; nothing to keep in memory
    }

    /// Never on screen (the app has no menu bar); it's what makes ⌘W and ⌘Q work in the settings.
    private func makeMainMenu() -> NSMenu {
        let submenu = NSMenu()
        submenu.addItem(withTitle: "Close", action: #selector(NSWindow.performClose), keyEquivalent: "w")
        submenu.addItem(withTitle: "Quit Corners", action: #selector(NSApplication.terminate), keyEquivalent: "q")
        let item = NSMenuItem()
        item.submenu = submenu
        let menu = NSMenu()
        menu.addItem(item)
        return menu
    }
}

private extension NSScreen {
    /// The window server's name for this display.
    var uuid: String {
        guard let id = displayID, let uuid = CGDisplayCreateUUIDFromDisplayID(id)?.takeRetainedValue() else { return "" }
        return CFUUIDCreateString(nil, uuid) as String
    }
}
