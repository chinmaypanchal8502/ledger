import Foundation

struct SettlementTransfer: Hashable, Sendable, Identifiable {
    var from: UUID
    var to: UUID
    var amount: Decimal
    /// Stable while the amounts don't change, so "Paid" ticks survive re-renders but not edits.
    var id: String { "\(from.uuidString)|\(to.uuidString)|\(Money.toMinor(amount))" }
}

/// Two people who want to settle with each other first (roommates, a couple, a running tab).
struct SettlementPin: Codable, Hashable, Sendable {
    var a: UUID
    var b: UUID
}

enum SettlementEngine {
    /// Stands in for the "House / Rake" bucket when a force close assigns money to it.
    static let houseId = UUID(uuidString: "00000000-0000-0000-0000-00000000B0A5")!

    /// Greedy minimum cash flow. Balances: positive = owed money, negative = owes.
    /// 1. Pinned pairs settle with each other first.
    /// 2. Exact matches pay each other directly (one transfer clears two people).
    /// 3. The biggest debtor pays the biggest creditor until everyone is square.
    /// Deterministic: ties are broken by id, so the same game always shows the same plan.
    static func settle(_ balances: [UUID: Decimal], pins: [SettlementPin] = []) -> [SettlementTransfer] {
        var bal: [UUID: Int64] = [:]
        for (k, v) in balances { let m = Money.toMinor(v); if m != 0 { bal[k] = m } }
        var out: [SettlementTransfer] = []

        func pay(_ d: UUID, _ c: UUID, _ amount: Int64) {
            guard amount > 0 else { return }
            bal[d, default: 0] += amount
            bal[c, default: 0] -= amount
            if bal[d] == 0 { bal[d] = nil }
            if bal[c] == 0 { bal[c] = nil }
            out.append(SettlementTransfer(from: d, to: c, amount: Money.fromMinor(amount)))
        }

        for pin in pins {
            guard let x = bal[pin.a], let y = bal[pin.b] else { continue }
            if x < 0 && y > 0 { pay(pin.a, pin.b, min(-x, y)) }
            else if x > 0 && y < 0 { pay(pin.b, pin.a, min(x, -y)) }
        }

        let byId: (UUID, UUID) -> Bool = { $0.uuidString < $1.uuidString }
        for d in bal.keys.sorted(by: byId) {
            guard let owe = bal[d], owe < 0 else { continue }
            if let c = bal.keys.sorted(by: byId).first(where: { bal[$0] == -owe }) { pay(d, c, -owe) }
        }

        while true {
            let debtors = bal.filter { $0.value < 0 }.sorted { $0.value != $1.value ? $0.value < $1.value : byId($0.key, $1.key) }
            let creditors = bal.filter { $0.value > 0 }.sorted { $0.value != $1.value ? $0.value > $1.value : byId($0.key, $1.key) }
            guard let d = debtors.first, let c = creditors.first else { break }
            pay(d.key, c.key, min(-d.value, c.value))
        }
        return out
    }
}
