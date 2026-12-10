import XCTest
@testable import LedgerCore

private func d(_ s: String) -> Decimal { Decimal(string: s)! }

final class AllocationTests: XCTestCase {
    func testHundredAcrossThreeSumsExactly() {
        let parts = Allocation.largestRemainder(10_000, weights: [1, 1, 1])
        XCTAssertEqual(parts, [3334, 3333, 3333])
        XCTAssertEqual(parts.reduce(0, +), 10_000)
    }

    func testNegativeTotalKeepsSign() {
        let parts = Allocation.largestRemainder(-100, weights: [1, 1, 1])
        XCTAssertEqual(parts.reduce(0, +), -100)
        XCTAssertTrue(parts.allSatisfy { $0 < 0 })
    }

    func testZeroWeightGetsNothing() {
        XCTAssertEqual(Allocation.largestRemainder(7, weights: [0, 1, 1]), [0, 4, 3])
    }

    func testCapsSpillOverToOthers() {
        let r = Allocation.capped(-900, weights: [1, 1, 1], caps: [100, nil, nil])
        XCTAssertEqual(r.parts, [-100, -400, -400])
        XCTAssertEqual(r.unallocated, 0)
    }

    func testCapsReportLeftover() {
        let r = Allocation.capped(-500, weights: [1, 1], caps: [100, 100])
        XCTAssertEqual(r.unallocated, -300)
    }
}

final class LedgerTests: XCTestCase {
    let a = UUID(), b = UUID(), c = UUID(), e = UUID()

    /// a: in 1000, ends 3000 (+2000) · b: in 1000, ends 2000 (+1000) · c: in 2000, ends 0 · e: in 3000, ends 0. In 7000, counted 5000+... adjusted per test.
    func game(endA: String, endB: String, endC: String = "0", endE: String = "0") -> GameLedger {
        GameLedger(
            participants: [
                ParticipantInput(id: a, endingChips: d(endA)),
                ParticipantInput(id: b, endingChips: d(endB)),
                ParticipantInput(id: c, endingChips: d(endC)),
                ParticipantInput(id: e, endingChips: d(endE)),
            ],
            entries: [
                LedgerEntry(playerId: a, kind: .buyIn, amount: 1000),
                LedgerEntry(playerId: b, kind: .buyIn, amount: 1000),
                LedgerEntry(playerId: c, kind: .buyIn, amount: 1000),
                LedgerEntry(playerId: c, kind: .rebuy, amount: 1000),
                LedgerEntry(playerId: e, kind: .buyIn, amount: 1000),
            ])
    }

    func testBalancedGame() {
        let g = game(endA: "3000", endB: "2000")
        XCTAssertEqual(g.totalIn, 5000)
        XCTAssertEqual(g.delta, 0)
        XCTAssertTrue(g.isBalanced)
        XCTAssertEqual(g.totals(for: g.participants[2]).buyInCount, 2)
    }

    func testSurplusHaircutProportionalAmongWinners() throws {
        // Counted 3300 against 3000 in: ₹300 more on the table than was bought in (a forgotten rebuy).
        // a won 2000, b won 1000 → a takes 200 less, b 100 less; the loser pays exactly what they lost.
        let g = GameLedger(
            participants: [ParticipantInput(id: a, endingChips: 3000), ParticipantInput(id: b, endingChips: 2000), ParticipantInput(id: c, endingChips: 0)],
            entries: [
                LedgerEntry(playerId: a, kind: .buyIn, amount: 1000),
                LedgerEntry(playerId: b, kind: .buyIn, amount: 1000),
                LedgerEntry(playerId: c, kind: .buyIn, amount: 2700),
            ])
        XCTAssertEqual(g.delta, 300)
        let out = try g.forceClose(.init(scope: .winners))
        XCTAssertEqual(out.adjustments[a], -200)
        XCTAssertEqual(out.adjustments[b], -100)
        XCTAssertNil(out.adjustments[c])
    }

