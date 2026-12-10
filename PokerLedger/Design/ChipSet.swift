import SwiftUI
import SwiftData

// MARK: Model

/// A physical chip colour on the table.
enum ChipColor: String, Codable, CaseIterable, Identifiable {
    case red, green, blue, black, white, yellow, purple, pink, orange, gray
    var id: String { rawValue }
    var name: String { rawValue.capitalized }
    var fill: Color {
        switch self {
        case .red: Color(hex: 0xC8102E)
        case .green: Color(hex: 0x2E9E62)
        case .blue: Color(hex: 0x2563C9)
        case .black: Color(hex: 0x1C1C1F)
        case .white: Color(hex: 0xEDEBE6)
        case .yellow: Color(hex: 0xE8B923)
        case .purple: Color(hex: 0x6D3FC0)
        case .pink: Color(hex: 0xE0619B)
        case .orange: Color(hex: 0xE5772B)
        case .gray: Color(hex: 0x6B6E75)
        }
    }
    /// Text/inlay colour that reads on this chip.
    var ink: Color { self == .white || self == .yellow ? Color(hex: 0x1C1C1F) : .white }
}

/// One denomination: "red = 10". Value is in chip units (₹ when there's no chip ratio).
struct ChipDenom: Codable, Hashable, Identifiable {
    var color: ChipColor
    var value: String
    var id: ChipColor { color }
    var amount: Decimal { Money.parse(value) ?? 0 }
}

enum ChipSet {
    /// Red 10 · Green 20 · Blue 50 · Black 100 · White 500.
    static let usual: [ChipDenom] = [
        .init(color: .red, value: "10"), .init(color: .green, value: "20"), .init(color: .blue, value: "50"),
        .init(color: .black, value: "100"), .init(color: .white, value: "500"),
    ]
    static func decode(_ data: Data?) -> [ChipDenom]? {
        guard let data, let s = try? JSONDecoder().decode([ChipDenom].self, from: data), !s.isEmpty else { return nil }
        return s
    }
    static func encode(_ s: [ChipDenom]) -> Data? { try? JSONEncoder().encode(s) }
    /// The house default, remembered between games.
    static var saved: [ChipDenom] {
        get { decode(UserDefaults.standard.data(forKey: "chipSet")) ?? usual }
        set { UserDefaults.standard.set(encode(newValue), forKey: "chipSet") }
    }
    static func total(_ set: [ChipDenom], counts: [ChipColor: Int]) -> Decimal {
        set.reduce(0) { $0 + $1.amount * Decimal(counts[$1.color] ?? 0) }
    }
    /// A sensible starting stack for a buy-in worth `chips`: a few of each small colour, the rest in big ones.
    static func startingStack(_ set: [ChipDenom], chips: Decimal) -> [ChipColor: Int] {
        let sorted = set.filter { $0.amount > 0 }.sorted { $0.amount < $1.amount }
        var left = chips, out: [ChipColor: Int] = [:]
        // Give up to 5 of each colour, smallest first, while it leaves room for the rest.
        for d in sorted.dropLast() {
            var n = 0
            while n < 5, left - d.amount >= 0 { left -= d.amount; n += 1 }
            if n > 0 { out[d.color] = n }
        }
        for d in sorted.reversed() {
            let n = NSDecimalNumber(decimal: left / d.amount).intValue
            if n > 0 { out[d.color, default: 0] += n; left -= d.amount * Decimal(n) }
        }
        return left == 0 ? out : [:]
    }
}

extension GameSession {
    var chipSet: [ChipDenom]? {
        get { ChipSet.decode(chipSetData) }
        set { chipSetData = newValue.flatMap(ChipSet.encode) }
    }
}

extension SessionParticipation {
    var chipCounts: [ChipColor: Int] {
        get { (chipCountsData.flatMap { try? JSONDecoder().decode([ChipColor: Int].self, from: $0) }) ?? [:] }
        set { chipCountsData = try? JSONEncoder().encode(newValue) }
    }
}

// MARK: Views

/// A small flat chip with its value printed on it.
struct MiniChip: View {
    var color: ChipColor
    var value: String
    var size: CGFloat = 40
    var body: some View {
        ZStack {
            Circle().fill(color.fill)
            Circle().strokeBorder(color.ink.opacity(0.85), style: StrokeStyle(lineWidth: size * 0.1, dash: [size * 0.16, size * 0.16]))
            Circle().strokeBorder(color.ink.opacity(0.35), lineWidth: 1).padding(size * 0.2)
            Text(value).font(.system(size: size * (value.count > 3 ? 0.24 : 0.3), weight: .heavy, design: .serif))
                .foregroundStyle(color.ink).minimumScaleFactor(0.5).lineLimit(1).padding(size * 0.22)
        }
        .frame(width: size, height: size)
        .overlay(Circle().strokeBorder(Color.white.opacity(color == .black ? 0.25 : 0), lineWidth: 1))
        .shadow(color: .black.opacity(0.35), radius: 2, y: 1)
        .accessibilityLabel("\(color.name) \(value)")
    }
}

/// The chip strip shown before and during a game.
struct ChipStrip: View {
    var set: [ChipDenom]
    var size: CGFloat = 40
    var body: some View {
        HStack(spacing: 8) {
            ForEach(set) { d in MiniChip(color: d.color, value: d.value, size: size) }
        }
    }
}

