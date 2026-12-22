import AppKit
import Carbon.HIToolbox
import Combine
import SwiftUI

final class MessageField: NSTextView {
    var submit: () -> Void = {}
    var stop: () -> Void = {}

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        // The hosting view installs its own first responder during the first layout.
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            window?.makeFirstResponder(self)
        }
    }

    override func insertNewline(_ sender: Any?) { submit() }
    override func cancelOperation(_ sender: Any?) { stop() }
    override func accessibilityPerformConfirm() -> Bool { submit(); return true }
    override func accessibilityPerformCancel() -> Bool { stop(); return true }

    override func draw(_ dirtyRect: NSRect) {
        super.draw(dirtyRect)
        if string.isEmpty {
            ("Type or paste a message…" as NSString).draw(
                at: NSPoint(x: textContainerInset.width, y: textContainerInset.height),
                withAttributes: [.font: font!, .foregroundColor: NSColor.white.withAlphaComponent(0.48)]
            )
        }
    }
}

struct Editor: NSViewRepresentable {
    let field: MessageField
    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.autohidesScrollers = true
        field.isRichText = false
        field.isAutomaticQuoteSubstitutionEnabled = false
        field.isAutomaticDashSubstitutionEnabled = false
        field.isAutomaticSpellingCorrectionEnabled = false
        field.isContinuousSpellCheckingEnabled = false
        field.drawsBackground = false
        field.font = .systemFont(ofSize: 19)
        field.textColor = .white
        field.insertionPointColor = .init(red: 0.76, green: 0.69, blue: 1, alpha: 1)
        field.textContainerInset = NSSize(width: 16, height: 15)
        field.textContainer?.lineFragmentPadding = 0
        field.autoresizingMask = [.width]
        field.isVerticallyResizable = true
        field.textContainer?.widthTracksTextView = true
        field.setAccessibilityLabel("Message")
        field.setAccessibilityIdentifier("message")
        field.setAccessibilityHelp("Return to speak. Escape stops speech and clears the queue.")
        scroll.documentView = field
        return scroll
    }
    func updateNSView(_ view: NSScrollView, context: Context) {}
}

enum Screen {
    case speak, install, skydive

    var height: CGFloat {
        switch self {
        case .speak: 246
        case .install: 340
        case .skydive: 310
        }
    }
}

@MainActor
final class Console: ObservableObject {
    let field = MessageField()
    let speech = Speech()
    let installer = Installer()
    @Published var screen = Screen.speak
    @Published var voice = Voice.saved
    @Published var copied = false
    @Published var working: Voice?
    @Published var status = "Loading \(Voice.saved.shortName)"
    @Published var busy = false
    @Published var shortcutAvailable = false

    init() {
        field.submit = { [weak self] in self?.submit() }
        field.stop = { [weak self] in self?.stop() }
        speech.update = { [weak self] state, busy in
            self?.status = state
            self?.busy = busy
        }
        speech.ready = { [weak self] in
            guard let self else { return }
            working = speech.voice
            // Saved only once it loads, so quitting during setup keeps the last voice that worked.
            UserDefaults.standard.set(speech.voice.rawValue, forKey: "voice")
            if !UserDefaults.standard.bool(forKey: "onboarded") { screen = .skydive }
        }
        speech.unavailable = { [weak self] in self?.screen = .install }
        installer.finished = { [weak self] success in
            guard let self else { return }
            if success { use(voice) } else { status = "Setup needed" }
        }
    }

    func use(_ choice: Voice) {
        voice = choice
        speech.shutdown()
        speech.voice = choice
        screen = .speak
        speech.start()
    }

    func install() {
        status = "Installing"
        installer.start(voice)
    }

    func cancelInstall() {
        installer.cancel()
        status = "Setup needed"
    }

    func finishOnboarding() {
        UserDefaults.standard.set(true, forKey: "onboarded")
        screen = .speak
    }

    func focus() { field.window?.makeFirstResponder(field) }

    func submit() {
        defer { focus() }
        let message = field.string.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !message.isEmpty, speech.submit(message) else { return }
        field.string = ""
        field.undoManager?.removeAllActions()
        field.scrollRangeToVisible(NSRange(location: 0, length: 0))
        field.needsDisplay = true
    }

    func stop() {
        speech.stop()
        focus()
    }
}

