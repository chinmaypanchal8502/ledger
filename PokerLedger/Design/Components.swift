import SwiftUI

// Layout pieces carried over from Forge, plus a few ledger-specific ones.

extension Theme {
    /// Profit, loss and "table doesn't balance" — high contrast on OLED black.
    static let profit = Theme.mint
    static let loss = Theme.heart
    static let unbalanced = Theme.amber
    static func tone(_ v: Decimal) -> Color { v > 0 ? profit : v < 0 ? loss : Theme.mute }
}

enum Fmt {
    static var currencyCode: String { UserDefaults.standard.string(forKey: "currencyCode") ?? "INR" }

    static func money(_ v: Decimal, signed: Bool = false) -> String {
        let whole = v == Money.rounded(v, scale: 0)
        let locale = currencyCode == "INR" ? Locale(identifier: "en_IN") : Locale.current
        let s = v.formatted(.currency(code: currencyCode).locale(locale).precision(.fractionLength(whole ? 0 : 2)))
        return signed && v > 0 ? "+" + s : s
    }

    static var symbol: String {
        Decimal(0).formatted(.currency(code: currencyCode).precision(.fractionLength(0)))
            .replacingOccurrences(of: "0", with: "").trimmingCharacters(in: .whitespaces)
    }

    /// "2h 31m", "45m"
    static func duration(_ t: TimeInterval) -> String {
        let m = Int(t / 60)
        return m >= 60 ? "\(m / 60)h \(String(format: "%02d", m % 60))m" : "\(m)m"
    }

    static func time(_ d: Date) -> String { d.formatted(date: .omitted, time: .shortened) }

    static func chips(_ v: Decimal) -> String { v.formatted(.number.precision(.fractionLength(0...2))) }
}

struct Page<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        ScrollView {
            VStack(spacing: 14) { content }
                .padding(.horizontal, 16).padding(.top, 8).padding(.bottom, 130)
        }
        .scrollIndicators(.hidden)
        .modifier(SoftBottomEdge())
        .background { FeltBackground() }
    }
}

struct ScreenHeader: View {
    var small: String? = nil
    var title: String
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.display(38)).tracking(-1.2).foregroundStyle(Theme.ink)
                .lineLimit(2).minimumScaleFactor(0.7)
            if let small { Text(small).font(.ui(17, .regular)).foregroundStyle(Theme.ink.opacity(0.85)) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 4).padding(.top, 12)
    }
}

struct Wordmark: View {
    var body: some View {
        HStack(spacing: 14) {
            Text("♠").foregroundStyle(Theme.silver.opacity(0.6))
            Text("LEDGER").font(.system(size: 20, weight: .bold, design: .serif)).tracking(9).foregroundStyle(Theme.ink.opacity(0.75))
            Text("♥").foregroundStyle(Theme.red)
        }
        .font(.system(size: 15))
            .frame(maxWidth: .infinity).padding(.vertical, 8).accessibilityHidden(true)
    }
}

struct Pill: View {
    var text: String
    var color: Color = Theme.ink
    var body: some View {
        Text(text).font(.ui(11, .bold)).tracking(1.6).textCase(.uppercase).foregroundStyle(color.opacity(0.9))
            .padding(.horizontal, 10).padding(.vertical, 4)
            .overlay(Capsule().strokeBorder(color.opacity(0.4), lineWidth: 1.2))
            .fixedSize()
    }
}

struct SectionHeader<Trailing: View>: View {
    var title: String
    @ViewBuilder var trailing: Trailing
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).overline(Theme.mute.opacity(0.85), size: 14)
            Spacer()
            trailing
        }
        .padding(.horizontal, 4).padding(.top, 10)
    }
}
extension SectionHeader where Trailing == EmptyView {
    init(_ title: String) { self.title = title; self.trailing = EmptyView() }
}

struct SoftBottomEdge: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26.0, *) { content.scrollEdgeEffectStyle(.soft, for: .bottom) } else { content }
    }
}

