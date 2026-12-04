//
//  PermissionsManager.swift
//  VoiceNotes
//
//  Created by Jonathan Rajya on 07/07/2025.
//

import AVFoundation
import Observation

@MainActor
@Observable
final class PermissionsManager {
    var micPermission: AVAudioApplication.recordPermission = .undetermined

    /// Transcription happens on the device, so it needs no permission.
    var canRecord: Bool {
        micPermission == .granted
    }

    /// Asks for permission if the user hasn't been asked yet.
    func requestPermissions() async {
        micPermission = AVAudioApplication.shared.recordPermission
        if micPermission == .undetermined {
            micPermission = await AVAudioApplication.requestRecordPermission() ? .granted : .denied
        }
    }
}
