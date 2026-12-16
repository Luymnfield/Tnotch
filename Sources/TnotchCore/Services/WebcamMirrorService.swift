import AVFoundation
import AppKit
import Foundation
import SwiftUI

public enum WebcamAuthorizationState: String, Sendable {
    case notDetermined
    case authorized
    case denied
}

@MainActor
public final class WebcamMirrorService: ObservableObject {
    @Published public private(set) var isRunning = false
    @Published public private(set) var isMirrored = true
    @Published public private(set) var authorizationState: WebcamAuthorizationState = .notDetermined
    @Published public private(set) var statusNote: String = "Camera ready"

    public let session = AVCaptureSession()
    private var configured = false
    private let isDemo: Bool

    public init(isDemo: Bool = false) {
        self.isDemo = isDemo
        refreshAuthorizationState()
    }

    public static func demo() -> WebcamMirrorService {
        let svc = WebcamMirrorService(isDemo: true)
        svc.authorizationState = .authorized
        svc.statusNote = "Mirror Preview Ready"
        return svc
    }

    public func refreshAuthorizationState() {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized: authorizationState = .authorized
        case .notDetermined: authorizationState = .notDetermined
        case .denied, .restricted: authorizationState = .denied
        @unknown default: authorizationState = .denied
        }
    }

    public func toggleMirrorPreview() {
        if isRunning {
            stopPreview()
        } else {
            startPreview()
        }
    }

    public func toggleHorizontalFlip() {
        isMirrored.toggle()
    }

    public func startPreview() {
        guard !isDemo else {
            isRunning = true
            return
        }
        let status = AVCaptureDevice.authorizationStatus(for: .video)
        if status == .notDetermined {
            AVCaptureDevice.requestAccess(for: .video) { [weak self] granted in
                Task { @MainActor in
                    self?.refreshAuthorizationState()
                    if granted {
                        self?.startPreview()
                    } else {
                        self?.statusNote = "Camera permission denied"
                    }
                }
            }
            return
        }
        guard status == .authorized else {
            authorizationState = .denied
            statusNote = "Grant Camera in System Settings"
            return
        }

        if !configured {
            configureSession()
        }
        guard configured else { return }
        let captureSession = session
        DispatchQueue.global(qos: .userInitiated).async {
            if !captureSession.isRunning {
                captureSession.startRunning()
            }
        }
        isRunning = true
        statusNote = "Live Mirror"
    }

    public func stopPreview() {
        isRunning = false
        guard !isDemo else { return }
        let captureSession = session
        DispatchQueue.global(qos: .userInitiated).async {
            if captureSession.isRunning {
                captureSession.stopRunning()
            }
        }
        statusNote = "Paused"
    }

    private func configureSession() {
        session.beginConfiguration()
        session.sessionPreset = .medium
        defer { session.commitConfiguration() }

        guard let device = AVCaptureDevice.default(for: .video),
              let input = try? AVCaptureDeviceInput(device: device),
              session.canAddInput(input) else {
            statusNote = "No camera found"
            return
        }
        session.addInput(input)
        configured = true
    }
}

public struct WebcamPreviewRepresentable: NSViewRepresentable {
    public let session: AVCaptureSession
    public let isMirrored: Bool

    public init(session: AVCaptureSession, isMirrored: Bool) {
        self.session = session
        self.isMirrored = isMirrored
    }

    public func makeNSView(context: Context) -> WebcamPreviewNSView {
        WebcamPreviewNSView(session: session, isMirrored: isMirrored)
    }

    public func updateNSView(_ nsView: WebcamPreviewNSView, context: Context) {
        nsView.updateMirrored(isMirrored)
    }
}

public final class WebcamPreviewNSView: NSView {
    private let previewLayer: AVCaptureVideoPreviewLayer

    public init(session: AVCaptureSession, isMirrored: Bool) {
        self.previewLayer = AVCaptureVideoPreviewLayer(session: session)
        super.init(frame: .zero)
        wantsLayer = true
        previewLayer.videoGravity = .resizeAspectFill
        layer = previewLayer
        updateMirrored(isMirrored)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    public override func layout() {
        super.layout()
        previewLayer.frame = bounds
    }

    public func updateMirrored(_ mirrored: Bool) {
        if let conn = previewLayer.connection, conn.isVideoMirroringSupported {
            conn.automaticallyAdjustsVideoMirroring = false
            conn.isVideoMirrored = mirrored
        }
    }
}
