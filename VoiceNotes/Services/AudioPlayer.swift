//
//  AudioPlayer.swift
//  VoiceNotes
//
//  Created by Jonathan Rajya on 07/07/2025.
//

import AudioWaveform
import AVFoundation
import Observation

@MainActor
@Observable
final class AudioPlayer {
    private static let fftSize = 4096

    private(set) var isPlaying = false
    private(set) var currentPlaybackTime: TimeInterval = 0
    private(set) var duration: TimeInterval = 0
    private(set) var segments: [SegmentTiming] = []
    private(set) var highlightedSegmentIndex: Int?

    let waveform = AudioWaveformMonitor(fftSize: AudioPlayer.fftSize)

    @ObservationIgnored private var player: AVAudioPlayer?
    @ObservationIgnored private var reader: SampleReader?
    @ObservationIgnored private var updates: Task<Void, Never>?

    func prepareAudioPlayback(recording: Recording) {
        showTranscript(of: recording)
        do {
            try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default, options: [.duckOthers])
        } catch {
            print("Setting up playback session failed: \(error)")
        }
        do {
            player = try AVAudioPlayer(contentsOf: recording.fileURL, fileTypeHint: AVFileType.m4a.rawValue)
            duration = player?.duration ?? 0
            reader = try SampleReader(url: recording.fileURL)
        } catch {
            print("Playback failed: \(error)")
        }
    }

    func showTranscript(of recording: Recording) {
        segments = recording.segmentTimings
        showTime(currentPlaybackTime)
    }

    /// Pauses when the device that was playing goes away, such as headphones.
    func followRouteChanges() async {
        let reasons = NotificationCenter.default.notifications(named: AVAudioSession.routeChangeNotification)
            .compactMap { $0.userInfo?[AVAudioSessionRouteChangeReasonKey] as? UInt }
        for await reason in reasons where reason == AVAudioSession.RouteChangeReason.oldDeviceUnavailable.rawValue {
            pausePlayback()
        }
    }

    func stopPlayback() {
        player?.stop()
        stopUpdates()
        highlightedSegmentIndex = nil
        try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
    }

    func pausePlayback() {
        guard isPlaying else { return }
        player?.pause()
        stopUpdates()
    }

    func resumePlayback() {
        guard let player else { return }
        try? AVAudioSession.sharedInstance().setActive(true)
        guard player.play() else { return }
        isPlaying = true
        startUpdates()
    }

    func seek(to time: TimeInterval) {
        player?.currentTime = time
        showTime(time)
    }

    private func startUpdates() {
        updates?.cancel()
        updates = Task { [weak self] in
            while !Task.isCancelled {
                guard let self, let player else { return }
                guard player.isPlaying else {
                    finished()
                    return
                }
                let time = player.currentTime
                showTime(time)
                // The player doesn't give out its audio, so the waveform reads it from the file.
                if let reader {
                    let samples = await reader.samples(at: time, count: AVAudioFrameCount(Self.fftSize))
                    if !Task.isCancelled {
                        waveform.process(samples: samples, sampleRate: reader.sampleRate)
                    }
                }
                try? await Task.sleep(for: .milliseconds(50))
            }
        }
    }

    private func stopUpdates() {
        updates?.cancel()
        updates = nil
        isPlaying = false
        waveform.reset()
    }

    private func finished() {
        stopUpdates()
        showTime(player?.currentTime ?? 0)
    }

    private func showTime(_ time: TimeInterval) {
        currentPlaybackTime = time
        // The last segment that starts before or at the current time
        let index = segments.lastIndex { $0.startTime <= time }
        if highlightedSegmentIndex != index {
            highlightedSegmentIndex = index
        }
    }
}
