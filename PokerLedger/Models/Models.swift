import Foundation
import SwiftData

// Storage rules that prevent the classic ledger bugs:
// • Every record has an immutable UUID. Names are never copied into game records.
// • Money is stored as Int64 minor units (paise), never Double.
// • No running totals are stored. Everything is derived from LedgerTransaction rows via GameLedger.
// • Every property has a default and relationships are optional, so the schema is CloudKit-ready.

enum GameStatus: String, Codable, CaseIterable {
    case active, settling, completed, forceClosed
    var isClosed: Bool { self == .completed || self == .forceClosed }
}

@Model final class Player {
    var id: UUID = UUID()
    var name: String = ""
    var nickname: String?
    var emoji: String = "🂠"
    var paymentHandle: String?
    var isArchived: Bool = false
    var mergedIntoPlayerId: UUID?
    var createdAt: Date = Date()
    @Relationship(deleteRule: .nullify, inverse: \SessionParticipation.player)
    var participations: [SessionParticipation]? = []

    init(name: String, emoji: String = Player.randomEmoji()) {
        self.name = name
        self.emoji = emoji
    }

    var displayName: String {
        if let n = nickname?.trimmingCharacters(in: .whitespaces), !n.isEmpty { return n }
        return name
    }

    static let emojis = ["🂡", "♠️", "♥️", "♦️", "♣️", "🃏", "🎲", "🦈", "🐟", "🦊", "🐯", "🦁", "🐺", "🦉", "🐙", "🔥", "💎", "👑", "🎩", "🍀", "🚀", "🌶️", "🧊", "⚡️"]
    static func randomEmoji() -> String { emojis.randomElement() ?? "🃏" }
}

@Model final class GameSession {
    var id: UUID = UUID()
    var title: String = ""
    var date: Date = Date()
    var statusRaw: String = GameStatus.active.rawValue
    var baseBuyInMinor: Int64 = 0
    var chipUnits: String = "1"
    var chipValue: String = "1"
    var notes: String?
    var forceCloseData: Data?
    var pinsData: Data?
    var paidTransferIds: [String] = []
    var closedAt: Date?
    /// When the last hand was dealt (counting stacks started). `date` is when play started.
    var endedAt: Date?
    /// Variant names played tonight, e.g. "Pineapple", "PLO-5".
    var variantsPlayed: [String] = []
    /// Chip colours and values for this game (JSON [ChipDenom]); nil = typed totals only.
    var chipSetData: Data?
    @Relationship(deleteRule: .cascade, inverse: \SessionParticipation.session)
    var participations: [SessionParticipation]? = []
    @Relationship(deleteRule: .cascade, inverse: \LedgerTransaction.session)
    var transactions: [LedgerTransaction]? = []

    init(title: String, baseBuyIn: Decimal, ratio: ChipRatio) {
        self.title = title
        self.baseBuyInMinor = Money.toMinor(baseBuyIn)
        self.chipUnits = Money.string(ratio.chips)
        self.chipValue = Money.string(ratio.value)
    }
}

@Model final class SessionParticipation {
    var id: UUID = UUID()
    var session: GameSession?
    var player: Player?
    /// Raw chips counted at the end, as typed. Stored as a decimal string so nothing rounds.
    var endingChips: String?
    var cashedOutAt: Date?
    var joinedAt: Date = Date()
    /// Set on a seat that took over from someone who left mid-game.
    var replacedPlayerId: UUID?
    /// Last colour-by-colour count (JSON [ChipColor: Int]), kept so a recount starts from it.
    var chipCountsData: Data?

    init(player: Player) { self.player = player }
}

@Model final class LedgerTransaction {
    var id: UUID = UUID()
    var session: GameSession?
    var playerId: UUID = UUID()
    var kindRaw: String = EntryKind.buyIn.rawValue
    var amountMinor: Int64 = 0
    var timestamp: Date = Date()
    var note: String?
    /// The other side of a player-to-player chip transfer.
    var counterpartyId: UUID?

    init(playerId: UUID, kind: EntryKind, amount: Decimal, note: String? = nil, counterpartyId: UUID? = nil) {
        self.playerId = playerId
        self.kindRaw = kind.rawValue
        self.amountMinor = Money.toMinor(amount)
        self.note = note
        self.counterpartyId = counterpartyId
    }

    var kind: EntryKind { EntryKind(rawValue: kindRaw) ?? .buyIn }
    var amount: Decimal {
        get { Money.fromMinor(amountMinor) }
        set { amountMinor = Money.toMinor(newValue) }
    }
}

/// A home game your group invented or plays with its own rules (Excess, Cuts, Auction…).
@Model final class HouseGame {
    var id: UUID = UUID()
    var name: String = ""
    var rules: String = ""
    var createdAt: Date = Date()
    init(name: String, rules: String = "") { self.name = name; self.rules = rules }
}

/// What a force close did, kept for the audit trail and to pre-select the same choice if the game is reopened.
struct ForceCloseRecord: Codable, Equatable {
    var plan: ForceClosePlan
    var delta: String
    var houseAmount: String
    var appliedAt: Date
}
