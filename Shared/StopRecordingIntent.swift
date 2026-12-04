//
//  StopRecordingIntent.swift
//  VoiceNotes
//
//  Created by Jonathan Rajya on 12/07/2025.
//

import AppIntents

/// Stops recording from the Live Activity. The system runs this in the app, not in the widget that shows the button.
struct StopRecordingIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "Stop Recording"
    static let description = IntentDescription("Stops the current audio recording.")

    /// Set by the app when it launches. The widget, which also needs this type, knows nothing about recording.
    @MainActor static var stopRecording: () async -> Void = {}

    @MainActor
    func perform() async throws -> some IntentResult {
        await Self.stopRecording()
        return .result()
    }
}
