import SwiftUI

/// A clay casino chip: coloured body, white edge inserts, dashed inlay ring and a printed centre.
/// Flips like a tossed chip whenever its value changes. Optional red ring shows progress.
struct PokerChip: View {
    var value: String = ""
    var color: Color = Theme.chipRed
    var size: CGFloat = 104
    var progress: Double? = nil
    @State private var flip = 0.0
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        ZStack {
            if let progress {
                Circle().stroke(Color.white.opacity(0.08), lineWidth: size * 0.045)
                    .frame(width: size * 1.14, height: size * 1.14)
                Circle().trim(from: 0, to: max(0.001, min(1, progress)))
                    .stroke(LinearGradient(colors: [Theme.redLight, Theme.red, Theme.redDeep], startPoint: .top, endPoint: .bottom),
                            style: StrokeStyle(lineWidth: size * 0.045, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: size * 1.14, height: size * 1.14)
                    .animation(.spring(response: 0.6, dampingFraction: 0.85), value: progress)
            }
            chipFace
                .rotation3DEffect(.degrees(flip), axis: (x: 1, y: 0, z: 0), perspective: 0.5)
        }
        .frame(width: size * (progress == nil ? 1 : 1.14), height: size * (progress == nil ? 1 : 1.14))
        .onChange(of: value) { _, _ in
            guard !reduce else { return }
            withAnimation(.spring(response: 0.5, dampingFraction: 0.7)) { flip += 360 }
        }
        .accessibilityHidden(true)
    }

    private var chipFace: some View {
        ZStack {
            Circle().fill(RadialGradient(colors: [color.opacity(1), color.mix(with: .black, by: 0.45)], center: UnitPoint(x: 0.35, y: 0.3), startRadius: 1, endRadius: size * 0.7))
            // Six white edge inserts around the rim.
            ForEach(0..<6, id: \.self) { i in
                RoundedRectangle(cornerRadius: size * 0.02)
                    .fill(Color.white.opacity(0.92))
                    .frame(width: size * 0.14, height: size * 0.17)
                    .offset(y: -size * 0.415)
                    .rotationEffect(.degrees(Double(i) * 60))
            }
            Circle().strokeBorder(Color.black.opacity(0.25), lineWidth: size * 0.01).frame(width: size * 0.7, height: size * 0.7)
            Circle().fill(color.mix(with: .black, by: 0.15)).frame(width: size * 0.64, height: size * 0.64)
            Circle().strokeBorder(Color.white.opacity(0.75), style: StrokeStyle(lineWidth: size * 0.018, dash: [size * 0.05, size * 0.035]))
                .frame(width: size * 0.56, height: size * 0.56)
            Text(value).font(.system(size: size * 0.24, weight: .heavy, design: .serif)).monospacedDigit()
                .foregroundStyle(.white).shadow(color: .black.opacity(0.5), radius: 2, y: 1)
                .minimumScaleFactor(0.4).lineLimit(1).padding(.horizontal, size * 0.24)
                .contentTransition(.numericText())
            // Sheen across the clay.
            Ellipse().fill(Color.white.opacity(0.1)).frame(width: size * 0.5, height: size * 0.2).offset(x: -size * 0.12, y: -size * 0.28).blur(radius: 3)
        }
        .frame(width: size, height: size)
        .overlay(Circle().strokeBorder(Color.white.opacity(0.18), lineWidth: 1))
        .shadow(color: .black.opacity(0.55), radius: size * 0.08, y: size * 0.05)
    }
}

/// A short stack of chips seen at an angle, for the splash and empty states.
struct ChipStack: View {
    var colors: [Color] = [Theme.chipBlack, Theme.chipRed, Theme.chipGray, Theme.chipRed]
    var size: CGFloat = 70
    var body: some View {
        ZStack {
            ForEach(Array(colors.enumerated()), id: \.offset) { i, c in
                Ellipse()
                    .fill(c.mix(with: .black, by: 0.3))
                    .overlay(Ellipse().strokeBorder(Color.white.opacity(0.85), style: StrokeStyle(lineWidth: 3, dash: [6, 9])))
                    .frame(width: size, height: size * 0.32)
                    .offset(y: -CGFloat(i) * size * 0.11)
            }
        }
        .frame(width: size, height: size * 0.32 + CGFloat(colors.count) * size * 0.11)
        .accessibilityHidden(true)
    }
}
