//
//  AudioRecorder.swift
//  VoiceNotes
//
//  Created by Jonathan Rajya on 07/07/2025.
//

import ActivityKit
import AudioWaveform
import AVFoundation
import SwiftData
import SwiftUI

@MainActor
@Observable
final class AudioRecorder {
    static let shared = AudioRecorder()

    private(set) var isRecording = false
    private(set) var isPaused = false
    private(set) var recordingDuration: TimeInterval = 0
    private(set) var liveTranscript = ""
    var showErrorAlert = false
    private(set) var errorMessage = ""

    let waveform = AudioWaveformMonitor()

    @ObservationIgnored private var modelContext: ModelContext?
    @ObservationIgnored private var transcriptionService: TranscriptionService?

    // The recording in progress.
    @ObservationIgnored private var isStarting = false
    /// Set if recording should stop before it has started.
    @ObservationIgnored private var isStartCancelled = false
    @ObservationIgnored private var capture: AudioCapture?
    @ObservationIgnored private var transcriber: LiveTranscriber?
    @ObservationIgnored private var clock = RecordingClock()
    @ObservationIgnored private var fileName = ""
    @ObservationIgnored private var durationTask: Task<Void, Never>?
    @ObservationIgnored private var activityID: String?
    @ObservationIgnored private var recordingStartDate = Date.now

    private init() {
        observeAudioSession()
    }

    func setup(modelContext: ModelContext, transcriptionService: TranscriptionService) {
        self.modelContext = modelContext
        self.transcriptionService = transcriptionService
    }

    // MARK: - Recording

    func startRecording() async {
        guard !isRecording, !isStarting else { return }
        isStarting = true
        isStartCancelled = false
        defer { isStarting = false }

        guard hasSufficientStorage() else {
            showError("Not enough storage space.")
            return
        }

        liveTranscript = ""
        var input: TranscriptionInput?
        do {
            if let live = try await LiveTranscriber.start(onUpdate: { [weak self] in self?.liveTranscript = $0 }) {
                transcriber = live.transcriber
                input = live.input
            }
        } catch {
            // The recording is transcribed from its file instead.
            print("Live transcription isn't available: \(error)")
        }

        guard !isStartCancelled else {
            await discardTranscriber()
            return
        }

        do {
            fileName = "\(UUID().uuidString).m4a"
            let quality = UserDefaults.standard.string(forKey: AudioQuality.storageKey).flatMap(AudioQuality.init)
            capture = try await AudioCapture.start(
                fileURL: Recording.fileURL(for: fileName),
                quality: quality ?? .medium,
                monitor: waveform,
                transcription: input
            )
        } catch {
            await discardTranscriber()
            try? FileManager.default.removeItem(at: Recording.fileURL(for: fileName))
            showError("Could not start recording: \(error.localizedDescription)")
            return
        }

        guard !isStartCancelled else {
            capture?.stop()
            capture = nil
            await discardTranscriber()
            try? FileManager.default.removeItem(at: Recording.fileURL(for: fileName))
            return
        }

        clock = RecordingClock()
        clock.start()
        recordingDuration = 0
        isRecording = true
        isPaused = false
        recordingStartDate = .now
        showDuration()
        startActivity()
    }

    private func discardTranscriber() async {
        let unused = transcriber
        transcriber = nil
        await unused?.cancel()
    }

    func pauseRecording() {
        guard isRecording, !isPaused else { return }
        capture?.pause()
        clock.pause()
        isPaused = true
        durationTask?.cancel()
        recordingDuration = clock.timeInterval()
        waveform.reset()
        endActivity()
    }

    func resumeRecording() {
        guard isRecording, isPaused else { return }
        do {
            try capture?.start()
        } catch {
            showError("Failed to resume recording.")
            return
        }
        clock.start()
        isPaused = false
        showDuration()
        startActivity()
    }

    /// Saves the recording, then waits for its transcript.
    func stopRecording() async {
        isStartCancelled = true
        let transcriber = self.transcriber
        guard let recording = saveRecording() else {
            await transcriber?.cancel()
            return
        }

        let duration = recording.duration
        async let activity: Void = finishActivity(duration: duration)
        do {
            guard let transcriber else { throw CancellationError() }
            let transcript = try await transcriber.finish()
            // The user may have deleted it in the meantime.
            if !recording.isDeleted, recording.modelContext != nil {
                recording.setTranscript(transcript)
                try modelContext?.save()
            }
        } catch {
            await transcriptionService?.processPendingRecordings()
        }
        await activity
    }

