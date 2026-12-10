import SwiftUI
import SwiftData

struct SettlementView: View {
    @Bindable var game: GameSession
    @Environment(\.modelContext) private var context
    @State private var showLog = false
    @State private var confirmUnlock = false
    @State private var pinning = false
    @State private var editingTimes = false

    var body: some View {
        let l = game.ledger
        let transfers = game.transfers
        let paid = transfers.filter { game.paidTransferIds.contains($0.id) }.count
        Page {
            ScreenHeader(small: game.date.formatted(date: .abbreviated, time: .omitted), title: game.title)
            hero(transfers.count, paid)
            Button { editingTimes = true } label: {
                HStack(spacing: 12) {
                    Image(systemName: "clock").font(.system(size: 18, weight: .semibold)).foregroundStyle(Theme.redLight)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Game time").overline(size: 11)
                        Text("\(Fmt.time(game.date)) → \(game.endedAt.map(Fmt.time) ?? "—")").font(.ui(16, .semibold)).foregroundStyle(Theme.ink)
                    }
                    Spacer()
                    Text(Fmt.duration(game.playDuration)).font(.display(22)).foregroundStyle(Theme.ink)
                    Image(systemName: "pencil").font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.faint)
                }
                .panel(16)
            }
            .buttonStyle(.plain)

            if game.status == .forceClosed, let rec = game.forceClose {
                HStack(spacing: 12) {
                    Image(systemName: "scale.3d").font(.system(size: 20, weight: .semibold)).foregroundStyle(Theme.unbalanced)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Force closed").overline(Theme.unbalanced, size: 12)
                        Text("Table was off by \(Fmt.money(Money.parse(rec.delta) ?? 0, signed: true)). Adjustments are shown on each player below.")
                            .font(.ui(14, .regular)).foregroundStyle(Theme.mute)
                    }
                }
                .panel(16)
            }

            SectionHeader(title: "Who pays whom") {
                Button(game.pins.isEmpty ? "Pin a pair" : "Pins · \(game.pins.count)") { pinning = true }.buttonStyle(LinkButton())
            }
            if transfers.isEmpty {
                Text("Everyone broke even. Nothing to settle.").font(.ui(15, .regular)).foregroundStyle(Theme.mute).panel()
            }
            ForEach(transfers) { t in
                TransferRow(game: game, transfer: t, paid: game.paidTransferIds.contains(t.id)) {
                    withAnimation(.snappy) { game.togglePaid(t, in: context) }
                    haptic(.medium)
                }
            }

            SectionHeader("Results")
            VStack(spacing: 0) {
                ForEach(l.playerTotals.sorted { $0.net > $1.net }) { t in
                    ResultRow(name: game.name(for: t.id), emoji: game.seat(for: t.id)?.player?.emoji ?? "🃏", totals: t)
                    Divider().overlay(Theme.line)
                }
                if l.houseAmount != 0 {
                    HStack {
                        Text("House / Rake").font(.ui(16, .semibold)).foregroundStyle(Theme.amber)
                        Spacer()
                        Text(Fmt.money(l.houseAmount, signed: true)).font(.ui(17, .bold)).foregroundStyle(Theme.amber)
                    }
                    .padding(14)
                }
            }
            .panel(4)

            ShareLink(item: shareText(l, transfers)) { Label("Share summary", systemImage: "square.and.arrow.up") }
                .modifier(ProminentAction())
                .padding(.top, 6)
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Audit log", systemImage: "list.bullet.rectangle") { showLog = true }
                    Button("Unlock to edit", systemImage: "lock.open") { confirmUnlock = true }
                } label: { Image(systemName: "ellipsis.circle") }
            }
        }
        .sheet(isPresented: $showLog) { AuditLogView(game: game) }
        .sheet(isPresented: $pinning) { PinSheet(game: game) }
        .sheet(isPresented: $editingTimes) { GameTimesSheet(game: game) }
        .confirmationDialog("Unlock this game?", isPresented: $confirmUnlock, titleVisibility: .visible) {
            Button("Unlock to edit") { game.reopen(in: context); haptic(.rigid) }
        } message: {
            Text(game.status == .forceClosed
                 ? "The force close adjustment is removed and the real counts are checked again. Fix a buy-in or a stack, then close the game again."
                 : "You'll be back on the count screen. Every change recalculates settle-up and lifetime stats.")
        }
    }

    private func hero(_ count: Int, _ paid: Int) -> some View {
        let done = count == 0 || paid == count
        let frac = count == 0 ? 1 : Double(paid) / Double(count)
        return HStack(spacing: 18) {
            PokerChip(value: "\(paid)/\(count)", color: done ? Theme.chipGreen : Theme.chipBlack, size: 92, progress: frac)
            VStack(alignment: .leading, spacing: 6) {
                Text(done ? "All square" : "Settling up").overline(done ? Theme.profit : Theme.redLight, size: 12)
                Text(count == 0 ? "No payments needed" : "\(count) payment\(count == 1 ? "" : "s") settle\(count == 1 ? "s" : "") the table")
                    .font(.ui(19, .bold)).foregroundStyle(Theme.ink)
                Text("Tap a payment when the money arrives.").font(.ui(14, .regular)).foregroundStyle(Theme.faint)
            }
            Spacer(minLength: 0)
        }
        .heroCard()
    }

    private func shareText(_ l: GameLedger, _ transfers: [SettlementTransfer]) -> String {
        var lines = ["♠️ \(game.title) · \(game.date.formatted(date: .abbreviated, time: .omitted))",
                     "🕗 \(Fmt.time(game.date)) → \(game.endedAt.map(Fmt.time) ?? "—") (\(Fmt.duration(game.playDuration)))", ""]
        lines.append("RESULTS")
        for t in l.playerTotals.sorted(by: { $0.net > $1.net }) {
            var line = "\(game.name(for: t.id)): \(Fmt.money(t.net, signed: true))"
            if t.adjustment != 0 { line += " (counted \(Fmt.money(t.countedNet, signed: true)), adj \(Fmt.money(t.adjustment, signed: true)))" }
            lines.append(line)
        }
        if l.houseAmount != 0 { lines.append("House / Rake: \(Fmt.money(l.houseAmount, signed: true))") }
        lines.append("")
        lines.append("SETTLE UP")
        if transfers.isEmpty { lines.append("Nothing to settle.") }
        for t in transfers {
            var line = "\(game.name(for: t.from)) → \(game.name(for: t.to)): \(Fmt.money(t.amount))"
            let payee = game.seat(for: t.to)?.player
            if let h = payee?.paymentHandle, !h.isEmpty { line += " (\(h))" }
            if game.paidTransferIds.contains(t.id) { line += " ✅" }
            else if Fmt.currencyCode == "INR", let p = payee, let h = p.paymentHandle, h.contains("@") {
                var c = URLComponents(); c.scheme = "upi"; c.host = "pay"
                c.queryItems = [.init(name: "pa", value: h), .init(name: "pn", value: p.displayName), .init(name: "am", value: Money.string(t.amount)), .init(name: "cu", value: "INR")]
                if let u = c.url?.absoluteString { line += "\n   Pay: \(u)" }
            }
            lines.append(line)
        }
        if game.status == .forceClosed, let rec = game.forceClose {
            lines.append("")
            lines.append("⚠️ Force closed: table was off by \(Fmt.money(Money.parse(rec.delta) ?? 0, signed: true)).")
        }
        lines.append("Total in play: \(Fmt.money(l.totalIn))")
        return lines.joined(separator: "\n")
    }
}

