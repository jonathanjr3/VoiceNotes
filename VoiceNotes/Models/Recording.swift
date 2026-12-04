//
//  Recording.swift
//  VoiceNotes
//
//  Created by Jonathan Rajya on 07/07/2025.
//

import Foundation
import SwiftData

@Model
final class Recording {
    @Attribute(.unique) var id: UUID
    var fileName: String
    var createdAt: Date
    var duration: TimeInterval
    var title: String
    var transcript: String = ""
    var segmentTimingsData: Data?
    var isTranscriptFinal: Bool = true
    
    var fileURL: URL {
        Self.fileURL(for: fileName)
    }

    static func fileURL(for fileName: String) -> URL {
        URL.documentsDirectory.appending(path: fileName)
    }

    /// Decodes the timings each time, so keep the result.
    var segmentTimings: [SegmentTiming] {
        guard let data = segmentTimingsData else { return [] }
        do {
            return try JSONDecoder().decode([SegmentTiming].self, from: data)
        } catch {
            print("Error decoding word timings: \(error)")
            return []
        }
    }
    
    init(id: UUID = UUID(), fileName: String, createdAt: Date, duration: TimeInterval) {
        self.id = id
        self.fileName = fileName
        self.createdAt = createdAt
        self.duration = duration
        
        self.title = "Recording \(createdAt.formatted(date: .abbreviated, time: .shortened))"
    }

    func setTranscript(_ newTranscript: Transcript) {
        transcript = newTranscript.text.trimmingCharacters(in: .whitespacesAndNewlines)
        segmentTimingsData = try? JSONEncoder().encode(newTranscript.segments)
        isTranscriptFinal = true
    }
}

nonisolated struct SegmentTiming: Codable, Hashable, Sendable {
    let text: String
    let startTime: TimeInterval
}
