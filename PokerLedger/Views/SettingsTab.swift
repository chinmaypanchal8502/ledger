import SwiftUI
import SwiftData
import CloudKit

struct SettingsTab: View {
    @Query(sort: \GameSession.date) private var games: [GameSession]
    @Query(sort: \Player.name) private var players: [Player]
    @AppStorage("currencyCode") private var currency = "INR"
    @State private var exportURL: URL?
    @State private var importing = false
    @State private var restoreResult: String?
    @State private var account: CKAccountStatus?
    @Environment(\.modelContext) private var context

    var body: some View {
        Page {
            Wordmark()
            ScreenHeader(small: "Currency and backups", title: "Settings")

            SectionHeader("Currency")
            Picker("Currency", selection: $currency) {
                ForEach(["INR", "USD", "EUR", "GBP", "AUD", "CAD", "SGD", "AED"], id: \.self) { Text($0) }
            }
            .pickerStyle(.segmented)
            .padding(4)

            SectionHeader("iCloud sync")
            HStack(alignment: .top, spacing: 14) {
                Image(systemName: syncIcon).font(.system(size: 24, weight: .semibold)).foregroundStyle(syncOn ? Theme.profit : Theme.amber)
                    .frame(width: 34)
                VStack(alignment: .leading, spacing: 4) {
                    Text(syncTitle).font(.ui(17, .bold)).foregroundStyle(Theme.ink)
                    Text(syncDetail).font(.ui(14, .regular)).foregroundStyle(Theme.mute).fixedSize(horizontal: false, vertical: true)
                }
            }
            .panel(18)
            .task { if SyncState.cloudEnabled { account = try? await CKContainer(identifier: PokerLedgerApp.cloudContainerID).accountStatus() } }

            SectionHeader("Backup")
            VStack(alignment: .leading, spacing: 12) {
                Text("Everything is saved on this phone the moment you tap. Export a full backup now and then so years of games can't be lost.")
                    .font(.ui(15, .regular)).foregroundStyle(Theme.mute)
                HStack(spacing: 12) {
                    Stat(label: "Games", value: "\(games.count)")
                    Stat(label: "Players", value: "\(players.count)")
                    Stat(label: "Transactions", value: "\(games.reduce(0) { $0 + ($1.transactions?.count ?? 0) })")
                }
                if let exportURL {
                    ShareLink(item: exportURL) { Label("Share backup file", systemImage: "square.and.arrow.up") }
                        .modifier(ProminentAction())
                } else {
                    Button { exportURL = Backup.write(games: games, players: players) } label: { Label("Export full backup (.json)", systemImage: "externaldrive") }
                        .modifier(ProminentAction())
                }
                Button { importing = true } label: { Label("Restore from a backup file", systemImage: "arrow.down.doc") }
                    .buttonStyle(QuietButton())
                Text("Restoring adds games and players that aren't on this phone yet. Nothing already here is changed or deleted.")
                    .font(.ui(13, .regular)).foregroundStyle(Theme.faint)
            }
            .panel(18)
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
                guard case .success(let url) = result else { return }
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                do {
                    let r = try Backup.restore(Data(contentsOf: url), into: context, existingGames: games, existingPlayers: players)
                    restoreResult = "Added \(r.games) game\(r.games == 1 ? "" : "s") and \(r.players) player\(r.players == 1 ? "" : "s"). \(r.skipped) already on this phone."
                } catch {
                    restoreResult = "That file isn't a Ledger backup, or it's damaged. Nothing was changed."
                }
            }
            .alert("Restore", isPresented: .init(get: { restoreResult != nil }, set: { if !$0 { restoreResult = nil } })) {
                Button("OK") { restoreResult = nil }
            } message: { Text(restoreResult ?? "") }

            SectionHeader("How the money works")
            VStack(alignment: .leading, spacing: 10) {
                rule("Totals are never stored", "Every number is recalculated from the transaction log, so fixing an old buy-in fixes everything downstream.")
                rule("No rounding drift", "Money is exact decimal math, and splits use the largest remainder method so the parts always add up.")
                rule("Players never disappear", "Players who've played are archived, not deleted, and duplicates can be merged later.")
            }
            .panel(18)
        }
    }

    private var syncOn: Bool { SyncState.cloudEnabled && account == .available }
    private var syncIcon: String { syncOn ? "checkmark.icloud.fill" : "exclamationmark.icloud.fill" }
    private var syncTitle: String {
        guard SyncState.cloudEnabled else { return "Saved on this phone only" }
        switch account {
        case .available: return "Syncing with iCloud"
        case nil: return "Checking iCloud…"
        default: return "Sign in to iCloud to sync"
        }
    }
    private var syncDetail: String {
        guard SyncState.cloudEnabled else { return "This copy was signed with a free Apple developer account, which Apple doesn't allow to use iCloud. Export a backup now and then, or rebuild with a paid account to switch sync on." }
        return account == .available
            ? "Games, players and house games save to your private iCloud and appear on your other devices signed in to the same Apple ID. A lost phone loses nothing."
            : "Turn on iCloud in the Settings app (your name → iCloud) and everything here will sync automatically."
    }

    private func rule(_ title: String, _ body: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title).font(.ui(15, .bold)).foregroundStyle(Theme.ink)
            Text(body).font(.ui(14, .regular)).foregroundStyle(Theme.mute)
        }
    }
}

