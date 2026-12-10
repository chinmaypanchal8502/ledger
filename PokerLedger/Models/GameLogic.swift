import Foundation
import SwiftData

/// Bridges SwiftData rows to the pure engine, and holds every write the UI performs.
/// Every write saves immediately: nothing waits for a "Save game" tap.
extension GameSession {
    var status: GameStatus {
        get { GameStatus(rawValue: statusRaw) ?? .active }
        set { statusRaw = newValue.rawValue }
    }
    var baseBuyIn: Decimal {
        get { Money.fromMinor(baseBuyInMinor) }
        set { baseBuyInMinor = Money.toMinor(newValue) }
    }
    var ratio: ChipRatio {
        ChipRatio(chips: Money.parse(chipUnits) ?? 1, value: Money.parse(chipValue) ?? 1)
    }
    var seats: [SessionParticipation] {
        (participations ?? []).sorted { $0.joinedAt != $1.joinedAt ? $0.joinedAt < $1.joinedAt : $0.id.uuidString < $1.id.uuidString }
    }
    var log: [LedgerTransaction] { (transactions ?? []).sorted { $0.timestamp < $1.timestamp } }

    var forceClose: ForceCloseRecord? {
        get { forceCloseData.flatMap { try? JSONDecoder().decode(ForceCloseRecord.self, from: $0) } }
        set { forceCloseData = newValue.flatMap { try? JSONEncoder().encode($0) } }
    }
    var pins: [SettlementPin] {
        get { pinsData.flatMap { try? JSONDecoder().decode([SettlementPin].self, from: $0) } ?? [] }
        set { pinsData = try? JSONEncoder().encode(newValue) }
    }

    var ledger: GameLedger {
        GameLedger(
            participants: seats.compactMap { s in
                guard let p = s.player else { return nil }
                return ParticipantInput(id: p.id, endingChips: s.endingChips.flatMap(Money.parse), hasLeft: s.cashedOutAt != nil)
            },
            entries: log.map { LedgerEntry(id: $0.id, playerId: $0.playerId, kind: $0.kind, amount: $0.amount, timestamp: $0.timestamp) },
            ratio: ratio,
            houseAmount: forceClose.flatMap { Money.parse($0.houseAmount) } ?? 0)
    }

    var transfers: [SettlementTransfer] { SettlementEngine.settle(ledger.finalBalances(), pins: pins) }

    /// Time at the table: start of play until the last hand (or now, while live).
    var playDuration: TimeInterval { max(0, (endedAt ?? Date()).timeIntervalSince(date)) }

    func seatDuration(_ s: SessionParticipation) -> TimeInterval {
        max(0, (s.cashedOutAt ?? endedAt ?? Date()).timeIntervalSince(s.joinedAt))
    }

    /// Last hand dealt: freeze the clock and move to counting.
    func endPlay(in context: ModelContext) {
        if endedAt == nil { endedAt = Date() }
        status = .settling
        context.saveQuietly()
    }

    /// Back to the table: the clock runs again.
    func resumePlay(in context: ModelContext) {
        endedAt = nil
        status = .active
        context.saveQuietly()
    }

    /// Someone leaves and a new player takes the seat.
    /// `takeOver` = the new player buys the leaver's whole stack directly (no bank involved).
    /// Otherwise the leaver cashes out to the bank and the new player buys in fresh.
    func replace(_ leaving: SessionParticipation, chips: Decimal, with newcomer: Player, takeOver: Bool, freshBuyIn: Bool, in context: ModelContext) {
        guard let leaverId = leaving.player?.id else { return }
        let value = ratio.money(forChips: chips)
        if takeOver {
            transferChips(amount: value, from: leaverId, to: newcomer.id, in: context)
            leaving.cashedOutAt = Date()
            leaving.endingChips = nil
        } else {
            cashOut(leaving, chips: chips, in: context)
        }
        if let existing = seat(for: newcomer.id) {
            existing.cashedOutAt = nil
            existing.replacedPlayerId = leaverId
        } else {
            let s = SessionParticipation(player: newcomer)
            s.replacedPlayerId = leaverId
            context.insert(s)
            s.session = self
        }
        if !takeOver && freshBuyIn { record(.buyIn, for: newcomer.id, amount: baseBuyIn, in: context) }
        context.saveQuietly()
    }

