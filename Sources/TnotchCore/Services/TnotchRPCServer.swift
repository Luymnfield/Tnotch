import Foundation
import Network

@MainActor
public final class TnotchRPCServer: ObservableObject {
    @Published public private(set) var isListening = false
    @Published public private(set) var port: UInt16 = 49210

    private var listener: NWListener?
    private weak var coordinator: NotchCoordinator?

    public init(coordinator: NotchCoordinator? = nil) {
        self.coordinator = coordinator
    }

    public func attach(coordinator: NotchCoordinator) {
        self.coordinator = coordinator
    }

    public func start(port: UInt16 = 49210) {
        stop()
        self.port = port
        guard let nwPort = NWEndpoint.Port(rawValue: port) else { return }

        let params = NWParameters.tcp
        params.requiredLocalEndpoint = NWEndpoint.hostPort(host: .ipv4(.loopback), port: nwPort)

        do {
            let listener = try NWListener(using: params)
            listener.stateUpdateHandler = { [weak self] state in
                Task { @MainActor in
                    switch state {
                    case .ready:
                        self?.isListening = true
                    case .failed, .cancelled:
                        self?.isListening = false
                    default:
                        break
                    }
                }
            }
            listener.newConnectionHandler = { [weak self] conn in
                self?.handleConnection(conn)
            }
            listener.start(queue: DispatchQueue(label: "com.toolula.tnotch.rpc"))
            self.listener = listener
        } catch {
            isListening = false
        }
    }

    public func stop() {
        listener?.cancel()
        listener = nil
        isListening = false
    }

    private nonisolated func handleConnection(_ connection: NWConnection) {
        connection.start(queue: DispatchQueue(label: "com.toolula.tnotch.rpc.conn"))
        connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { [weak self] data, _, _, _ in
            guard let data, !data.isEmpty, let self else {
                connection.cancel()
                return
            }
            Task { @MainActor in
                let response = self.handleRPCData(data)
                connection.send(content: response, completion: .contentProcessed { _ in
                    connection.cancel()
                })
            }
        }
    }

    /// Pure JSON-RPC 2.0 request dispatcher (testable directly without sockets).
    public func handleRPCData(_ data: Data) -> Data {
        guard let req = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let method = req["method"] as? String else {
            return encodeJSON(["jsonrpc": "2.0", "error": ["code": -32700, "message": "Invalid JSON-RPC request"], "id": NSNull()])
        }

        let id = req["id"] ?? NSNull()
        let params = req["params"] as? [String: Any] ?? [:]

        switch method {
        case "tnotch.ping":
            return encodeJSON(["jsonrpc": "2.0", "result": ["status": "ok", "app": "Tnotch", "version": "1.0.0"], "id": id])

        case "tnotch.showHUD":
            let title = (params["title"] as? String) ?? "Notification"
            let subtitle = params["subtitle"] as? String
            let symbol = (params["symbol"] as? String) ?? "sparkles"
            let duration = (params["duration"] as? Double) ?? 2.4
            coordinator?.hudService.triggerHUD(.custom(title: title, subtitle: subtitle, symbolName: symbol), duration: duration)
            return encodeJSON(["jsonrpc": "2.0", "result": ["shown": true], "id": id])

        case "tnotch.setLiveActivity":
            let activityID = (params["id"] as? String) ?? "rpc"
            let title = (params["title"] as? String) ?? "Live Activity"
            let subtitle = (params["subtitle"] as? String) ?? ""
            let symbol = (params["symbol"] as? String) ?? "bolt.fill"
            let progress = params["progress"] as? Double
            coordinator?.hudService.setLiveActivity(
                CustomLiveActivity(id: activityID, title: title, subtitle: subtitle, symbolName: symbol, progress: progress)
            )
            return encodeJSON(["jsonrpc": "2.0", "result": ["active": true], "id": id])

        case "tnotch.clearLiveActivity":
            coordinator?.hudService.setLiveActivity(nil)
            return encodeJSON(["jsonrpc": "2.0", "result": ["cleared": true], "id": id])

        case "tnotch.startTimer":
            let seconds = (params["seconds"] as? Double) ?? 300
            let label = (params["label"] as? String) ?? "RPC Timer"
            coordinator?.utilities.startTimer(seconds: seconds, label: label)
            return encodeJSON(["jsonrpc": "2.0", "result": ["started": true, "seconds": seconds], "id": id])

        case "tnotch.registerExtension":
            let extID = (params["id"] as? String) ?? UUID().uuidString
            let title = (params["title"] as? String) ?? "Extension"
            let subtitle = (params["subtitle"] as? String) ?? ""
            let symbol = (params["symbol"] as? String) ?? "puzzlepiece.extension.fill"
            let badge = params["badge"] as? String
            let lines = (params["lines"] as? [String]) ?? []
            let actionURL = params["actionURL"] as? String
            coordinator?.extensionHost.upsert(
                ExtensionWidgetPayload(
                    id: extID,
                    title: title,
                    subtitle: subtitle,
                    symbolName: symbol,
                    badgeText: badge,
                    contentLines: lines,
                    actionURL: actionURL
                )
            )
            return encodeJSON(["jsonrpc": "2.0", "result": ["registered": true, "id": extID], "id": id])

        case "tnotch.removeExtension":
            if let extID = params["id"] as? String {
                coordinator?.extensionHost.remove(id: extID)
            }
            return encodeJSON(["jsonrpc": "2.0", "result": ["removed": true], "id": id])

        default:
            return encodeJSON(["jsonrpc": "2.0", "error": ["code": -32601, "message": "Method not found: \(method)"], "id": id])
        }
    }

    private func encodeJSON(_ obj: [String: Any]) -> Data {
        (try? JSONSerialization.data(withJSONObject: obj)) ?? Data("{\"jsonrpc\":\"2.0\"}\n".utf8)
    }
}
