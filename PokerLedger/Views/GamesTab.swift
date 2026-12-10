import SwiftUI
import SwiftData

enum GameFilter: String, CaseIterable {
    case all = "All", unpaid = "Unpaid", forceClosed = "Force closed"
}

struct GamesTab: View {
    @Environment(Router.self) private var router
    @Environment(\.modelContext) private var context
    @Query(sort: \GameSession.date, order: .reverse) private var games: [GameSession]
    @State private var showingNew = false
    @State private var filter: GameFilter = .all
    @State private var pendingDelete: GameSession?

    var body: some View {
        @Bindable var router = router
        NavigationStack(path: $router.games) {
            Page {
                Wordmark()
                ScreenHeader(small: subtitle, title: "Games")
                if let live = games.first(where: { !$0.status.isClosed }) {
                    NavigationLink(value: live) { LiveHero(game: live) }.buttonStyle(.plain)
                }
                Button { showingNew = true } label: { Label("New game", systemImage: "plus") }
                    .modifier(ProminentAction())
                    .padding(.top, 4)

                if games.contains(where: { $0.status.isClosed }) {
                    SectionHeader(title: "History") {
                        Menu {
                            Picker("Filter", selection: $filter) { ForEach(GameFilter.allCases, id: \.self) { Text($0.rawValue) } }
                        } label: { Text(filter.rawValue).font(.ui(13, .bold)).tracking(1.6).textCase(.uppercase).foregroundStyle(Theme.accent) }
                    }
                    let shown = history
                    if shown.isEmpty {
                        Text("No games match this filter.").font(.ui(15, .regular)).foregroundStyle(Theme.faint).panel()
                    }
                    ForEach(shown) { g in
                        NavigationLink(value: g) { GameRow(game: g) }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button("Delete game", systemImage: "trash", role: .destructive) { pendingDelete = g }
                            }
                    }
                } else if games.isEmpty {
                    EmptyGames()
                }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: GameSession.self) { GameScreen(game: $0) }
            .sheet(isPresented: $showingNew) {
                NewGameSheet { game in router.games.append(game) }
            }
            .confirmationDialog("Delete this game?", isPresented: .init(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }), titleVisibility: .visible) {
                Button("Delete game and all its transactions", role: .destructive) {
                    if let g = pendingDelete { context.delete(g); context.saveQuietly() }
                    pendingDelete = nil
                }
            } message: { Text("Lifetime stats will be recalculated without it. This can't be undone.") }
        }
    }

    private var subtitle: String {
        let closed = games.filter { $0.status.isClosed }.count
        return closed == 0 ? "Your home game, on the books." : "\(closed) game\(closed == 1 ? "" : "s") on the books"
    }

    private var history: [GameSession] {
        games.filter { g in
            guard g.status.isClosed else { return false }
            switch filter {
            case .all: return true
            case .unpaid: return g.unpaidCount > 0
            case .forceClosed: return g.status == .forceClosed
            }
        }
    }
}

/// The big card for a game in progress — pot in a liquid ball, like Forge's score balls.
struct LiveHero: View {
    var game: GameSession
    var body: some View {
        let l = game.ledger
        HStack(spacing: 18) {
            PokerChip(value: "\(l.buyInEvents)", color: game.status == .settling ? Theme.chipGray : Theme.chipRed, size: 92)
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Circle().fill(game.status == .settling ? Theme.amber : Theme.red).frame(width: 8, height: 8)
                    Text(game.status == .settling ? "Counting stacks" : "Live now").overline(game.status == .settling ? Theme.amber : Theme.redLight, size: 12)
                }
                Text(game.title).font(.display(22)).foregroundStyle(Theme.ink).lineLimit(1)
                Text("\(Fmt.money(l.potOnTable)) on the table").font(.ui(16, .regular)).foregroundStyle(Theme.mute)
                TimelineView(.periodic(from: .now, by: 30)) { _ in
                    Text("\(l.buyInEvents) buy-ins · \(game.seats.filter { $0.cashedOutAt == nil }.count) seated · \(Fmt.duration(game.playDuration))").font(.ui(14, .regular)).foregroundStyle(Theme.faint)
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right").font(.system(size: 14, weight: .semibold)).foregroundStyle(Theme.faint)
        }
        .heroCard()
        .accessibilityElement(children: .combine)
    }
}

struct GameRow: View {
    var game: GameSession
    var body: some View {
        let l = game.ledger
        let top = l.playerTotals.max { $0.net < $1.net }
        let unpaid = game.unpaidCount
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(game.title).font(.display(19)).foregroundStyle(Theme.ink).lineLimit(1)
                Spacer()
                Text("\(game.date.formatted(.dateTime.day().month(.abbreviated))) · \(Fmt.duration(game.playDuration))").font(.ui(14, .medium)).foregroundStyle(Theme.faint)
            }
            Text("\(Fmt.money(l.totalIn)) in play · \(game.seats.count) players").font(.ui(14, .regular)).foregroundStyle(Theme.mute)
            if !game.variantsPlayed.isEmpty {
                Text(game.variantsPlayed.joined(separator: " · ")).font(.ui(12, .semibold)).foregroundStyle(Theme.redLight).lineLimit(1)
            }
            HStack(spacing: 8) {
                if game.status == .forceClosed { Pill(text: "Force closed", color: Theme.unbalanced) }
                if unpaid > 0 { Pill(text: "\(unpaid) unpaid", color: Theme.loss) } else { Pill(text: "Settled", color: Theme.profit) }
                Spacer()
            }
            if let top, top.net > 0 {
                HStack(spacing: 6) {
                    Image(systemName: "crown.fill").font(.system(size: 11)).foregroundStyle(Theme.silver)
                    Text(game.name(for: top.id)).font(.ui(14, .semibold)).foregroundStyle(Theme.ink)
                    Text(Fmt.money(top.net, signed: true)).font(.ui(14, .bold)).foregroundStyle(Theme.profit)
                }
            }
        }
        .panel(18)
        .contentShape(Rectangle())
    }
}

struct EmptyGames: View {
    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 10) {
                PokerChip(value: "♠", color: Theme.chipBlack, size: 54)
                PokerChip(value: "♥", color: Theme.chipRed, size: 54)
                PokerChip(value: "♣", color: Theme.chipGray, size: 54)
            }
            Text("No games yet").font(.ui(20, .bold)).foregroundStyle(Theme.ink)
            Text("Start a game, tap +1 for every buy-in, count the stacks at the end. The ledger does the rest.")
                .font(.ui(15, .regular)).foregroundStyle(Theme.mute).multilineTextAlignment(.center)
        }
        .padding(.vertical, 30)
        .panel()
    }
}

/// Picks the right screen for where the game is in its life.
struct GameScreen: View {
    @Bindable var game: GameSession
    var body: some View {
        Group {
            switch game.status {
            case .active: LiveTableView(game: game)
            case .settling: CashOutView(game: game)
            case .completed, .forceClosed: SettlementView(game: game)
            }
        }
        .animation(.snappy, value: game.statusRaw)
        .toolbarBackground(.hidden, for: .navigationBar)
        .navigationBarTitleDisplayMode(.inline)
    }
}
