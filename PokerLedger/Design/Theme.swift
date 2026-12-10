import SwiftUI

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }
}

/// Card-room tokens: black lacquer, graphite and smoke grays, casino red, ivory type.
/// The background is a dark monogram of the four suits, like a luxury canvas print.
/// Layout ideas (hero cards, tracked overlines, floating bar) come from Forge.
enum Theme {
    // Surfaces
    static let bg = Color(hex: 0x0B0B0D)          // the room
    static let felt = Color(hex: 0x1B1B1F)        // monogram ground
    static let feltDeep = Color(hex: 0x111114)
    static let panel = Color(hex: 0x141417)       // black lacquer card
    static let panelTop = Color(hex: 0x1D1D21)
    static let hero = Color(hex: 0x070708)
    static let raise = Color(hex: 0x26262B)       // fields, chips and controls
    static let sheet = Color(hex: 0x0F0F12)
    static let line = Color.white.opacity(0.07)
    static let border = Color.white.opacity(0.10) // smoke-gray hairline

    // Text
    static let ink = Color(hex: 0xF4F2EE)         // ivory
    static let mute = Color(hex: 0xC3C1BC)
    static let faint = Color(hex: 0x9C9BA1)
    static let silver = Color(hex: 0xB9BCC2)

    // Casino red does the talking; gold is gone, silver trims.
    static let red = Color(hex: 0xD7263D)
    static let redDeep = Color(hex: 0x8E0F22)
    static let redLight = Color(hex: 0xFF5A6E)
    static let gold = red                         // legacy name: primary accent
    static let goldDeep = redDeep
    static let goldLight = redLight
    static let accent = red
    static let accentDeep = redDeep
    static let chipRed = Color(hex: 0xC8102E)
    static let chipBlack = Color(hex: 0x1C1C1F)
    static let chipGray = Color(hex: 0x6B6E75)
    static let chipBlue = chipGray
    static let chipGreen = Color(hex: 0x2E9E62)
    static let mint = Color(hex: 0x4CD787)        // winnings — the one non-scheme colour, kept for money clarity
    static let heart = Color(hex: 0xFF5A6E)       // losses
    static let amber = Color(hex: 0xF2A65A)       // unbalanced / force closed
    static let warn = Color(hex: 0xE4572E)
    static let azure = chipGray
    static let star = Color(hex: 0x8E6FD6)

    static let radius: CGFloat = 20
}

// MARK: Surfaces

struct PanelStyle: ViewModifier {
    var padding: CGFloat = 20
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(LinearGradient(colors: [Theme.panelTop, Theme.panel], startPoint: .top, endPoint: .bottom),
                        in: RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).strokeBorder(Theme.border, lineWidth: 1))
    }
}

extension View {
    func panel(_ padding: CGFloat = 20) -> some View { modifier(PanelStyle(padding: padding)) }