/// Emoji token in a graphite disc: the player's avatar everywhere.
struct Avatar: View {
    var emoji: String
    var size: CGFloat = 44
    var dimmed = false
    var body: some View {
        Text(emoji).font(.system(size: size * 0.5))
            .frame(width: size, height: size)
            .background(Circle().fill(RadialGradient(colors: [Theme.raise, Theme.hero], center: UnitPoint(x: 0.35, y: 0.3), startRadius: 1, endRadius: size)))
            .overlay(Circle().strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
            .overlay(Circle().inset(by: 3).strokeBorder(Theme.red.opacity(0.35), style: StrokeStyle(lineWidth: 1, dash: [3, 3])))
            .opacity(dimmed ? 0.45 : 1)
            .accessibilityHidden(true)
    }
}

/// Overline label above a big rounded number.
struct Stat: View {
    var label: String
    var value: String
    var color: Color = Theme.ink
    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).overline(Theme.faint, size: 11)
            Text(value).font(.display(22)).foregroundStyle(color).lineLimit(1).minimumScaleFactor(0.6)
                .contentTransition(.numericText())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// A styled numeric field on the raised control colour.
struct AmountField: View {
    var title: String
    @Binding var text: String
    var prefix: String? = nil
    var suffix: String? = nil
    var body: some View {
        HStack(spacing: 8) {
            if let prefix { Text(prefix).font(.ui(17, .semibold)).foregroundStyle(Theme.faint) }
            TextField(title, text: $text)
                .keyboardType(.decimalPad)
                .font(.display(20))
                .foregroundStyle(Theme.ink)
            if let suffix { Text(suffix).font(.ui(14, .semibold)).foregroundStyle(Theme.faint) }
        }
        .field()
    }
}

/// Sheet chrome in the Forge style: dark sheet colour, big title, close button.
struct SheetScaffold<Content: View>: View {
    var title: String
    var subtitle: String? = nil
    @ViewBuilder var content: Content
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(title).font(.display(28)).foregroundStyle(Theme.ink)
                        if let subtitle { Text(subtitle).font(.ui(15, .regular)).foregroundStyle(Theme.mute) }
                    }
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.system(size: 14, weight: .bold)).foregroundStyle(Theme.mute)
                            .frame(width: 34, height: 34).background(Theme.raise, in: Circle())
                    }
                    .accessibilityLabel("Close")
                }
                content
            }
            .padding(20).padding(.bottom, 30)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .background(Theme.sheet.ignoresSafeArea())
        .presentationBackground(Theme.sheet)
        .presentationDragIndicator(.visible)
    }
}

/// Bottom toast with an Undo action — the safety net for one-tap buy-ins.
struct UndoToast: View {
    var message: String
    var undo: () -> Void
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "checkmark.circle.fill").foregroundStyle(Theme.profit)
            Text(message).font(.ui(15, .semibold)).foregroundStyle(Theme.ink).lineLimit(1)
            Spacer(minLength: 8)
            Button("Undo", action: undo).buttonStyle(LinkButton())
        }
        .padding(.horizontal, 18).padding(.vertical, 6)
        .background(Theme.raise, in: Capsule())
        .overlay(Capsule().strokeBorder(Color.white.opacity(0.14), lineWidth: 1))
        .contentShape(Capsule())
        .shadow(color: .black.opacity(0.4), radius: 16, y: 8)
        .padding(.horizontal, 16)
    }
}

/// The table balance banner: green when the money adds up, amber when it doesn't.
struct BalanceBanner: View {
    var delta: Decimal
    var missing: Bool
    var body: some View {
        let ok = Money.toMinor(delta) == 0
        let color = missing ? Theme.faint : ok ? Theme.profit : Theme.unbalanced
        HStack(spacing: 14) {
            Image(systemName: missing ? "hourglass" : ok ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                .font(.system(size: 24, weight: .semibold)).foregroundStyle(color)
            VStack(alignment: .leading, spacing: 2) {
                Text(missing ? "Waiting for counts" : ok ? "Table balances" : delta < 0 ? "Chips missing" : "Extra chips on the table")
                    .overline(color, size: 13)
                Text(missing ? "Enter every stack still on the table."
                     : ok ? "Everything bought in is accounted for."
                     : delta < 0 ? "\(Fmt.money(-delta)) less was counted than was bought in."
                     : "\(Fmt.money(delta)) more was counted than was bought in.")
                    .font(.ui(15, .regular)).foregroundStyle(Theme.mute)
            }
            Spacer()
            if !missing && !ok {
                Text(Fmt.money(delta, signed: true)).font(.display(22)).foregroundStyle(color)
            }
        }
        .panel(18)
        .overlay(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous).strokeBorder(color.opacity(ok || missing ? 0 : 0.55), lineWidth: 1.5))
        .animation(.snappy, value: ok)
    }
}

/// "Delete this ₹500 buy-in?" confirmation for ledger rows. No silent long-press deletes.
struct ConfirmDelete: ViewModifier {
    @Binding var item: LedgerTransaction?
    var name: (LedgerTransaction) -> String
    var perform: (LedgerTransaction) -> Void
    func body(content: Content) -> some View {
        content.confirmationDialog(item.map { "Delete \(name($0))'s \(Fmt.money($0.amount)) \($0.kind.label.lowercased())?" } ?? "",
                                   isPresented: .init(get: { item != nil }, set: { if !$0 { item = nil } }), titleVisibility: .visible) {
            Button("Delete", role: .destructive) { if let t = item { perform(t); haptic(.rigid) }; item = nil }
        } message: { Text("Totals and settle-up update straight away.") }
    }
}
