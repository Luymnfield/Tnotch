import Foundation
import Network

public struct LocalSendPeer: Identifiable, Equatable, Codable, Sendable {
    public let id: String
    public let alias: String
    public let deviceModel: String
    public let deviceType: String
    public let ipAddress: String
    public let port: Int
    public let useHTTPS: Bool
    public let lastSeen: Date

    public init(
        id: String,
        alias: String,
        deviceModel: String = "Device",
        deviceType: String = "desktop",
        ipAddress: String,
        port: Int = 53317,
        useHTTPS: Bool = true,
        lastSeen: Date = Date()
    ) {
        self.id = id
        self.alias = alias
        self.deviceModel = deviceModel
        self.deviceType = deviceType
        self.ipAddress = ipAddress
        self.port = port
        self.useHTTPS = useHTTPS
        self.lastSeen = lastSeen
    }

    public var symbolName: String {
        switch deviceType.lowercased() {
        case "mobile", "phone": return "iphone"
        case "tablet": return "ipad"
        case "laptop": return "laptopcomputer"
        default: return "desktopcomputer"
        }
    }
}

/// Clean-room LocalSend v2 LAN discovery (UDP multicast 224.0.0.167:53317) and HTTP/HTTPS sender.
@MainActor
public final class LocalSendService: ObservableObject {
    @Published public private(set) var peers: [LocalSendPeer] = []
    @Published public private(set) var transferStatus: String?
    @Published public private(set) var isSending = false

    private var listener: NWListener?
    private let ownFingerprint = UUID().uuidString
    private let isDemo: Bool

    public init(isDemo: Bool = false) {
        self.isDemo = isDemo
    }

    public static func demo() -> LocalSendService {
        let svc = LocalSendService(isDemo: true)
        svc.peers = [
            LocalSendPeer(id: "demo-iphone", alias: "Yang’s iPhone", deviceModel: "iPhone", deviceType: "mobile", ipAddress: "192.168.1.42"),
            LocalSendPeer(id: "demo-studio", alias: "Mac Studio", deviceModel: "Mac", deviceType: "desktop", ipAddress: "192.168.1.88")
        ]
        return svc
    }

    public func startDiscovery() {
        guard !isDemo, listener == nil else { return }
        guard let port = NWEndpoint.Port(rawValue: 53317) else { return }
        do {
            let params = NWParameters.udp
            params.allowLocalEndpointReuse = true
            let udpListener = try NWListener(using: params, on: port)
            udpListener.newConnectionHandler = { [weak self] connection in
                connection.start(queue: .global(qos: .utility))
                connection.receiveMessage { data, _, _, _ in
                    if let data,
                       let endpointIP = Self.extractIPv4(from: connection.endpoint),
                       let peer = Self.parseAnnouncement(data: data, senderIP: endpointIP) {
                        Task { @MainActor in
                            guard let self, peer.id != self.ownFingerprint else { return }
                            self.upsertPeer(peer)
                        }
                    }
                    connection.cancel()
                }
            }
            udpListener.start(queue: .global(qos: .utility))
            listener = udpListener
        } catch {
            // Port may be bound by another LocalSend app on the host; degrade cleanly.
        }
    }

    public func stopDiscovery() {
        listener?.cancel()
        listener = nil
    }

