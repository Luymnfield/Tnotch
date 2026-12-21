import AppKit
import Combine
import SwiftUI

@MainActor
public final class NotchWindowController: NSWindowController {
    private let coordinator: NotchCoordinator
    private let panel: NotchPanel
    private let containerView: NotchDropContainerView
    private var cancellables = Set<AnyCancellable>()
    private var globalClickMonitor: Any?
    private var localMouseMonitor: Any?
    private var globalPointerMonitor: Any?
    private var localPointerMonitor: Any?
    private var lastHoverState = false

    public init(coordinator: NotchCoordinator) {
        self.coordinator = coordinator
        let initialFrame = coordinator.metrics.containerWindowFrame
        self.panel = NotchPanel(contentRect: initialFrame)
        self.containerView = NotchDropContainerView(coordinator: coordinator)

        super.init(window: panel)

        let hosting = NSHostingView(rootView: NotchRootView(coordinator: coordinator))
        hosting.translatesAutoresizingMaskIntoConstraints = false
        containerView.addSubview(hosting)
        NSLayoutConstraint.activate([
            hosting.leadingAnchor.constraint(equalTo: containerView.leadingAnchor),
            hosting.trailingAnchor.constraint(equalTo: containerView.trailingAnchor),
            hosting.topAnchor.constraint(equalTo: containerView.topAnchor),
            hosting.bottomAnchor.constraint(equalTo: containerView.bottomAnchor)
        ])

        panel.contentView = containerView
        observeCoordinator()
        observeScreenChanges()
        installMouseMonitors()
        syncWindowFrame()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public func showNotch() {
        syncWindowFrame()
        panel.orderFrontRegardless()
    }

    private func observeCoordinator() {
        coordinator.$metrics
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.syncWindowFrame()
            }
            .store(in: &cancellables)

        coordinator.$isExpanded
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.updateMousePassThrough()
                self?.updateKeyboardFocusPolicy()
                self?.updateFullscreenVisibility()
            }
            .store(in: &cancellables)

        coordinator.fullscreenMonitor.$isFullscreenAppActive
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.updateFullscreenVisibility()
            }
            .store(in: &cancellables)

        coordinator.$activeTab
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.updateKeyboardFocusPolicy()
            }
            .store(in: &cancellables)
    }

    private func updateFullscreenVisibility() {
        let targetAlpha: CGFloat = coordinator.shouldHideForFullscreen ? 0.0 : 1.0
        if panel.alphaValue != targetAlpha {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.18
                panel.animator().alphaValue = targetAlpha
            }
        }
    }

    private func observeScreenChanges() {
        NotificationCenter.default.publisher(for: NSApplication.didChangeScreenParametersNotification)
            .receive(on: RunLoop.main)
            .sink { [weak self] _ in
                self?.coordinator.recomputeGeometry()
            }
            .store(in: &cancellables)
    }

    private func syncWindowFrame() {
        let target = coordinator.metrics.containerWindowFrame
        if panel.frame != target {
            panel.setFrame(target, display: true)
        }
        updateMousePassThrough()
    }

    private func installMouseMonitors() {
        globalClickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                let mouse = NSEvent.mouseLocation
                let activeRect = self.activeScreenRect(padded: 4)
                if self.coordinator.isExpanded && !self.coordinator.isPinned && !activeRect.contains(mouse) {
                    self.coordinator.collapse()
                }
            }
        }

        localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.keyDown]) { [weak self] event in
            guard let self else { return event }
            if event.keyCode == 53, self.coordinator.isExpanded { // Esc
                self.coordinator.collapse(force: true)
                return nil
            }
            return event
        }

        // Follow pointer input events instead of polling the main run loop 20 times per second.
        // This keeps hover wake and drag wake responsive without waking the app while the
        // pointer is still.
        let pointerEvents: NSEvent.EventTypeMask = [.mouseMoved, .leftMouseDragged, .rightMouseDragged]
        globalPointerMonitor = NSEvent.addGlobalMonitorForEvents(matching: pointerEvents) { [weak self] _ in
            Task { @MainActor in
                self?.evaluatePointerLocation()
            }
        }
        localPointerMonitor = NSEvent.addLocalMonitorForEvents(matching: pointerEvents) { [weak self] event in
            self?.evaluatePointerLocation()
            return event
        }
    }

    private func evaluatePointerLocation() {
        let mouse = NSEvent.mouseLocation
        let isMouseDragging = (NSEvent.pressedMouseButtons & 1) != 0
        let padX: CGFloat = isMouseDragging ? 26 : (coordinator.isExpanded ? 12 : 4)
        let padY: CGFloat = isMouseDragging ? 18 : (coordinator.isExpanded ? 12 : 4)
        let hoverRect = activeScreenRect(paddedX: padX, paddedY: padY)
        let inside = hoverRect.contains(mouse)

        if !isMouseDragging, inside != lastHoverState {
            lastHoverState = inside
            coordinator.handlePointerHoverChanged(inside)
        }

        // Allow clicks to pass through when pointer is outside the active notch silhouette,
        // while keeping drag-drop wake receptive whenever the user drags near the top notch.
        let shouldIgnoreMouse = !inside && !coordinator.isDragTargeted
        if panel.ignoresMouseEvents != shouldIgnoreMouse {
            panel.ignoresMouseEvents = shouldIgnoreMouse
        }
    }

    private func updateMousePassThrough() {
        let mouse = NSEvent.mouseLocation
        let inside = activeScreenRect(paddedX: 8, paddedY: 8).contains(mouse)
        panel.ignoresMouseEvents = !inside && !coordinator.isDragTargeted
    }

    private func updateKeyboardFocusPolicy() {
        let wantsKey = coordinator.allowsKeyboardFocus
        panel.allowsKeyFocus = wantsKey
        if wantsKey {
            panel.makeKey()
        } else if panel.isKeyWindow {
            panel.resignKey()
        }
    }

    private func activeScreenRect(paddedX: CGFloat, paddedY: CGFloat) -> CGRect {
        let base = coordinator.isExpanded ? coordinator.metrics.expandedFrame : coordinator.metrics.collapsedFrame
        return base.insetBy(dx: -paddedX, dy: -paddedY)
    }

    private func activeScreenRect(padded: CGFloat) -> CGRect {
        activeScreenRect(paddedX: padded, paddedY: padded)
    }

    deinit {
        if let globalClickMonitor { NSEvent.removeMonitor(globalClickMonitor) }
        if let localMouseMonitor { NSEvent.removeMonitor(localMouseMonitor) }
        if let globalPointerMonitor { NSEvent.removeMonitor(globalPointerMonitor) }
        if let localPointerMonitor { NSEvent.removeMonitor(localPointerMonitor) }
    }
}

