//
//  WaveformView.swift
//  VoiceNotes
//

import AudioWaveform
import SwiftUI

/// The waveform, drawn the way the user chose in the settings.
struct WaveformView: View {
    let monitor: AudioWaveformMonitor
    /// Used unless the user chose a color.
    let automaticColor: Color

    @AppStorage(WaveformStyle.storageKey) private var style = WaveformStyle.capsule
    @AppStorage(WaveformColor.storageKey) private var color = WaveformColor.automatic

    var body: some View {
        AudioWaveformView(
            monitor: monitor,
            style: color.shapeStyle(automatic: automaticColor),
            chartType: style.chartType
        )
        .accessibilityHidden(true)
    }
}
