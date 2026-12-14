//
//  Haptics.swift
//  TheDApp
//
//  One place for every vibration in the app, so each kind of event always feels the same.
//  Each call also plays its matching sound (see Sounds.swift).
//
//    selection()  a light tick: switching tabs, adding a point
//    adding()     a long, rising buzz that ends with a firm tap: something was added or created
//    right()      two quick pleasant taps: correct password or key
//    wrong()      two hard knocks and a low buzz: wrong password or key, something is wrong
//    completed()  a bright run of rising taps: a task or item was checked
//    unchecked()  three heavy taps that fade away: a check was taken back
//
//  Custom patterns need Core Haptics (iPhone 8 and later). On other devices the standard
//  iOS feedback is used instead. Haptics also follow the phone's own "System Haptics"
//  setting and don't play in the Simulator.
//

import UIKit
import CoreHaptics

@MainActor
enum Haptics {

    // MARK: - Public

    static func selection() {
        Sounds.selection()
        guard AppSettings.haptics else { return }
        UISelectionFeedbackGenerator().selectionChanged()
    }

    static func adding() {
        Sounds.adding()
        guard AppSettings.haptics else { return }
        play([
            buzz(at: 0, for: 0.45, intensity: 0.85, sharpness: 0.35),
            tap(at: 0.5, intensity: 1.0, sharpness: 0.8)
        ], fallback: {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        })
    }

    static func right() {
        Sounds.right()
        guard AppSettings.haptics else { return }
        UINotificationFeedbackGenerator().notificationOccurred(.success)
    }

    static func wrong() {
        Sounds.wrong()
        guard AppSettings.haptics else { return }
        play([
            tap(at: 0, intensity: 1.0, sharpness: 1.0),
            tap(at: 0.12, intensity: 1.0, sharpness: 1.0),
            buzz(at: 0.24, for: 0.3, intensity: 0.8, sharpness: 0.15)
        ], fallback: {
            UINotificationFeedbackGenerator().notificationOccurred(.error)
        })
    }

    static func completed() {
        Sounds.completed()
        guard AppSettings.haptics else { return }
        play([
            tap(at: 0.00, intensity: 0.40, sharpness: 0.5),
            tap(at: 0.07, intensity: 0.60, sharpness: 0.6),
            tap(at: 0.14, intensity: 0.80, sharpness: 0.8),
            tap(at: 0.21, intensity: 1.00, sharpness: 1.0),
            buzz(at: 0.24, for: 0.18, intensity: 0.5, sharpness: 0.7)
        ], fallback: {
            UINotificationFeedbackGenerator().notificationOccurred(.success)
        })
    }

    static func unchecked() {
        Sounds.unchecked()
        guard AppSettings.haptics else { return }
        play([
            tap(at: 0.00, intensity: 1.0, sharpness: 0.15),
            tap(at: 0.11, intensity: 0.7, sharpness: 0.15),
            tap(at: 0.22, intensity: 0.4, sharpness: 0.15)
        ], fallback: {
            UINotificationFeedbackGenerator().notificationOccurred(.warning)
        })
    }

    // MARK: - Core Haptics plumbing

    private static var engine: CHHapticEngine?
    private static let supportsHaptics = CHHapticEngine.capabilitiesForHardware().supportsHaptics

    private static func tap(at time: TimeInterval, intensity: Float, sharpness: Float) -> CHHapticEvent {
        CHHapticEvent(
            eventType: .hapticTransient,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness)
            ],
            relativeTime: time
        )
    }

    private static func buzz(at time: TimeInterval, for duration: TimeInterval,
                             intensity: Float, sharpness: Float) -> CHHapticEvent {
        CHHapticEvent(
            eventType: .hapticContinuous,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness)
            ],
            relativeTime: time,
            duration: duration
        )
    }

    /// Plays the events, or runs `fallback` if this device can't or the engine fails.
    private static func play(_ events: [CHHapticEvent], fallback: () -> Void) {
        guard supportsHaptics else { fallback(); return }

        do {
            if engine == nil {
                let newEngine = try CHHapticEngine()
                newEngine.isAutoShutdownEnabled = true
                newEngine.resetHandler = { [weak newEngine] in try? newEngine?.start() }
                engine = newEngine
            }
            try engine?.start()
            let pattern = try CHHapticPattern(events: events, parameters: [])
            let player = try engine?.makePlayer(with: pattern)
            try player?.start(atTime: CHHapticTimeImmediate)
        } catch {
            engine = nil
            fallback()
        }
    }
}