    /// Takes a player out of the game entirely, with every transaction they're part of
    /// (both legs of any chip transfer), so the table stays balanced.
    func removeFromGame(_ s: SessionParticipation, in context: ModelContext) {
        guard let pid = s.player?.id else { context.delete(s); context.saveQuietly(); return }
        for t in transactions ?? [] where t.playerId == pid || t.counterpartyId == pid { context.delete(t) }
        context.delete(s)
        context.saveQuietly()
    }

    func seat(for playerId: UUID) -> SessionParticipation? { seats.first { $0.player?.id == playerId } }

    func name(for id: UUID) -> String {
        id == SettlementEngine.houseId ? "House / Rake" : (seat(for: id)?.player?.displayName ?? "Removed player")
    }

    // MARK: Writes

    @discardableResult
    func record(_ kind: EntryKind, for playerId: UUID, amount: Decimal, note: String? = nil, counterparty: UUID? = nil, in context: ModelContext) -> LedgerTransaction {
        let t = LedgerTransaction(playerId: playerId, kind: kind, amount: amount, note: note, counterpartyId: counterparty)
        context.insert(t)
        t.session = self
        context.saveQuietly()
        return t
    }

    /// One tap at the table. The first buy-in is a buy-in, every later one a rebuy.
    @discardableResult
    func quickBuyIn(_ playerId: UUID, in context: ModelContext) -> LedgerTransaction {
        let first = !(transactions ?? []).contains { $0.playerId == playerId && $0.kind.isBuyInEvent }
        return record(first ? .buyIn : .rebuy, for: playerId, amount: baseBuyIn, in: context)
    }

    /// B takes chips straight from A's stack and pays A directly. Bank-neutral: +X in for B, +X out for A.
    func transferChips(amount: Decimal, from seller: UUID, to buyer: UUID, in context: ModelContext) {
        let sellerName = name(for: seller), buyerName = name(for: buyer)
        record(.chipTransferIn, for: buyer, amount: amount, note: "From \(sellerName)", counterparty: seller, in: context)
        record(.chipTransferOut, for: seller, amount: amount, note: "To \(buyerName)", counterparty: buyer, in: context)
    }

    func cashOut(_ seat: SessionParticipation, chips: Decimal, in context: ModelContext) {
        guard let pid = seat.player?.id else { return }
        let value = ratio.money(forChips: chips)
        let note = ratio.isIdentity ? nil : "\(Fmt.chips(chips)) chips"
        record(.midGameCashOut, for: pid, amount: value, note: note, in: context)
        seat.cashedOutAt = Date()
        seat.endingChips = nil
        context.saveQuietly()
    }

    func addPlayer(_ player: Player, buyIn: Bool, in context: ModelContext) {
        guard seat(for: player.id) == nil else { return }
        let s = SessionParticipation(player: player)
        context.insert(s)
        s.session = self
        if buyIn { record(.buyIn, for: player.id, amount: baseBuyIn, in: context) }
        context.saveQuietly()
    }

    func delete(_ t: LedgerTransaction, in context: ModelContext) {
        context.delete(t)
        context.saveQuietly()
    }

    /// Removes every force close adjustment so the game is judged on its real numbers again.
    func stripForceClose(in context: ModelContext) {
        for t in transactions ?? [] where t.kind == .forceCloseAdjustment { context.delete(t) }
        var rec = forceClose
        rec?.houseAmount = "0"
        forceClose = rec        // keep the plan so the sheet can pre-select it
        context.saveQuietly()
    }

