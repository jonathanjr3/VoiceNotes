//
//  SettingsView.swift
//  VoiceNotes
//
//  Created by Jonathan Rajya on 07/07/2025.
//

import AudioWaveform
import SwiftUI

struct SettingsView: View {
    @AppStorage(AudioQuality.storageKey) private var audioQuality = AudioQuality.medium
    @AppStorage(WaveformStyle.storageKey) private var waveformStyle = WaveformStyle.capsule
    @AppStorage(WaveformColor.storageKey) private var waveformColor = WaveformColor.automatic
    @State private var waveformPreview = AudioWaveformMonitor()
    @Environment(\.dismiss) private var dismiss
    
    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Quality", selection: $audioQuality) {
                        ForEach(AudioQuality.allCases) { quality in
                            Text(quality.rawValue).tag(quality)
                        }
                    }
                } header: {
                    Label("Audio Quality", systemImage: "waveform")
                } footer: {
                    Text("\(audioQuality.description), \(audioQuality.fileSizePerMinute)")
                }

                Section {
                    WaveformView(monitor: waveformPreview, automaticColor: .accentColor)
                        .frame(height: 100)
                    Picker("Style", selection: $waveformStyle) {
                        ForEach(WaveformStyle.allCases) { style in
                            Text(style.name).tag(style)
                        }
                    }
                    Picker("Colour", selection: $waveformColor) {
                        ForEach(WaveformColor.allCases) { color in
                            Text(color.name).tag(color)
                        }
                    }
                } header: {
                    Label("Waveform", systemImage: "waveform.path")
                } footer: {
                    Text("Shown while recording and playing. The automatic colour is red while recording.")
                }
            }
            .navigationTitle("Settings")
            .toolbar(content: {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                }
            })
        }
        .presentationDetents([.large])
        .task {
            await animatePreview()
        }
    }

    /// Plays a made-up sound, so the styles can be compared.
    private func animatePreview() async {
        while !Task.isCancelled {
            waveformPreview.process(samples: Self.previewSamples(), sampleRate: 44_100)
            try? await Task.sleep(for: .milliseconds(200))
        }
    }

    private static func previewSamples() -> [Float] {
        // Tones spread over the waveform's bars, quieter as they get higher, like a voice.
        let tones = (0..<25).map { bar in
            let decibels = Float.random(in: -50 ... -10) - Float(bar)
            return (frequency: 65 * pow(1.25, Float(bar)), amplitude: pow(10, decibels / 20))
        }
        return (0..<4096).map { index in
            let time = Float(index) / 44_100
            return tones.reduce(0) { $0 + $1.amplitude * sin(2 * .pi * $1.frequency * time) }
        }
    }
}
