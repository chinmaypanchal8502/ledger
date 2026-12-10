import SwiftUI
import SwiftData

/// Comma-separated id set in AppStorage — per-device preferences, not game data.
private func ids(_ s: String) -> Set<String> { Set(s.split(separator: ",").map(String.init)) }
private func joined(_ s: Set<String>) -> String { s.sorted().joined(separator: ",") }

enum VariantFilter: Hashable { case all, ours, favourites, family(Variant.Family) }

struct VariantsTab: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \HouseGame.createdAt) private var house: [HouseGame]
    @AppStorage("variantsPlayed") private var played = VariantCatalog.yours.sorted().joined(separator: ",")
    @AppStorage("variantsFav") private var favs = ""
    @AppStorage("houseSeeded") private var houseSeeded = false
    @State private var filter: VariantFilter = .all
    @State private var search = ""
    @State private var open: Variant?
    @State private var openHouse: HouseGame?

    var body: some View {
        let shown = VariantCatalog.all.filter { v in
            let q = search.trimmingCharacters(in: .whitespaces).lowercased()
            if !q.isEmpty && !(v.name.lowercased().contains(q) || v.oneLiner.lowercased().contains(q) || v.tags.joined().lowercased().contains(q)) { return false }
            switch filter {
            case .all: return true
            case .ours: return ids(played).contains(v.id)
            case .favourites: return ids(favs).contains(v.id)
            case .family(let f): return v.family == f
            }
        }
        NavigationStack {
            Page {
                Wordmark()
                ScreenHeader(small: "Something new for poker night", title: "Variants")

                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass").foregroundStyle(Theme.faint)
                    TextField("Search games, e.g. wild, hi-lo", text: $search).font(.ui(16, .medium)).foregroundStyle(Theme.ink)
                }
                .field()

                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        chip("All", .all)
                        chip("♥ We play", .ours)
                        chip("★ Favourites", .favourites)
                        ForEach(Variant.Family.allCases, id: \.self) { f in chip("\(f.suit) \(f.rawValue)", .family(f)) }
                    }
                    .padding(.horizontal, 2)
                }
                .scrollIndicators(.hidden)

                if filter == .all || filter == .ours {
                    SectionHeader(title: "House games") {
                        Button("Add") { let g = HouseGame(name: "New game"); context.insert(g); context.saveQuietly(); openHouse = g }.buttonStyle(LinkButton())
                    }
                    ForEach(house) { g in
                        Button { openHouse = g } label: { HouseRow(game: g) }.buttonStyle(.plain)
                    }
                }

                if !shown.isEmpty { SectionHeader("\(shown.count) game\(shown.count == 1 ? "" : "s")") }
                if shown.isEmpty {
                    Text(filter == .favourites ? "Tap ★ on any game to save it here." : "No games match.").font(.ui(15, .regular)).foregroundStyle(Theme.faint).panel()
                }
                ForEach(shown) { v in
                    Button { open = v } label: { VariantRow(v: v, ours: ids(played).contains(v.id), fav: ids(favs).contains(v.id)) }
                        .buttonStyle(.plain)
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Sources").overline(size: 11)
                    ForEach(VariantCatalog.sources, id: \.1) { title, url in
                        if let u = URL(string: url) { Link(title, destination: u).font(.ui(13, .medium)).foregroundStyle(Theme.redLight) }
                    }
                    Text("Every table plays these a little differently. Agree the house rules before the first deal.")
                        .font(.ui(12, .regular)).foregroundStyle(Theme.faint)
                }
                .panel(16)
            }
            .toolbar(.hidden, for: .navigationBar)
        }
        .sheet(item: $open) { v in
            VariantDetail(v: v,
                          ours: Binding(get: { ids(played).contains(v.id) }, set: { on in var s = ids(played); if on { s.insert(v.id) } else { s.remove(v.id) }; played = joined(s) }),
                          fav: Binding(get: { ids(favs).contains(v.id) }, set: { on in var s = ids(favs); if on { s.insert(v.id) } else { s.remove(v.id) }; favs = joined(s) }))
        }
        .sheet(item: $openHouse) { g in HouseGameSheet(game: g) }
        .onChange(of: house.count) { _, _ in dedupeHouse() }
        .task {
            // Your group's own games: no public rules exist, so they start blank for you to fill in.
            guard !houseSeeded else { return }
            houseSeeded = true
            if house.isEmpty {
                for n in ["Excess", "Auction", "Cuts"] { context.insert(HouseGame(name: n)) }
                context.saveQuietly()
            }
        }
    }

    /// Two phones can each seed "Excess", "Auction", "Cuts" before iCloud syncs; keep the one with rules (or the oldest).
    private func dedupeHouse() {
        var seen: [String: HouseGame] = [:]
        for g in house {
            let key = g.name.lowercased().trimmingCharacters(in: .whitespaces)
            guard let first = seen[key] else { seen[key] = g; continue }
            if g.rules.isEmpty { context.delete(g) }
            else if first.rules.isEmpty { context.delete(first); seen[key] = g }
        }
        context.saveQuietly()
    }

    private func chip(_ label: String, _ f: VariantFilter) -> some View {
        let on = filter == f
        return Button { haptic(.soft); withAnimation(.snappy) { filter = f } } label: {
            Text(label).font(.ui(14, .semibold)).foregroundStyle(on ? .white : Theme.mute)
                .padding(.horizontal, 14).padding(.vertical, 8)
                .background(on ? AnyShapeStyle(LinearGradient(colors: [Theme.red, Theme.redDeep], startPoint: .top, endPoint: .bottom)) : AnyShapeStyle(Theme.raise), in: Capsule())
                .overlay(Capsule().strokeBorder(on ? Color.white.opacity(0.2) : Theme.border, lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}

struct ActionMeter: View {
    var level: Int
    var body: some View {
        HStack(spacing: 3) {
            ForEach(1...5, id: \.self) { i in
                Circle().fill(i <= level ? Theme.red : Color.white.opacity(0.12)).frame(width: 7, height: 7)
            }
        }
        .accessibilityLabel("Action \(level) of 5")
    }
}

struct VariantRow: View {
    var v: Variant
    var ours: Bool
    var fav: Bool
    var body: some View {
        HStack(spacing: 14) {
            Text(v.family.suit)
                .font(.system(size: 22))
                .foregroundStyle(v.family == .omaha || v.family == .draw ? Theme.red : Theme.ink)
                .frame(width: 46, height: 46)
                .background(Theme.raise, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.border, lineWidth: 1))
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(v.name).font(.display(18)).foregroundStyle(Theme.ink).lineLimit(1)
                    if fav { Image(systemName: "star.fill").font(.system(size: 11)).foregroundStyle(Theme.amber) }
                }
                Text(v.oneLiner).font(.ui(13, .regular)).foregroundStyle(Theme.mute).lineLimit(2)
                HStack(spacing: 8) {
                    ActionMeter(level: v.action)
                    Text(v.players + " players").font(.ui(11, .semibold)).foregroundStyle(Theme.faint)
                    if ours { Pill(text: "We play", color: Theme.redLight) }
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.faint)
        }
        .panel(14)
    }
}

struct VariantDetail: View {
    var v: Variant
    @Binding var ours: Bool
    @Binding var fav: Bool

    var body: some View {
        SheetScaffold(title: v.name, subtitle: v.oneLiner) {
            HStack(spacing: 8) {
                Pill(text: "\(v.family.suit) \(v.family.rawValue)", color: Theme.silver)
                ForEach(v.tags, id: \.self) { Pill(text: $0, color: Theme.redLight) }
            }
            HStack(spacing: 12) {
                Stat(label: "Players", value: v.players)
                Stat(label: "Cards", value: v.cards)
                VStack(alignment: .leading, spacing: 8) {
                    Text("Action").overline(Theme.faint, size: 11)
                    ActionMeter(level: v.action)
                }
            }
            .panel(16)

            HStack(spacing: 10) {
                Button { ours.toggle(); haptic() } label: { Label(ours ? "We play this" : "Add to our games", systemImage: ours ? "checkmark.circle.fill" : "plus.circle") }
                    .buttonStyle(QuietButton())
                Button { fav.toggle(); haptic() } label: { Label(fav ? "Favourite" : "Favourite", systemImage: fav ? "star.fill" : "star") }
                    .buttonStyle(QuietButton())
                    .foregroundStyle(fav ? Theme.amber : Theme.ink)
            }

            SectionHeader("How to play")
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(v.steps.enumerated()), id: \.offset) { i, step in
                    HStack(alignment: .top, spacing: 12) {
                        Text("\(i + 1)").font(.display(15)).foregroundStyle(.white)
                            .frame(width: 26, height: 26).background(Theme.red, in: Circle())
                        Text(step).font(.ui(15, .regular)).foregroundStyle(Theme.ink).fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .panel(16)

            SectionHeader("How to win")
            Text(v.winning).font(.ui(15, .regular)).foregroundStyle(Theme.ink).panel(16)

            SectionHeader("Why it works at home")
            Text(v.whyHome).font(.ui(15, .regular)).foregroundStyle(Theme.mute).panel(16)

            if let agree = v.agreeFirst {
                HStack(alignment: .top, spacing: 12) {
                    Image(systemName: "exclamationmark.bubble.fill").foregroundStyle(Theme.amber)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Agree before you deal").overline(Theme.amber, size: 11)
                        Text(agree).font(.ui(14, .regular)).foregroundStyle(Theme.mute)
                    }
                }
                .panel(16)
            }
        }
    }
}

struct HouseRow: View {
    var game: HouseGame
    var body: some View {
        HStack(spacing: 14) {
            Text("🏠").font(.system(size: 22)).frame(width: 46, height: 46)
                .background(Theme.red.opacity(0.18), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Theme.red.opacity(0.5), lineWidth: 1))
            VStack(alignment: .leading, spacing: 4) {
                Text(game.name).font(.display(18)).foregroundStyle(Theme.ink)
                Text(game.rules.isEmpty ? "Tap to write down your table's rules" : game.rules)
                    .font(.ui(13, .regular)).foregroundStyle(game.rules.isEmpty ? Theme.faint : Theme.mute).lineLimit(2)
            }
            Spacer(minLength: 0)
            Pill(text: "Our rules", color: Theme.redLight)
        }
        .panel(14)
    }
}

struct HouseGameSheet: View {
    @Bindable var game: HouseGame
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var confirmDelete = false

    var body: some View {
        SheetScaffold(title: game.name.isEmpty ? "House game" : game.name, subtitle: "Your table's own game. Write the rules once so new players can read them.") {
            Text("Name").overline(size: 11)
            TextField("Game name", text: $game.name).font(.ui(18, .semibold)).foregroundStyle(Theme.ink).field()
            Text("Rules").overline(size: 11).padding(.top, 4)
            TextField("How many cards, how betting works, how you win…", text: $game.rules, axis: .vertical)
                .lineLimit(8...30)
                .font(.ui(16, .regular)).foregroundStyle(Theme.ink).field()
            Button(role: .destructive) { confirmDelete = true } label: { Label("Delete game", systemImage: "trash") }
                .buttonStyle(QuietButton()).frame(maxWidth: .infinity).padding(.top, 8)
        }
        .onDisappear { context.saveQuietly() }
        .confirmationDialog("Delete \(game.name)?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) { context.delete(game); context.saveQuietly(); dismiss() }
        }
    }
}
