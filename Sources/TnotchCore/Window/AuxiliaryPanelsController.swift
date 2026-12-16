import AppKit
import SwiftUI

/// Floating always-on-top PTY Terminal pop-out window synced to the live `TerminalSessionService`.
@MainActor
public final class TerminalPopOutController: ObservableObject {
    @Published public private(set) var isPoppedOut = false
    private var panel: NSPanel?

    public init() {}

    public func togglePopOut(coordinator: NotchCoordinator) {
        if isPoppedOut {
            dockBack()
        } else {
            popOut(coordinator: coordinator)
        }
    }

    public func popOut(coordinator: NotchCoordinator) {
        if let panel {
            panel.makeKeyAndOrderFront(nil)
            isPoppedOut = true
            return
        }

        let size = NSSize(width: 560, height: 340)
        let screenFrame = NSScreen.main?.visibleFrame ?? NSRect(x: 200, y: 200, width: 1200, height: 800)
        let origin = NSPoint(x: screenFrame.midX - size.width / 2, y: screenFrame.midY - size.height / 2 + 80)

        let p = NSPanel(
            contentRect: NSRect(origin: origin, size: size),
            styleMask: [.titled, .closable, .resizable, .utilityWindow],
            backing: .buffered,
            defer: false
        )
        p.title = "Tnotch Terminal"
        p.isFloatingPanel = true
        p.level = .floating
        p.appearance = NSAppearance(named: .darkAqua)
        p.isReleasedWhenClosed = false
        p.contentView = NSHostingView(
            rootView: PopOutTerminalView(
                coordinator: coordinator,
                onDockBack: { [weak self] in self?.dockBack() }
            )
        )
        NotificationCenter.default.addObserver(forName: NSWindow.willCloseNotification, object: p, queue: .main) { [weak self] _ in
            Task { @MainActor in
                self?.isPoppedOut = false
            }
        }
        panel = p
        p.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        isPoppedOut = true
    }

    public func dockBack() {
        panel?.orderOut(nil)
        isPoppedOut = false
    }
}

private struct PopOutTerminalView: View {
    @ObservedObject var coordinator: NotchCoordinator
    @ObservedObject private var terminal: TerminalSessionService
    @State private var inputText = ""
    let onDockBack: () -> Void

    init(coordinator: NotchCoordinator, onDockBack: @escaping () -> Void) {
        self.coordinator = coordinator
        self.terminal = coordinator.terminalService
        self.onDockBack = onDockBack
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Circle()
                    .fill(Color(red: 0.52, green: 0.78, blue: 0.68))
                    .frame(width: 7, height: 7)
                Text("zsh · \(terminal.displayDirectory)")
                    .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.9))
                Spacer()
                Button("Dock to Notch") {
                    onDockBack()
                    coordinator.expand(tab: .terminal)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
            }
            .padding(.horizontal, 12)
            .padding(.top, 10)

            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(terminal.lines) { line in
                            Text(line.plainText)
                                .font(.system(size: 11.5, design: .monospaced))
                                .foregroundStyle(.white.opacity(0.88))
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .id(line.id)
                        }
                    }
                    .padding(10)
                }
                .onChange(of: terminal.lines.last?.id) { _, last in
                    if let last {
                        proxy.scrollTo(last, anchor: .bottom)
                    }
                }
            }
            .background(Color.black.opacity(0.72), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            .padding(.horizontal, 12)

            HStack(spacing: 8) {
                Text("❯")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundStyle(Color(red: 0.52, green: 0.78, blue: 0.68))
                TextField("Command…", text: $inputText)
                    .textFieldStyle(.plain)
                    .font(.system(size: 12, design: .monospaced))
                    .onSubmit {
                        let cmd = inputText
                        inputText = ""
                        terminal.submitCommand(cmd)
                    }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .padding(.horizontal, 12)
            .padding(.bottom, 10)
        }
        .background(Color(red: 0.06, green: 0.07, blue: 0.08))
    }
}

/// Optional liquid notch-shaped floating mini media controls bar beneath the top edge.
@MainActor
public final class FloatingMediaWindowController {
    private var panel: NSPanel?

    public init() {}

    public func syncVisibility(shouldShow: Bool, coordinator: NotchCoordinator) {
        if shouldShow {
            show(coordinator: coordinator)
        } else {
            hide()
        }
    }