    func testAppliedForceCloseBalancesTheGame() throws {
        for (endB, scope) in [("2300", ForceCloseScope.winners), ("1700", .losers), ("1700", .everyone), ("2300", .everyone)] {
            var g = game(endA: "3000", endB: endB)
            for w in ForceCloseWeighting.allCases {
                var h = g
                let out = try h.forceClose(.init(scope: scope, weighting: w))
                for (pid, amt) in out.adjustments { h.entries.append(LedgerEntry(playerId: pid, kind: .forceCloseAdjustment, amount: amt)) }
                XCTAssertTrue(h.isBalanced, "\(scope) \(w)")
                XCTAssertEqual(h.finalBalances().values.reduce(0, +), 0)
            }
            g.houseAmount = 0
        }
    }

    func testEqualSplitOfOddAmountUsesLargestRemainder() throws {
        // ₹100 too many chips across three equal winners → each takes 33.34 / 33.33 / 33.33 less.
        let p = [a, b, c]
        let g = GameLedger(
            participants: p.map { ParticipantInput(id: $0, endingChips: 2000) } + [ParticipantInput(id: e, endingChips: 0)],
            entries: p.map { LedgerEntry(playerId: $0, kind: .buyIn, amount: 1000) } + [LedgerEntry(playerId: e, kind: .buyIn, amount: 2900)])
        XCTAssertEqual(g.delta, 100)
        let out = try g.forceClose(.init(scope: .winners, weighting: .equal, exact: true))
        XCTAssertEqual(out.adjustments.values.sorted(), [d("-33.34"), d("-33.33"), d("-33.33")])
        XCTAssertEqual(out.adjustments.values.reduce(0, +), -100)
    }

    func testShortageRebatesLosersProportionally() throws {
        // ₹400 of chips went missing, so the bank holds ₹400 spare. c lost 2000, e lost 1000 → rebate 266.67 / 133.33.
        let g = game(endA: "3000", endB: "1600")
        XCTAssertEqual(g.delta, -400)
        let out = try g.forceClose(.init(scope: .losers, exact: true))
        XCTAssertEqual(out.adjustments[c], d("266.67"))
        XCTAssertEqual(out.adjustments[e], d("133.33"))
        // Default is whole rupees: 267 / 133, still exactly ₹400.
        let whole = try g.forceClose(.init(scope: .losers))
        XCTAssertEqual(whole.adjustments[c], 267)
        XCTAssertEqual(whole.adjustments[e], 133)
    }

    func testWinnersDisabledWhenNobodyWon() {
        let g = GameLedger(
            participants: [ParticipantInput(id: a, endingChips: 900), ParticipantInput(id: b, endingChips: 1000)],
            entries: [LedgerEntry(playerId: a, kind: .buyIn, amount: 1000), LedgerEntry(playerId: b, kind: .buyIn, amount: 1000)])
        XCTAssertNotNil(g.unavailableReason(.winners))
        XCTAssertNil(g.unavailableReason(.everyone))
        XCTAssertThrowsError(try g.forceClose(.init(scope: .winners)))
    }

    func testHaircutCanTakeWinnersExactlyToBreakEven() throws {
        // Surplus = winnings − losses, so winners can always cover it. Worst case (no losers) lands them at exactly zero.
        let g = GameLedger(
            participants: [ParticipantInput(id: a, endingChips: 1050), ParticipantInput(id: b, endingChips: 900)],
            entries: [LedgerEntry(playerId: a, kind: .buyIn, amount: 1000), LedgerEntry(playerId: b, kind: .buyIn, amount: 500)])
        XCTAssertNil(g.unavailableReason(.winners))
        let out = try g.forceClose(.init(scope: .winners, weighting: .equal))   // equal would ask 225 each; a is capped at 50
        XCTAssertEqual(out.adjustments[a], -50)
        XCTAssertEqual(out.adjustments[b], -400)
    }

    func testHouseBucketBalancesSettlement() throws {
        // ₹300 of chips missing: the bank's spare ₹300 goes to the rake / food & drinks bucket.
        var g = game(endA: "3000", endB: "1700")
        let out = try g.forceClose(.init(scope: .house))
        XCTAssertEqual(out.houseAmount, 300)
        g.houseAmount = out.houseAmount
        XCTAssertTrue(g.isBalanced)
        let balances = g.finalBalances()
        XCTAssertEqual(balances[SettlementEngine.houseId], 300)
        XCTAssertEqual(balances.values.reduce(0, +), 0)
    }

