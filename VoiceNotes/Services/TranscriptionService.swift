//
//  TranscriptionService.swift
//  VoiceNotes
//
//  Created by Jonathan Rajya on 11/07/2025.
//

import AVFoundation
import Speech
import SwiftData

/// Transcribes saved recordings that don't have a transcript yet, on the device.
@MainActor
final class TranscriptionService {
    private let modelContext: ModelContext
    private var isProcessing = false

    init(modelContext: ModelContext) {
        self.modelContext = modelContext
    }

    /// Downloads the model that live transcription needs, if necessary.
    func prepare() async {
        guard let transcriber = await SpeechTranscriber.make(isLive: true) else { return }
        do {
            try await Self.installAssets(for: transcriber)
        } catch {
            print("Failed to download the transcription model: \(error)")
        }
    }

    func processPendingRecordings() async {
        guard !isProcessing else { return }
        isProcessing = true
        defer { isProcessing = false }

        let descriptor = FetchDescriptor<Recording>(predicate: #Predicate { !$0.isTranscriptFinal })
        for recording in (try? modelContext.fetch(descriptor)) ?? [] {
            await transcribe(recording)
        }
    }

    private func transcribe(_ recording: Recording) async {
        do {
            let transcript = try await Self.transcribe(recording.fileURL)
            // It may have been deleted, or have received its live transcript, in the meantime.
            guard !recording.isDeleted, recording.modelContext != nil, !recording.isTranscriptFinal else { return }
            recording.setTranscript(transcript)
            try modelContext.save()
        } catch {
            // Left to try again at the next launch. For example, there may be no connection to download the model.
            print("Transcription failed: \(error)")
        }
    }

    /// Returns an empty transcript if there's nothing to transcribe, or no way to.
    nonisolated private static func transcribe(_ url: URL) async throws -> Transcript {
        guard let transcriber = await SpeechTranscriber.make(isLive: false), let file = try? AVAudioFile(forReading: url)
        else { return Transcript() }
        try await installAssets(for: transcriber)

        async let transcript = transcriber.results.reduce(into: Transcript()) { $0.append($1.text) }
        let analyzer = SpeechAnalyzer(modules: [transcriber])
        if let end = try await analyzer.analyzeSequence(from: file) {
            try await analyzer.finalizeAndFinish(through: end)
        } else {
            await analyzer.cancelAndFinishNow()
        }
        return try await transcript
    }

    nonisolated private static func installAssets(for transcriber: SpeechTranscriber) async throws {
        if let request = try await AssetInventory.assetInstallationRequest(supporting: [transcriber]) {
            try await request.downloadAndInstall()
        }
    }
}
