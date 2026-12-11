import AVFoundation
import Foundation

/// Synthesised sounds: a soft fire crackle and little bell chimes. No audio
/// files; everything is generated, and the audio engine only runs while a
/// sound is actually playing.
final class AudioFX {
    enum Chime { case snowman, gift }

    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 1)!
    private let crackle = CrackleState()
    private var crackleOn = false
    private var pendingChimes = 0
    private var wired = false

    private func wire() {
        guard !wired else { return }
        wired = true
        let state = crackle
        let source = AVAudioSourceNode(format: format) { isSilence, _, frameCount, bufferList -> OSStatus in
            let buffers = UnsafeMutableAudioBufferListPointer(bufferList)
            guard let data = buffers[0].mData?.assumingMemoryBound(to: Float.self) else { return noErr }
            let silent = state.render(into: data, frames: Int(frameCount))
            isSilence.pointee = ObjCBool(silent)
            return noErr
        }
        engine.attach(source)
        engine.attach(player)
        engine.connect(source, to: engine.mainMixerNode, format: format)
        engine.connect(player, to: engine.mainMixerNode, format: format)
        engine.mainMixerNode.outputVolume = 0.9
    }

    private func run() {
        wire()
        if !engine.isRunning {
            do { try engine.start() } catch { NSLog("Hushfall: audio unavailable: \(error)") }
        }
    }

    private func idleCheck() {
        if !crackleOn && pendingChimes == 0 && engine.isRunning { engine.pause() }
    }

    /// The fire's gentle hiss and crackle.
    func setCrackle(_ on: Bool) {
        crackleOn = on
        crackle.target = on ? 1 : 0
        if on {
            run()
        } else {
            // Let it fade out, then stop the engine.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { [weak self] in self?.idleCheck() }
        }
    }

    func chime(_ kind: Chime) {
        run()
        guard engine.isRunning, let buffer = makeChime(kind) else { return }
        pendingChimes += 1
        player.scheduleBuffer(buffer) { [weak self] in
            DispatchQueue.main.async {
                guard let self else { return }
                self.pendingChimes -= 1
                self.idleCheck()
            }
        }
        if !player.isPlaying { player.play() }
    }

    /// Soft bell tones: a few notes, each a fundamental plus slightly inharmonic
    /// overtones, with a quick attack and a long exponential ring.
    private func makeChime(_ kind: Chime) -> AVAudioPCMBuffer? {
        let notes: [(freq: Float, at: Float)]
        switch kind {
        case .snowman: notes = [(1318.5, 0), (1568.0, 0.12), (1975.5, 0.24), (2637.0, 0.40)]   // E6 G6 B6 E7
        case .gift: notes = [(1046.5, 0), (1318.5, 0.08), (1568.0, 0.16), (2093.0, 0.26)]      // C6 E6 G6 C7
        }
        let sr = Float(format.sampleRate)
        let length = Int(sr * 2.2)
        guard let buf = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(length)),
              let out = buf.floatChannelData?[0] else { return nil }
        buf.frameLength = AVAudioFrameCount(length)
        for i in 0..<length { out[i] = 0 }
        let partials: [(mul: Float, amp: Float, decay: Float)] = [(1, 1, 2.2), (2.76, 0.35, 4.5), (5.4, 0.12, 8)]
        for n in notes {
            let start = Int(n.at * sr)
            for i in start..<length {
                let t = Float(i - start) / sr
                let attack = min(1, t / 0.004)
                var v: Float = 0
                for p in partials {
                    v += p.amp * sin(2 * Float.pi * n.freq * p.mul * t) * exp(-t * p.decay)
                }
                out[i] += v * attack * 0.07
            }
        }
        return buf
    }
}

/// Generates fire noise on the audio thread. Plain stored state; only the
/// audio thread writes it, except `target`, a single float set from the main thread.
private final class CrackleState {
    var target: Float = 0
    private var gain: Float = 0
    private var rng: UInt32 = 0x1234_5678
    private var low: Float = 0         // low-passed noise: the fire's breath
    private var burst: Float = 0       // current crackle envelope
    private var burstDecay: Float = 0.995
    private var burstLevel: Float = 0

    private func noise() -> Float {
        rng ^= rng << 13; rng ^= rng >> 17; rng ^= rng << 5
        return Float(rng) / Float(UInt32.max) * 2 - 1
    }

    /// Returns true when the output is silent.
    func render(into out: UnsafeMutablePointer<Float>, frames: Int) -> Bool {
        let goal = target
        if gain < 0.0005 && goal == 0 {
            for i in 0..<frames { out[i] = 0 }
            return true
        }
        for i in 0..<frames {
            gain += (goal - gain) * 0.0002
            let n = noise()
            low += (n - low) * 0.02
            // Random pops: sparse, sharp, decaying bursts of noise.
            if burst < 0.001 && (noise() + 1) * 0.5 < 0.00009 {
                burst = 1
                burstLevel = 0.25 + (noise() + 1) * 0.35
                burstDecay = 0.9965 + (noise() + 1) * 0.0015
            }
            burst *= burstDecay
            let crack = noise() * burst * burstLevel
            out[i] = (low * 0.12 + crack * 0.55) * gain * 0.35
        }
        return false
    }
}
