import AppKit
import Carbon.HIToolbox
import Combine
import SwiftUI

final class MessageField: NSTextView {
    var submit: () -> Void = {}
    var stop: () -> Void = {}
    var draftChanged: (Bool) -> Void = { _ in }
    var reading = false { didSet { needsDisplay = true } }

    override func didChangeText() {
        super.didChangeText()
        draftChanged(!string.isEmpty)
    }

    override func drawInsertionPoint(in rect: NSRect, color: NSColor, turnedOn flag: Bool) {
        if !reading { super.drawInsertionPoint(in: rect, color: color, turnedOn: flag) }
    }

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
        if string.isEmpty && !reading {
            ("Type or paste a message…" as NSString).draw(
                at: NSPoint(x: textContainerInset.width, y: textContainerInset.height),
                withAttributes: [.font: font!, .foregroundColor: NSColor.white.withAlphaComponent(0.62)]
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
        field.insertionPointColor = NSColor(Theme.sky)
        field.textContainerInset = NSSize(width: 20, height: 17)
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
        case .speak: 256
        case .install: 344
        case .skydive: 316
        }
    }
}

@MainActor
final class Console: ObservableObject {
    let field = MessageField()
    let speech = Speech()
    let installer = Installer()
    let updates = Updates()
    @Published var screen = Screen.speak
    @Published var voice = Voice.saved
    @Published var copied = false
    @Published var working: Voice?
    @Published var status = "Loading \(Voice.saved.shortName)"
    @Published var busy = false
    @Published var message: String? {
        didSet { field.reading = message != nil && !hasDraft }
    }
    @Published var hasDraft = false {
        didSet { field.reading = message != nil && !hasDraft }
    }
    @Published var focused = false
    @Published var shortcutAvailable = false

    init() {
        field.submit = { [weak self] in self?.submit() }
        field.stop = { [weak self] in self?.stop() }
        field.draftChanged = { [weak self] present in
            guard let self, present != hasDraft else { return }
            hasDraft = present
            if present && !busy { message = nil }
        }
        speech.update = { [weak self] state, busy in
            guard let self else { return }
            status = state
            self.busy = busy
            message = !busy && hasDraft ? nil : speech.message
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
        hasDraft = false
        field.undoManager?.removeAllActions()
        field.scrollRangeToVisible(NSRange(location: 0, length: 0))
        field.needsDisplay = true
    }

    func stop() {
        speech.stop()
        focus()
    }
}

struct Backdrop: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        return view
    }
    func updateNSView(_ view: NSVisualEffectView, context: Context) {}
}

struct Panel: View {
    @ObservedObject var console: Console
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var split: Bool { console.screen == .speak && console.message != nil && console.hasDraft }