    nonisolated public static func parseAnnouncement(data: Data, senderIP: String, now: Date = Date()) -> LocalSendPeer? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let alias = json["alias"] as? String else {
            return nil
        }
        let fingerprint = (json["fingerprint"] as? String) ?? senderIP
        let model = (json["deviceModel"] as? String) ?? "Device"
        let type = (json["deviceType"] as? String) ?? "desktop"
        let port = (json["port"] as? Int) ?? 53317
        let proto = (json["protocol"] as? String) ?? "https"
        return LocalSendPeer(
            id: fingerprint,
            alias: alias,
            deviceModel: model,
            deviceType: type,
            ipAddress: senderIP,
            port: port,
            useHTTPS: proto.lowercased() != "http",
            lastSeen: now
        )
    }

    private static func extractIPv4(from endpoint: NWEndpoint) -> String? {
        if case let .hostPort(host, _) = endpoint {
            switch host {
            case let .ipv4(addr):
                return "\(addr)".components(separatedBy: "%").first
            case let .name(name, _):
                return name
            default:
                return nil
            }
        }
        return nil
    }

    private func upsertPeer(_ peer: LocalSendPeer) {
        peers.removeAll { $0.id == peer.id }
        peers.insert(peer, at: 0)
        let cutoff = Date().addingTimeInterval(-120)
        peers.removeAll { $0.lastSeen < cutoff }
    }

    public func sendFiles(_ urls: [URL], to peer: LocalSendPeer) {
        guard !urls.isEmpty else { return }
        if isDemo {
            transferStatus = "Sent \(urls.count) file(s) to \(peer.alias)"
            return
        }
        isSending = true
        transferStatus = "Preparing transfer to \(peer.alias)…"

        Task.detached(priority: .userInitiated) {
            let scheme = peer.useHTTPS ? "https" : "http"
            let sessionDelegate = LocalSendInsecureCertDelegate()
            let session = URLSession(configuration: .ephemeral, delegate: sessionDelegate, delegateQueue: nil)

            var filesPayload: [String: [String: Any]] = [:]
            var fileMap: [(id: String, url: URL)] = []
            for url in urls {
                let fid = UUID().uuidString
                let size = (try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0
                filesPayload[fid] = [
                    "id": fid,
                    "fileName": url.lastPathComponent,
                    "size": size,
                    "fileType": "application/octet-stream"
                ]
                fileMap.append((fid, url))
            }

            let prepareBody: [String: Any] = [
                "info": [
                    "alias": Host.current().localizedName ?? "Tnotch",
                    "version": "2.1",
                    "deviceModel": "Mac",
                    "deviceType": "laptop",
                    "fingerprint": self.ownFingerprint
                ],
                "files": filesPayload
            ]

            guard let prepURL = URL(string: "\(scheme)://\(peer.ipAddress):\(peer.port)/api/localsend/v2/prepare-upload"),
                  let prepData = try? JSONSerialization.data(withJSONObject: prepareBody) else {
                await MainActor.run {
                    self.isSending = false
                    self.transferStatus = "Invalid LocalSend endpoint"
                }
                return
            }

            var prepReq = URLRequest(url: prepURL)
            prepReq.httpMethod = "POST"
            prepReq.timeoutInterval = 15
            prepReq.setValue("application/json", forHTTPHeaderField: "Content-Type")
            prepReq.httpBody = prepData

            do {
                let (data, resp) = try await session.data(for: prepReq)
                guard let http = resp as? HTTPURLResponse, (200...299).contains(http.statusCode),
                      let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let sessionId = json["sessionId"] as? String,
                      let tokens = json["files"] as? [String: String] else {
                    throw NSError(domain: "LocalSend", code: -1, userInfo: [NSLocalizedDescriptionKey: "Peer declined or unavailable"])
                }

                for (fid, fileURL) in fileMap {
                    guard let tok = tokens[fid],
                          let fileData = try? Data(contentsOf: fileURL),
                          let uploadURL = URL(string: "\(scheme)://\(peer.ipAddress):\(peer.port)/api/localsend/v2/upload?sessionId=\(sessionId)&fileId=\(fid)&token=\(tok)") else {
                        continue
                    }
                    var upReq = URLRequest(url: uploadURL)
                    upReq.httpMethod = "POST"
                    upReq.timeoutInterval = 60
                    upReq.httpBody = fileData
                    _ = try await session.data(for: upReq)
                }

                await MainActor.run {
                    self.isSending = false
                    self.transferStatus = "Sent \(urls.count) file(s) to \(peer.alias)"
                }
            } catch {
                await MainActor.run {
                    self.isSending = false
                    self.transferStatus = error.localizedDescription
                }
            }
        }
    }
}

private final class LocalSendInsecureCertDelegate: NSObject, URLSessionDelegate, @unchecked Sendable {
    func urlSession(
        _ session: URLSession,
        didReceive challenge: URLAuthenticationChallenge,
        completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        // LocalSend peers on LAN use self-signed TLS certificates.
        if let trust = challenge.protectionSpace.serverTrust {
            completionHandler(.useCredential, URLCredential(trust: trust))
        } else {
            completionHandler(.performDefaultHandling, nil)
        }
    }
}
