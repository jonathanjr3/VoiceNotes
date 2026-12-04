//
//  RecordingClock.swift
//  VoiceNotes
//

import Foundation

/// How long a recording is, not counting pauses.
nonisolated struct RecordingClock: Sendable {
    private var elapsed = Duration.zero
    private var startedAt: ContinuousClock.Instant?

    mutating func start(at now: ContinuousClock.Instant = .now) {
        guard startedAt == nil else { return }
        startedAt = now
    }

    mutating func pause(at now: ContinuousClock.Instant = .now) {
        elapsed = duration(at: now)
        startedAt = nil
    }

    func duration(at now: ContinuousClock.Instant = .now) -> Duration {
        elapsed + (startedAt.map { now - $0 } ?? .zero)
    }

    func timeInterval(at now: ContinuousClock.Instant = .now) -> TimeInterval {
        duration(at: now) / .seconds(1)
    }
}
