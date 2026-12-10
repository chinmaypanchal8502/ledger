import SwiftUI
import SwiftData

struct LiveTableView: View {
    @Bindable var game: GameSession
    @Environment(\.modelContext) private var context
    @State private var toast: (id: UUID, text: String)?
    @State private var toastTask: Task<Void, Never>?
    @State private var actionSeat: SessionParticipation?
    @State private var addingPlayer = false
    @State private var showLog = false
    @State private var confirmEnd = false
    @State private var tapCount = 0

    var body: some View {
        let l = game.ledger
        Page {
                ScreenHeader(small: game.date.formatted(.dateTime.weekday(.wide).day().month(.abbreviated)), title: game.title)
                header(l)
                SectionHeader(title: "At the table") {
                    Button("Add player") { addingPlayer = true }.buttonStyle(LinkButton())
                }
                ForEach(game.seats) { seat in
                    if let p = seat.player {
                        PlayerCard(game: game, seat: seat, player: p, totals: l.playerTotals.first { $0.id == p.id } ?? PlayerTotals(id: p.id), base: game.baseBuyIn) {
                            buyIn(p)
                        } open: { actionSeat = seat }
                    }
                }
                Button { confirmEnd = true } label: { Label("End game & count stacks", systemImage: "flag.checkered") }
                    .buttonStyle(QuietButton())
                    .frame(maxWidth: .infinity)
                    .padding(.top, 10)
            }
        .safeAreaInset(edge: .bottom) {
            if let toast {
                UndoToast(message: toast.text) { undo(toast.id) }
                    .padding(.bottom, 8)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.85), value: toast?.id)
        .sensoryFeedback(.impact(weight: .medium), trigger: tapCount)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showLog = true } label: { Image(systemName: "list.bullet.rectangle") }.accessibilityLabel("Audit log")
            }
        }
        .sheet(item: $actionSeat) { seat in PlayerActionSheet(game: game, seat: seat) }
        .sheet(isPresented: $addingPlayer) { AddPlayerSheet(game: game) }
        .sheet(isPresented: $showLog) { AuditLogView(game: game) }
        .confirmationDialog("End the game?", isPresented: $confirmEnd, titleVisibility: .visible) {
            Button("Stop the clock & count stacks") { withAnimation { game.endPlay(in: context) } }
        } message: { Text("The game clock stops now. You'll enter everyone's final chip count next, and you can go back to the live table any time.") }
    }

    private func header(_ l: GameLedger) -> some View {
        let seated = game.seats.filter { $0.cashedOutAt == nil }.count
        return HStack(spacing: 18) {
            PokerChip(value: "\(l.buyInEvents)", color: Theme.chipRed, size: 100)
                .accessibilityLabel("\(l.buyInEvents) buy-ins")
            VStack(alignment: .leading, spacing: 12) {
                Stat(label: "Pot on table", value: Fmt.money(l.potOnTable))
                HStack {
                    Stat(label: "Seated", value: "\(seated)\(game.seats.count > seated ? " · \(game.seats.count - seated) left" : "")")
                    TimelineView(.periodic(from: .now, by: 30)) { _ in
                        Stat(label: "Since \(Fmt.time(game.date))", value: Fmt.duration(game.playDuration))
                    }
                }
            }
        }
        .heroCard()
    }

    private func buyIn(_ p: Player) {
        let t = game.quickBuyIn(p.id, in: context)
        tapCount += 1
        showToast(t.id, "\(p.displayName) +\(Fmt.money(game.baseBuyIn))")
    }

    private func showToast(_ id: UUID, _ text: String) {
        toastTask?.cancel()
        toast = (id, text)
        toastTask = Task {
            try? await Task.sleep(for: .seconds(5))
            if !Task.isCancelled { await MainActor.run { toast = nil } }
        }
    }

    private func undo(_ id: UUID) {
        if let t = game.transactions?.first(where: { $0.id == id }) { game.delete(t, in: context) }
        toastTask?.cancel()
        toast = nil
        haptic(.rigid)
    }
}

