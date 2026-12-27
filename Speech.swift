import AVFoundation

@MainActor
final class Speech {
    var update: (String, Bool) -> Void = { _, _ in }
    var ready: () -> Void = {}
    var unavailable: () -> Void = {}
    var voice = Voice.saved
    private var process: Process?
    private var input: FileHandle?
    private let writer = DispatchQueue(label: "tts.input")
    private var pending: [String] = []
    private var active = false
    private var stopping = false
    private var loaded = false
    private var playing = false
    private let audio = Playback()
    private(set) var message: String?
    var position: Double { playing && !stopping ? audio.position : 0 }

    func start() {
        let worker = Process()
        worker.executableURL = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("mlx-audio/.venv/bin/python")
        worker.arguments = ["-u", Bundle.main.path(forResource: "voice", ofType: "py")!, voice.rawValue]
        let commands = Pipe(), events = Pipe()
        worker.standardInput = commands
        worker.standardOutput = events
        do {
            try worker.run()
        } catch {
            update("Setup needed", false)
            unavailable()
            return
        }
        process = worker
        input = commands.fileHandleForWriting
        refresh()
        Task {
            do {
                for try await event in events.fileHandleForReading.bytes.lines {
                    guard process === worker else { return }
                    try await receive(event, from: worker)
                }
            } catch { NSLog("TTS: %@", error.localizedDescription) }
            if process === worker {
                // A worker that never became ready is missing packages or model files.
                let installed = loaded
                shutdown()
                update(installed ? "Error: voice unavailable" : "Setup needed", false)
                if !installed { unavailable() }
            }
        }
    }

    func submit(_ text: String) -> Bool {
        if process == nil { start() }
        guard process != nil else { return false }
        if (!active || stopping) && pending.isEmpty { message = text }
        pending.append(text)
        advance()
        return true
    }

    func stop() {
        message = nil
        pending.removeAll()
        if active && !stopping {
            stopping = true
            audio.stop()
            send(nil)
        }
        refresh()
    }

    func shutdown() {
        message = nil
        audio.stop()
        if let process, process.isRunning { process.terminate() }
        process = nil
        input = nil
        pending.removeAll()
        loaded = false
        active = false
        stopping = false
        playing = false
    }

    private func send(_ text: String?) {
        guard let input else { return }
        writer.async {
            do {
                var data = try JSONEncoder().encode(text)
                data.append(10)
                try input.write(contentsOf: data)
            } catch { NSLog("TTS: %@", error.localizedDescription) }
        }
    }

    private func receive(_ event: String, from worker: Process) async throws {
        if event.hasPrefix("span:") {
            let parts = event.split(separator: ":")
            if !stopping, parts.count == 3, let start = Int(parts[1]), let end = Int(parts[2]), end > start {
                audio.beginSpan(from: start, to: end)
            }
            return
        }
        if event.hasPrefix("pcm:") {
            // Backpressure on the worker pipe bounds audio queued for long pastes.
            while audio.queued >= 6 {
                try await Task.sleep(for: .milliseconds(20))
            }
            guard !stopping, process === worker else { return }
            try audio.enqueue(String(event.dropFirst(4)))
            if !playing {
                playing = true
                refresh()
            }
            return
        }
        switch event {
        case "end":
            if !stopping { audio.endSpan() }
            return
        case "ready":
            loaded = true
            ready()
        case "done", "error":
            while event == "done" && audio.queued > 0 {
                try await Task.sleep(for: .milliseconds(20))
                guard process === worker else { return }
            }
            audio.stop()
            active = false
            stopping = false
            playing = false
            if event == "error" {
                message = nil
                pending.removeAll()
                update("Error: speech failed", false)
                return
            }
        default: return
        }
        advance()
    }

    private func advance() {
        if loaded && !active && !pending.isEmpty {
            active = true
            message = pending.removeFirst()
            send(message)
        }
        refresh()
    }

    private func refresh() {
        let busy = active || !pending.isEmpty
        let status = stopping ? "Stopping" : playing ? "Playing" : busy ? "Generating" : loaded ? "Ready" : "Loading \(voice.shortName)"
        let waiting = pending.count - (active ? 0 : 1)
        update(status + (waiting > 0 ? " · \(waiting) queued" : ""), busy)
    }
}
