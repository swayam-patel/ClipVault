// MARK: - ClipVaultApp.swift

import SwiftUI
import AppKit

@main
struct ClipVaultApp: App {

    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        WindowGroup {
            MainHistoryView(viewModel: appDelegate.viewModel)
                .frame(minWidth: 480, maxWidth: 800, minHeight: 400, maxHeight: 700)
        }
        .windowStyle(.hiddenTitleBar)
        .windowResizability(.contentMinSize)
        .commands { CommandGroup(replacing: .newItem) {} }

        Settings {
            SettingsView(settings: appDelegate.settings, viewModel: appDelegate.viewModel)
        }
    }
}

// MARK: - AppDelegate

final class AppDelegate: NSObject, NSApplicationDelegate {

    let settings = SettingsManager.shared
    let store    = ClipboardStore()

    private(set) lazy var monitor: ClipboardMonitor = {
        ClipboardMonitor(store: store, settings: settings)
    }()

    @MainActor
    private(set) lazy var viewModel: ClipboardViewModel = {
        ClipboardViewModel(store: store, monitor: monitor, settings: settings)
    }()

    private let shortcutManager = GlobalShortcutManager()
    private var statusItem: NSStatusItem?

    func applicationDidFinishLaunching(_ notification: Notification) {
        monitor.start()
        configureMainWindow()
        shortcutManager.onShortcutTriggered = { [weak self] in self?.showMainWindow() }
        shortcutManager.start()
        setupMenuBarItem()
    }

    func applicationWillTerminate(_ notification: Notification) {
        monitor.stop()
        shortcutManager.stop()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag { showMainWindow() }
        return true
    }

    private func configureMainWindow() {
        guard let window = NSApplication.shared.windows.first else { return }
        window.titlebarAppearsTransparent = true
        window.titleVisibility            = .hidden
        window.isMovableByWindowBackground = true
        window.standardWindowButton(.zoomButton)?.isHidden        = true
        window.standardWindowButton(.miniaturizeButton)?.isHidden  = true
        window.level              = .normal
        window.collectionBehavior = [.canJoinAllSpaces, .managed]
        window.center()
    }

    private func showMainWindow() {
        NSApplication.shared.windows.first?.makeKeyAndOrderFront(nil)
        NSApplication.shared.activate(ignoringOtherApps: true)
    }

    private func setupMenuBarItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        guard let button = statusItem?.button else { return }
        button.image = NSImage(systemSymbolName: "clipboard", accessibilityDescription: "ClipVault")
        button.image?.isTemplate = true

        let menu = NSMenu()
        menu.addItem(withTitle: "Show ClipVault", action: #selector(showFromMenu), keyEquivalent: "")
        menu.addItem(.separator())
        menu.addItem(withTitle: "Quit ClipVault", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        statusItem?.menu = menu
    }

    @objc private func showFromMenu() { showMainWindow() }
}