/// "● LIVE · Started 8:14 PM · 2h 31m", ticking every 30 seconds.
struct GameClock: View {
    var game: GameSession
    var body: some View {
        TimelineView(.periodic(from: .now, by: 30)) { _ in
            HStack(spacing: 8) {
                Circle().fill(game.endedAt == nil ? Theme.red : Theme.faint).frame(width: 8, height: 8)
                    .shadow(color: Theme.red.opacity(game.endedAt == nil ? 0.8 : 0), radius: 4)
                Text(game.endedAt == nil ? "Live" : "Ended").overline(game.endedAt == nil ? Theme.redLight : Theme.faint, size: 11)
                Text("Started \(Fmt.time(game.date))\(game.endedAt.map { " · Ended \(Fmt.time($0))" } ?? "")")
                    .font(.ui(13, .medium)).foregroundStyle(Theme.mute)
                Spacer()
                Label(Fmt.duration(game.playDuration), systemImage: "clock").font(.ui(14, .bold)).foregroundStyle(Theme.ink)
                    .contentTransition(.numericText())
            }
            .padding(.horizontal, 16).padding(.vertical, 10)
            .background(Theme.panel.opacity(0.9), in: Capsule())
            .overlay(Capsule().strokeBorder(Theme.border, lineWidth: 1))
        }
        .accessibilityElement(children: .combine)
    }
}

struct PlayerCard: View {
    var game: GameSession
    var seat: SessionParticipation
    var player: Player
    var totals: PlayerTotals
    var base: Decimal
    var buyIn: () -> Void
    var open: () -> Void

