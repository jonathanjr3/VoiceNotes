//
//  AudioCapture.swift
//  VoiceNotes
//

import AudioWaveform
import AVFoundation

/// Records the microphone to a file, and passes the audio on as it arrives.
///
/// `@unchecked Sendable` because the engine is only used through the recorder, which is on the main actor.
nonisolated final class AudioCapture: @unchecked Sendable {
    private let engine = AVAudioEngine()
    private let writer: AudioWriter

    /// Starts recording. This can take a while, so it doesn't run on the main thread.
    @concurrent
    static func start(
        fileURL: URL, quality: AudioQuality, monitor: AudioWaveformMonitor, transcription: sending TranscriptionInput?
    ) async throws -> AudioCapture {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(.record, mode: .measurement, options: .allowBluetoothHFP)
        try session.setActive(true, options: .notifyOthersOnDeactivation)
        let capture = try AudioCapture(fileURL: fileURL, quality: quality, monitor: monitor, transcription: transcription)
        try capture.start()
        return capture
    }

    /// The audio session must be active, so that the input's format is known.
    private init(
        fileURL: URL, quality: AudioQuality, monitor: AudioWaveformMonitor, transcription: TranscriptionInput?
    ) throws {
        let format = engine.inputNode.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else {
            throw CocoaError(.featureUnsupported, userInfo: [NSLocalizedDescriptionKey: "No microphone is available."])
        }
        let writer = AudioWriter(
            file: try quality.makeFile(at: fileURL, format: format), monitor: monitor, transcription: transcription
        )
        self.writer = writer
        engine.inputNode.installTap(onBus: 0, bufferSize: 4096, format: format) { buffer, _ in
            writer.write(buffer)
        }
        engine.prepare()
    }

    /// Starts, or carries on after a pause.
    func start() throws {
        try engine.start()
    }

    func pause() {
        engine.pause()
    }

    func stop() {
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        writer.finish()
        Task.detached {
            do {
                try AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
            } catch {
                print("Failed to deactivate audio session: \(error)")
            }
        }
    }
}

/// Receives audio on the engine's thread.
///
/// `@unchecked Sendable` because the lock protects the file and the transcription.
nonisolated final class AudioWriter: @unchecked Sendable {
    private let lock = NSLock()
    private var file: AVAudioFile?
    private var transcription: TranscriptionInput?
    private let monitor: AudioWaveformMonitor

    init(file: AVAudioFile, monitor: AudioWaveformMonitor, transcription: TranscriptionInput?) {
        self.file = file
        self.monitor = monitor
        self.transcription = transcription
    }

    func write(_ buffer: AVAudioPCMBuffer) {
        lock.withLock {
            guard let file else { return }
            do {
                try file.write(from: buffer)
            } catch {
                print("Error writing audio buffer to file: \(error)")
            }
            transcription?.append(buffer)
            monitor.process(buffer: buffer)
        }
    }

    /// Closes the file. Audio that arrives afterwards is ignored.
    func finish() {
        lock.withLock {
            file = nil
            transcription?.finish()
            transcription = nil
        }
    }
}