/// Fix the start and finish if someone forgot to start or stop the clock. Money is unaffected.
struct GameTimesSheet: View {
    @Bindable var game: GameSession
    @Environment(\.modelContext) private var context
    var body: some View {
        SheetScaffold(title: "Game time", subtitle: "Forgot to start or stop the clock? Fix it here. It doesn't change any money.") {
            VStack(spacing: 12) {
                DatePicker("Started", selection: $game.date, displayedComponents: [.date, .hourAndMinute])
                DatePicker("Finished", selection: Binding(get: { game.endedAt ?? Date() }, set: { game.endedAt = max($0, game.date) }), in: game.date..., displayedComponents: [.date, .hourAndMinute])
            }
            .font(.ui(16, .semibold)).foregroundStyle(Theme.ink).tint(Theme.red)
            .panel(18)
            HStack {
                Text("Played for").overline(size: 12)
                Spacer()
                Text(Fmt.duration(game.playDuration)).font(.display(26)).foregroundStyle(Theme.ink)
            }
            .panel(18)
            SectionHeader("Seat times")
            VStack(spacing: 0) {
                ForEach(game.seats) { s in
                    HStack {
                        Text(s.player?.displayName ?? "—").font(.ui(15, .semibold)).foregroundStyle(Theme.ink)
                        Spacer()
                        Text("\(Fmt.time(s.joinedAt)) → \(Fmt.time(s.cashedOutAt ?? game.endedAt ?? Date()))").font(.ui(13, .regular)).foregroundStyle(Theme.faint)
                        Text(Fmt.duration(game.seatDuration(s))).font(.ui(15, .bold)).foregroundStyle(Theme.mute).frame(minWidth: 60, alignment: .trailing)
                    }
                    .padding(12)
                    Divider().overlay(Theme.line)
                }
            }
            .panel(4)
        }
        .presentationDetents([.medium, .large])
        .onDisappear { context.saveQuietly() }
    }
}