    var body: some View {
        let left = seat.cashedOutAt != nil
        HStack(spacing: 14) {
            Button(action: open) {
                HStack(spacing: 14) {
                    ZStack(alignment: .topTrailing) {
                        Avatar(emoji: player.emoji, size: 50, dimmed: left)
                        if totals.buyInCount > 0 {
                            Text("\(totals.buyInCount)x").font(.ui(11, .heavy)).foregroundStyle(.black)
                                .padding(.horizontal, 5).padding(.vertical, 1)
                                .background(totals.buyInCount > 2 ? Theme.red : Theme.silver, in: Capsule())
                                .offset(x: 8, y: -4)
                        }
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(player.displayName).font(.ui(18, .bold)).foregroundStyle(left ? Theme.faint : Theme.ink).lineLimit(1)
                        Text("In for \(Fmt.money(totals.invested))").font(.ui(15, .semibold)).foregroundStyle(Theme.mute)
                        if left, let out = seat.cashedOutAt {
                            Text("Cashed out \(Fmt.money(totals.cashedOut)) · \(Fmt.money(totals.countedNet, signed: true))")
                                .font(.ui(13, .medium)).foregroundStyle(Theme.tone(totals.countedNet))
                            Text("Left \(Fmt.time(out)) after \(Fmt.duration(game.seatDuration(seat)))")
                                .font(.ui(12, .regular)).foregroundStyle(Theme.faint)
                        } else {
                            if let last = totals.lastBuyIn {
                                (Text("Last buy-in ") + Text(last, style: .relative) + Text(" ago"))
                                    .font(.ui(13, .regular)).foregroundStyle(Theme.faint)
                            }
                            if let r = seat.replacedPlayerId {
                                Text("Took \(game.name(for: r))'s seat at \(Fmt.time(seat.joinedAt))")
                                    .font(.ui(12, .medium)).foregroundStyle(Theme.redLight)
                            }
                        }
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens top-ups, chip transfers and cash-out")

            if !left {
                Button(action: buyIn) {
                    VStack(spacing: 2) {
                        PokerChip(value: "+1", color: Theme.chipRed, size: 50)
                        Text(Fmt.money(base)).font(.ui(10, .bold)).foregroundStyle(Theme.mute)
                    }
                    .frame(width: 66)
                }
                .buttonStyle(PressScale())
                .accessibilityLabel("Add a \(Fmt.money(base)) buy-in for \(player.displayName)")
            } else {
                Pill(text: "Left", color: Theme.faint)
            }
        }
        .panel(16)
    }
}

struct PressScale: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.scaleEffect(configuration.isPressed ? 0.92 : 1)
            .animation(.spring(response: 0.2, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

// MARK: Player actions

struct PlayerActionSheet: View {
    @Bindable var game: GameSession
    @Bindable var seat: SessionParticipation
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    enum Mode: String, CaseIterable { case topUp = "Top up", transfer = "Buy chips", cashOut = "Leave / swap" }
    @State private var mode: Mode = .topUp
    @State private var amount = ""
    @State private var kind: EntryKind = .rebuy
    @State private var seller: UUID?
    @State private var chips = ""
    @State private var swapIn = false
    @State private var counting = false
    @State private var takeOver = true
    @State private var newcomerId: UUID?
    @State private var newcomerName = ""
    @State private var editing: LedgerTransaction?
    @State private var editText = ""
    @State private var confirmRemove = false
    @State private var deleting: LedgerTransaction?
    @State private var showSeatTimes = false
    @Query(filter: #Predicate<Player> { $0.isArchived == false }, sort: \Player.name) private var roster: [Player]

    var body: some View {
        let player = seat.player
        let pid = player?.id ?? UUID()
        let totals = game.ledger.playerTotals.first { $0.id == pid } ?? PlayerTotals(id: pid)
        let editable = !game.status.isClosed
        SheetScaffold(title: player?.displayName ?? "Player", subtitle: "In for \(Fmt.money(totals.invested)) · \(totals.buyInCount) buy-in\(totals.buyInCount == 1 ? "" : "s") · \(Fmt.duration(game.seatDuration(seat))) at the table") {
            if seat.cashedOutAt != nil {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Checked out").overline(Theme.amber, size: 12)
                    HStack(spacing: 12) {
                        Stat(label: "Bought in", value: Fmt.money(totals.invested))
                        Stat(label: "Took off", value: Fmt.money(totals.cashedOut))
                        Stat(label: "Net", value: Fmt.money(totals.countedNet, signed: true), color: Theme.tone(totals.countedNet))
                    }
                    Text("Edit the cash-out amount in History below. Coming back? Re-seat them, then add a buy-in.")
                        .font(.ui(13, .regular)).foregroundStyle(Theme.faint)
                    if editable {
                        Button("Return to table") { seat.cashedOutAt = nil; context.saveQuietly(); dismiss() }.buttonStyle(QuietButton())
                    }
                }
                .panel(18)
            } else if editable && game.status == .active {
                Picker("Action", selection: $mode) { ForEach(Mode.allCases, id: \.self) { Text($0.rawValue) } }
                    .pickerStyle(.segmented)
                switch mode {
                case .topUp: topUp(pid)
                case .transfer: transfer(pid)
                case .cashOut: cashOut()
                }
            }

            SectionHeader(title: "History") {
                if editable { Text("Tap to edit").font(.ui(11, .semibold)).foregroundStyle(Theme.faint) }
            }
            let mine = Array(game.log.filter { $0.playerId == pid }.reversed())
            if mine.isEmpty { Text("Nothing logged yet.").font(.ui(15, .regular)).foregroundStyle(Theme.faint).panel(16) }
            if !mine.isEmpty {
                VStack(spacing: 0) {
                    ForEach(mine) { t in
                        let canEdit = editable && t.kind != .forceCloseAdjustment
                        Button { if canEdit { editText = Money.string(t.amount); editing = t } } label: {
                            HStack(spacing: 0) {
                                TransactionRow(t: t, ratioNote: nil)
                                if canEdit { Image(systemName: "pencil").font(.system(size: 12, weight: .bold)).foregroundStyle(Theme.faint).padding(.trailing, 10) }
                            }
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            if canEdit {
                                Button("Change amount", systemImage: "pencil") { editText = Money.string(t.amount); editing = t }
                                Button("Delete", systemImage: "trash", role: .destructive) { deleting = t }
                            }
                        }
                        if t.id != mine.last?.id { Divider().overlay(Theme.line) }
                    }
                }
                .panel(6)
            }

            if editable {
                DisclosureGroup(isExpanded: $showSeatTimes) {
                VStack(spacing: 10) {
                    DatePicker("Sat down", selection: $seat.joinedAt, displayedComponents: [.date, .hourAndMinute])
                    if seat.cashedOutAt != nil {
                        DatePicker("Left", selection: Binding(get: { seat.cashedOutAt ?? Date() }, set: { seat.cashedOutAt = $0 }), displayedComponents: [.date, .hourAndMinute])
                    }
                }
                .font(.ui(15, .semibold)).foregroundStyle(Theme.ink).tint(Theme.red)
                .panel(16)
                .onChange(of: seat.joinedAt) { _, _ in context.saveQuietly() }
                .padding(.top, 8)
                } label: { Text("More: seat times").overline(size: 12) }
                .tint(Theme.mute)

                Button(role: .destructive) { confirmRemove = true } label: { Label("Remove from this game", systemImage: "person.fill.xmark") }
                    .buttonStyle(QuietButton()).frame(maxWidth: .infinity).padding(.top, 6)
            }
        }
        .presentationDetents([.medium, .large])
        .modifier(ConfirmDelete(item: $deleting, name: { game.name(for: $0.playerId) }) { game.delete($0, in: context) })
        .alert("Change amount", isPresented: .init(get: { editing != nil }, set: { if !$0 { editing = nil } })) {
            TextField("Amount", text: $editText).keyboardType(.decimalPad)
            Button("Save") {
                if let t = editing, let v = Money.parse(editText), v > 0 { t.amount = v; context.saveQuietly(); haptic() }
                editing = nil
            }
            Button("Cancel", role: .cancel) { editing = nil }
        } message: {
            if let t = editing { Text("\(t.kind.label) at \(Fmt.time(t.timestamp)). Totals and settle-up update straight away.") }
        }
        .confirmationDialog("Remove \(player?.displayName ?? "player") from this game?", isPresented: $confirmRemove, titleVisibility: .visible) {
            Button("Remove and delete their transactions", role: .destructive) { game.removeFromGame(seat, in: context); dismiss() }
        } message: { Text("For players added by mistake. Any chip transfer with them is removed on both sides so the table still balances.") }
    }

    @ViewBuilder private func topUp(_ pid: UUID) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                ForEach(["1x", "½x", "2x"], id: \.self) { label in
                    let mult: Decimal = label == "1x" ? 1 : label == "2x" ? 2 : Decimal(string: "0.5")!
                    Button {
                        amount = Money.string(Money.rounded(game.baseBuyIn * mult))
                    } label: {
                        VStack(spacing: 2) {
                            Text(label).font(.ui(16, .bold))
                            Text(Fmt.money(game.baseBuyIn * mult)).font(.ui(11, .semibold)).foregroundStyle(Theme.faint)
                        }
                        .frame(maxWidth: .infinity).padding(.vertical, 10)
                        .background(Theme.raise, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain).foregroundStyle(Theme.ink)
                }
            }
            AmountField(title: "Custom amount", text: $amount, prefix: Fmt.symbol)
            Button {
                guard let a = Money.parse(amount), a > 0 else { return }
                let first = !(game.transactions ?? []).contains { $0.playerId == pid && $0.kind.isBuyInEvent }
                game.record(first ? .buyIn : kind, for: pid, amount: a, in: context)
                haptic(.medium); dismiss()
            } label: { Text("Add \(Money.parse(amount).map { Fmt.money($0) } ?? "")") }
                .modifier(ProminentAction())
                .disabled((Money.parse(amount) ?? 0) <= 0)
        }
        .panel(18)
    }

    @ViewBuilder private func transfer(_ pid: UUID) -> some View {
        let others = game.seats.filter { $0.cashedOutAt == nil && $0.player?.id != pid }
        VStack(alignment: .leading, spacing: 12) {
            Text("\(seat.player?.displayName ?? "They") take chips straight from another stack and pay that player directly. The bank isn't touched.")
                .font(.ui(14, .regular)).foregroundStyle(Theme.mute)
            Text("From").overline(size: 12)
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(others) { s in
                        if let p = s.player {
                            let on = seller == p.id
                            Button { seller = p.id } label: {
                                HStack(spacing: 6) { Text(p.emoji); Text(p.displayName).font(.ui(14, .semibold)) }
                                    .padding(.horizontal, 12).padding(.vertical, 8)
                                    .background(on ? Theme.accent.opacity(0.25) : Theme.raise, in: Capsule())
                                    .overlay(Capsule().strokeBorder(on ? Theme.accent : .clear, lineWidth: 1.5))
                            }
                            .buttonStyle(.plain).foregroundStyle(Theme.ink)
                        }
                    }
                }
            }
            .scrollIndicators(.hidden)
            AmountField(title: "Value of chips", text: $amount, prefix: Fmt.symbol)
            Button {
                guard let a = Money.parse(amount), a > 0, let from = seller else { return }
                game.transferChips(amount: a, from: from, to: pid, in: context)
                haptic(.medium); dismiss()
            } label: { Text("Record transfer") }
                .modifier(ProminentAction())
                .disabled(seller == nil || (Money.parse(amount) ?? 0) <= 0)
        }
        .panel(18)
    }

    @ViewBuilder private func cashOut() -> some View {
        let r = game.ratio
        let seatedIds = Set(game.seats.filter { $0.cashedOutAt == nil }.compactMap { $0.player?.id })
        let candidates = roster.filter { !seatedIds.contains($0.id) }
        VStack(alignment: .leading, spacing: 12) {
            Text("Leaving early? Count their stack. The game and the clock carry on for everyone else.")
                .font(.ui(14, .regular)).foregroundStyle(Theme.mute)
            AmountField(title: r.isIdentity ? "Stack value" : "Chip count", text: $chips, prefix: r.isIdentity ? Fmt.symbol : nil, suffix: r.isIdentity ? nil : "chips")
            if let set = game.chipSet {
                Button { counting = true } label: { Label("Count by colour", systemImage: "circle.grid.3x3.fill") }.buttonStyle(LinkButton())
                    .sheet(isPresented: $counting) {
                        ChipCounter(title: "\(seat.player?.displayName ?? "Player")'s stack", set: set, ratio: r, counts: seat.chipCounts) { counts, total in
                            seat.chipCounts = counts
                            chips = Money.string(total)
                        }
                    }
            }
            if !r.isIdentity, let c = Money.parse(chips) {
                Text("= \(Fmt.money(r.money(forChips: c)))").font(.ui(15, .semibold)).foregroundStyle(Theme.mute)
            }
            Toggle("Someone's taking their seat", isOn: $swapIn.animation(.snappy)).font(.ui(15, .semibold)).foregroundStyle(Theme.ink).tint(Theme.red)
            if swapIn {
                Text("Who's sitting in?").overline(size: 11)
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(candidates) { p in
                            let on = newcomerId == p.id
                            Button { newcomerId = p.id; newcomerName = "" } label: {
                                HStack(spacing: 6) { Text(p.emoji); Text(p.displayName).font(.ui(14, .semibold)) }
                                    .padding(.horizontal, 12).padding(.vertical, 8)
                                    .background(on ? Theme.red.opacity(0.3) : Theme.raise, in: Capsule())
                                    .overlay(Capsule().strokeBorder(on ? Theme.red : .clear, lineWidth: 1.5))
                            }
                            .buttonStyle(.plain).foregroundStyle(Theme.ink)
                        }
                    }
                }
                .scrollIndicators(.hidden)
                TextField("…or type a new player's name", text: $newcomerName)
                    .font(.ui(15, .medium)).foregroundStyle(Theme.ink).field()
                    .onChange(of: newcomerName) { _, v in if !v.isEmpty { newcomerId = nil } }
                Picker("How", selection: $takeOver) {
                    Text("Takes over their chips").tag(true)
                    Text("Fresh \(Fmt.money(game.baseBuyIn)) buy-in").tag(false)
                }
                .pickerStyle(.segmented)
                Text(takeOver ? "The new player pays the leaver directly for the whole stack. The bank isn't touched."
                              : "The leaver cashes out to the bank and the new player buys in from the bank.")
                    .font(.ui(12, .regular)).foregroundStyle(Theme.faint)
            }
            Button(role: .destructive) {
                guard let c = Money.parse(chips), c >= 0 else { return }
                if swapIn, let newcomer = resolveNewcomer() {
                    game.replace(seat, chips: c, with: newcomer, takeOver: takeOver, freshBuyIn: true, in: context)
                } else {
                    game.cashOut(seat, chips: c, in: context)
                }
                haptic(.medium); dismiss()
            } label: { Text(swapIn ? "Swap seat" : "Cash out & leave table") }
                .buttonStyle(PrimaryButton(tint: swapIn ? Theme.red : Theme.warn))
                .disabled(Money.parse(chips) == nil || (swapIn && newcomerId == nil && newcomerName.trimmingCharacters(in: .whitespaces).isEmpty))
        }
        .panel(18)
    }

    private func resolveNewcomer() -> Player? {
        if let id = newcomerId { return roster.first { $0.id == id } }
        let n = newcomerName.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty else { return nil }
        if let p = roster.first(where: { $0.name.caseInsensitiveCompare(n) == .orderedSame }) { return p }
        let p = Player(name: n)
        context.insert(p)
        return p
    }
}

