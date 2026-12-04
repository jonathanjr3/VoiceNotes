//
//  Extensions.swift
//  VoiceNotes
//
//  Created by Jonathan Rajya on 07/07/2025.
//

import Foundation

nonisolated extension TimeInterval {
    func asString() -> String {
        let minutes = Int(self) / 60
        let seconds = Int(self) % 60
        return String(format: "%02i:%02i", minutes, seconds)
    }
}
