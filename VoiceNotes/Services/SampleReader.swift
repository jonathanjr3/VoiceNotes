//
//  SampleReader.swift
//  VoiceNotes
//

import AVFoundation

/// Reads the samples at any point of an audio file.
actor SampleReader {
    nonisolated let sampleRate: Double
    private let file: AVAudioFile

    init(url: URL) throws {
        file = try AVAudioFile(forReading: url)
        sampleRate = file.processingFormat.sampleRate
    }

    /// The first channel's samples, or none past the end of the file.
    func samples(at time: TimeInterval, count: AVAudioFrameCount) -> [Float] {
        let position = AVAudioFramePosition(time * sampleRate)
        guard position >= 0, position < file.length,
              let buffer = AVAudioPCMBuffer(pcmFormat: file.processingFormat, frameCapacity: count)
        else { return [] }
        do {
            file.framePosition = position
            try file.read(into: buffer, frameCount: count)
        } catch {
            return []
        }
        guard let channel = buffer.floatChannelData?.pointee else { return [] }
        return Array(UnsafeBufferPointer(start: channel, count: Int(buffer.frameLength)))
    }
}