    /// The marquee card: black lacquer, a smoke-gray inner bevel and a thin red pinstripe.
    func heroCard() -> some View {
        let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
        return self.padding(20)
            .frame(maxWidth: .infinity)
            .background {
                ZStack {
                    shape.fill(LinearGradient(colors: [Color(hex: 0x1E1E22), Theme.hero], startPoint: .top, endPoint: .bottom))
                    shape.inset(by: 5).strokeBorder(Theme.red.opacity(0.55), lineWidth: 1)
                }
            }
            .overlay(shape.strokeBorder(LinearGradient(colors: [Color.white.opacity(0.28), Color.white.opacity(0.04)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
            .shadow(color: .black.opacity(0.7), radius: 24, y: 12)
    }

    /// Field / control background.
    func field() -> some View {
        self.padding(14)
            .background(Theme.raise, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Theme.line, lineWidth: 1))
    }

    func glassControl(_ shape: some Shape, solid: some ShapeStyle, interactive: Bool = true) -> some View {
        self.background(solid, in: shape)
    }
}

/// Dark monogram canvas: a staggered grid of ♠ ♥ ♦ ♣ in smoke gray on black, with a faint red glow up top.
struct FeltBackground: View {
    var body: some View {
        ZStack {
            Theme.bg
            Canvas { ctx, size in
                let suits = ["♠", "♥", "♦", "♣"]
                let step: CGFloat = 46
                var row = 0
                var y: CGFloat = -step / 2
                while y < size.height + step {
                    var col = 0
                    var x: CGFloat = row % 2 == 0 ? 0 : step / 2
                    while x < size.width + step {
                        let suit = suits[(row + col * 3) % 4]
                        let text = Text(suit).font(.system(size: 15, weight: .regular))
                            .foregroundColor(Color.white.opacity(suit == "♥" || suit == "♦" ? 0.045 : 0.06))
                        ctx.draw(text, at: CGPoint(x: x, y: y))
                        // the little monogram dot between motifs
                        ctx.fill(Path(ellipseIn: CGRect(x: x + step / 2 - 1.2, y: y - 1.2, width: 2.4, height: 2.4)), with: .color(.white.opacity(0.03)))
                        x += step; col += 1
                    }
                    y += step / 2; row += 1
                }
            }
            RadialGradient(colors: [Theme.red.opacity(0.22), .clear], center: UnitPoint(x: 0.5, y: -0.05), startRadius: 10, endRadius: 420)
            LinearGradient(colors: [.clear, Theme.bg.opacity(0.9)], startPoint: UnitPoint(x: 0.5, y: 0.5), endPoint: .bottom)
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

// MARK: Buttons

/// Casino-red bar with white type.
struct PrimaryButton: ButtonStyle {
    var tint: Color = Theme.red
    func makeBody(configuration: Configuration) -> some View {
        let red = tint == Theme.red
        configuration.label
            .font(.ui(17, .bold))
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(LinearGradient(colors: red ? [Theme.redLight, Theme.red, Theme.redDeep] : [tint, tint.opacity(0.75)],
                                       startPoint: .top, endPoint: .bottom), in: Capsule())
            .overlay(Capsule().strokeBorder(Color.white.opacity(0.22), lineWidth: 1))
            .shadow(color: tint.opacity(0.35), radius: 14, y: 6)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .opacity(configuration.isPressed ? 0.9 : 1)
            .animation(.spring(response: 0.25, dampingFraction: 0.8), value: configuration.isPressed)
    }
}

/// Primary call to action. Always the red bar, so it reads the same on every iOS version.
struct ProminentAction: ViewModifier {
    func body(content: Content) -> some View { content.buttonStyle(PrimaryButton()) }
}

struct QuietButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.ui(15, .semibold))
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 18)
            .frame(minHeight: 46)
            .background(Color.black.opacity(configuration.isPressed ? 0.5 : 0.35), in: Capsule())
            .overlay(Capsule().strokeBorder(Theme.border, lineWidth: 1))
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
    }
}

/// Red, tracked uppercase text button.
struct LinkButton: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.ui(12, .bold)).tracking(1.8).textCase(.uppercase)
            .foregroundStyle(Theme.redLight)
            .frame(minHeight: 44)
            .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

// MARK: Type: serif headlines like a card-room marquee, clean sans for everything you read at the table.

extension Font {
    static func display(_ size: CGFloat) -> Font { .system(size: size, weight: .bold, design: .serif).monospacedDigit() }
    static func ui(_ size: CGFloat, _ w: Font.Weight = .semibold) -> Font { .system(size: size, weight: w, design: .default) }
}

extension Text {
    /// Wide-tracked uppercase label in silver.
    func overline(_ color: Color = Theme.silver.opacity(0.8), size: CGFloat = 13) -> some View {
        self.font(.ui(size, .bold)).tracking(size * 0.2).textCase(.uppercase).foregroundStyle(color)
    }
}

func haptic(_ style: UIImpactFeedbackGenerator.FeedbackStyle = .light) {
    UIImpactFeedbackGenerator(style: style).impactOccurred()
}