    var body: some View {
        VStack(spacing: 12) {
            ZStack {
                LiveBlossom(size: split ? 38 : 54, speaking: console.status.hasPrefix("Playing"))
                    .offset(y: console.screen == .speak && !split ? 11 : 2)
                if console.screen != .speak {
                    StatusPill(status: console.status, busy: console.installer.running)
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            .frame(height: split ? 26 : 44)
            .zIndex(1)
            switch console.screen {
            case .speak: speak
            case .install: InstallView(console: console, installer: console.installer)
            case .skydive: SkydiveView(console: console)
            }
        }
        .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 14)
        .background(Theme.night.opacity(0.86))
        .background(Backdrop())
        .ignoresSafeArea()
        .preferredColorScheme(.dark)
    }

    private func reading(_ message: String) -> some View {
        TimelineView(.animation(minimumInterval: reduceMotion ? 0.25 : 1 / 60, paused: !console.status.hasPrefix("Playing"))) { _ in
            ReadAlong(text: message, position: console.busy ? console.speech.position : .infinity)
        }
        .allowsHitTesting(false)
    }

    @ViewBuilder private var speak: some View {
        let shape = RoundedRectangle(cornerRadius: split ? 20 : 28, style: .continuous)
        let full = console.message != nil && !split
        if split, let message = console.message {
            reading(message).padding(.horizontal, 8)
        }
        HStack(alignment: .bottom, spacing: 8) {
            Editor(field: console.field)
            HStack(spacing: 8) {
                if !full {
                    Button(action: console.submit) {
                        Image(systemName: "arrow.up").font(.system(size: 16, weight: .bold))
                    }
                    .buttonStyle(RoundButton(prominent: !console.busy))
                    .accessibilityLabel("Speak")
                    .help("Speak (Return)")
                }
                if console.busy {
                    Button(action: console.stop) {
                        RoundedRectangle(cornerRadius: 3.5, style: .continuous).frame(width: 13, height: 13)
                    }
                    .buttonStyle(RoundButton())
                    .accessibilityLabel("Stop")
                    .help("Stop speech and clear the queue (Esc)")
                }
            }
            // Room for both buttons, so the message does not rewrap when Stop appears.
            .frame(width: 80, alignment: .trailing)
            .padding([.trailing, .bottom], 10)
        }
        .frame(height: split ? 56 : nil)
        .overlay {
            if full, let message = console.message {
                reading(message).padding(.leading, 18).padding(.trailing, 55).padding(.vertical, 10)
            }
        }
        .clipShape(shape)
        .glass(shape, selected: console.focused)
        HStack(spacing: 10) {
            Menu {
                ForEach(Voice.allCases, id: \.self) { voice in
                    Button(voice.name + (voice == console.voice ? "  ✓" : "")) { console.use(voice) }
                }
                Divider()
                Button("Skydive Setup…") {
                    console.copied = false
                    console.screen = .skydive
                }
                Button("Check for Updates…") { console.updates.check(nil) }
            } label: {
                Text(console.voice.name).font(.system(size: 12, weight: .medium))
            }
            .menuStyle(.borderlessButton)
            .fixedSize()
            .accessibilityLabel("Voice: \(console.voice.name)")
            .help("Change voice, show Skydive setup or check for updates")
            .frame(maxWidth: .infinity, alignment: .leading)
            StatusPill(status: console.status, busy: console.busy)
                .fixedSize()
            Text(console.shortcutAvailable ? "⌃⌥⌘T" : "Shortcut unavailable")
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.65))
                .lineLimit(1)
                .help("Show or hide TTS with Control-Option-Command-T")
                .accessibilityLabel(console.shortcutAvailable ? "Show or hide: Control Option Command T" : "Shortcut unavailable")
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.horizontal, 6)
    }
}

final class SpeechPanel: NSPanel {
    var focusChanged: (Bool) -> Void = { _ in }

    override var canBecomeKey: Bool { true }
    override func becomeKey() { super.becomeKey(); focusChanged(true) }
    override func resignKey() { super.resignKey(); focusChanged(false) }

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
        app.addItem(withTitle: "Check for Updates…", action: #selector(Updates.check(_:)), keyEquivalent: "")
            .target = console.updates
        app.addItem(.separator())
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

        window = SpeechPanel(contentRect: NSRect(x: 0, y: 0, width: 550, height: 256),
                             styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView, .nonactivatingPanel],
                             backing: .buffered, defer: false)
        window.focusChanged = { [weak self] in self?.console.focused = $0 }
        window.isFloatingPanel = true
        window.level = .floating
        window.hidesOnDeactivate = false
        window.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .canJoinAllApplications, .transient]
        window.title = "TTS"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isOpaque = false
        window.backgroundColor = .clear
        window.appearance = NSAppearance(named: .darkAqua)
        window.isReleasedWhenClosed = false
        window.minSize = NSSize(width: 430, height: 216)
        let content = NSHostingView(rootView: Panel(console: console))
        // Each screen sets the window height, so the content must not resize the window itself.
        content.sizingOptions = []
        window.contentView = content
        // @Published emits before it stores, and resizing redraws at once, so wait for the new value.
        sizing = console.$screen.removeDuplicates().receive(on: DispatchQueue.main)
            .sink { [weak self] screen in MainActor.assumeIsolated { self?.resize(for: screen) } }
        // Sparkle's windows open at the normal level, where the floating panel would cover them.
        console.updates.presenting = { [weak self] in self?.window.level = $0 ? .normal : .floating }
        registerShortcut()
        summon()
        console.updates.start()
        console.speech.start()
    }

    private func resize(for screen: Screen) {
        var frame = window.frame
        frame.origin.y += frame.height - screen.height
        frame.size.height = screen.height
        if screen != .speak { frame.size.width = max(frame.width, 550) }
        window.minSize = screen == .speak ? NSSize(width: 430, height: 216) : NSSize(width: 550, height: screen.height)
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
