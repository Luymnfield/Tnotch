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
    private let clipboardPointerController = ClipboardPointerPanelController()
    private var settingsWindow: NSWindow?
    private var onboardingWindow: NSWindow?
    private var statusItem: NSStatusItem?
    private var cancellables = Set<AnyCancellable>()

    func applicationDidFinishLaunching(_ notification: Notification) {
        StandardEditMenu.install()
        if let icon = SettingsView.loadAppIconImage() {
            NSApp.applicationIconImage = icon
        }

        coordinator.onOpenSettings = { [weak self] in
            self?.showSettings()
        }
        coordinator.onOpenOnboarding = { [weak self] in
            self?.showOnboarding()
        }
        coordinator.onOpenClipboardAtPointer = { [weak self] in
            guard let self else { return }
            self.clipboardPointerController.toggleAtPointer(coordinator: self.coordinator)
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
        coordinator.utilities.deactivateCleanKeyboard()
    }

    private func syncMenuBarExtra() {
        if coordinator.settings.showMenuBarExtra {
            if statusItem == nil {
                let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
                if let button = item.button {
                    button.image = Self.makeMenuBarTIcon()
                    button.toolTip = "Tnotch"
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

        let btItem = NSMenuItem(title: "Toggle Bluetooth", action: #selector(toggleBluetoothAction), keyEquivalent: "b")
        btItem.target = self
        menu.addItem(btItem)

        let clipItem = NSMenuItem(title: "Clipboard at Pointer", action: #selector(openClipboardPointerAction), keyEquivalent: "v")
        clipItem.target = self
        menu.addItem(clipItem)

        let pickerItem = NSMenuItem(title: "Screen Color Picker", action: #selector(openColorPickerAction), keyEquivalent: "c")
        pickerItem.target = self
        menu.addItem(pickerItem)

        let assistantItem = NSMenuItem(title: "Screen AI Assistant", action: #selector(openScreenAssistantAction), keyEquivalent: "")
        assistantItem.target = self
        menu.addItem(assistantItem)

        let popTermItem = NSMenuItem(title: "Pop Out Terminal", action: #selector(popOutTerminalAction), keyEquivalent: "")
        popTermItem.target = self
        menu.addItem(popTermItem)

        let lockPreviewItem = NSMenuItem(title: "Preview Lock Screen", action: #selector(previewLockScreenAction), keyEquivalent: "")
        lockPreviewItem.target = self
        menu.addItem(lockPreviewItem)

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

    @objc private func toggleBluetoothAction() {
        coordinator.bluetoothMonitor.toggleBluetoothPower()
    }

    private static func makeMenuBarTIcon() -> NSImage {
        let size = NSSize(width: 18, height: 18)
        let img = NSImage(size: size, flipped: false) { _ in
            let combined = NSBezierPath()
            // Top horizontal pill crossbar (inspired by Tnotch hardware notch 'T' mark)
            let topBar = NSBezierPath(
                roundedRect: NSRect(x: 2.2, y: 11.4, width: 13.6, height: 4.0),
                xRadius: 2.0,
                yRadius: 2.0
            )
            // Vertical rounded stem
            let stem = NSBezierPath(
                roundedRect: NSRect(x: 7.0, y: 2.5, width: 4.0, height: 11.8),
                xRadius: 2.0,
                yRadius: 2.0
            )
            // Subtle pinhole camera dot on the crossbar using even-odd cutout
            let dot = NSBezierPath(ovalIn: NSRect(x: 4.1, y: 12.7, width: 1.4, height: 1.4))

            combined.append(topBar)
            combined.append(stem)
            combined.append(dot)
            combined.windingRule = .evenOdd

            NSColor.black.setFill()
            combined.fill()
            return true
        }
        img.isTemplate = true
        return img
    }

    @objc private func openClipboardPointerAction() {
        clipboardPointerController.toggleAtPointer(coordinator: coordinator)
    }

    @objc private func openColorPickerAction() {
        coordinator.colorPicker.sampleFromScreen { [weak self] in
            self?.coordinator.expand(tab: .tools)
        }
    }

    @objc private func openScreenAssistantAction() {
        coordinator.screenAssistant.captureInteractiveRegion()
        coordinator.expand(tab: .tools)
    }

    @objc private func popOutTerminalAction() {
        coordinator.terminalService.startIfNeeded()
        coordinator.terminalPopOut.togglePopOut(coordinator: coordinator)
    }

    @objc private func previewLockScreenAction() {
        coordinator.lockScreenManager.showPreviewOverlay()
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