    func applyForceClose(_ plan: ForceClosePlan, outcome: ForceCloseOutcome, summary: String, in context: ModelContext) {
        stripForceClose(in: context)
        for (pid, amt) in outcome.adjustments.sorted(by: { $0.key.uuidString < $1.key.uuidString }) {
            record(.forceCloseAdjustment, for: pid, amount: amt, note: summary, in: context)
        }
        forceClose = ForceCloseRecord(plan: plan, delta: Money.string(outcome.delta), houseAmount: Money.string(outcome.houseAmount), appliedAt: Date())
        if endedAt == nil { endedAt = Date() }
        status = .forceClosed
        closedAt = Date()
        paidTransferIds = []
        context.saveQuietly()
    }

    func finalize(in context: ModelContext) {
        if endedAt == nil { endedAt = Date() }
        stripForceClose(in: context)
        forceClose = nil
        status = .completed
        closedAt = Date()
        context.saveQuietly()
    }

    /// "Unlock to edit": back to the count screen, adjustments stripped so the real numbers are re-checked.
    func reopen(in context: ModelContext) {
        stripForceClose(in: context)
        status = .settling
        context.saveQuietly()
    }

    func togglePaid(_ t: SettlementTransfer, in context: ModelContext) {
        if let i = paidTransferIds.firstIndex(of: t.id) { paidTransferIds.remove(at: i) } else { paidTransferIds.append(t.id) }
        context.saveQuietly()
    }

    var unpaidCount: Int {
        guard status.isClosed else { return 0 }
        return transfers.filter { !paidTransferIds.contains($0.id) }.count
    }
}

extension Player {
    /// Folds `other` into this profile: every seat and transaction is re-pointed, then `other` is archived (never deleted).
    func absorb(_ other: Player, in context: ModelContext) {
        guard other.id != id else { return }
        for seat in other.participations ?? [] {
            guard let game = seat.session else { continue }
            for t in game.transactions ?? [] {
                if t.playerId == other.id { t.playerId = id }
                if t.counterpartyId == other.id { t.counterpartyId = id }
            }
            if let mine = game.seat(for: id) {
                // Both profiles sat in the same game: combine the stacks into one seat.
                let a = mine.endingChips.flatMap(Money.parse), b = seat.endingChips.flatMap(Money.parse)
                if a != nil || b != nil { mine.endingChips = Money.string((a ?? 0) + (b ?? 0)) }
                context.delete(seat)
            } else {
                seat.player = self
            }
        }
        other.isArchived = true
        other.mergedIntoPlayerId = id
        if paymentHandle?.isEmpty ?? true { paymentHandle = other.paymentHandle }
        context.saveQuietly()
    }

    struct Career {
        var games = 0, wins = 0
        var net: Decimal = 0, invested: Decimal = 0, buyIns = 0
        var best: Decimal = 0, worst: Decimal = 0
        var roi: Double? { invested > 0 ? NSDecimalNumber(decimal: net / invested * 100).doubleValue : nil }
        var itm: Double? { games > 0 ? Double(wins) / Double(games) * 100 : nil }
    }

    /// Lifetime numbers, derived fresh from closed games every time.
    func career(includeAdjustments: Bool = true) -> Career {
        var c = Career()
        for seat in participations ?? [] {
            guard let g = seat.session, g.status.isClosed,
                  let t = g.ledger.playerTotals.first(where: { $0.id == id }) else { continue }
            let net = includeAdjustments ? t.net : t.countedNet
            c.games += 1
            c.net += net
            c.invested += t.invested
            c.buyIns += t.buyInCount
            if net > 0 { c.wins += 1 }
            c.best = max(c.best, net)
            c.worst = min(c.worst, net)
        }
        return c
    }
}

extension ModelContext {
    func saveQuietly() {
        do { try save() } catch { print("Save failed:", error) }
    }
}
