import SwiftUI

// MARK: - Time of Day Visual Mood

enum DayPhase {
    case dawn
    case day
    case dusk
    case night

    static func forDate(_ date: Date, in timeZoneID: String) -> DayPhase {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: timeZoneID) ?? .current
        let hour = cal.component(.hour, from: date)
        switch hour {
        case 5..<8: return .dawn
        case 8..<17: return .day
        case 17..<20: return .dusk
        default: return .night
        }
    }

    var symbolName: String {
        switch self {
        case .dawn: return "sunrise.fill"
        case .day: return "sun.max.fill"
        case .dusk: return "sunset.fill"
        case .night: return "moon.stars.fill"
        }
    }

    var accentColor: Color {
        switch self {
        case .dawn: return Color(red: 1.0, green: 0.62, blue: 0.30)
        case .day: return Color(red: 0.22, green: 0.64, blue: 1.0)
        case .dusk: return Color(red: 0.96, green: 0.45, blue: 0.42)
        case .night: return Color(red: 0.48, green: 0.52, blue: 1.0)
        }
    }

    var label: String {
        switch self {
        case .dawn: return "Dawn"
        case .day: return "Day"
        case .dusk: return "Evening"
        case .night: return "Night"
        }
    }
}

// MARK: - Ambient Liquid Glass Backdrop

struct AmbientGlassBackdrop: View {
    @Environment(\.colorScheme) private var colorScheme
    let now: Date

    var body: some View {
        ZStack {
            if colorScheme == .dark {
                LinearGradient(
                    colors: [
                        Color(red: 0.06, green: 0.08, blue: 0.14),
                        Color(red: 0.07, green: 0.10, blue: 0.17),
                        Color(red: 0.05, green: 0.07, blue: 0.12)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            } else {
                LinearGradient(
                    colors: [
                        Color(red: 0.91, green: 0.94, blue: 0.99),
                        Color(red: 0.94, green: 0.96, blue: 0.99),
                        Color(red: 0.90, green: 0.95, blue: 0.97)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }

            // Soft luminous ambient orbs for Liquid Glass refraction
            GeometryReader { geo in
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                Color.blue.opacity(colorScheme == .dark ? 0.24 : 0.18),
                                Color.clear
                            ],
                            center: .center,
                            startRadius: 10,
                            endRadius: geo.size.width * 0.42
                        )
                    )
                    .frame(width: geo.size.width * 0.85, height: geo.size.width * 0.85)
                    .position(x: geo.size.width * 0.16, y: geo.size.height * 0.12)

                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                Color.cyan.opacity(colorScheme == .dark ? 0.18 : 0.16),
                                Color.clear
                            ],
                            center: .center,
                            startRadius: 10,
                            endRadius: geo.size.width * 0.36
                        )
                    )
                    .frame(width: geo.size.width * 0.72, height: geo.size.width * 0.72)
                    .position(x: geo.size.width * 0.86, y: geo.size.height * 0.22)

                Circle()
                    .fill(
                        RadialGradient(
                            colors: [
                                Color.indigo.opacity(colorScheme == .dark ? 0.20 : 0.12),
                                Color.clear
                            ],
                            center: .center,
                            startRadius: 10,
                            endRadius: geo.size.width * 0.40
                        )
                    )
                    .frame(width: geo.size.width * 0.75, height: geo.size.width * 0.75)
                    .position(x: geo.size.width * 0.52, y: geo.size.height * 0.92)
            }
            .blur(radius: 26)
        }
        .ignoresSafeArea()
    }
}

// MARK: - Live Apple-Style Mini Analog Clock Dial

struct AnalogClockDial: View {
    let date: Date
    let timeZoneID: String
    var size: CGFloat = 46
    var showSecondsHand: Bool = true

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let phase = DayPhase.forDate(date, in: timeZoneID)
        let isNightFace = (phase == .night)

        Canvas { context, canvasSize in
            let center = CGPoint(x: canvasSize.width / 2, y: canvasSize.height / 2)
            let radius = min(canvasSize.width, canvasSize.height) / 2 - 1

            // Dial face
            let faceRect = CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)
            let faceColor: Color = isNightFace
                ? Color(red: 0.11, green: 0.13, blue: 0.20)
                : (colorScheme == .dark ? Color.white.opacity(0.92) : Color.white)
            context.fill(Path(ellipseIn: faceRect), with: .color(faceColor))

            // Subtle rim
            let rimColor: Color = isNightFace ? Color.white.opacity(0.18) : Color.black.opacity(0.10)
            context.stroke(Path(ellipseIn: faceRect), with: .color(rimColor), lineWidth: 1)

            // 12 hour markers
            let tickColor: Color = isNightFace ? Color.white.opacity(0.65) : Color.black.opacity(0.55)
            for i in 0..<12 {
                let angle = Double(i) * (.pi / 6.0) - (.pi / 2.0)
                let isMajor = (i % 3 == 0)
                let inner = radius * (isMajor ? 0.72 : 0.82)
                let outer = radius * 0.90
                var tick = Path()
                tick.move(to: CGPoint(x: center.x + cos(angle) * inner, y: center.y + sin(angle) * inner))
                tick.addLine(to: CGPoint(x: center.x + cos(angle) * outer, y: center.y + sin(angle) * outer))
                context.stroke(tick, with: .color(tickColor), lineWidth: isMajor ? 1.4 : 0.8)
            }