/// Plain, human-readable JSON. Amounts are decimal strings so nothing is lost to floating point.
enum Backup {
    struct File: Codable {
        var exportedAt: Date
        var players: [P]
        var games: [G]
    }
    struct P: Codable { var id: UUID; var name: String; var nickname: String?; var emoji: String; var paymentHandle: String?; var isArchived: Bool; var mergedIntoPlayerId: UUID? }
    struct G: Codable {
        var id: UUID; var title: String; var date: Date; var endedAt: Date?; var status: String; var baseBuyIn: String
        var chipUnits: String; var chipValue: String; var forceClose: ForceCloseRecord?
        var variantsPlayed: [String]? = nil; var paidTransferIds: [String]? = nil; var closedAt: Date? = nil
        var chipSet: [ChipDenom]? = nil
        var seats: [S]; var transactions: [T]
    }
    struct S: Codable { var playerId: UUID?; var endingChips: String?; var joinedAt: Date; var cashedOutAt: Date?; var replacedPlayerId: UUID? }
    struct T: Codable { var id: UUID; var playerId: UUID; var kind: String; var amount: String; var timestamp: Date; var note: String?; var counterpartyId: UUID? }

    static func write(games: [GameSession], players: [Player]) -> URL? {
        let file = File(
            exportedAt: Date(),
            players: players.map { P(id: $0.id, name: $0.name, nickname: $0.nickname, emoji: $0.emoji, paymentHandle: $0.paymentHandle, isArchived: $0.isArchived, mergedIntoPlayerId: $0.mergedIntoPlayerId) },
            games: games.map { g in
                G(id: g.id, title: g.title, date: g.date, endedAt: g.endedAt, status: g.statusRaw, baseBuyIn: Money.string(g.baseBuyIn),
                  chipUnits: g.chipUnits, chipValue: g.chipValue, forceClose: g.forceClose,
                  variantsPlayed: g.variantsPlayed, paidTransferIds: g.paidTransferIds, closedAt: g.closedAt, chipSet: g.chipSet,
                  seats: g.seats.map { S(playerId: $0.player?.id, endingChips: $0.endingChips, joinedAt: $0.joinedAt, cashedOutAt: $0.cashedOutAt, replacedPlayerId: $0.replacedPlayerId) },
                  transactions: g.log.map { T(id: $0.id, playerId: $0.playerId, kind: $0.kindRaw, amount: Money.string($0.amount), timestamp: $0.timestamp, note: $0.note, counterpartyId: $0.counterpartyId) })
            })
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        enc.dateEncodingStrategy = .iso8601
        guard let data = try? enc.encode(file) else { return nil }
        let name = "ledger-backup-\(Date().formatted(.iso8601.year().month().day())).json"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        do { try data.write(to: url) } catch { return nil }
        return url
    }

