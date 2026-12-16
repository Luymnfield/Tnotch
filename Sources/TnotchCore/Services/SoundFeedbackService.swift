import AppKit
import Foundation

public enum TnotchSoundEvent: String, Sendable {
    case timerComplete
    case lock
    case unlock
    case lowBattery
    case dropConfirm

    var systemSoundName: NSSound.Name {
        switch self {
        case .timerComplete: return NSSound.Name("Glass")
        case .lock: return NSSound.Name("Tink")
        case .unlock: return NSSound.Name("Pop")
        case .lowBattery: return NSSound.Name("Basso")
        case .dropConfirm: return NSSound.Name("Bottle")
        }
    }
}

@MainActor
public final class SoundFeedbackService {
    public static let shared = SoundFeedbackService()

    public var isEnabled: Bool = true
    private var lastPlayedAt: [TnotchSoundEvent: Date] = [:]

    private init() {}

    public func play(_ event: TnotchSoundEvent, cooldown: TimeInterval = 0.6) {
        guard isEnabled else { return }
        let now = Date()
        if let prev = lastPlayedAt[event], now.timeIntervalSince(prev) < cooldown {
            return
        }
        lastPlayedAt[event] = now
        NSSound(named: event.systemSoundName)?.play()
    }
}