struct TransactionRow: View {
    var t: LedgerTransaction
    var ratioNote: String?
    var name: String? = nil
    var body: some View {
        let isIn = t.kind.isInvestment
        let isAdj = t.kind == .forceCloseAdjustment
        HStack(spacing: 12) {
            Image(systemName: isAdj ? "scale.3d" : t.kind.isCashOut ? "arrow.up.right" : "arrow.down.left")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(isAdj ? Theme.amber : isIn ? Theme.redLight : Theme.mint)
                .frame(width: 30, height: 30)
                .background((isAdj ? Theme.amber : isIn ? Theme.red : Theme.mint).opacity(0.15), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(name.map { "\($0) · \(t.kind.label)" } ?? t.kind.label).font(.ui(15, .semibold)).foregroundStyle(Theme.ink).lineLimit(1)
                Text([t.timestamp.formatted(date: .omitted, time: .shortened), t.note].compactMap { $0 }.joined(separator: " · "))
                    .font(.ui(12, .regular)).foregroundStyle(Theme.faint).lineLimit(2)
            }
            Spacer()
            Text(isAdj ? Fmt.money(t.amount, signed: true) : Fmt.money(t.amount)).font(.ui(16, .bold)).foregroundStyle(isAdj ? Theme.amber : Theme.ink)
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .contentShape(Rectangle())
    }
}

struct AddPlayerSheet: View {
    @Bindable var game: GameSession
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(filter: #Predicate<Player> { $0.isArchived == false }, sort: \Player.name) private var roster: [Player]
    @State private var name = ""
    @State private var buyIn = true

    var body: some View {
        let seatedIds = Set(game.seats.compactMap { $0.player?.id })
        let available = roster.filter { !seatedIds.contains($0.id) }
        SheetScaffold(title: "Add player", subtitle: "Someone joining late? Seat them here.") {
            HStack(spacing: 10) {
                TextField("New player or guest", text: $name).font(.ui(16, .medium)).foregroundStyle(Theme.ink).onSubmit(addNew)
                Button("Add", action: addNew).buttonStyle(LinkButton()).disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .field()
            Toggle("Log a \(Fmt.money(game.baseBuyIn)) buy-in", isOn: $buyIn).font(.ui(15, .medium)).foregroundStyle(Theme.ink).tint(Theme.accent).panel(16)
            if !available.isEmpty { SectionHeader("From your roster") }
            ForEach(available) { p in
                Button { seat(p) } label: {
                    HStack(spacing: 12) {
                        Avatar(emoji: p.emoji, size: 40)
                        Text(p.displayName).font(.ui(17, .semibold)).foregroundStyle(Theme.ink)
                        Spacer()
                        Image(systemName: "plus.circle.fill").font(.system(size: 22)).foregroundStyle(Theme.accent)
                    }
                    .panel(14)
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func addNew() {
        let n = name.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty else { return }
        let p = roster.first { $0.name.caseInsensitiveCompare(n) == .orderedSame } ?? {
            let p = Player(name: n); context.insert(p); return p
        }()
        seat(p)
    }

    private func seat(_ p: Player) {
        game.addPlayer(p, buyIn: buyIn, in: context)
        haptic(.medium)
        dismiss()
    }
}
