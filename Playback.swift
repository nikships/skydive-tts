import AVFoundation

// Core Audio renders scheduled PCM independently of the Python interpreter and MLX.
@MainActor
final class Playback {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let format = AVAudioFormat(standardFormatWithSampleRate: 24_000, channels: 1)!
    private var generation = 0
    private(set) var queued = 0
    private var scheduled: AVAudioFramePosition = 0
    private var origin: AVAudioFramePosition = 0

    private struct Span {
        var frame: AVAudioFramePosition
        var offset: Double
        let limit: Double
        var end: AVAudioFramePosition?

        func position(at now: AVAudioFramePosition, rate: Double) -> Double {
            let elapsed = Double(max(0, now - frame))
            if let end {
                guard now < end else { return limit }
                return offset + (limit - offset) * elapsed / Double(end - frame)
            }
            // Voxtral streams before the duration is known. Ease off near the
            // end rather than finishing the text while audio is still arriving.
            let fraction = elapsed / rate * 14 / (limit - offset)
            let progress = fraction < 0.8 ? fraction : 1 - 0.2 * exp(-5 * (fraction - 0.8))
            return offset + (limit - offset) * progress
        }
    }
    private var spans: [Span] = []

    private var played: AVAudioFramePosition {
        guard queued > 0 else { return scheduled }
        guard let time = player.lastRenderTime, let local = player.playerTime(forNodeTime: time) else { return origin }
        let latency = AVAudioFramePosition(player.outputPresentationLatency * format.sampleRate)
        return min(scheduled, origin + max(0, local.sampleTime - latency))
    }

    var position: Double {
        let now = played
        return spans.last(where: { $0.frame <= now })?.position(at: now, rate: format.sampleRate) ?? 0
    }

    func beginSpan(from start: Int, to end: Int) {
        spans.append(Span(frame: scheduled, offset: Double(start), limit: Double(end)))
    }

    func endSpan() {
        guard var span = spans.popLast() else { return }
        // Anchor the remaining glide at the current position so learning the
        // actual duration mid-sentence never jumps the highlight backwards.
        let now = played
        if now > span.frame {
            span.offset = span.position(at: now, rate: format.sampleRate)
            span.frame = now
        }
        span.end = scheduled
        spans.append(span)
    }

    init() {
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
    }

    func enqueue(_ encoded: String) throws {
        guard let data = Data(base64Encoded: encoded),
              !data.isEmpty, data.count.isMultiple(of: MemoryLayout<Float>.size),
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(data.count / MemoryLayout<Float>.size)),
              let samples = buffer.floatChannelData?[0] else {
            throw CocoaError(.fileReadCorruptFile)
        }
        buffer.frameLength = buffer.frameCapacity
        data.copyBytes(to: UnsafeMutableRawBufferPointer(start: samples, count: data.count))
        if !engine.isRunning { try engine.start() }
        if queued == 0 {
            // A slow generator can leave silence between buffers. Restart the
            // player clock there so silence never counts as spoken text.
            player.stop()
            origin = scheduled
        }
        scheduled += AVAudioFramePosition(buffer.frameLength)
        queued += 1
        player.scheduleBuffer(buffer, completionCallbackType: .dataPlayedBack) { @Sendable [weak self, generation] _ in
            Task { @MainActor in
                // Stopping also completes cancelled buffers, possibly after a new request.
                guard let self, generation == self.generation else { return }
                self.queued -= 1
            }
        }
        if !player.isPlaying { player.play() }
    }

    func stop() {
        generation += 1
        queued = 0
        scheduled = 0
        origin = 0
        spans.removeAll()
        player.stop()
        engine.stop()
    }
}