            var cal = Calendar(identifier: .gregorian)
            cal.timeZone = TimeZone(identifier: timeZoneID) ?? .current
            let comps = cal.dateComponents([.hour, .minute, .second], from: date)
            let hour = Double(comps.hour ?? 0)
            let minute = Double(comps.minute ?? 0)
            let second = Double(comps.second ?? 0)

            let handPrimary: Color = isNightFace ? .white : Color(red: 0.10, green: 0.11, blue: 0.14)

            // Hour hand
            let hourAngle = ((hour.truncatingRemainder(dividingBy: 12) + minute / 60.0) / 12.0) * 2.0 * .pi - (.pi / 2.0)
            var hourPath = Path()
            hourPath.move(to: center)
            hourPath.addLine(to: CGPoint(
                x: center.x + cos(hourAngle) * radius * 0.48,
                y: center.y + sin(hourAngle) * radius * 0.48
            ))
            context.stroke(hourPath, with: .color(handPrimary), style: StrokeStyle(lineWidth: max(1.8, size * 0.048), lineCap: .round))

            // Minute hand
            let minAngle = ((minute + second / 60.0) / 60.0) * 2.0 * .pi - (.pi / 2.0)
            var minPath = Path()
            minPath.move(to: center)
            minPath.addLine(to: CGPoint(
                x: center.x + cos(minAngle) * radius * 0.70,
                y: center.y + sin(minAngle) * radius * 0.70
            ))
            context.stroke(minPath, with: .color(handPrimary), style: StrokeStyle(lineWidth: max(1.3, size * 0.034), lineCap: .round))

            // Orange Apple-Clock second hand
            if showSecondsHand {
                let secAngle = (second / 60.0) * 2.0 * .pi - (.pi / 2.0)
                var secPath = Path()
                secPath.move(to: CGPoint(
                    x: center.x - cos(secAngle) * radius * 0.16,
                    y: center.y - sin(secAngle) * radius * 0.16
                ))
                secPath.addLine(to: CGPoint(
                    x: center.x + cos(secAngle) * radius * 0.78,
                    y: center.y + sin(secAngle) * radius * 0.78
                ))
                context.stroke(secPath, with: .color(.orange), style: StrokeStyle(lineWidth: 1.0, lineCap: .round))
            }

            // Center pivot
            let dotR: CGFloat = max(1.6, size * 0.045)
            let dotRect = CGRect(x: center.x - dotR, y: center.y - dotR, width: dotR * 2, height: dotR * 2)
            context.fill(Path(ellipseIn: dotRect), with: .color(.orange))
        }
        .frame(width: size, height: size)
        .shadow(color: .black.opacity(0.14), radius: 4, x: 0, y: 2)
    }
}

// MARK: - Cross-macOS Liquid Glass Modifiers (Native macOS 26 + Frosted Specular Fallback for macOS 14-15)

extension View {
    @ViewBuilder
    func liquidGlassCard(
        cornerRadius: CGFloat = 20,
        tint: Color? = nil,
        interactive: Bool = false
    ) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        if #available(macOS 26.0, *) {
            let baseGlass: Glass = {
                var g = Glass.regular
                if let tint { g = g.tint(tint) }
                if interactive { g = g.interactive() }
                return g
            }()
            self.glassEffect(baseGlass, in: shape)
        } else {
            self
                .background(.ultraThinMaterial, in: shape)
                .background {
                    if let tint {
                        shape.fill(tint.opacity(0.14))
                    }
                }
                .overlay(
                    shape.strokeBorder(
                        LinearGradient(
                            colors: [Color.white.opacity(0.36), Color.white.opacity(0.08)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        ),
                        lineWidth: 1
                    )
                )
                .shadow(color: .black.opacity(0.12), radius: 12, x: 0, y: 5)
        }
    }

    @ViewBuilder
    func liquidGlassCapsule(
        tint: Color? = nil,
        interactive: Bool = true
    ) -> some View {
        if #available(macOS 26.0, *) {
            let baseGlass: Glass = {
                var g = Glass.regular
                if let tint { g = g.tint(tint) }
                if interactive { g = g.interactive() }
                return g
            }()
            self.glassEffect(baseGlass, in: Capsule())
        } else {
            self
                .background(.ultraThinMaterial, in: Capsule())
                .background {
                    if let tint {
                        Capsule().fill(tint.opacity(0.18))
                    }
                }
                .overlay(
                    Capsule().strokeBorder(Color.white.opacity(0.25), lineWidth: 0.8)
                )
        }
    }

    @ViewBuilder
    func appleGlassButton(prominent: Bool = false) -> some View {
        if #available(macOS 26.0, *) {
            if prominent {
                self.buttonStyle(.glassProminent)
            } else {
                self.buttonStyle(.glass)
            }
        } else {
            if prominent {
                self.buttonStyle(.borderedProminent)
            } else {
                self.buttonStyle(.bordered)
            }
        }
    }
}

struct AdaptiveGlassGroup<Content: View>: View {
    let spacing: CGFloat
    @ViewBuilder let content: () -> Content

    init(spacing: CGFloat = 10, @ViewBuilder content: @escaping () -> Content) {
        self.spacing = spacing
        self.content = content
    }

    var body: some View {
        if #available(macOS 26.0, *) {
            GlassEffectContainer(spacing: spacing) {
                content()
            }
        } else {
            content()
        }
    }
}

struct TransparentWindowToolbarModifier: ViewModifier {
    func body(content: Content) -> some View {
        if #available(macOS 15.0, *) {
            content.toolbarBackgroundVisibility(.hidden, for: .windowToolbar)
        } else {
            content
        }
    }
}
