//
//  AudioQuality.swift
//  VoiceNotes
//
//  Created by Jonathan Rajya on 07/07/2025.
//

import AVFoundation

nonisolated enum AudioQuality: String, CaseIterable, Identifiable {
    case low = "Low"
    case medium = "Medium"
    case high = "High"

    static let storageKey = "audioQuality"

    var id: String { rawValue }

    private var bitRate: Int {
        switch self {
        case .low: 32_000
        case .medium: 64_000
        case .high: 128_000
        }
    }

    var description: String {
        "\(bitRate / 1000) kbps"
    }

    var fileSizePerMinute: String {
        let megabytesPerMinute = Double(bitRate) / 8 * 60 / 1_000_000
        return String(format: "~%.1f MB/min", megabytesPerMinute)
    }

    /// Makes an encrypted file to record audio in `format` to.
    func makeFile(at url: URL, format: AVAudioFormat) throws -> AVAudioFile {
        var settings: [String: Any] = [
            AVFormatIDKey: kAudioFormatMPEG4AAC,
            AVSampleRateKey: format.sampleRate,
            AVNumberOfChannelsKey: format.channelCount,
            AVEncoderBitRateKey: bitRate,
        ]
        let file: AVAudioFile
        do {
            file = try AVAudioFile(forWriting: url, settings: settings)
        } catch {
            // AAC doesn't support every bit rate at the low sample rates that some Bluetooth microphones have.
            settings[AVEncoderBitRateKey] = nil
            file = try AVAudioFile(forWriting: url, settings: settings)
        }
        try FileManager.default.setAttributes([.protectionKey: FileProtectionType.completeUnlessOpen], ofItemAtPath: url.path)
        return file
    }
}
