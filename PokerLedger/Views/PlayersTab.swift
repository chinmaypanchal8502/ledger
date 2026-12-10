import SwiftUI
import SwiftData

struct PlayersTab: View {
    @Environment(Router.self) private var router
    @Environment(\.modelContext) private var context
    @Query(sort: \Player.name) private var players: [Player]
    @State private var newName = ""
    @State private var showArchived = false
    private let withAdjustments = true

    var body: some View {
        @Bindable var router = router
        let active = players.filter { !$0.isArchived }
        let ranked = active.map { ($0, $0.career(includeAdjustments: withAdjustments)) }.sorted { $0.1.net > $1.1.net }
        NavigationStack(path: $router.players) {
            Page {
                Wordmark()
                ScreenHeader(small: "\(active.count) on the roster", title: "Players")

                HStack(spacing: 10) {
                    TextField("Add a player", text: $newName).font(.ui(16, .medium)).foregroundStyle(Theme.ink).onSubmit(add)
                    Button(action: add) {
                        Image(systemName: "plus").font(.system(size: 15, weight: .bold)).foregroundStyle(.white)
                            .frame(width: 34, height: 34).background(Theme.accent, in: Circle())
                    }
                    .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
                    .accessibilityLabel("Add player")
                }
                .field()

                if ranked.contains(where: { $0.1.games > 0 }) {
                    SectionHeader("Leaderboard")
                } else if !active.isEmpty {
                    SectionHeader("Roster")
                }
                ForEach(Array(ranked.enumerated()), id: \.element.0.id) { i, pair in
                    NavigationLink(value: pair.0) { LeaderRow(rank: i + 1, player: pair.0, career: pair.1) }.buttonStyle(.plain)
                }

                let archived = players.filter(\.isArchived)
                if !archived.isEmpty {
                    SectionHeader(title: "Archived · \(archived.count)") {
                        Button(showArchived ? "Hide" : "Show") { withAnimation(.snappy) { showArchived.toggle() } }.buttonStyle(LinkButton())
                    }
                    if showArchived {
                        ForEach(archived) { p in
                            NavigationLink(value: p) {
                                HStack(spacing: 12) {
                                    Avatar(emoji: p.emoji, size: 38, dimmed: true)
                                    Text(p.name).font(.ui(16, .semibold)).foregroundStyle(Theme.faint)
                                    Spacer()
                                    if p.mergedIntoPlayerId != nil { Pill(text: "Merged", color: Theme.faint) }
                                }
                                .panel(14)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: Player.self) { PlayerDetail(player: $0) }
        }
    }

    private func add() {
        let n = newName.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty else { return }
        context.insert(Player(name: n))
        context.saveQuietly()
        newName = ""
        haptic()
    }
}

struct LeaderRow: View {
    var rank: Int
    var player: Player
    var career: Player.Career
    var body: some View {
        HStack(spacing: 12) {
            Text("\(rank)").font(.display(15)).foregroundStyle(rank <= 3 && career.games > 0 ? Theme.redLight : Theme.faint).frame(width: 22)
            Avatar(emoji: player.emoji, size: 42)
            VStack(alignment: .leading, spacing: 2) {
                Text(player.displayName).font(.ui(17, .bold)).foregroundStyle(Theme.ink)
                Text(career.games == 0 ? "No games yet" : "\(career.games) games · \(Int(career.itm ?? 0))% in the money")
                    .font(.ui(13, .regular)).foregroundStyle(Theme.faint)
            }
            Spacer()
            if career.games > 0 {
                Text(Fmt.money(career.net, signed: true)).font(.display(19)).foregroundStyle(Theme.tone(career.net))
            }
            Image(systemName: "chevron.right").font(.system(size: 13, weight: .semibold)).foregroundStyle(Theme.faint)
        }
        .panel(14)
    }
}

struct PlayerDetail: View {
    @Bindable var player: Player
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \Player.name) private var all: [Player]
    @State private var merging = false
    @State private var mergeSource: Player?
    @State private var confirmDelete = false

    var body: some View {
        let c = player.career()
        let raw = player.career(includeAdjustments: false)
        Page {
            HStack(spacing: 16) {
                Menu {
                    ForEach(Player.emojis, id: \.self) { e in Button(e) { player.emoji = e; context.saveQuietly() } }
                } label: { Avatar(emoji: player.emoji, size: 72) }
                VStack(alignment: .leading, spacing: 4) {
                    Text(player.displayName).font(.display(32)).foregroundStyle(Theme.ink).lineLimit(1).minimumScaleFactor(0.6)
                    if player.isArchived { Pill(text: player.mergedIntoPlayerId != nil ? "Merged" : "Archived", color: Theme.faint) }
                }
                Spacer()
            }
            .padding(.top, 8)

            HStack(spacing: 18) {
                PokerChip(value: c.games == 0 ? "–" : "\(Int(c.itm ?? 0))%", color: c.net > 0 ? Theme.chipGreen : c.net < 0 ? Theme.chipRed : Theme.chipBlack, size: 88, progress: (c.itm ?? 0) / 100)
                VStack(alignment: .leading, spacing: 12) {
                    Stat(label: "Lifetime", value: c.games == 0 ? "–" : Fmt.money(c.net, signed: true), color: Theme.tone(c.net))
                    HStack {
                        Stat(label: "ROI", value: c.roi.map { "\(Int($0.rounded()))%" } ?? "–")
                        Stat(label: "Games", value: "\(c.games)")
                    }
                }
            }
            .heroCard()

            if c.games > 0 {
                HStack(spacing: 12) {
                    Stat(label: "Best night", value: Fmt.money(c.best, signed: true), color: Theme.profit)
                    Stat(label: "Worst beat", value: Fmt.money(c.worst, signed: true), color: Theme.loss)
                    Stat(label: "Buy-ins/game", value: String(format: "%.1f", Double(c.buyIns) / Double(c.games)))
                }
                .panel(18)
                if raw.net != c.net {
                    Text("Without force close adjustments: \(Fmt.money(raw.net, signed: true))").font(.ui(13, .regular)).foregroundStyle(Theme.faint)
                }
            }

            SectionHeader("Profile")
            VStack(spacing: 10) {
                labeled("Name") { TextField("Name", text: $player.name) }
                labeled("Nickname") { TextField("Optional", text: Binding(get: { player.nickname ?? "" }, set: { player.nickname = $0.isEmpty ? nil : $0 })) }
                labeled("UPI / payment") {
                    TextField("name@upi", text: Binding(get: { player.paymentHandle ?? "" }, set: { player.paymentHandle = $0.isEmpty ? nil : $0 }))
                        .textInputAutocapitalization(.never).autocorrectionDisabled()
                }
            }
            .onDisappear { context.saveQuietly() }

            SectionHeader("Manage")
            VStack(spacing: 10) {
                Button { merging = true } label: { Label("Merge a duplicate into \(player.displayName)", systemImage: "arrow.triangle.merge") }
                    .buttonStyle(QuietButton()).frame(maxWidth: .infinity)
                Button {
                    player.isArchived.toggle(); context.saveQuietly(); haptic()
                } label: { Label(player.isArchived ? "Restore to roster" : "Archive", systemImage: player.isArchived ? "tray.and.arrow.up" : "archivebox") }
                    .buttonStyle(QuietButton()).frame(maxWidth: .infinity)
                if (player.participations ?? []).isEmpty {
                    Button(role: .destructive) { confirmDelete = true } label: { Label("Delete player", systemImage: "trash") }
                        .buttonStyle(QuietButton()).frame(maxWidth: .infinity)
                } else {
                    Text("Played in \(player.participations?.count ?? 0) game\(player.participations?.count == 1 ? "" : "s"), so archive instead of deleting. Their history stays intact.")
                        .font(.ui(13, .regular)).foregroundStyle(Theme.faint).multilineTextAlignment(.center)
                }
            }
        }
        .sheet(isPresented: $merging) {
            MergeSheet(target: player, candidates: all.filter { $0.id != player.id && $0.mergedIntoPlayerId == nil })
        }
        .confirmationDialog("Delete \(player.name)?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) { context.delete(player); context.saveQuietly(); dismiss() }
        }
    }

    private func labeled<F: View>(_ title: String, @ViewBuilder _ field: () -> F) -> some View {
        HStack {
            Text(title).font(.ui(14, .semibold)).foregroundStyle(Theme.faint).frame(width: 110, alignment: .leading)
            field().font(.ui(16, .medium)).foregroundStyle(Theme.ink)
        }
        .field()
    }
}

struct MergeSheet: View {
    var target: Player
    var candidates: [Player]
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var source: Player?

    var body: some View {
        SheetScaffold(title: "Merge players", subtitle: "Pick the duplicate. Every game it played moves to \(target.displayName), then the duplicate is archived. Nothing is deleted.") {
            ForEach(candidates) { p in
                let on = source?.id == p.id
                Button { source = p } label: {
                    HStack(spacing: 12) {
                        Avatar(emoji: p.emoji, size: 40)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(p.name).font(.ui(16, .bold)).foregroundStyle(Theme.ink)
                            Text("\(p.participations?.count ?? 0) games · \(Fmt.money(p.career().net, signed: true))").font(.ui(13, .regular)).foregroundStyle(Theme.faint)
                        }
                        Spacer()
                        Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.system(size: 22)).foregroundStyle(on ? Theme.accent : Theme.faint)
                    }
                    .panel(14)
                }
                .buttonStyle(.plain)
            }
            if let s = source {
                let a = target.career(), b = s.career()
                VStack(alignment: .leading, spacing: 6) {
                    Text("After merging").overline(size: 12)
                    Text("\(target.displayName): \(a.games + b.games) games · \(Fmt.money(a.net + b.net, signed: true)) lifetime")
                        .font(.ui(16, .semibold)).foregroundStyle(Theme.ink)
                }
                .panel(16)
                Button { target.absorb(s, in: context); haptic(.heavy); dismiss() } label: { Text("Merge \(s.name) into \(target.displayName)") }
                    .modifier(ProminentAction())
            }
        }
    }
}