struct Panel: View {
    @ObservedObject var console: Console
    let lilac = Color(red: 0.78, green: 0.71, blue: 1)
    var indicator: Color {
        if console.status.hasPrefix("Error") { return .red }
        if console.status == "Ready" || console.status.hasPrefix("Playing") { return .mint }
        return lilac
    }

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                Text("TTS").font(.system(size: 14, weight: .semibold, design: .rounded))
                HStack(spacing: 7) {
                    Spacer()
                    Circle().fill(indicator).frame(width: 7, height: 7)
                        .shadow(color: indicator.opacity(0.65), radius: 5)
                        .accessibilityHidden(true)
                    Text(console.status).font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.82))
                        .accessibilityIdentifier("status")
                }
            }
            .frame(height: 22)
            switch console.screen {
            case .speak: speak
            case .install: InstallView(console: console, installer: console.installer)
            case .skydive: SkydiveView(console: console)
            }
        }
        .padding(.horizontal, 18).padding(.top, 12).padding(.bottom, 16)
        .background(LinearGradient(colors: [Color(red: 0.17, green: 0.14, blue: 0.25),
                                            Color(red: 0.08, green: 0.09, blue: 0.14)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing))
        .ignoresSafeArea()
        .preferredColorScheme(.dark)
    }

    @ViewBuilder private var speak: some View {
            Editor(field: console.field)
                .background(.black.opacity(0.32), in: .rect(cornerRadius: 15))
                .clipShape(.rect(cornerRadius: 15))
                .overlay(RoundedRectangle(cornerRadius: 15).stroke(lilac.opacity(0.5), lineWidth: 1))
                .shadow(color: .purple.opacity(0.09), radius: 10)
            HStack(spacing: 14) {
                Image(systemName: "waveform")
                    .font(.system(size: 22, weight: .medium))
                    .symbolEffect(.variableColor.iterative, isActive: console.status.hasPrefix("Playing"))
                    .foregroundStyle(LinearGradient(colors: [lilac, .cyan], startPoint: .leading, endPoint: .trailing))
                    .accessibilityHidden(true)
                Menu {
                    ForEach(Voice.allCases, id: \.self) { voice in
                        Button(voice.name + (voice == console.voice ? "  ✓" : "")) { console.use(voice) }
                    }
                    Divider()
                    Button("Skydive Setup…") {
                        console.copied = false
                        console.screen = .skydive
                    }
                } label: {
                    Text(console.voice.name).font(.system(size: 14, weight: .medium))
                }
                .menuStyle(.borderlessButton)
                .fixedSize()
                .padding(.leading, -6)
                .accessibilityLabel("Voice: \(console.voice.name)")
                .help("Change voice or show Skydive setup")
                Text(console.shortcutAvailable ? "⌃⌥⌘T" : "Shortcut unavailable")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .help("Show or hide TTS with Control-Option-Command-T")
                    .accessibilityLabel(console.shortcutAvailable ? "Show or hide: Control Option Command T" : "Shortcut unavailable")
                Spacer()
                if console.busy {
                    Button(action: console.stop) {
                        HStack(spacing: 6) {
                            Image(systemName: "stop.fill").font(.system(size: 10))
                            Text("Stop")
                            Text("esc").font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }.padding(6).contentShape(Rectangle())
                    }
                    .accessibilityLabel("Stop")
                    .help("Stop speech and clear the queue (Esc)")
                }
                Button(action: console.submit) {
                    HStack(spacing: 10) {
                        Text("Speak")
                        Image(systemName: "return").font(.system(size: 12, weight: .bold))
                    }
                    .font(.system(size: 14, weight: .semibold))
                    .padding(.horizontal, 17).frame(height: 36)
                    .foregroundStyle(Color(red: 0.10, green: 0.06, blue: 0.21))
                    .background(LinearGradient(colors: [lilac, Color(red: 0.65, green: 0.78, blue: 1)],
                                               startPoint: .leading, endPoint: .trailing), in: .rect(cornerRadius: 11))
                }
                .accessibilityLabel("Speak")
                .help("Speak (Return)")
            }
            .buttonStyle(.plain)
    }
}