    func testChipRatioConversion() {
        // 10,000 chips = ₹500, so 24,500 chips = ₹1,225.
        let r = ChipRatio(chips: 10_000, value: 500)
        XCTAssertEqual(r.money(forChips: 24_500), 1225)
        // 3 chips = ₹1 rounds once, to the paisa.
        XCTAssertEqual(ChipRatio(chips: 3, value: 1).money(forChips: 1), d("0.33"))
    }

    func testChipTransferIsBalanceNeutral() {
        // b takes ₹400 of a's chips directly. Bank sees +400 in and +400 out.
        let g = GameLedger(
            participants: [ParticipantInput(id: a, endingChips: 600), ParticipantInput(id: b, endingChips: 1400)],
            entries: [
                LedgerEntry(playerId: a, kind: .buyIn, amount: 1000),
                LedgerEntry(playerId: b, kind: .buyIn, amount: 1000),
                LedgerEntry(playerId: b, kind: .chipTransferIn, amount: 400),
                LedgerEntry(playerId: a, kind: .chipTransferOut, amount: 400),
            ])
        XCTAssertEqual(g.delta, 0)
        XCTAssertEqual(g.totals(for: g.participants[0]).net, 0)
        XCTAssertEqual(g.totals(for: g.participants[1]).net, 0)
    }

    func testMidGameCashOutNeedsNoEndCount() {
        let g = GameLedger(
            participants: [ParticipantInput(id: a, endingChips: nil, hasLeft: true), ParticipantInput(id: b, endingChips: 500)],
            entries: [
                LedgerEntry(playerId: a, kind: .buyIn, amount: 1000),
                LedgerEntry(playerId: b, kind: .buyIn, amount: 1000),
                LedgerEntry(playerId: a, kind: .midGameCashOut, amount: 1500),
            ])
        XCTAssertFalse(g.hasMissingCounts)
        XCTAssertTrue(g.isBalanced)
        XCTAssertEqual(g.potOnTable, 500)
    }
}

final class SettlementTests: XCTestCase {
    func apply(_ transfers: [SettlementTransfer], to balances: [UUID: Decimal]) -> [UUID: Decimal] {
        var b = balances
        for t in transfers { b[t.from, default: 0] += t.amount; b[t.to, default: 0] -= t.amount }
        return b
    }

    func testSixPlayersSettleInAtMostFiveTransfersAndClearEveryone() {
        let ids = (0..<6).map { _ in UUID() }
        let balances: [UUID: Decimal] = [ids[0]: 1500, ids[1]: 700, ids[2]: -300, ids[3]: -900, ids[4]: -600, ids[5]: -400]
        let t = SettlementEngine.settle(balances)
        XCTAssertLessThanOrEqual(t.count, 5)
        XCTAssertTrue(apply(t, to: balances).values.allSatisfy { $0 == 0 })
        XCTAssertTrue(t.allSatisfy { $0.amount > 0 })
    }

    func testExactMatchesPayDirectly() {
        let x = UUID(), y = UUID(), z = UUID(), w = UUID()
        let t = SettlementEngine.settle([x: 500, y: -500, z: 300, w: -300])
        XCTAssertEqual(t.count, 2)
        XCTAssertTrue(t.contains(SettlementTransfer(from: y, to: x, amount: 500)))
    }

    func testPinnedPairSettlesFirst() {
        let rahul = UUID(), amit = UUID(), big = UUID(), small = UUID()
        let balances: [UUID: Decimal] = [rahul: -1000, amit: 400, big: 600, small: 0]
        let t = SettlementEngine.settle(balances, pins: [SettlementPin(a: rahul, b: amit)])
        XCTAssertEqual(t.first, SettlementTransfer(from: rahul, to: amit, amount: 400))
        XCTAssertTrue(apply(t, to: balances).values.allSatisfy { $0 == 0 })
    }

    func testDeterministic() {
        let ids = (0..<5).map { _ in UUID() }
        let balances: [UUID: Decimal] = [ids[0]: 250, ids[1]: 250, ids[2]: -100, ids[3]: -200, ids[4]: -200]
        XCTAssertEqual(SettlementEngine.settle(balances), SettlementEngine.settle(balances))
    }
}