public final class NotchPanel: NSPanel {
    public var allowsKeyFocus = false

    public init(contentRect: CGRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + 3)
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]
        appearance = NSAppearance(named: .darkAqua)
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isMovable = false
        hidesOnDeactivate = false
        acceptsMouseMovedEvents = true
    }

    public override var canBecomeKey: Bool { allowsKeyFocus }
    public override var canBecomeMain: Bool { false }

    public override func performKeyEquivalent(with event: NSEvent) -> Bool {
        if StandardEditMenu.handle(event, in: self) { return true }
        return super.performKeyEquivalent(with: event)
    }
}

private final class NotchDropContainerView: NSView {
    private unowned let coordinator: NotchCoordinator

    init(coordinator: NotchCoordinator) {
        self.coordinator = coordinator
        super.init(frame: .zero)
        registerForDraggedTypes([.fileURL])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func draggingEntered(_ sender: NSDraggingInfo) -> NSDragOperation {
        let urls = extractURLs(from: sender)
        guard !urls.isEmpty else { return [] }
        Task { @MainActor in
            coordinator.handleDragEntered()
        }
        return .copy
    }

    override func draggingUpdated(_ sender: NSDraggingInfo) -> NSDragOperation {
        extractURLs(from: sender).isEmpty ? [] : .copy
    }

    override func draggingExited(_ sender: NSDraggingInfo?) {
        Task { @MainActor in
            coordinator.handleDragExited()
        }
    }

    override func performDragOperation(_ sender: NSDraggingInfo) -> Bool {
        let urls = extractURLs(from: sender)
        guard !urls.isEmpty else { return false }
        Task { @MainActor in
            _ = coordinator.handleDrop(urls: urls)
        }
        return true
    }

    private func extractURLs(from info: NSDraggingInfo) -> [URL] {
        let pb = info.draggingPasteboard
        return pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL] ?? []
    }
}

@MainActor
public final class ClipboardPointerPanelController {
    private var panel: ClipboardPopoverPanel?
    private var clickMonitor: Any?

    public init() {}

    public func toggleAtPointer(coordinator: NotchCoordinator) {
        if let panel, panel.isVisible {
            close()
            return
        }
        showAtPointer(coordinator: coordinator)
    }

    public func showAtPointer(coordinator: NotchCoordinator) {
        close()
        let size = NSSize(width: 340, height: 290)
        let mouse = NSEvent.mouseLocation
        let screenFrame = NSScreen.screens.first(where: { $0.frame.contains(mouse) })?.visibleFrame
            ?? NSScreen.main?.visibleFrame
            ?? NSRect(x: 0, y: 0, width: 1440, height: 900)

        var originX = mouse.x - size.width / 2
        var originY = mouse.y - size.height - 12
        originX = max(screenFrame.minX + 12, min(screenFrame.maxX - size.width - 12, originX))
        if originY < screenFrame.minY + 12 {
            originY = min(screenFrame.maxY - size.height - 12, mouse.y + 16)
        }

        let popoverPanel = ClipboardPopoverPanel(contentRect: NSRect(origin: NSPoint(x: originX, y: originY), size: size))
        let view = ClipboardTabView(
            clipboardManager: coordinator.clipboardManager,
            isDemoMode: false,
            compactPopover: true,
            onDismiss: { [weak self] in
                self?.close()
            }
        )
        .padding(10)
        .background(Color.black.opacity(0.92), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .strokeBorder(Color.white.opacity(0.14), lineWidth: 0.8)
        )

        popoverPanel.contentViewController = NSHostingController(rootView: view)
        popoverPanel.onEscape = { [weak self] in
            self?.close()
        }
        popoverPanel.makeKeyAndOrderFront(nil)
        self.panel = popoverPanel

        clickMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            Task { @MainActor in
                guard let self, let p = self.panel else { return }
                if !p.frame.contains(NSEvent.mouseLocation) {
                    self.close()
                }
            }
        }
    }

    public func close() {
        if let clickMonitor {
            NSEvent.removeMonitor(clickMonitor)
            self.clickMonitor = nil
        }
        panel?.orderOut(nil)
        panel = nil
    }
}

private final class ClipboardPopoverPanel: NSPanel {
    var onEscape: (() -> Void)?

    init(contentRect: CGRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        level = .floating
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
    }

    override var canBecomeKey: Bool { true }

    override func cancelOperation(_ sender: Any?) {
        onEscape?()
    }
}