struct TransferRow: View {
    var game: GameSession
    var transfer: SettlementTransfer
    var paid: Bool
    var toggle: () -> Void

    var body: some View {
        let to = game.seat(for: transfer.to)?.player
        Button(action: toggle) {
            HStack(spacing: 12) {
                Image(systemName: paid ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 24)).foregroundStyle(paid ? Theme.profit : Theme.faint)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(game.name(for: transfer.from)).font(.ui(16, .bold))
                        Image(systemName: "arrow.right").font(.system(size: 11, weight: .heavy)).foregroundStyle(Theme.faint)
                        Text(game.name(for: transfer.to)).font(.ui(16, .bold))
                    }
                    .foregroundStyle(paid ? Theme.faint : Theme.ink)
                    .strikethrough(paid, color: Theme.faint)
                    .lineLimit(1)
                    if let h = to?.paymentHandle, !h.isEmpty {
                        Text(h).font(.ui(12, .medium)).foregroundStyle(Theme.accent)
                    }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 6) {
                    Text(Fmt.money(transfer.amount)).font(.display(20)).foregroundStyle(paid ? Theme.faint : Theme.ink)
                    if !paid, let url = upiURL(to) {
                        Link(destination: url) {
                            Text("Pay").font(.ui(13, .bold)).foregroundStyle(.white)
                                .padding(.horizontal, 14).padding(.vertical, 5).background(Theme.red, in: Capsule())
                        }
                        .accessibilityLabel("Pay \(Fmt.money(transfer.amount)) by UPI")
                    }
                }
            }
            .panel(16)
        }
        .buttonStyle(.plain)
        .contextMenu {
            if let h = to?.paymentHandle, !h.isEmpty {
                Button("Copy \(h)", systemImage: "doc.on.doc") { UIPasteboard.general.string = h }
            }
        }
        .accessibilityLabel("\(game.name(for: transfer.from)) pays \(game.name(for: transfer.to)) \(Fmt.money(transfer.amount))")
        .accessibilityValue(paid ? "Paid" : "Not paid")
    }
}

extension TransferRow {
    /// upi://pay link with payee, name and amount filled in (INR and a handle containing "@" only).
    func upiURL(_ p: Player?) -> URL? {
        guard Fmt.currencyCode == "INR", let p, let h = p.paymentHandle?.trimmingCharacters(in: .whitespaces), h.contains("@") else { return nil }
        var c = URLComponents(); c.scheme = "upi"; c.host = "pay"
        c.queryItems = [.init(name: "pa", value: h), .init(name: "pn", value: p.displayName),
                        .init(name: "am", value: Money.string(transfer.amount)), .init(name: "cu", value: "INR"),
                        .init(name: "tn", value: game.title)]
        return c.url
    }
}

struct ResultRow: View {
    var name: String
    var emoji: String
    var totals: PlayerTotals
    var body: some View {
        HStack(spacing: 12) {
            Avatar(emoji: emoji, size: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.ui(16, .semibold)).foregroundStyle(Theme.ink)
                if totals.adjustment != 0 {
                    Text("Counted \(Fmt.money(totals.countedOut)) · Adj \(Fmt.money(totals.adjustment, signed: true)) · Final \(Fmt.money(totals.finalOut))")
                        .font(.ui(12, .medium)).foregroundStyle(Theme.unbalanced)
                } else {
                    Text("In \(Fmt.money(totals.invested)) · Out \(Fmt.money(totals.finalOut)) · \(totals.buyInCount)x").font(.ui(12, .regular)).foregroundStyle(Theme.faint)
                }
            }
            Spacer()
            Text(Fmt.money(totals.net, signed: true)).font(.display(19)).foregroundStyle(Theme.tone(totals.net))
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
    }
}

struct PinSheet: View {
    @Bindable var game: GameSession
    @Environment(\.modelContext) private var context
    @State private var first: UUID?

