//
//  PlaybackView.swift
//  VoiceNotes
//
//  Created by Jonathan Rajya on 07/07/2025.
//

import SwiftUI

struct PlaybackView: View {
    @State private var audioPlayer = AudioPlayer()
    @State private var sliderValue: Double = 0
    @State private var isScrubbing = false
    
    @Bindable var recording: Recording

    var body: some View {
        VStack(spacing: 15) {
            Text(recording.createdAt.formatted(date: .long, time: .shortened))
                .font(.subheadline)
                .foregroundStyle(.secondary)
            
            WaveformView(monitor: audioPlayer.waveform, automaticColor: .accentColor)
                .frame(height: 100)
                .background(Color.gray.opacity(0.3))
                .cornerRadius(12)
            
            VStack(alignment: .leading) {
                if !recording.isTranscriptFinal {
                    ContentUnavailableView("Transcribing audio...", systemImage: "text.badge.plus")
                } else if recording.transcript.isEmpty {
                    ContentUnavailableView("Couldn't transcribe audio", systemImage: "text.badge.xmark")
                } else {
                    HStack {
                        Label("Transcript", systemImage: "quote.bubble")
                            .font(.footnote)
                        Spacer()
                        Button("Copy Transcript", systemImage: "document.on.document") {
                            UIPasteboard.general.string = recording.transcript
                        }
                        .labelStyle(.iconOnly)
                        .buttonStyle(.plain)
                    }
                    Divider()
                    ScrollView {
                        TranscriptText(
                            segments: audioPlayer.segments, highlightedIndex: audioPlayer.highlightedSegmentIndex
                        )
                    }
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 10)
            .background(Color.gray.opacity(0.3))
            .cornerRadius(12)
            
            Slider(value: $sliderValue, in: 0...max(audioPlayer.duration, 0.1), onEditingChanged: { editing in
                isScrubbing = editing
                if !editing {
                    audioPlayer.seek(to: sliderValue)
                }
            })
            .onChange(of: audioPlayer.currentPlaybackTime) { _, newTime in
                if !isScrubbing {
                    sliderValue = newTime
                }
            }
            
            HStack {
                Text(audioPlayer.currentPlaybackTime.asString())
                Spacer()
                Text(audioPlayer.duration.asString())
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            
            HStack(spacing: 40) {
                Button(action: {
                    let newTime = max(0, audioPlayer.currentPlaybackTime - 15)
                    audioPlayer.seek(to: newTime)
                }) { Image(systemName: "gobackward.15").font(.largeTitle) }
                
                Button(action: {
                    if audioPlayer.isPlaying {
                        audioPlayer.pausePlayback()
                    } else {
                        audioPlayer.resumePlayback()
                    }
                }) {
                    Image(systemName: audioPlayer.isPlaying ? "pause.circle.fill" : "play.circle.fill")
                        .font(.system(size: 70))
                        .contentTransition(.symbolEffect(.replace.magic(fallback: .downUp.byLayer), options: .nonRepeating))
                }
                .animation(.bouncy, value: audioPlayer.isPlaying)
                
                Button(action: {
                    let newTime = min(audioPlayer.duration, audioPlayer.currentPlaybackTime + 15)
                    audioPlayer.seek(to: newTime)
                }) { Image(systemName: "goforward.15").font(.largeTitle) }
            }
            .foregroundStyle(.primary)
            
            Spacer()
        }
        .padding(.horizontal)
        .navigationTitle($recording.title)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            audioPlayer.prepareAudioPlayback(recording: recording)
        }
        .onChange(of: recording.isTranscriptFinal) {
            audioPlayer.showTranscript(of: recording)
        }
        .task {
            await audioPlayer.followRouteChanges()
        }
        .onDisappear {
            audioPlayer.stopPlayback()
        }
    }
}

/// A view of its own, so that the text is only made again when another segment is highlighted.
private struct TranscriptText: View {
    let segments: [SegmentTiming]
    let highlightedIndex: Int?

    var body: some View {
        Text(transcript)
            .textSelection(.enabled)
            .font(.body)
            .fontWeight(.semibold)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var transcript: AttributedString {
        var transcript = AttributedString()
        for (index, segment) in segments.enumerated() {
            var text = AttributedString(segment.text + " ")
            if index == highlightedIndex {
                text.foregroundColor = .accentColor
                text.font = .body.bold()
            }
            transcript.append(text)
        }
        return transcript
    }
}
