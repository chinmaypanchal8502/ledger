import Foundation

// The pure, deterministic core of the app. Nothing here touches SwiftData or UI,
// so every rule is unit-testable. Totals are always derived from the transaction list,
// never stored, so editing an old transaction self-heals every number downstream.

enum EntryKind: String, Codable, CaseIterable, Sendable {
    case buyIn, rebuy, addon, midGameCashOut, chipTransferIn, chipTransferOut, forceCloseAdjustment

    /// Money the player put in (on credit or in cash).
    var isInvestment: Bool { self == .buyIn || self == .rebuy || self == .addon || self == .chipTransferIn }
    /// Value the player took off the table before the final count.
    var isCashOut: Bool { self == .midGameCashOut || self == .chipTransferOut }
    /// Counts toward the "3x" buy-in badge.
    var isBuyInEvent: Bool { self == .buyIn || self == .rebuy || self == .addon }

    var label: String {
        switch self {
        case .buyIn: "Buy-in"
        case .rebuy: "Rebuy"
        case .addon: "Top-up"
        case .midGameCashOut: "Cash-out"
        case .chipTransferIn: "Chips bought from player"
        case .chipTransferOut: "Chips sold to player"
        case .forceCloseAdjustment: "Force close adjustment"
        }
    }
}

struct LedgerEntry: Sendable, Identifiable {
    var id = UUID()
    var playerId: UUID
    var kind: EntryKind
    var amount: Decimal
    var timestamp = Date()
}

struct ParticipantInput: Sendable {
    var id: UUID
    /// Raw chips counted at the end of the night. nil = not counted yet.
    var endingChips: Decimal?
    /// Cashed out mid-game, so their value lives in a `midGameCashOut` entry and no end count is needed.
    var hasLeft = false
}

/// `chips` chips are worth `value` in real money (10,000 chips = ₹500 → chips 10000, value 500).
struct ChipRatio: Codable, Equatable, Sendable {
    var chips: Decimal = 1
    var value: Decimal = 1
    var isIdentity: Bool { chips == value }
    /// Converts a chip count to money in a single multiply-then-divide, rounded once to the minor unit.
    func money(forChips count: Decimal) -> Decimal {
        guard chips > 0 else { return 0 }
        return Money.rounded(count * value / chips)
    }
}

struct PlayerTotals: Sendable, Identifiable {
    var id: UUID
    var invested: Decimal = 0
    var cashedOut: Decimal = 0
    var endingValue: Decimal = 0
    var adjustment: Decimal = 0
    var buyInCount = 0
    var lastBuyIn: Date?
    var missingCount = false

    /// What the player physically walked away with, before any force close.
    var countedOut: Decimal { cashedOut + endingValue }
    var finalOut: Decimal { countedOut + adjustment }
    var countedNet: Decimal { countedOut - invested }
    /// Positive = they are owed money, negative = they owe.
    var net: Decimal { finalOut - invested }
}

// MARK: Force close

enum ForceCloseScope: String, Codable, CaseIterable, Sendable, Identifiable {
    case winners, losers, everyone, specificPlayer, house
    var id: String { rawValue }
    var supportsWeighting: Bool { self == .winners || self == .losers || self == .everyone }
}

enum ForceCloseWeighting: String, Codable, CaseIterable, Sendable {
    case proportional, equal
}

struct ForceClosePlan: Codable, Equatable, Sendable {
    var scope: ForceCloseScope
    var weighting: ForceCloseWeighting = .proportional
    var playerId: UUID?
    /// Split in whole currency units (₹40, not ₹39.66). Any paise that can't be split evenly
    /// go to the player with the biggest share. nil (older saved plans) means whole units.
    var exact: Bool? = nil
}

struct ForceCloseOutcome: Sendable, Equatable {
    /// Counted out minus total in, before resolution. Negative = shortage.
    var delta: Decimal
    var adjustments: [UUID: Decimal]
    /// Positive = the house/rake bucket receives money; negative = the house tops up the table.
    var houseAmount: Decimal
}

enum ForceCloseError: Error, Equatable, LocalizedError {
    case alreadyBalanced
    case noEligiblePlayers(String)
    case playerRequired
    case cannotAbsorb(Decimal)