/// Edit colours and values. Remembers the set as the default for next time when `remember` is on.
struct ChipSetEditor: View {
    @Binding var set: [ChipDenom]
    var unitLabel: String
    @Environment(\.dismiss) private var dismiss
    @State private var remember = true

    var body: some View {
        SheetScaffold(title: "Chips", subtitle: "What each colour is worth \(unitLabel). Set it before the first deal.") {
            ChipStrip(set: set.sorted { $0.amount < $1.amount }, size: 46).frame(maxWidth: .infinity)
            VStack(spacing: 10) {
                ForEach($set) { $d in
                    HStack(spacing: 12) {
                        Menu {
                            ForEach(ChipColor.allCases.filter { c in c == d.color || !set.contains { $0.color == c } }) { c in
                                Button(c.name) { d.color = c }
                            }
                        } label: {
                            HStack(spacing: 8) {
                                MiniChip(color: d.color, value: d.value, size: 38)
                                Text(d.color.name).font(.ui(16, .semibold)).foregroundStyle(Theme.ink)
                                Image(systemName: "chevron.up.chevron.down").font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.faint)
                            }
                        }
                        Spacer()
                        Text("=").foregroundStyle(Theme.faint)
                        TextField("10", text: $d.value).keyboardType(.decimalPad).multilineTextAlignment(.trailing)
                            .font(.display(20)).foregroundStyle(Theme.ink).frame(width: 90).field()
                        Button { set.removeAll { $0.color == d.color } } label: {
                            Image(systemName: "minus.circle.fill").font(.system(size: 20)).foregroundStyle(Theme.faint)
                        }
                        .disabled(set.count <= 1)
                        .accessibilityLabel("Remove \(d.color.name)")
                    }
                }
            }
            .panel(14)
            HStack {
                if let next = ChipColor.allCases.first(where: { c in !set.contains { $0.color == c } }) {
                    Button { set.append(.init(color: next, value: "")) } label: { Label("Add colour", systemImage: "plus") }.buttonStyle(LinkButton())
                }
                Spacer()
                Button("Reset to usual") { set = ChipSet.usual }.buttonStyle(LinkButton())
            }
            Toggle("Use this set for future games", isOn: $remember).font(.ui(15, .medium)).foregroundStyle(Theme.ink).tint(Theme.accent).panel(14)
            Button("Done") {
                set = set.filter { $0.amount > 0 }.sorted { $0.amount < $1.amount }
                if set.isEmpty { set = ChipSet.usual }
                if remember { ChipSet.saved = set }
                dismiss()
            }
            .modifier(ProminentAction())
        }
        .presentationDetents([.large])
    }
}

/// Count a stack colour by colour; returns the total in chip units.
struct ChipCounter: View {
    var title: String
    var set: [ChipDenom]
    var ratio: ChipRatio
    @State var counts: [ChipColor: Int]
    var onSave: ([ChipColor: Int], Decimal) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let total = ChipSet.total(set, counts: counts)
        SheetScaffold(title: title, subtitle: "Count each colour. The total updates as you go.") {
            VStack(spacing: 0) {
                ForEach(set) { d in
                    let n = counts[d.color] ?? 0
                    HStack(spacing: 12) {
                        MiniChip(color: d.color, value: d.value, size: 42)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(n) × \(d.value)").font(.ui(16, .bold)).foregroundStyle(Theme.ink)
                            Text("= \(Fmt.chips(d.amount * Decimal(n)))").font(.ui(13, .regular)).foregroundStyle(Theme.faint)
                        }
                        Spacer()
                        Button { counts[d.color] = max(0, n - 1); haptic(.soft) } label: { stepIcon("minus") }.disabled(n == 0)
                        TextField("0", text: Binding(get: { n == 0 ? "" : "\(n)" }, set: { counts[d.color] = Int($0.filter(\.isNumber)) ?? 0 }))
                            .keyboardType(.numberPad).multilineTextAlignment(.center)
                            .font(.display(20)).foregroundStyle(Theme.ink).frame(width: 56)
                        Button { counts[d.color] = n + 1; haptic(.soft) } label: { stepIcon("plus") }
                    }
                    .padding(.vertical, 10).padding(.horizontal, 6)
                    if d.id != set.last?.id { Divider().overlay(Theme.line) }
                }
            }
            .panel(10)
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Stack").overline(size: 11)
                    Text(ratio.isIdentity ? Fmt.money(total) : "\(Fmt.chips(total)) chips").font(.display(28)).foregroundStyle(Theme.ink)
                        .contentTransition(.numericText())
                }
                Spacer()
                if !ratio.isIdentity {
                    Text("= \(Fmt.money(ratio.money(forChips: total)))").font(.ui(18, .bold)).foregroundStyle(Theme.mute)
                }
            }
            .panel(16)
            Button("Use this count") { onSave(counts, total); haptic(.medium); dismiss() }
                .modifier(ProminentAction())
        }
        .presentationDetents([.large])
    }

    private func stepIcon(_ name: String) -> some View {
        Image(systemName: name).font(.system(size: 14, weight: .bold)).foregroundStyle(Theme.ink)
            .frame(width: 36, height: 36).background(Theme.raise, in: Circle())
    }
}
