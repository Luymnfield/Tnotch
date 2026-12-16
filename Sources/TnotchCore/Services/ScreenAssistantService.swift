import AppKit
import Foundation

public struct ScreenAssistantMessage: Identifiable, Equatable, Sendable {
    public let id: UUID
    public let prompt: String
    public let response: String
    public let createdAt: Date

    public init(id: UUID = UUID(), prompt: String, response: String, createdAt: Date = Date()) {
        self.id = id
        self.prompt = prompt
        self.response = response
        self.createdAt = createdAt
    }
}

/// Captures a screen snapshot and queries any OpenAI-compatible vision/chat endpoint.
@MainActor
public final class ScreenAssistantService: ObservableObject {
    @Published public private(set) var capturedImageData: Data?
    @Published public private(set) var messages: [ScreenAssistantMessage] = []
    @Published public private(set) var isAsking = false
    @Published public private(set) var errorMessage: String?

    private static let apiKeyAccount = "tnotch.screenAssistant.apiKey"
    private let isDemo: Bool

    public init(isDemo: Bool = false) {
        self.isDemo = isDemo
    }

    public static func demo() -> ScreenAssistantService {
        let svc = ScreenAssistantService(isDemo: true)
        svc.messages = [
            ScreenAssistantMessage(
                prompt: "Summarize this window",
                response: "Tnotch is running live with pure Display P3 black bezel matching, per-core CPU telemetry, synced lyrics, and local AI quota tracking."
            )
        ]
        return svc
    }

    public func saveAPIKey(_ key: String) {
        AIKeychainStore.save(account: Self.apiKeyAccount, secret: key)
    }

    public func loadAPIKey() -> String {
        AIKeychainStore.load(account: Self.apiKeyAccount) ?? ""
    }

    public func captureInteractiveRegion() {
        errorMessage = nil
        let tmpURL = FileManager.default.temporaryDirectory
            .appendingPathComponent("tnotch-capture-\(UUID().uuidString).png")

        Task.detached(priority: .userInitiated) {
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
            proc.arguments = ["-i", "-x", tmpURL.path]
            try? proc.run()
            proc.waitUntilExit()

            let data = try? Data(contentsOf: tmpURL)
            try? FileManager.default.removeItem(at: tmpURL)
            await MainActor.run {
                if let data {
                    self.capturedImageData = data
                }
            }
        }
    }

    public func captureFullMainDisplay() {
        errorMessage = nil
        if let cgImage = CGDisplayCreateImage(CGMainDisplayID()) {
            let rep = NSBitmapImageRep(cgImage: cgImage)
            capturedImageData = rep.representation(using: .png, properties: [:])
        }
    }

    public func clearCapture() {
        capturedImageData = nil
        errorMessage = nil
    }

    public func ask(
        prompt: String,
        baseURLString: String,
        model: String
    ) {
        let trimmedPrompt = prompt.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedPrompt.isEmpty else { return }

        let apiKey = loadAPIKey()
        guard !apiKey.isEmpty else {
            errorMessage = "Add an API key in Settings › AI & Cloud first."
            return
        }

        let cleanBase = baseURLString
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        guard let url = URL(string: "\(cleanBase)/chat/completions") else {
            errorMessage = "Invalid OpenAI-compatible base URL."
            return
        }

        isAsking = true
        errorMessage = nil
        let imageData = capturedImageData

        Task.detached(priority: .userInitiated) {
            do {
                var contentParts: [[String: Any]] = [
                    ["type": "text", "text": trimmedPrompt]
                ]
                if let imageData {
                    let b64 = imageData.base64EncodedString()
                    contentParts.append([
                        "type": "image_url",
                        "image_url": ["url": "data:image/png;base64,\(b64)"]
                    ])
                }

                let body: [String: Any] = [
                    "model": model.isEmpty ? "gpt-4o-mini" : model,
                    "messages": [
                        ["role": "system", "content": "You are a concise macOS screen assistant inside the MacBook notch. Answer clearly in 2-4 sentences."],
                        ["role": "user", "content": contentParts]
                    ],
                    "max_tokens": 500
                ]

                var req = URLRequest(url: url)
                req.httpMethod = "POST"
                req.timeoutInterval = 30
                req.setValue("application/json", forHTTPHeaderField: "Content-Type")
                req.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
                req.httpBody = try JSONSerialization.data(withJSONObject: body)

                let (data, resp) = try await URLSession.shared.data(for: req)
                guard let http = resp as? HTTPURLResponse else {
                    throw NSError(domain: "ScreenAssistant", code: -1, userInfo: [NSLocalizedDescriptionKey: "No response"])
                }
                guard (200...299).contains(http.statusCode) else {
                    let errTxt = String(data: data, encoding: .utf8) ?? "HTTP \(http.statusCode)"
                    throw NSError(domain: "ScreenAssistant", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: errTxt])
                }

                guard let json = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let choices = json["choices"] as? [[String: Any]],
                      let msg = choices.first?["message"] as? [String: Any],
                      let answer = msg["content"] as? String else {
                    throw NSError(domain: "ScreenAssistant", code: -2, userInfo: [NSLocalizedDescriptionKey: "Unexpected response schema"])
                }

                await MainActor.run {
                    self.isAsking = false
                    self.messages.insert(
                        ScreenAssistantMessage(prompt: trimmedPrompt, response: answer.trimmingCharacters(in: .whitespacesAndNewlines)),
                        at: 0
                    )
                }
            } catch {
                await MainActor.run {
                    self.isAsking = false
                    self.errorMessage = error.localizedDescription
                }
            }
        }
    }
}