    var errorDescription: String? {
        switch self {
        case .alreadyBalanced: "The table already balances. No force close needed."
        case .noEligiblePlayers(let why): why
        case .playerRequired: "Choose who absorbs the difference."
        case .cannotAbsorb(let left): "They can't absorb all of it without going below zero. \(Money.string(left)) is left over, so pick another option."
        }
    }
}

// MARK: Game ledger

struct GameLedger: Sendable {
    var participants: [ParticipantInput]
    var entries: [LedgerEntry]
    var ratio = ChipRatio()
    var houseAmount: Decimal = 0

    func totals(for p: ParticipantInput) -> PlayerTotals {
        var t = PlayerTotals(id: p.id)
        for e in entries where e.playerId == p.id {
            if e.kind.isInvestment { t.invested += e.amount }
            if e.kind.isCashOut { t.cashedOut += e.amount }
            if e.kind == .forceCloseAdjustment { t.adjustment += e.amount }
            if e.kind.isBuyInEvent {
                t.buyInCount += 1
                if t.lastBuyIn.map({ e.timestamp > $0 }) ?? true { t.lastBuyIn = e.timestamp }
            }
        }
        if let chips = p.endingChips { t.endingValue = ratio.money(forChips: chips) }
        t.missingCount = !p.hasLeft && p.endingChips == nil
        return t
    }

    var playerTotals: [PlayerTotals] { participants.map(totals(for:)) }

    var totalIn: Decimal { playerTotals.reduce(0) { $0 + $1.invested } }
    var totalCountedOut: Decimal { playerTotals.reduce(0) { $0 + $1.countedOut } }
    /// Money still on the table during play: everything bought in minus everything taken off.
    var potOnTable: Decimal { playerTotals.reduce(0) { $0 + $1.invested - $1.cashedOut } }
    var buyInEvents: Int { playerTotals.reduce(0) { $0 + $1.buyInCount } }
    var hasMissingCounts: Bool { playerTotals.contains { $0.missingCount } }
    var hasAdjustments: Bool { entries.contains { $0.kind == .forceCloseAdjustment } || houseAmount != 0 }

    /// Table balance before any force close: counted minus bought in. 0 = balanced.
    var delta: Decimal { totalCountedOut - totalIn }
    /// What's still unexplained after adjustments and the house bucket. Must be 0 to close.
    var residual: Decimal { playerTotals.reduce(0) { $0 + $1.finalOut } + houseAmount - totalIn }
    var isBalanced: Bool { Money.toMinor(residual) == 0 }

    /// Who is owed (+) or owes (−) once the game is closed. Includes the house bucket if it holds money.
    func finalBalances() -> [UUID: Decimal] {
        var out: [UUID: Decimal] = [:]
        for t in playerTotals { out[t.id] = t.net }
        if houseAmount != 0 { out[SettlementEngine.houseId] = houseAmount }
        return out
    }

    /// nil when the option can be used, otherwise a plain-language reason it is disabled.
    func unavailableReason(_ scope: ForceCloseScope) -> String? {
        if Money.toMinor(delta) == 0 { return "The table already balances." }
        let totals = playerTotals
        switch scope {
        case .winners:
            if !totals.contains(where: { $0.countedNet > 0 }) {
                return "Nobody finished ahead, so there are no winners to adjust. Split it across everyone instead."
            }
            if delta > 0 {   // too many chips counted: winners take less, never below break-even
                let profit = totals.filter { $0.countedNet > 0 }.reduce(Decimal(0)) { $0 + $1.countedNet }
                if profit < delta { return "The extra chips add up to more than the winners won." }
            }
        case .losers:
            if !totals.contains(where: { $0.countedNet < 0 }) {
                return "Nobody finished behind, so there are no losers to adjust. Split it across everyone instead."
            }
            if delta < 0 {   // chips missing, bank holds spare cash: losers get it back, never past break-even
                let losses = totals.filter { $0.countedNet < 0 }.reduce(Decimal(0)) { $0 - $1.countedNet }
                if losses < -delta { return "The spare cash is more than the losers lost." }
            }
        case .everyone, .specificPlayer:
            if totals.isEmpty { return "There are no players in this game." }
        case .house:
            break
        }
        return nil
    }

