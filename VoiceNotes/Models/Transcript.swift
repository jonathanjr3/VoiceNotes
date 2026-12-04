//
//  Transcript.swift
//  VoiceNotes
//

import CoreMedia
import Foundation
import Speech

nonisolated struct Transcript: Sendable, Equatable {
    private(set) var text = ""
    private(set) var segments: [SegmentTiming] = []

    /// Adds a transcriber's result, whose words have the time they were spoken as an attribute.
    mutating func append(_ result: AttributedString) {
        text += String(result.characters)
        for run in result.runs {
            let word = String(result[run.range].characters).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !word.isEmpty else { continue }
            let startTime = run.audioTimeRange?.start.seconds ?? segments.last?.startTime ?? 0
            segments.append(SegmentTiming(text: word, startTime: startTime))
        }
    }
}