final class SpeechPanel: NSPanel {
    override var canBecomeKey: Bool { true }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        // When another app owns the menu bar, handle the panel's own shortcuts here.
        if event.modifierFlags.intersection(.deviceIndependentFlagsMask) == .command {
            switch event.charactersIgnoringModifiers {
            case "w": orderOut(nil); return true
            case "q": NSApp.terminate(nil); return true
            default: break
            }
        }
        return super.performKeyEquivalent(with: event)
    }
}

@main
@MainActor
final class App: NSObject, NSApplicationDelegate {
    private let console = Console()
    private var window: SpeechPanel!
    private var hotKey: EventHotKeyRef?
    private var sizing: AnyCancellable?

    static func main() {
        signal(SIGPIPE, SIG_IGN)
        let app = NSApplication.shared
        let delegate = App()
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        let menu = NSMenu()
        let app = NSMenu()
        app.addItem(withTitle: "Quit TTS", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(withTitle: "TTS", action: nil, keyEquivalent: "").submenu = app
        let edit = NSMenu(title: "Edit")
        for (title, key, action) in [
            ("Undo", "z", "undo:"), ("Cut", "x", "cut:"), ("Copy", "c", "copy:"),
            ("Paste", "v", "paste:"), ("Select All", "a", "selectAll:")
        ] {
            edit.addItem(withTitle: title, action: Selector(action), keyEquivalent: key)
        }
        menu.addItem(withTitle: "Edit", action: nil, keyEquivalent: "").submenu = edit
        NSApp.mainMenu = menu

        window = SpeechPanel(contentRect: NSRect(x: 0, y: 0, width: 550, height: 246),
                             styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView, .nonactivatingPanel],
                             backing: .buffered, defer: false)
        window.isFloatingPanel = true
        window.level = .floating
        window.hidesOnDeactivate = false
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .canJoinAllApplications, .transient]
        window.title = "TTS"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.appearance = NSAppearance(named: .darkAqua)
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 430, height: 205)
        let content = NSHostingView(rootView: Panel(console: console))
        // Each screen sets the window height, so the content must not resize the window itself.
        content.sizingOptions = []
        window.contentView = content
        // @Published emits before it stores, and resizing redraws at once, so wait for the new value.
        sizing = console.$screen.removeDuplicates().receive(on: DispatchQueue.main)
            .sink { [weak self] screen in MainActor.assumeIsolated { self?.resize(for: screen) } }
        registerShortcut()
        summon()
        console.speech.start()
    }

    private func resize(for screen: Screen) {
        var frame = window.frame
        frame.origin.y += frame.height - screen.height
        frame.size.height = screen.height
        if screen != .speak { frame.size.width = max(frame.width, 550) }
        window.minSize = screen == .speak ? NSSize(width: 430, height: 205) : NSSize(width: 550, height: screen.height)
        window.setFrame(frame, display: true)
    }

    private func registerShortcut() {
        var type = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let target = GetApplicationEventTarget()
        let result = InstallEventHandler(target, { _, _, _ in
            MainActor.assumeIsolated { (NSApp.delegate as? App)?.togglePanel() }
            return noErr
        }, 1, &type, nil, nil)
        guard result == noErr else { return }
        let id = EventHotKeyID(signature: 0x54545320, id: 1)
        console.shortcutAvailable = RegisterEventHotKey(
            UInt32(kVK_ANSI_T), UInt32(controlKey | optionKey | cmdKey), id,
            target, OptionBits(kEventHotKeyExclusive), &hotKey
        ) == noErr
    }

    private func togglePanel() {
        if window.isVisible && window.isKeyWindow && !window.isMiniaturized {
            window.orderOut(nil)
        } else {
            summon()
        }
    }

    private func summon() {
        // Activating the application can switch to the Space assigned to its Dock icon.
        if NSApp.isHidden { NSApp.unhideWithoutActivation() }
        if window.isMiniaturized { window.deminiaturize(nil) }
        if let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }) ?? NSScreen.main {
            let area = screen.visibleFrame
            let origin = NSPoint(x: area.midX - window.frame.width / 2, y: area.midY - window.frame.height / 2)
            window.setFrameOrigin(origin)
        }
        window.makeKeyAndOrderFront(nil)
        console.focus()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        summon()
        return false
    }

    func applicationDidBecomeActive(_ notification: Notification) { console.focus() }
    func applicationWillTerminate(_ notification: Notification) {
        if let hotKey { UnregisterEventHotKey(hotKey) }
        console.installer.cancel()
        console.speech.shutdown()
    }
}
