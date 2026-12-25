import SwiftUI

extension Color {
    init(hex: UInt32) {
        self.init(.sRGB, red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255)
    }
}

enum Theme {
    static let navy = Color(hex: 0x0C2340)
    static let halo = Color(hex: 0x1F78C4)
    static let line = Color(hex: 0x62B4FA)
    static let sky = Color(hex: 0x6DC4FA)
    static let error = Color(hex: 0xFF9C92)
    static let night = LinearGradient(colors: [Color(hex: 0x1A4A78), navy], startPoint: .top, endPoint: .bottom)
    // Light catches the top and bottom lips of the glass and fades along the sides.
    static let rim = LinearGradient(colors: [.white.opacity(0.42), .white.opacity(0.10), .white.opacity(0.28)],
                                    startPoint: .top, endPoint: .bottom)
}

/// Six overlapping circles traced as one outline.
struct Petals: Shape {
    /// Distance from the center to each petal's center, relative to the full radius.
    var spread = 0.47
    var angle = Angle.zero

    func path(in rect: CGRect) -> Path {
        let radius = min(rect.width, rect.height) / 2
        let center = CGPoint(x: rect.midX, y: rect.midY)
        let distance = radius * spread, petal = radius - distance
        let valley = distance * cos(.pi / 6) + (petal * petal - distance * distance / 4).squareRoot()
        func point(_ length: Double, _ turn: Double) -> CGPoint {
            CGPoint(x: center.x + length * cos(turn), y: center.y + length * sin(turn))
        }
        var path = Path()
        for index in 0..<6 {
            let turn = angle.radians + Double(index) * .pi / 3
            let middle = point(distance, turn)
            let from = point(valley, turn - .pi / 6), to = point(valley, turn + .pi / 6)
            path.addArc(center: middle, radius: petal,
                        startAngle: .radians(atan2(from.y - middle.y, from.x - middle.x)),
                        endAngle: .radians(atan2(to.y - middle.y, to.x - middle.x)), clockwise: false)
        }
        path.closeSubpath()
        return path
    }
}

struct Blossom: View {
    var size: CGFloat
    /// Seconds of speech motion. Zero is the resting pose.
    var phase = 0.0

    var body: some View {
        let shape = Petals(spread: 0.47 + 0.02 * sin(phase * 3.1), angle: .degrees(-18 + 9 * sin(phase * 0.8)))
        ZStack {
            LinearGradient(colors: [Color(hex: 0x7ADCF8), Color(hex: 0x3DB4F5), Color(hex: 0x2585EE)],
                           startPoint: .top, endPoint: .bottom)
            pool(0x5CE0FC, width: 0.62, x: 0.13 + 0.10 * sin(phase * 1.3), y: -0.20 + 0.06 * sin(phase * 0.9))
            pool(0x2F62EE, width: 0.40, x: -0.02 - 0.12 * sin(phase * 1.1), y: 0.24 - 0.05 * sin(phase * 1.7))
            shape.stroke(.white, lineWidth: size * 0.15).blur(radius: size * 0.045)
            shape.stroke(Color(hex: 0x8DC3F5), lineWidth: size * 0.018)
            glyph
        }
        .frame(width: size, height: size)
        .clipShape(shape)
    }

    private func pool(_ hex: UInt32, width: Double, x: Double, y: Double) -> some View {
        Ellipse().fill(Color(hex: hex))
            .frame(width: size * width, height: size * width * 0.8)
            .blur(radius: size * 0.09)
            .offset(x: size * x, y: size * y)
    }

    private var glyph: some View {
        HStack(spacing: size * 0.035) {
            ForEach(Array([0.13, 0.25, 0.38, 0.25, 0.13].enumerated()), id: \.offset) { index, height in
                Capsule().frame(width: size * 0.058,
                                height: size * height * (1 + 0.32 * sin(phase * 7 + Double(index) * 1.9) * min(phase, 1)))
            }
        }
        .foregroundStyle(LinearGradient(colors: [Color(hex: 0x06506E), Color(hex: 0x031A5C)],
                                        startPoint: .top, endPoint: .bottom))
        .frame(height: size * 0.5)
    }
}

/// Silver-blue at rest and vivid while speaking.
struct LiveBlossom: View {
    let size: CGFloat
    let speaking: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    // SwiftUI's @State macro needs the Xcode toolchain; this is its expansion.
    private var _began = State(initialValue: Date.now)
    private var began: Date {
        get { _began.wrappedValue }
        nonmutating set { _began.wrappedValue = newValue }
    }

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !speaking || reduceMotion)) { context in
            Blossom(size: size, phase: speaking && !reduceMotion ? max(0, context.date.timeIntervalSince(began)) : 0)
        }
        .saturation(speaking ? 1 : 0.55)
        .animation(.easeInOut(duration: 0.35), value: speaking)
        .shadow(color: .black.opacity(0.35), radius: 6, y: 3)
        .onChange(of: speaking) { began = .now }
        .accessibilityHidden(true)
    }
}

struct Glass<S: InsettableShape>: ViewModifier {
    let shape: S
    var selected = false

    func body(content: Content) -> some View {
        content
            .background(LinearGradient(colors: [Color(hex: 0x8CC4FF).opacity(0.14), Color(hex: 0x4A9CF5).opacity(0.24)],
                                       startPoint: .top, endPoint: .bottom), in: shape)
            .overlay {
                if selected {
                    shape.inset(by: -3).strokeBorder(Theme.halo, lineWidth: 3)
                    shape.strokeBorder(Theme.line, lineWidth: 1)
                } else {
                    shape.strokeBorder(Theme.rim, lineWidth: 1)
                }
            }
    }
}

extension View {
    func glass(_ shape: some InsettableShape, selected: Bool = false) -> some View {
        modifier(Glass(shape: shape, selected: selected))
    }
}

struct StatusPill: View {
    let status: String
    let busy: Bool

    var body: some View {
        Text(status)
            .font(.system(size: 12, weight: .medium))
            .foregroundStyle(status.hasPrefix("Error") ? Theme.error : .white.opacity(0.88))
            .lineLimit(1)
            .modifier(Shimmer(active: busy))
            .padding(.horizontal, 12).frame(height: 26)
            .glass(Capsule())
            .accessibilityIdentifier("status")
    }
}

struct Shimmer: ViewModifier {
    let active: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        let moving = active && !reduceMotion
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !moving)) { context in
            let position = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.8) / 1.8 * 2 - 0.5
            content.mask(LinearGradient(colors: [.black, .black.opacity(moving ? 0.45 : 1), .black],
                                        startPoint: UnitPoint(x: position - 0.4, y: 0.5),
                                        endPoint: UnitPoint(x: position + 0.4, y: 0.5)))
        }
    }
}

struct PrimaryButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .padding(.horizontal, 18).frame(height: 36)
            .foregroundStyle(Theme.navy)
            .background(.white, in: Capsule())
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}

struct RoundButton: ButtonStyle {
    var prominent = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(width: 36, height: 36)
            .foregroundStyle(prominent ? Theme.navy : .white)
            .background(.white.opacity(prominent ? 1 : 0.14), in: Circle())
            .contentShape(Circle())
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}