    /// Adds games and players from a backup that aren't already here (matched by id). Never edits or deletes.
    @MainActor static func restore(_ data: Data, into context: ModelContext, existingGames: [GameSession], existingPlayers: [Player]) throws -> (games: Int, players: Int, skipped: Int) {
        let dec = JSONDecoder(); dec.dateDecodingStrategy = .iso8601
        let file = try dec.decode(File.self, from: data)
        var byId = Dictionary(existingPlayers.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        var addedPlayers = 0
        for p in file.players where byId[p.id] == nil {
            let n = Player(name: p.name, emoji: p.emoji)
            n.id = p.id; n.nickname = p.nickname; n.paymentHandle = p.paymentHandle
            n.isArchived = p.isArchived; n.mergedIntoPlayerId = p.mergedIntoPlayerId
            context.insert(n); byId[p.id] = n; addedPlayers += 1
        }
        let have = Set(existingGames.map(\.id))
        var added = 0, skipped = 0
        for g in file.games {
            if have.contains(g.id) { skipped += 1; continue }
            let ratio = ChipRatio(chips: Money.parse(g.chipUnits) ?? 1, value: Money.parse(g.chipValue) ?? 1)
            let n = GameSession(title: g.title, baseBuyIn: Money.parse(g.baseBuyIn) ?? 0, ratio: ratio)
            n.id = g.id; n.date = g.date; n.endedAt = g.endedAt; n.statusRaw = g.status
            n.chipUnits = g.chipUnits; n.chipValue = g.chipValue; n.forceClose = g.forceClose
            n.variantsPlayed = g.variantsPlayed ?? []; n.paidTransferIds = g.paidTransferIds ?? []; n.closedAt = g.closedAt; n.chipSet = g.chipSet
            context.insert(n)
            for s in g.seats {
                guard let pid = s.playerId, let p = byId[pid] else { continue }
                let seat = SessionParticipation(player: p)
                seat.endingChips = s.endingChips; seat.joinedAt = s.joinedAt; seat.cashedOutAt = s.cashedOutAt; seat.replacedPlayerId = s.replacedPlayerId
                context.insert(seat); seat.session = n
            }
            for t in g.transactions {
                let kind = EntryKind(rawValue: t.kind) ?? .buyIn
                let x = LedgerTransaction(playerId: t.playerId, kind: kind, amount: Money.parse(t.amount) ?? 0, note: t.note, counterpartyId: t.counterpartyId)
                x.id = t.id; x.timestamp = t.timestamp
                context.insert(x); x.session = n
            }
            added += 1
        }
        try context.save()
        return (added, addedPlayers, skipped)
    }
}

#if DEBUG
/// Launch with -demo to fill an empty store with a realistic few weeks of games.
enum DemoData {
    @MainActor static func load(into context: ModelContext) {
        let existing = (try? context.fetchCount(FetchDescriptor<Player>())) ?? 0
        guard existing == 0 else { return }
        let names = [("Rahul", "🦈", "rahul@okicici"), ("Amit", "🦊", "amit@ybl"), ("Priya", "💎", "priya@okaxis"), ("Vikram", "🐯", nil), ("Sneha", "🍀", "sneha@paytm"), ("Rohan", "🔥", nil)]
        let ps = names.map { n, e, h -> Player in let p = Player(name: n, emoji: e); p.paymentHandle = h; context.insert(p); return p }
        let cal = Calendar.current

        func game(_ title: String, daysAgo: Int, buys: [Int], ends: [Decimal], status: GameStatus) {
            let g = GameSession(title: title, baseBuyIn: 500, ratio: ChipRatio())
            g.chipSet = ChipSet.usual
            g.date = cal.date(byAdding: .day, value: -daysAgo, to: Date())!.addingTimeInterval(-3 * 3600)
            context.insert(g)
            for (i, p) in ps.enumerated() {
                let s = SessionParticipation(player: p)
                s.joinedAt = g.date.addingTimeInterval(Double(i))
                context.insert(s); s.session = g
                for b in 0..<buys[i] {
                    let t = LedgerTransaction(playerId: p.id, kind: b == 0 ? .buyIn : .rebuy, amount: 500)
                    t.timestamp = g.date.addingTimeInterval(Double(b) * 2400 + Double(i) * 60)
                    context.insert(t); t.session = g
                }
                if status != .active { s.endingChips = Money.string(ends[i]) }
            }
            g.status = status
            if status != .active { g.endedAt = g.date.addingTimeInterval(Double(4 * 3600 + daysAgo * 300)) }
            if status.isClosed { g.closedAt = g.endedAt }
        }
        game("Friday night", daysAgo: 21, buys: [1, 2, 1, 3, 1, 1], ends: [1800, 0, 1200, 400, 650, 450], status: .completed)
        game("Diwali special", daysAgo: 14, buys: [2, 1, 1, 1, 2, 1], ends: [0, 1500, 900, 1100, 500, 0], status: .completed)
        game("Friday night", daysAgo: 7, buys: [1, 1, 2, 2, 1, 1], ends: [1800, 300, 1150, 0, 450, 400], status: .settling)
        context.saveQuietly()
        // Close the last one with a real force close: ₹100 of chips more than was bought in.
        if let g = try? context.fetch(FetchDescriptor<GameSession>()).first(where: { $0.status == .settling }) {
            let plan = ForceClosePlan(scope: .winners)
            if let o = try? g.ledger.forceClose(plan) {
                g.applyForceClose(plan, outcome: o, summary: "Force close: \(Fmt.money(o.delta, signed: true)) · Winners take less, proportionally", in: context)
                g.paidTransferIds = Array(g.transfers.prefix(2).map(\.id))
            }
        }
        game("Thursday cash game", daysAgo: 0, buys: [1, 2, 1, 1, 3, 1], ends: [], status: .active)
        context.saveQuietly()
        let all = (try? context.fetch(FetchDescriptor<GameSession>())) ?? []
        for g in all { g.variantsPlayed = g.status == .active ? ["Pineapple", "Five-Card Omaha"] : ["No-Limit Hold'em", "Pot-Limit Omaha", "Excess"] }
        // Mid-game swap: Rohan heads home, Kabir takes over his chips.
        if let live = all.first(where: { $0.status == .active }), let rohan = live.seats.first(where: { $0.player?.name == "Rohan" }) {
            let kabir = Player(name: "Kabir", emoji: "🎩")
            context.insert(kabir)
            live.replace(rohan, chips: 650, with: kabir, takeOver: true, freshBuyIn: false, in: context)
            let swapAt = Date().addingTimeInterval(-50 * 60)
            rohan.cashedOutAt = swapAt
            live.seat(for: kabir.id)?.joinedAt = swapAt
            for t in live.transactions ?? [] where t.kind == .chipTransferIn || t.kind == .chipTransferOut { t.timestamp = swapAt }
        }
        context.saveQuietly()
    }
}
#endif
