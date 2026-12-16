import AppKit
import Combine
import SwiftUI
import TnotchCore

@main
struct TnotchEntry {
    static func main() {
        let args = CommandLine.arguments
        if let demoIndex = args.firstIndex(of: "--demo") {
            let outPath: String
            if demoIndex + 1 < args.count {
                outPath = args[demoIndex + 1]
            } else {
                outPath = FileManager.default.currentDirectoryPath + "/demo-output"
            }

            MainActor.assumeIsolated {
                let _ = NSApplication.shared
                let outURL = URL(fileURLWithPath: outPath, isDirectory: true)
                do {
                    let files = try DemoSnapshotRenderer.renderAll(to: outURL)
                    for f in files {
                        print("Rendered:", f.path)
                    }
                    exit(0)
                } catch {
                    fputs("Demo render failed: \(error)\n", stderr)
                    exit(1)
                }
            }
        }

        let app = NSApplication.shared
        let delegate = TnotchAppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}

@MainActor
final class TnotchAppDelegate: NSObject, NSApplicationDelegate {
    private let coordinator = NotchCoordinator()
    private var notchWindowController: NotchWindowController?
    private var settingsWindow: NSWindow?
    private var onboardingWindow: NSWindow?
    private var statusItem: NSStatusItem?
    private var cancellables = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let icon = SettingsView.loadAppIconImage() {
            NSApp.applicationIconImage = icon
        }

        coordinator.onOpenSettings = { [weak self] in
            self?.showSettings()
        }
        coordinator.onOpenOnboarding = { [weak self] in
            self?.showOnboarding()
        }
        coordinator.onQuit = {
            NSApp.terminate(nil)
        }

        let controller = NotchWindowController(coordinator: coordinator)
        self.notchWindowController = controller
        controller.showNotch()

        coordinator.startServices()
        syncMenuBarExtra()

        coordinator.settings.$showMenuBarExtra
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.syncMenuBarExtra()
            }
            .store(in: &cancellables)

        if !coordinator.settings.hasCompletedOnboarding {
            showOnboarding()
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        coordinator.stopServices()
        coordinator.utilities.disableKeepAwake()
        coordinator.utilities.deactivateCleanScreen()
    }

    private func syncMenuBarExtra() {
        if coordinator.settings.showMenuBarExtra {
            if statusItem == nil {
                let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
                if let button = item.button {
                    button.image = NSImage(systemSymbolName: "rectangle.topthird.inset.filled", accessibilityDescription: "Tnotch")
                    button.image?.isTemplate = true
                }
                item.menu = buildStatusMenu()
                statusItem = item
            }
        } else {
            if let statusItem {
                NSStatusBar.system.removeStatusItem(statusItem)
                self.statusItem = nil
            }
        }
    }

    private func buildStatusMenu() -> NSMenu {
        let menu = NSMenu()
        let toggle = NSMenuItem(title: "Toggle Tnotch", action: #selector(toggleNotchAction), keyEquivalent: "t")
        toggle.target = self
        menu.addItem(toggle)

        let settingsItem = NSMenuItem(title: "Settings…", action: #selector(openSettingsAction), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        let welcomeItem = NSMenuItem(title: "Welcome Guide", action: #selector(openOnboardingAction), keyEquivalent: "")
        welcomeItem.target = self
        menu.addItem(welcomeItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Quit Tnotch", action: #selector(quitAction), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
        return menu
    }

    @objc private func toggleNotchAction() {
        coordinator.toggleExpanded()
    }

    @objc private func openSettingsAction() {
        showSettings()
    }

    @objc private func openOnboardingAction() {
        showOnboarding()
    }

    @objc private func quitAction() {
        NSApp.terminate(nil)
    }

    private func showSettings() {
        if settingsWindow == nil {
            let view = SettingsView(coordinator: coordinator)
            let hosting = NSHostingController(rootView: view)
            let win = NSWindow(contentViewController: hosting)
            win.title = "Tnotch Settings"
            win.styleMask = [.titled, .closable, .miniaturizable]
            win.setContentSize(NSSize(width: 640, height: 430))
            win.center()
            win.isReleasedWhenClosed = false
            settingsWindow = win
        }
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    private func showOnboarding() {
        if onboardingWindow == nil {
            let view = OnboardingView(coordinator: coordinator) { [weak self] in
                self?.onboardingWindow?.close()
            }
            let hosting = NSHostingController(rootView: view)
            let win = NSWindow(contentViewController: hosting)
            win.title = "Welcome to Tnotch"
            win.styleMask = [.titled, .closable]
            win.center()
            win.isReleasedWhenClosed = false
            onboardingWindow = win
        }
        NSApp.activate(ignoringOtherApps: true)
        onboardingWindow?.makeKeyAndOrderFront(nil)
    }
}
