import CoreMedia
import Foundation
import QuartzCore
import ScreenCaptureKit
import SnowCore

/// Listens to what the Mac is playing (via ScreenCaptureKit's audio capture)
/// and reports loudness and beats for the light show. Capturing system audio
/// needs Screen Recording permission; without it the lights simply twinkle.
final class AudioMeter: NSObject, SCStreamOutput, SCStreamDelegate {
    enum Status: Equatable {
        case off
        case starting
        case listening
        /// Permission was refused or capture failed; the lights twinkle instead.
        case unavailable
    }

    private let queue = DispatchQueue(label: "app.hushfall.audio-meter")
    private let lock = NSLock()
    private var stream: SCStream?
    private var _status: Status = .off
    private var level: Float = 0
    private var average: Float = 0.02
    private var beats = 0
    private var lastBeat: CFTimeInterval = 0

    var status: Status {
        lock.lock(); defer { lock.unlock() }
        return _status
    }

    private func setStatus(_ s: Status) {
        lock.lock(); _status = s; lock.unlock()
    }

    /// The latest reading, cheap to call every frame.
    func snapshot() -> AudioInput {
        lock.lock(); defer { lock.unlock() }
        return AudioInput(live: _status == .listening, level: level, beats: beats)
    }

    func start() {
        let s = status
        guard s == .off || s == .unavailable else { return }   // retry after permission is granted
        setStatus(.starting)
        Task { await begin() }
    }

    func stop() {
        guard let s = stream else { setStatus(.off); return }
        stream = nil
        setStatus(.off)
        Task { try? await s.stopCapture() }
    }

    private func begin() async {
        do {
            // Asking for shareable content is what triggers the permission prompt.
            let content = try await SCShareableContent.excludingDesktopWindows(false, onScreenWindowsOnly: true)
            guard let display = content.displays.first else { throw CocoaError(.featureUnsupported) }
            let filter = SCContentFilter(display: display, excludingApplications: [], exceptingWindows: [])
            let cfg = SCStreamConfiguration()
            cfg.capturesAudio = true
            cfg.excludesCurrentProcessAudio = true   // don't dance to our own chimes
            cfg.sampleRate = 48_000
            cfg.channelCount = 2
            // We only want sound: keep the video side as cheap as it can be.
            cfg.width = 2
            cfg.height = 2
            cfg.minimumFrameInterval = CMTime(value: 1, timescale: 2)
            cfg.queueDepth = 3
            let s = SCStream(filter: filter, configuration: cfg, delegate: self)
            try s.addStreamOutput(self, type: .audio, sampleHandlerQueue: queue)
            try s.addStreamOutput(self, type: .screen, sampleHandlerQueue: queue)
            try await s.startCapture()
            if status == .starting {
                stream = s
                setStatus(.listening)
            } else {
                try? await s.stopCapture()   // turned off while we were starting
            }
        } catch {
            NSLog("Hushfall: system audio not available (\(error.localizedDescription)); lights will twinkle.")
            setStatus(.unavailable)
        }
    }

    func stream(_ stream: SCStream, didStopWithError error: Error) {
        NSLog("Hushfall: audio capture stopped: \(error.localizedDescription)")
        self.stream = nil
        setStatus(.unavailable)
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer buffer: CMSampleBuffer, of type: SCStreamOutputType) {
        guard type == .audio, buffer.isValid else { return }
        guard let rms = AudioMeter.rms(of: buffer) else { return }
        analyse(rms)
    }

    /// Loudness against a running average; a sudden jump above it is a beat.
    private func analyse(_ rms: Float) {
        let now = CACurrentMediaTime()
        lock.lock(); defer { lock.unlock() }
        average += (rms - average) * 0.03
        let relative = rms / max(average * 2.2, 0.015)
        level += (min(1, relative) - level) * 0.35
        if rms > 0.02 && rms > average * 1.45 && now - lastBeat > 0.18 {
            beats &+= 1
            lastBeat = now
        }
    }

    /// Root-mean-square of the first channel of a float PCM sample buffer.
    static func rms(of buffer: CMSampleBuffer) -> Float? {
        var blockBuffer: CMBlockBuffer?
        let list = AudioBufferList.allocate(maximumBuffers: 8)
        defer { free(list.unsafeMutablePointer) }   // allocate(maximumBuffers:) uses malloc
        let status = CMSampleBufferGetAudioBufferListWithRetainedBlockBuffer(
            buffer, bufferListSizeNeededOut: nil, bufferListOut: list.unsafeMutablePointer,
            bufferListSize: AudioBufferList.sizeInBytes(maximumBuffers: 8),
            blockBufferAllocator: nil, blockBufferMemoryAllocator: nil,
            flags: kCMSampleBufferFlag_AudioBufferList_Assure16ByteAlignment,
            blockBufferOut: &blockBuffer)
        guard status == noErr, list.count > 0, let data = list[0].mData else { return nil }
        let count = Int(list[0].mDataByteSize) / MemoryLayout<Float>.size
        guard count > 0 else { return nil }
        let samples = data.assumingMemoryBound(to: Float.self)
        var sum: Float = 0
        for i in 0..<count { sum += samples[i] * samples[i] }
        return (sum / Float(count)).squareRoot()
    }
}