    /// Saves the recording when there's no time to wait for its transcript, which is made at the next launch.
    func saveBeforeTerminating() {
        _ = saveRecording()
    }

    /// Stops and saves the recording without a transcript. Returns `nil` if there's nothing worth saving.
    private func saveRecording() -> Recording? {
        guard isRecording else { return nil }

        capture?.stop()
        capture = nil
        transcriber = nil
        clock.pause()
        durationTask?.cancel()
        isRecording = false
        isPaused = false
        recordingDuration = 0
        liveTranscript = ""
        waveform.reset()

        let duration = clock.timeInterval()
        guard duration > 0.5, let modelContext else {
            try? FileManager.default.removeItem(at: Recording.fileURL(for: fileName))
            endActivity()
            return nil
        }

        let recording = Recording(fileName: fileName, createdAt: .now, duration: duration)
        recording.isTranscriptFinal = false
        modelContext.insert(recording)
        do {
            try modelContext.save()
        } catch {
            print("Failed to save recording metadata: \(error)")
        }
        return recording
    }

    private func showDuration() {
        durationTask?.cancel()
        durationTask = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                recordingDuration = clock.timeInterval()
                try? await Task.sleep(for: .milliseconds(100))
            }
        }
    }

    private func showError(_ message: String) {
        errorMessage = message
        showErrorAlert = true
    }

    private func hasSufficientStorage(thresholdMB: Int64 = 50) -> Bool {
        let values = try? URL.documentsDirectory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey])
        guard let capacity = values?.volumeAvailableCapacityForImportantUsage else { return false }
        return capacity > thresholdMB * 1_000_000
    }

    // MARK: - Live Activity

    private func startActivity() {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        do {
            activityID = try Activity.request(
                attributes: RecordingActivityAttributes(recordingStartDate: recordingStartDate),
                content: .init(state: .init(recordingDuration: recordingDuration, hasFinishedRecording: false), staleDate: nil)
            ).id
        } catch {
            print("Error starting Live Activity: \(error)")
        }
    }

    private func endActivity() {
        guard let activityID else { return }
        self.activityID = nil
        Task { await Self.endActivity(activityID) }
    }

    /// Shows that recording has finished, then ends the activity.
    private func finishActivity(duration: TimeInterval) async {
        guard let activityID else { return }
        self.activityID = nil
        await Self.endActivity(activityID, finishedDuration: duration)
    }

    nonisolated private static func endActivity(_ id: String, finishedDuration: TimeInterval? = nil) async {
        guard let activity = Activity<RecordingActivityAttributes>.activities.first(where: { $0.id == id }) else { return }
        if let finishedDuration {
            await activity.update(.init(state: .init(recordingDuration: finishedDuration, hasFinishedRecording: true), staleDate: nil))
            // Wait for the animation to complete
            try? await Task.sleep(for: .seconds(2))
        }
        await activity.end(nil, dismissalPolicy: .immediate)
    }

    // MARK: - Audio session

    private func observeAudioSession() {
        Task { [weak self] in
            let reasons = NotificationCenter.default.notifications(named: AVAudioSession.routeChangeNotification)
                .compactMap { $0.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt }
            for await reason in reasons {
                await self?.routeChanged(AVAudioSession.RouteChangeReason(rawValue: reason))
            }
        }
        Task { [weak self] in
            let interruptions = NotificationCenter.default.notifications(named: AVAudioSession.interruptionNotification)
                .compactMap { notification -> (type: UInt, options: UInt)? in
                    guard let type = notification.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt else { return nil }
                    return (type, notification.userInfo?[AVAudioSessionInterruptionOptionKey] as? UInt ?? 0)
                }
            for await interruption in interruptions {
                self?.interrupted(
                    AVAudioSession.InterruptionType(rawValue: interruption.type),
                    options: AVAudioSession.InterruptionOptions(rawValue: interruption.options)
                )
            }
        }
    }

    /// Stops recording if the microphone changes, because the new one's audio may not fit the file.
    private func routeChanged(_ reason: AVAudioSession.RouteChangeReason?) async {
        guard let reason, reason != .categoryChange, isRecording else { return }
        showError("Audio device changed. Recording stopped and saved.")
        await stopRecording()
    }

    private func interrupted(_ type: AVAudioSession.InterruptionType?, options: AVAudioSession.InterruptionOptions) {
        switch type {
        case .began: pauseRecording()
        case .ended where options.contains(.shouldResume): resumeRecording()
        default: break
        }
    }
}
