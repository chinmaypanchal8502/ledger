import SwiftUI
import SwiftData

struct NewGameSheet: View {
    var onCreate: (GameSession) -> Void
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(filter: #Predicate<Player> { $0.isArchived == false }, sort: \Player.name) private var roster: [Player]

    @AppStorage("lastBuyIn") private var lastBuyIn = "500"
    @State private var title = NewGameSheet.defaultTitle()
    @State private var buyIn = ""
    @State private var useChips = false
    @State private var chipUnits = "10000"
    @State private var chipValue = "500"
    @State private var selected: [UUID] = []
    @State private var guestName = ""
    @State private var everyoneBuysIn = true
    @State private var tonight: [String] = []
    @State private var showOptions = false
    @State private var chips: [ChipDenom] = ChipSet.saved
    @State private var editingChips = false
    @AppStorage("variantsPlayed") private var playedIds = VariantCatalog.yours.sorted().joined(separator: ",")
    @Query(sort: \HouseGame.createdAt) private var house: [HouseGame]

    var body: some View {
        SheetScaffold(title: "New game", subtitle: "Pick who's playing and the standard buy-in.") {
            VStack(alignment: .leading, spacing: 10) {
                Text("Name").overline(size: 12)
                TextField("Friday night", text: $title).font(.ui(18, .semibold)).foregroundStyle(Theme.ink).field()
                Text("Base buy-in").overline(size: 12).padding(.top, 6)
                AmountField(title: "500", text: $buyIn, prefix: currencySymbol)
            }


            SectionHeader(title: "Players · \(selected.count)") {
                if !roster.isEmpty {
                    Button(selected.count == roster.count ? "None" : "All") {
                        withAnimation(.snappy) { selected = selected.count == roster.count ? [] : roster.map(\.id) }
                    }
                    .buttonStyle(LinkButton())
                }
            }
            HStack(spacing: 10) {
                TextField("Add a player or guest", text: $guestName)
                    .font(.ui(16, .medium)).foregroundStyle(Theme.ink)
                    .submitLabel(.done).onSubmit(addGuest)
                Button(action: addGuest) {
                    Image(systemName: "plus").font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
                        .frame(width: 34, height: 34).background(Theme.accent, in: Circle())
                }
                .disabled(guestName.trimmingCharacters(in: .whitespaces).isEmpty)
                .accessibilityLabel("Add player")
            }
            .field()

            LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 10)], spacing: 10) {
                ForEach(roster) { p in
                    let on = selected.contains(p.id)
                    Button {
                        haptic(.soft)
                        withAnimation(.snappy) { if on { selected.removeAll { $0 == p.id } } else { selected.append(p.id) } }
                    } label: {
                        VStack(spacing: 6) {
                            Avatar(emoji: p.emoji, size: 44, dimmed: !on)
                            Text(p.displayName).font(.ui(13, on ? .bold : .medium)).foregroundStyle(on ? Theme.ink : Theme.faint).lineLimit(1)
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 12)
                        .background(on ? Theme.accent.opacity(0.18) : Theme.raise.opacity(0.6), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(on ? Theme.accent.opacity(0.7) : .clear, lineWidth: 1.5))
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }

            SectionHeader(title: "Chips") {
                Button("Edit") { editingChips = true }.buttonStyle(LinkButton())
            }
            Button { editingChips = true } label: {
                VStack(alignment: .leading, spacing: 10) {
                    ChipStrip(set: chips, size: 44)
                    if let line = startingLine { Text(line).font(.ui(13, .regular)).foregroundStyle(Theme.mute) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .panel(14)
            }
            .buttonStyle(.plain)
            .accessibilityHint("Edit chip colours and values")

            SectionHeader("What are we playing?")
            let options = playedIds.split(separator: ",").compactMap { VariantCatalog.find(String($0))?.name } + house.map(\.name)
            FlowChips(options: options, selected: $tonight)

            DisclosureGroup(isExpanded: $showOptions) {
                VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 12) {
                Toggle(isOn: $useChips.animation(.snappy)) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Chip ratio").font(.ui(16, .semibold)).foregroundStyle(Theme.ink)
                        Text("Count chips at the end; the app converts to money.").font(.ui(13, .regular)).foregroundStyle(Theme.faint)
                    }
                }
                .tint(Theme.accent)
                if useChips {
                    HStack(spacing: 8) {
                        AmountField(title: "10000", text: $chipUnits, suffix: "chips")
                        Text("=").font(.ui(18, .bold)).foregroundStyle(Theme.faint)
                        AmountField(title: "500", text: $chipValue, prefix: currencySymbol)
                    }
                    if let r = ratio, let base = Money.parse(buyIn) {
                        Text("A \(Fmt.money(base)) buy-in is \(Fmt.chips(base * r.chips / max(r.value, 0.0001))) chips.")
                            .font(.ui(13, .regular)).foregroundStyle(Theme.mute)
                    }
                }
            }
            .panel(18)
                    Toggle("Log everyone's first buy-in now", isOn: $everyoneBuysIn).font(.ui(15, .medium)).foregroundStyle(Theme.ink).tint(Theme.accent).panel(16)
                }
                .padding(.top, 10)
            } label: {
                Text(useChips ? "Options · chip ratio on" : "Options").overline(size: 12)
            }
            .tint(Theme.mute)
        }
        .safeAreaInset(edge: .bottom) {
            Button(action: start) { Label(selected.isEmpty ? "Pick who's playing" : "Start game · \(selected.count) players", systemImage: "play.fill") }
                .modifier(ProminentAction())
                .disabled(!canStart)
                .opacity(canStart ? 1 : 0.5)
                .padding(.horizontal, 20).padding(.bottom, 8)
                .background(LinearGradient(colors: [Theme.sheet.opacity(0), Theme.sheet], startPoint: .top, endPoint: .center).ignoresSafeArea())
        }
        .onAppear { if buyIn.isEmpty { buyIn = lastBuyIn } }
        .sheet(isPresented: $editingChips) { ChipSetEditor(set: $chips, unitLabel: useChips ? "in chips" : "in \(Fmt.symbol)") }
    }

    private var currencySymbol: String { Fmt.symbol }

    /// "Starting stack: 5 red · 5 green · 4 blue · …" for one base buy-in.
    private var startingLine: String? {
        guard let base = Money.parse(buyIn), base > 0 else { return nil }
        let r = ratio ?? ChipRatio()
        let stackChips = base * r.chips / max(r.value, 0.0001)
        let s = ChipSet.startingStack(chips, chips: stackChips)
        guard !s.isEmpty else { return "A \(Fmt.money(base)) buy-in can't be made exactly from these chips." }
        let parts = chips.compactMap { d in s[d.color].map { "\($0) \(d.color.name.lowercased())" } }
        return "Starting stack for \(Fmt.money(base)): " + parts.joined(separator: " · ")
    }
    private var ratio: ChipRatio? {
        guard useChips, let c = Money.parse(chipUnits), let v = Money.parse(chipValue), c > 0, v > 0 else { return nil }
        return ChipRatio(chips: c, value: v)
    }
    private var canStart: Bool {
        guard let b = Money.parse(buyIn), b > 0, !selected.isEmpty else { return false }
        return !useChips || ratio != nil
    }

    private static func defaultTitle() -> String {
        let f = DateFormatter(); f.dateFormat = "EEEE"
        return "\(f.string(from: Date())) night"
    }

    private func addGuest() {
        let name = guestName.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return }
        if let existing = roster.first(where: { $0.name.caseInsensitiveCompare(name) == .orderedSame }) {
            if !selected.contains(existing.id) { selected.append(existing.id) }
        } else {
            let p = Player(name: name)
            context.insert(p)
            context.saveQuietly()
            selected.append(p.id)
        }
        guestName = ""
        haptic()
    }

    private func start() {
        guard let base = Money.parse(buyIn) else { return }
        lastBuyIn = buyIn
        let game = GameSession(title: title.isEmpty ? "Home game" : title, baseBuyIn: base, ratio: ratio ?? ChipRatio())
        game.variantsPlayed = tonight
        game.chipSet = chips
        context.insert(game)
        let start = Date()
        for (i, id) in selected.enumerated() {
            guard let p = roster.first(where: { $0.id == id }) else { continue }
            let s = SessionParticipation(player: p)
            s.joinedAt = start.addingTimeInterval(Double(i) * 0.001)   // keeps seat order stable
            context.insert(s)
            s.session = game
            if everyoneBuysIn { game.record(.buyIn, for: p.id, amount: base, in: context) }
        }
        context.saveQuietly()
        haptic(.medium)
        dismiss()
        onCreate(game)
    }
}

/// Wrapping multi-select chips.
struct FlowChips: View {
    var options: [String]
    @Binding var selected: [String]
    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 104), spacing: 8)], alignment: .leading, spacing: 8) {
            ForEach(options, id: \.self) { o in
                let on = selected.contains(o)
                Button {
                    haptic(.soft)
                    if on { selected.removeAll { $0 == o } } else { selected.append(o) }
                } label: {
                    Text(o).font(.ui(13, .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                        .foregroundStyle(on ? .white : Theme.mute)
                        .frame(maxWidth: .infinity).padding(.vertical, 9).padding(.horizontal, 6)
                        .background(on ? Theme.red.opacity(0.85) : Theme.raise, in: Capsule())
                        .overlay(Capsule().strokeBorder(on ? Color.white.opacity(0.2) : Theme.border, lineWidth: 1))
                }
                .buttonStyle(.plain)
            }
        }
    }
}
