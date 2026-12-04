//
//  LiveTranscriber.swift
//  VoiceNotes
//

import AVFoundation
import Speech

/// Audio on its way to a transcriber, converted to the format it needs. Not safe to use from several threads at once.
nonisolated final class TranscriptionInput {
    private let format: AVAudioFormat
    private let continuation: AsyncStream<AnalyzerInput>.Continuation
    private var converter: AVAudioConverter?

    init(format: AVAudioFormat, continuation: AsyncStream<AnalyzerInput>.Continuation) {
        self.format = format
        self.continuation = continuation
    }

    func append(_ buffer: AVAudioPCMBuffer) {
        guard let converted = convert(buffer) else { return }
        continuation.yield(AnalyzerInput(buffer: converted))
    }

    func finish() {
        continuation.finish()
    }

    /// Returns a new buffer even if the format is already right, because the engine reuses the ones it hands out.
    private func convert(_ buffer: AVAudioPCMBuffer) -> AVAudioPCMBuffer? {
        if converter?.inputFormat != buffer.format {
            converter = AVAudioConverter(from: buffer.format, to: format)
            // Otherwise the first buffer would be padded, which shifts every time that follows.
            converter?.primeMethod = .none
        }
        let frames = (Double(buffer.frameLength) * format.sampleRate / buffer.format.sampleRate).rounded(.up)
        guard let converter, let output = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(frames))
        else { return nil }

        nonisolated(unsafe) var pending: AVAudioPCMBuffer? = buffer
        var error: NSError?
        converter.convert(to: output, error: &error) { _, status in
            // Called synchronously, until there's nothing left.
            defer { pending = nil }
            status.pointee = pending == nil ? .noDataNow : .haveData
            return pending
        }
        if let error {
            print("Error converting audio: \(error)")
            return nil
        }
        return output.frameLength > 0 ? output : nil
    }
}

/// Transcribes audio as it's recorded, on the device.
nonisolated final class LiveTranscriber: Sendable {
    private let analyzer: SpeechAnalyzer
    private let transcript: Task<Transcript, any Error>

    /// Starts transcribing, if the model has been downloaded.
    ///
    /// - Parameter onUpdate: Receives everything heard so far, including words that may still change.
    static func start(
        onUpdate: @escaping @MainActor @Sendable (String) -> Void
    ) async throws -> (transcriber: LiveTranscriber, input: TranscriptionInput)? {
        guard let transcriber = await SpeechTranscriber.make(isLive: true),
              await AssetInventory.status(forModules: [transcriber]) == .installed,
              let format = await SpeechAnalyzer.bestAvailableAudioFormat(compatibleWith: [transcriber])
        else { return nil }

        let (inputs, continuation) = AsyncStream.makeStream(of: AnalyzerInput.self)
        let transcript = Task {
            var transcript = Transcript()
            for try await result in transcriber.results {
                if result.isFinal {
                    transcript.append(result.text)
                    await onUpdate(transcript.text)
                } else {
                    await onUpdate(transcript.text + String(result.text.characters))
                }
            }
            return transcript
        }
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        do {
            try await analyzer.start(inputSequence: inputs)
        } catch {
            transcript.cancel()
            throw error
        }
        return (LiveTranscriber(analyzer: analyzer, transcript: transcript), TranscriptionInput(format: format, continuation: continuation))
    }

    private init(analyzer: SpeechAnalyzer, transcript: Task<Transcript, any Error>) {
        self.analyzer = analyzer
        self.transcript = transcript
    }

    /// Waits for the rest of the transcript. The input must have been finished.
    func finish() async throws -> Transcript {
        try await analyzer.finalizeAndFinishThroughEndOfInput()
        return try await transcript.value
    }

    func cancel() async {
        transcript.cancel()
        await analyzer.cancelAndFinishNow()
    }
}

extension SpeechTranscriber {
    /// A transcriber for the user's language, or `nil` if it or the device isn't supported.
    nonisolated static func make(isLive: Bool) async -> SpeechTranscriber? {
        guard isAvailable, let locale = await supportedLocale(equivalentTo: .current) else { return nil }
        return SpeechTranscriber(
            locale: locale,
            transcriptionOptions: [],
            reportingOptions: isLive ? [.volatileResults] : [],
            attributeOptions: [.audioTimeRange]
        )
    }
}
