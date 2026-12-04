//
//  VoiceNotesTests.swift
//  VoiceNotesTests
//
//  Created by Jonathan Rajya on 07/07/2025.
//

import AudioWaveform
import AVFoundation
import Speech
import Testing

@testable import VoiceNotes

@MainActor
struct VoiceNotesTests {

    @Test func recordingInitialization() {
        let date = Date()
        let recording = Recording(fileName: "test.m4a", createdAt: date, duration: 12.5)

        #expect(recording.fileName == "test.m4a")
        #expect(recording.createdAt == date)
        #expect(recording.duration == 12.5)
        #expect(recording.transcript.isEmpty)
        #expect(recording.isTranscriptFinal)
        #expect(recording.title.contains("Recording"))
    }

    @Test(arguments: [(65.0, "01:05"), (59, "00:59"), (125, "02:05")])
    func timeIntervalFormatting(interval: TimeInterval, text: String) {
        #expect(interval.asString() == text)
    }

    @Test(arguments: [
        (AudioQuality.low, "32 kbps", "~0.2 MB/min"),
        (.medium, "64 kbps", "~0.5 MB/min"),
        (.high, "128 kbps", "~1.0 MB/min"),
    ])
    func audioQualityDescriptions(quality: AudioQuality, description: String, size: String) {
        #expect(quality.description == description)
        #expect(quality.fileSizePerMinute == size)
    }

    @Test(arguments: [(AVAudioApplication.recordPermission.denied, false), (.granted, true), (.undetermined, false)])
    func recordingNeedsTheMicrophone(permission: AVAudioApplication.recordPermission, canRecord: Bool) {
        let permissionsManager = PermissionsManager()
        permissionsManager.micPermission = permission
        #expect(permissionsManager.canRecord == canRecord)
    }

    @Test func transcriptKeepsWhenWordsWereSpoken() {
        func word(_ text: String, at seconds: Double) -> AttributedString {
            var word = AttributedString(text)
            word.audioTimeRange = CMTimeRange(
                start: CMTime(seconds: seconds, preferredTimescale: 1000), duration: CMTime(seconds: 0.4, preferredTimescale: 1000)
            )
            return word
        }
        var transcript = Transcript()
        transcript.append(word("Hello", at: 0.5) + AttributedString(" ") + word("world.", at: 1.25))
        transcript.append(word(" Bye", at: 3))

        #expect(transcript.text == "Hello world. Bye")
        #expect(transcript.segments == [
            SegmentTiming(text: "Hello", startTime: 0.5),
            SegmentTiming(text: "world.", startTime: 1.25),
            SegmentTiming(text: "Bye", startTime: 3),
        ])

        let recording = Recording(fileName: "test.m4a", createdAt: .now, duration: 4)
        recording.isTranscriptFinal = false
        recording.setTranscript(transcript)
        #expect(recording.isTranscriptFinal)
        #expect(recording.transcript == "Hello world. Bye")
        #expect(recording.segmentTimings == transcript.segments)
    }

    @Test func clockLeavesOutPauses() {
        let start = ContinuousClock.now
        var clock = RecordingClock()
        clock.start(at: start)
        clock.start(at: start + .seconds(1))
        #expect(clock.duration(at: start + .seconds(5)) == .seconds(5))
        clock.pause(at: start + .seconds(5))
        #expect(clock.duration(at: start + .seconds(60)) == .seconds(5))
        clock.start(at: start + .seconds(60))
        #expect(clock.timeInterval(at: start + .seconds(62)) == 7)
    }

    @Test func storedWaveformSettingsKeepTheirMeaning() {
        // Changing these would reset what users chose.
        #expect(WaveformStyle.allCases.map(\.rawValue) == ["capsule", "bar", "line", "area"])
        #expect(WaveformColor.allCases.map(\.rawValue) == ["automatic", "blue", "green", "orange", "purple", "rainbow"])
    }
}

