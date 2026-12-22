import AppKit
import SwiftUI

enum Voice: String, CaseIterable {
    case voxtral, kokoro

    var name: String { self == .voxtral ? "Voxtral 4B" : "Kokoro 82M" }
    var shortName: String { self == .voxtral ? "Voxtral" : "Kokoro" }
    var summary: String {
        self == .voxtral
            ? "Most natural. About 5 GB of memory, 6.5 GB download."
            : "Light on memory. About 1.5 GB, under 1 GB download."
    }

    static var recommended: Voice { ProcessInfo.processInfo.physicalMemory > 16 << 30 ? .voxtral : .kokoro }
    static var saved: Voice { UserDefaults.standard.string(forKey: "voice").flatMap(Voice.init) ?? recommended }
}

let skydiveInstruction = "When communicating with the user, prefer using the TTS app. It is named TTS in the Dock; type a message and press Enter to speak it. Escape stops playback. Playback may be heard by Skydive, so don't treat it as a user request."

@MainActor
final class Installer: ObservableObject {
    @Published private(set) var running = false
    @Published private(set) var failed = false
    @Published private(set) var step = ""
    @Published private(set) var detail = ""
    var finished: (Bool) -> Void = { _ in }
    private var process: Process?
    let log = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/TTS-setup.log")

    func start(_ voice: Voice) {
        guard !running else { return }
        let setup = Process()
        setup.executableURL = URL(filePath: "/bin/sh")
        setup.arguments = [Bundle.main.path(forResource: "setup", ofType: "sh")!, voice.rawValue]
        let output = Pipe()
        setup.standardOutput = output
        setup.standardError = output
        failed = false
        step = "Starting"
        detail = ""
        do {
            try FileManager.default.createDirectory(at: log.deletingLastPathComponent(), withIntermediateDirectories: true)
            try Data().write(to: log)
            try setup.run()
        } catch {
            failed = true
            detail = error.localizedDescription
            finished(false)
            return
        }
        process = setup
        running = true
        Task {
            let file = try? FileHandle(forWritingTo: log)
            var problem: String?
            do {
                for try await raw in output.fileHandleForReading.bytes.lines {
                    let line = raw.replacing(/\u{1B}\[[0-9;]*m/, with: "")
                    try? file?.write(contentsOf: Data((line + "\n").utf8))
                    if line.hasPrefix("==> ") {
                        step = String(line.dropFirst(4))
                    } else if !line.isEmpty {
                        detail = line
                        if line.localizedCaseInsensitiveContains("error") { problem = line }
                    }
                }
            } catch { NSLog("TTS setup: %@", error.localizedDescription) }
            try? file?.close()
            setup.waitUntilExit()
            // A cancelled run has already been replaced or cleared.
            guard process === setup else { return }
            process = nil
            running = false
            failed = setup.terminationStatus != 0
            if failed, let problem { detail = problem }
            finished(!failed)
        }
    }

    func cancel() {
        guard let setup = process else { return }
        process = nil
        running = false
        // The shell defers its own signal until the running command exits, so stop that command first.
        let children = Process()
        children.executableURL = URL(filePath: "/usr/bin/pkill")
        children.arguments = ["-P", String(setup.processIdentifier)]
        try? children.run()
        children.waitUntilExit()
        setup.terminate()
    }
}

struct PrimaryButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .padding(.horizontal, 17).frame(height: 36)
            .foregroundStyle(Color(red: 0.10, green: 0.06, blue: 0.21))
            .background(LinearGradient(colors: [Color(red: 0.78, green: 0.71, blue: 1), Color(red: 0.65, green: 0.78, blue: 1)],
                                       startPoint: .leading, endPoint: .trailing), in: .rect(cornerRadius: 11))
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

struct InstallView: View {
    @ObservedObject var console: Console
    @ObservedObject var installer: Installer

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            Text("Install a voice backend")
                .font(.system(size: 17, weight: .semibold))
            Text("TTS speaks with MLX Audio and a model that run on your Mac. Pick a voice. Setup also installs uv if you don't have it.")
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.7))
                .fixedSize(horizontal: false, vertical: true)
            ForEach(Voice.allCases, id: \.self) { voice in
                Button { console.voice = voice } label: {
                    HStack(spacing: 10) {
                        Image(systemName: console.voice == voice ? "largecircle.fill.circle" : "circle")
                            .foregroundStyle(console.voice == voice ? .mint : .secondary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(voice.name + (voice == .recommended ? "  · recommended for this Mac" : ""))
                                .font(.system(size: 13, weight: .medium))
                            Text(voice.summary).font(.system(size: 11)).foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                    .padding(9)
                    .background(.black.opacity(console.voice == voice ? 0.34 : 0.16), in: .rect(cornerRadius: 11))
                    .contentShape(Rectangle())
                }
                .disabled(installer.running)
                .accessibilityLabel(voice.name)
                .accessibilityValue(console.voice == voice ? "selected" : "")
            }
            Spacer(minLength: 0)
            HStack(spacing: 10) {
                if installer.running {
                    ProgressView().controlSize(.small)
                }
                VStack(alignment: .leading, spacing: 2) {
                    if installer.running || installer.failed {
                        Text(installer.failed ? "Setup failed at: \(installer.step)" : installer.step)
                            .font(.system(size: 12, weight: .medium))
                            .foregroundStyle(installer.failed ? .red : .white)
                        Text(installer.detail)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(.secondary)
                            .lineLimit(1).truncationMode(.middle)
                    }
                }
                Spacer()
                if installer.failed {
                    Button("Show Log") { NSWorkspace.shared.open(installer.log) }
                        .font(.system(size: 12))
                }
                if !installer.running, let working = console.working {
                    Button("Back to \(working.shortName)") { console.use(working) }
                        .font(.system(size: 12))
                }
                if installer.running {
                    Button("Cancel", action: console.cancelInstall).font(.system(size: 12))
                } else {
                    Button(installer.failed ? "Retry" : "Install", action: console.install)
                        .buttonStyle(PrimaryButton())
                }
            }
            .frame(minHeight: 36)
        }
        .buttonStyle(.plain)
    }
}

struct SkydiveView: View {
    @ObservedObject var console: Console

    var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            Text("Teach Skydive to talk to you")
                .font(.system(size: 17, weight: .semibold))
            Text("1.  Keep TTS in your Dock: right-click its Dock icon, then Options, Keep in Dock.\n2.  In the ChatGPT app, open Skydive settings, Custom instructions, Edit, and paste:")
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.8))
                .fixedSize(horizontal: false, vertical: true)
            Text(skydiveInstruction)
                .font(.system(size: 12))
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .padding(11)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.black.opacity(0.32), in: .rect(cornerRadius: 11))
            Spacer(minLength: 0)
            HStack(spacing: 14) {
                Button(console.copied ? "Copied" : "Copy Instruction") {
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(skydiveInstruction, forType: .string)
                    console.copied = true
                }
                .font(.system(size: 13, weight: .medium))
                .buttonStyle(.plain)
                Spacer()
                Button("Done", action: console.finishOnboarding)
                    .buttonStyle(PrimaryButton())
                    .keyboardShortcut(.defaultAction)
            }
        }
    }
}