    var body: some View {
        SheetScaffold(title: "Pin a pair", subtitle: "Roommates or partners who'd rather settle with each other first. Everyone else is optimised around them.") {
            if !game.pins.isEmpty {
                VStack(spacing: 0) {
                    ForEach(game.pins, id: \.self) { pin in
                        HStack {
                            Text("\(game.name(for: pin.a)) ⇄ \(game.name(for: pin.b))").font(.ui(16, .semibold)).foregroundStyle(Theme.ink)
                            Spacer()
                            Button { game.pins.removeAll { $0 == pin }; game.paidTransferIds = []; context.saveQuietly() } label: {
                                Image(systemName: "minus.circle.fill").foregroundStyle(Theme.loss)
                            }
                            .accessibilityLabel("Remove pin")
                        }
                        .padding(14)
                    }
                }
                .panel(4)
            }
            Text(first == nil ? "Tap the first player" : "Now tap who they settle with").overline(size: 12)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 10)], spacing: 10) {
                ForEach(game.seats) { s in
                    if let p = s.player {
                        let on = first == p.id
                        Button {
                            if let a = first, a != p.id {
                                game.pins.append(SettlementPin(a: a, b: p.id)); game.paidTransferIds = []
                                context.saveQuietly(); first = nil; haptic(.medium)
                            } else { first = on ? nil : p.id }
                        } label: {
                            VStack(spacing: 6) {
                                Avatar(emoji: p.emoji, size: 40)
                                Text(p.displayName).font(.ui(13, .semibold)).foregroundStyle(Theme.ink).lineLimit(1)
                            }
                            .frame(maxWidth: .infinity).padding(.vertical, 12)
                            .background(on ? Theme.accent.opacity(0.2) : Theme.raise.opacity(0.6), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(on ? Theme.accent : .clear, lineWidth: 1.5))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: Audit log

struct AuditLogView: View {
    @Bindable var game: GameSession
    @Environment(\.modelContext) private var context
    @State private var deleting: LedgerTransaction?
    @State private var editing: LedgerTransaction?
    @State private var editText = ""

    var body: some View {
        let editable = !game.status.isClosed
        SheetScaffold(title: "Audit log", subtitle: editable ? "Every transaction, in order. Press and hold one to change or delete it." : "Locked. Unlock the game to edit anything here.") {
            VStack(spacing: 0) {
                let log = game.log
                if log.isEmpty { Text("Nothing logged yet.").font(.ui(15, .regular)).foregroundStyle(Theme.faint).padding(16) }
                ForEach(log) { t in
                    TransactionRow(t: t, ratioNote: nil, name: game.name(for: t.playerId))
                        .contextMenu {
                            if editable && t.kind != .forceCloseAdjustment {
                                Button("Change amount", systemImage: "pencil") { editText = Money.string(t.amount); editing = t }
                                Button("Delete", systemImage: "trash", role: .destructive) { deleting = t }
                            }
                        }
                    Divider().overlay(Theme.line)
                }
                if let rec = game.forceClose, game.status == .forceClosed {
                    HStack(spacing: 12) {
                        Image(systemName: "lock.fill").font(.system(size: 13, weight: .bold)).foregroundStyle(Theme.unbalanced)
                            .frame(width: 30, height: 30).background(Theme.unbalanced.opacity(0.15), in: Circle())
                        Text("Force closed at \(rec.appliedAt.formatted(date: .omitted, time: .shortened)) · off by \(Fmt.money(Money.parse(rec.delta) ?? 0, signed: true))")
                            .font(.ui(14, .semibold)).foregroundStyle(Theme.unbalanced)
                        Spacer()
                    }
                    .padding(12)
                }
            }
            .panel(4)
        }
        .modifier(ConfirmDelete(item: $deleting, name: { game.name(for: $0.playerId) }) { game.delete($0, in: context) })
        .alert("Change amount", isPresented: .init(get: { editing != nil }, set: { if !$0 { editing = nil } })) {
            TextField("Amount", text: $editText).keyboardType(.decimalPad)
            Button("Save") {
                if let t = editing, let v = Money.parse(editText), v > 0 { t.amount = v; context.saveQuietly() }
                editing = nil
            }
            Button("Cancel", role: .cancel) { editing = nil }
        } message: {
            if let t = editing { Text("\(game.name(for: t.playerId)) · \(t.kind.label). Totals and settle-up update straight away.") }
        }
    }
}
