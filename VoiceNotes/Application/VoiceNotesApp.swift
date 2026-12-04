//
//  VoiceNotesApp.swift
//  VoiceNotes
//
//  Created by Jonathan Rajya on 07/07/2025.
//

import SwiftUI
import SwiftData

@main
struct VoiceNotesApp: App {
    @State private var audioRecorder = AudioRecorder.shared
    var sharedModelContainer: ModelContainer = {
        let schema = Schema([
            Recording.self,
        ])
        let modelConfiguration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: false)
        
        do {
            return try ModelContainer(for: schema, configurations: [modelConfiguration])
        } catch {
            fatalError("Could not create ModelContainer: \(error)")
        }
    }()
    
    init() {
        StopRecordingIntent.stopRecording = { await AudioRecorder.shared.stopRecording() }
    }

    var body: some Scene {
        WindowGroup {
            VoiceNotesView()
                .onReceive(NotificationCenter.default.publisher(for: UIScene.didDisconnectNotification)) { _ in
                    audioRecorder.saveBeforeTerminating()
                }
        }
        .modelContainer(sharedModelContainer)
    }
}
