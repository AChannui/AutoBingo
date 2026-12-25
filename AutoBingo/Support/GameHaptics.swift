import CoreHaptics
import UIKit

/// The buzzes during a game, each with its own feel so they can be told apart without looking:
/// a light tap for a hit, a double knock when a card is one number away, and a long build-up for
/// a bingo. There's no sound, as bingo rooms are quiet. A miss doesn't buzz at all.
@MainActor
final class GameHaptics {
    enum Buzz {
        case hit
        case oneAway
        case bingo
    }

    private var engine: CHHapticEngine?

    func play(_ buzz: Buzz) {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return }
        do {
            let engine = try engine ?? makeEngine()
            self.engine = engine
            // Does nothing if it's already running. It stops by itself when idle or in the background.
            try engine.start()
            try engine.makePlayer(with: Self.pattern(for: buzz)).start(atTime: CHHapticTimeImmediate)
        } catch {
            // Still say something, with the standard buzz, and start fresh next time.
            engine = nil
            UINotificationFeedbackGenerator().notificationOccurred(buzz == .bingo ? .success : .warning)
        }
    }

    private func makeEngine() throws -> CHHapticEngine {
        let engine = try CHHapticEngine()
        engine.playsHapticsOnly = true
        engine.isAutoShutdownEnabled = true
        return engine
    }

    private static func pattern(for buzz: Buzz) throws -> CHHapticPattern {
        switch buzz {
        case .hit:
            return try CHHapticPattern(events: [tap(at: 0, strength: 0.5, sharpness: 0.5)], parameters: [])
        case .oneAway:
            // Knock-knock.
            return try CHHapticPattern(events: [
                tap(at: 0, strength: 0.8, sharpness: 0.7),
                tap(at: 0.14, strength: 1, sharpness: 0.7),
            ], parameters: [])
        case .bingo:
            // A drumroll that gets stronger and faster, three big thumps, then a long rumble that fades.
            var events: [CHHapticEvent] = []
            var time = 0.0
            for step in 0..<8 {
                let progress = Float(step) / 7
                events.append(tap(at: time, strength: 0.35 + 0.5 * progress, sharpness: 0.3 + 0.5 * progress))
                time += 0.11 - 0.05 * Double(progress)
            }
            time += 0.08
            for _ in 0..<3 {
                events.append(tap(at: time, strength: 1, sharpness: 0.4))
                events.append(rumble(at: time, duration: 0.1, strength: 0.9))
                time += 0.2
            }
            events.append(tap(at: time, strength: 1, sharpness: 0.9))
            events.append(rumble(at: time, duration: 0.6, strength: 1))
            let fade = CHHapticParameterCurve(
                parameterID: .hapticIntensityControl,
                controlPoints: [.init(relativeTime: 0, value: 1), .init(relativeTime: 0.2, value: 1),
                                .init(relativeTime: 0.6, value: 0)],
                relativeTime: time
            )
            return try CHHapticPattern(events: events, parameterCurves: [fade])
        }
    }

    private static func tap(at time: TimeInterval, strength: Float, sharpness: Float) -> CHHapticEvent {
        CHHapticEvent(eventType: .hapticTransient, parameters: [
            .init(parameterID: .hapticIntensity, value: strength),
            .init(parameterID: .hapticSharpness, value: sharpness),
        ], relativeTime: time)
    }

    private static func rumble(at time: TimeInterval, duration: TimeInterval, strength: Float) -> CHHapticEvent {
        CHHapticEvent(eventType: .hapticContinuous, parameters: [
            .init(parameterID: .hapticIntensity, value: strength),
            .init(parameterID: .hapticSharpness, value: 0.3),
        ], relativeTime: time, duration: duration)
    }
}