    /// Works out who absorbs the difference. Ignores any adjustments already applied: a re-run starts clean.
    func forceClose(_ plan: ForceClosePlan) throws -> ForceCloseOutcome {
        let d = delta
        let target = Money.toMinor(-d)          // the total adjustment needed to balance
        guard target != 0 else { throw ForceCloseError.alreadyBalanced }
        let totals = playerTotals

        switch plan.scope {
        case .house:
            return ForceCloseOutcome(delta: d, adjustments: [:], houseAmount: -d)
        case .specificPlayer:
            guard let pid = plan.playerId, totals.contains(where: { $0.id == pid }) else { throw ForceCloseError.playerRequired }
            return ForceCloseOutcome(delta: d, adjustments: [pid: Money.fromMinor(target)], houseAmount: 0)
        case .winners, .losers, .everyone:
            if let why = unavailableReason(plan.scope), plan.scope != .everyone { throw ForceCloseError.noEligiblePlayers(why) }
            let eligible: [PlayerTotals]
            switch plan.scope {
            case .winners: eligible = totals.filter { $0.countedNet > 0 }
            case .losers: eligible = totals.filter { $0.countedNet < 0 }
            default: eligible = totals
            }
            guard !eligible.isEmpty else { throw ForceCloseError.noEligiblePlayers("No players to adjust.") }

            var weights: [Decimal]
            switch (plan.scope, plan.weighting) {
            case (_, .equal): weights = eligible.map { _ in 1 }
            case (.winners, .proportional): weights = eligible.map { $0.countedNet }
            case (.losers, .proportional): weights = eligible.map { -$0.countedNet }
            default: weights = eligible.map { $0.invested }
            }
            if weights.reduce(0, +) <= 0 { weights = eligible.map { _ in 1 } }

            // Sign convention: adjustments always sum to −delta.
            // Too many chips counted (delta > 0) → negative adjustments: someone takes less.
            // Chips missing (delta < 0) → the bank holds spare cash → positive adjustments: someone gets it back.
            // Guardrails: a haircut never pushes a winner below break-even,
            // and a rebate never turns a loser into a winner.
            let caps: [Int64?] = eligible.map { t in
                if plan.scope == .winners && target < 0 { return Money.toMinor(t.countedNet) }
                if plan.scope == .losers && target > 0 { return Money.toMinor(-t.countedNet) }
                return nil
            }
            var (parts, left) = (plan.exact ?? false) ? ([Int64](), Int64(0)) : Self.wholeUnitSplit(target, weights: weights, caps: caps)
            if (plan.exact ?? false) || left != 0 || parts.isEmpty {
                (parts, left) = Allocation.capped(target, weights: weights, caps: caps)
            }
            if left != 0 { throw ForceCloseError.cannotAbsorb(Money.fromMinor(abs(left))) }
            var adj: [UUID: Decimal] = [:]
            for (t, p) in zip(eligible, parts) where p != 0 { adj[t.id] = Money.fromMinor(p) }
            return ForceCloseOutcome(delta: d, adjustments: adj, houseAmount: 0)
        }
    }

    /// Splits in steps of one whole unit (100 minor), then gives any sub-unit remainder to the
    /// largest share that still has room. Returns a non-zero leftover if caps can't take it all.
    static func wholeUnitSplit(_ target: Int64, weights: [Decimal], caps: [Int64?]) -> ([Int64], Int64) {
        let unit = Int64(100)
        let whole = target / unit           // truncates toward zero
        let rest = target - whole * unit
        let unitCaps = caps.map { $0.map { $0 / unit } }
        let (units, left) = Allocation.capped(whole, weights: weights, caps: unitCaps)
        guard left == 0 else { return ([], left * unit + rest) }
        var parts = units.map { $0 * unit }
        if rest != 0 {
            let order = parts.indices.sorted { abs(parts[$0]) > abs(parts[$1]) || (abs(parts[$0]) == abs(parts[$1]) && $0 < $1) }
            guard let i = order.first(where: { idx in caps[idx].map { cap in abs(parts[idx] + rest) <= cap } ?? true }) else { return ([], rest) }
            parts[i] += rest
        }
        return (parts, 0)
    }
}
