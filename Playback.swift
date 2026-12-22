import AVFoundation

// Core Audio renders scheduled PCM independently of the Python interpreter and MLX.
@MainActor
final class Playback {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let format = AVAudioFormat(standardFormatWithSampleRate: 24_000, channels: 1)!
    private var generation = 0
    private(set) var queued = 0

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
        player.stop()
        engine.stop()
    }
}