    public func show(coordinator: NotchCoordinator) {
        let m = coordinator.metrics
        let w: CGFloat = 292
        let h: CGFloat = 46
        let screen = NSScreen.main?.frame ?? CGRect(x: 0, y: 0, width: 1728, height: 1117)
        let frame = NSRect(
            x: (m.collapsedFrame.midX - w / 2).rounded(),
            y: m.collapsedFrame.minY - h - 6,
            width: w,
            height: h
        )
        let safeFrame = NSRect(
            x: max(screen.minX + 12, min(screen.maxX - w - 12, frame.minX)),
            y: frame.minY,
            width: w,
            height: h
        )

        if let panel {
            if panel.frame != safeFrame {
                panel.setFrame(safeFrame, display: true)
            }
            if !panel.isVisible {
                panel.orderFrontRegardless()
            }
            return
        }

        let p = NSPanel(
            contentRect: safeFrame,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        p.level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.mainMenuWindow)) + 2)
        p.collectionBehavior = [.canJoinAllSpaces, .ignoresCycle, .stationary]
        p.appearance = NSAppearance(named: .darkAqua)
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = true
        p.contentView = NSHostingView(rootView: FloatingMediaPillView(coordinator: coordinator))
        panel = p
        p.orderFrontRegardless()
    }

    public func hide() {
        panel?.orderOut(nil)
    }
}

private struct FloatingMediaPillView: View {
    @ObservedObject var coordinator: NotchCoordinator
    @ObservedObject private var media: MediaController

    init(coordinator: NotchCoordinator) {
        self.coordinator = coordinator
        self.media = coordinator.mediaController
    }

    var body: some View {
        HStack(spacing: 10) {
            MiniArtworkOrBadge(data: media.state.artworkData)
            VStack(alignment: .leading, spacing: 1) {
                Text(media.state.title)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                Text(media.state.artist)
                    .font(.system(size: 9.5))
                    .foregroundStyle(.white.opacity(0.60))
                    .lineLimit(1)
            }
            Spacer(minLength: 4)
            HStack(spacing: 8) {
                Button { media.previousTrack() } label: {
                    Image(systemName: "backward.fill").font(.system(size: 11))
                }
                .buttonStyle(.plain)
                Button { media.togglePlayPause() } label: {
                    Image(systemName: media.state.isPlaying ? "pause.fill" : "play.fill").font(.system(size: 12))
                }
                .buttonStyle(.plain)
                Button { media.nextTrack() } label: {
                    Image(systemName: "forward.fill").font(.system(size: 11))
                }
                .buttonStyle(.plain)
            }
            .foregroundStyle(.white.opacity(0.92))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Color(.displayP3, red: 0, green: 0, blue: 0, opacity: 1), in: Capsule())
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.10), lineWidth: 0.7))
        .onTapGesture {
            coordinator.expand(tab: .media)
        }
    }
}

/// Optional Full-Screen Album Artwork ambient backdrop preview.
@MainActor
public final class FullScreenArtworkController {
    private var windows: [NSWindow] = []

    public init() {}

    public func toggle(mediaController: MediaController) {
        if !windows.isEmpty {
            close()
            return
        }
        for screen in NSScreen.screens {
            let win = NSWindow(
                contentRect: screen.frame,
                styleMask: [.borderless],
                backing: .buffered,
                defer: false,
                screen: screen
            )
            win.level = .screenSaver
            win.appearance = NSAppearance(named: .darkAqua)
            win.backgroundColor = .black
            win.contentView = NSHostingView(
                rootView: FullScreenArtworkBackdropView(mediaController: mediaController) { [weak self] in
                    self?.close()
                }
            )
            win.makeKeyAndOrderFront(nil)
            windows.append(win)
        }
    }

    public func close() {
        for w in windows { w.orderOut(nil) }
        windows.removeAll()
    }
}

private struct FullScreenArtworkBackdropView: View {
    @ObservedObject var mediaController: MediaController
    let onDismiss: () -> Void

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            if let data = mediaController.state.artworkData, let img = NSImage(data: data) {
                Image(nsImage: img)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .blur(radius: 72)
                    .opacity(0.45)
                    .ignoresSafeArea()
            }
            VStack(spacing: 20) {
                if let data = mediaController.state.artworkData, let img = NSImage(data: data) {
                    Image(nsImage: img)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(width: 280, height: 280)
                        .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                        .shadow(radius: 30)
                } else {
                    Image(systemName: "music.note")
                        .font(.system(size: 72, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.7))
                        .frame(width: 220, height: 220)
                        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                }
                Text(mediaController.state.title.isEmpty ? "No Track Playing" : mediaController.state.title)
                    .font(.system(size: 28, weight: .bold))
                    .foregroundStyle(.white)
                Text(mediaController.state.artist)
                    .font(.system(size: 16, weight: .medium))
                    .foregroundStyle(.white.opacity(0.7))
                Text("Click anywhere to dismiss")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.45))
                    .padding(.top, 16)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture { onDismiss() }
    }
}
