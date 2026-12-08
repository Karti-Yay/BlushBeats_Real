import AVFoundation
import Accelerate

struct Levels { var bass: Float = 0, mid: Float = 0, treble: Float = 0, amp: Float = 0 }

/// Microphone capture + FFT. Audio is analyzed in memory, never saved or sent.
final class AudioAnalyzer {
    private let engine = AVAudioEngine()
    private let n = 2048
    private let dft = vDSP_DFT_zop_CreateSetup(nil, 2048, .FORWARD)!
    private var window = [Float](repeating: 0, count: 2048)
    private let lock = NSLock()
    private var latest = Levels()
    private var wanted = false

    var levels: Levels { lock.lock(); defer { lock.unlock() }; return latest }
    private func publish(_ l: Levels) { lock.lock(); latest = l; lock.unlock() }

    init() {
        vDSP_hann_window(&window, vDSP_Length(n), Int32(vDSP_HANN_DENORM))
        // Restart when the input device changes.
        NotificationCenter.default.addObserver(forName: .AVAudioEngineConfigurationChange,
                                               object: engine, queue: .main) { [weak self] _ in
            guard let self, self.wanted else { return }
            self.stop(); self.start()
        }
    }

    func start() {
        wanted = true
        AVCaptureDevice.requestAccess(for: .audio) { ok in
            DispatchQueue.main.async { if ok && self.wanted { self.run() } }
        }
    }

    func stop() {
        wanted = false
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
        publish(Levels())
    }

    private func run() {
        let input = engine.inputNode
        input.removeTap(onBus: 0)
        let format = input.outputFormat(forBus: 0)
        guard format.sampleRate > 0, format.channelCount > 0 else { return }
        input.installTap(onBus: 0, bufferSize: 4096, format: format) { [weak self] buf, _ in
            self?.analyze(buf, rate: Float(format.sampleRate))
        }
        do { try engine.start() } catch { NSLog("Audio failed: \(error)") }
    }

    private func analyze(_ buf: AVAudioPCMBuffer, rate: Float) {
        guard let all = buf.floatChannelData?[0], Int(buf.frameLength) >= n else { return }
        let data = all + (Int(buf.frameLength) - n)   // newest samples
        var re = [Float](repeating: 0, count: n)
        vDSP_vmul(data, 1, window, 1, &re, 1, vDSP_Length(n))
        let im = [Float](repeating: 0, count: n)
        var outRe = im, outIm = im
        vDSP_DFT_Execute(dft, re, im, &outRe, &outIm)

        func band(_ lo: Float, _ hi: Float) -> Float {
            let a = max(1, Int(lo * Float(n) / rate))
            let b = min(n / 2 - 1, Int(hi * Float(n) / rate))
            guard b >= a else { return 0 }
            var power: Float = 0
            for i in a...b { power += outRe[i] * outRe[i] + outIm[i] * outIm[i] }
            return normalize(sqrt(power) * 4 / Float(n))
        }
        var rms: Float = 0
        vDSP_rmsqv(data, 1, &rms, vDSP_Length(n))
        publish(Levels(bass: band(30, 250), mid: band(250, 4000),
                       treble: band(4000, 12000), amp: normalize(rms)))
    }

    // Map -55...-10 dB to 0...1
    private func normalize(_ x: Float) -> Float {
        max(0, min(1, (20 * log10(x + 1e-7) + 55) / 45))
    }
}
