//
//  WaveformSettings.swift
//  VoiceNotes
//

import AudioWaveform
import SwiftUI

/// How the waveform is drawn. The raw values are stored in the user's settings.
enum WaveformStyle: String, CaseIterable, Identifiable {
    case capsule
    case bar
    case line
    case area

    static let storageKey = "waveformStyle"

    var id: Self { self }

    var name: LocalizedStringResource {
        switch self {
        case .capsule: "Capsules"
        case .bar: "Bars"
        case .line: "Line"
        case .area: "Area"
        }
    }

    var chartType: WaveformChartType {
        switch self {
        case .capsule: .capsule
        case .bar: .bar
        case .line: .line
        case .area: .area
        }
    }
}

/// The waveform's color. The raw values are stored in the user's settings.
enum WaveformColor: String, CaseIterable, Identifiable {
    case automatic
    case blue
    case green
    case orange
    case purple
    case rainbow

    static let storageKey = "waveformColor"

    var id: Self { self }

    var name: LocalizedStringResource {
        switch self {
        case .automatic: "Automatic"
        case .blue: "Blue"
        case .green: "Green"
        case .orange: "Orange"
        case .purple: "Purple"
        case .rainbow: "Rainbow"
        }
    }

    /// - Parameter automatic: The color to use for `.automatic`.
    func shapeStyle(automatic: Color) -> AnyShapeStyle {
        switch self {
        case .automatic: AnyShapeStyle(automatic)
        case .blue: AnyShapeStyle(.blue)
        case .green: AnyShapeStyle(.green)
        case .orange: AnyShapeStyle(.orange)
        case .purple: AnyShapeStyle(.purple)
        case .rainbow:
            AnyShapeStyle(.linearGradient(
                colors: [.red, .orange, .yellow, .green, .blue, .purple], startPoint: .leading, endPoint: .trailing
            ))
        }
    }
}