struct AudioFileTests {
    /// Records `seconds` of a tone.
    private func makeFile(_ quality: AudioQuality, sampleRate: Double, seconds: Double = 4) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).m4a")
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1))
        let frames = AVAudioFrameCount(seconds * sampleRate)
        let buffer = try #require(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames))
        buffer.frameLength = frames
        let channel = try #require(buffer.floatChannelData?.pointee)
        for index in 0..<Int(frames) {
            channel[index] = .random(in: -0.3...0.3)
        }
        let file = try quality.makeFile(at: url, format: format)
        try file.write(from: buffer)
        file.close()
        return url
    }

    @Test(arguments: AudioQuality.allCases, [8_000.0, 16_000, 24_000, 44_100, 48_000])
    func everyMicrophoneCanBeRecorded(quality: AudioQuality, sampleRate: Double) throws {
        let url = try makeFile(quality, sampleRate: sampleRate)
        defer { try? FileManager.default.removeItem(at: url) }
        let file = try AVAudioFile(forReading: url)
        #expect(abs(Double(file.length) / sampleRate - 4) < 0.1)
    }

    @Test func higherQualityMakesLargerFiles() throws {
        let sizes = try AudioQuality.allCases.map { quality in
            let url = try makeFile(quality, sampleRate: 48_000)
            defer { try? FileManager.default.removeItem(at: url) }
            return try Data(contentsOf: url).count
        }
        #expect(sizes[0] < sizes[1])
        #expect(sizes[1] < sizes[2])
    }

    /// The engine calls the writer on a thread of its own.
    @Test func audioIsWrittenOffTheMainThread() async throws {
        let url = FileManager.default.temporaryDirectory.appending(path: "\(UUID().uuidString).m4a")
        defer { try? FileManager.default.removeItem(at: url) }
        let format = try #require(AVAudioFormat(standardFormatWithSampleRate: 48_000, channels: 1))
        let monitor = await AudioWaveformMonitor()
        let speechFormat = try #require(AVAudioFormat(commonFormat: .pcmFormatInt16, sampleRate: 16_000, channels: 1, interleaved: true))
        let (inputs, continuation) = AsyncStream.makeStream(of: AnalyzerInput.self)
        let writer = AudioWriter(
            file: try AudioQuality.medium.makeFile(at: url, format: format),
            monitor: monitor,
            transcription: TranscriptionInput(format: speechFormat, continuation: continuation)
        )
        await withCheckedContinuation { done in
            DispatchQueue(label: "audio").async {
                for _ in 0..<48 {
                    let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 4096)!
                    buffer.frameLength = 4096
                    for index in 0..<4096 {
                        buffer.floatChannelData![0][index] = .random(in: -0.3...0.3)
                    }
                    writer.write(buffer)
                }
                writer.finish()
                done.resume()
            }
        }

        let file = try AVAudioFile(forReading: url)
        #expect(abs(Double(file.length) / 48_000 - 4.096) < 0.1)

        var transcribed = 0.0
        for await input in inputs {
            #expect(input.buffer.format == speechFormat)
            transcribed += Double(input.buffer.frameLength) / speechFormat.sampleRate
        }
        #expect(abs(transcribed - 4.096) < 0.05)
        while await monitor.levels.allSatisfy({ $0 == 0 }) { await Task.yield() }
    }

    @Test func samplesAreReadFromTheRightPlace() async throws {
        let url = try makeFile(.high, sampleRate: 44_100)
        defer { try? FileManager.default.removeItem(at: url) }
        let reader = try SampleReader(url: url)
        let middle = await reader.samples(at: 2, count: 4096)
        #expect(middle.count == 4096)
        #expect(middle.contains { abs($0) > 0.01 })
        #expect(await reader.samples(at: 10, count: 4096).isEmpty)
        #expect(await reader.samples(at: -1, count: 4096).isEmpty)
    }
}
