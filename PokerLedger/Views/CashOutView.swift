import SwiftUI
import SwiftData

struct CashOutView: View {
    @Bindable var game: GameSession
    @Environment(\.modelContext) private var context
    @State private var forceClosing = false
    @State private var showLog = false
    @State private var actionSeat: SessionParticipation?
    @State private var editingChips = false
    @FocusState private var focused: UUID?

    var body: some View {
        let l = game.ledger
        Page {
            ScreenHeader(small: "Count every stack still on the table", title: "Cash out")
            BalanceBanner(delta: l.delta, missing: l.hasMissingCounts)
            if let set = game.chipSet {
                Button { editingChips = true } label: {
                    HStack { ChipStrip(set: set, size: 34); Spacer(); Image(systemName: "pencil").foregroundStyle(Theme.faint) }.panel(12)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Chip values. Tap to edit.")
            }
            HStack(spacing: 12) {
                Stat(label: "Bought in", value: Fmt.money(l.totalIn))
                Stat(label: "Counted", value: Fmt.money(l.totalCountedOut))
            }
            .panel(18)

            SectionHeader(title: "Stacks") {
                if !game.ratio.isIdentity {
                    Text("\(Fmt.chips(game.ratio.chips)) chips = \(Fmt.money(game.ratio.value))").font(.ui(12, .semibold)).foregroundStyle(Theme.faint)
                }
            }
            ForEach(game.seats) { seat in
                if let p = seat.player {
                    StackRow(game: game, seat: seat, player: p, totals: l.playerTotals.first { $0.id == p.id } ?? PlayerTotals(id: p.id), focused: $focused) { actionSeat = seat }
                }
            }

            let ready = !l.hasMissingCounts
            let balanced = ready && l.isBalanced && Money.toMinor(l.delta) == 0
            if balanced {
                Button { game.finalize(in: context); haptic(.heavy) } label: { Label("Close game & settle up", systemImage: "checkmark.seal.fill") }
                    .modifier(ProminentAction())
                    .padding(.top, 6)
            } else {
                Button { forceClosing = true } label: { Label("Force close…", systemImage: "scale.3d") }
                    .buttonStyle(PrimaryButton(tint: Theme.unbalanced))
                    .disabled(!ready)
                    .opacity(ready ? 1 : 0.45)
                    .padding(.top, 6)
                Text(ready ? "Can't find the difference? Force close shows exactly who absorbs it before anything is saved." : "Enter every stack first.")
                    .font(.ui(13, .regular)).foregroundStyle(Theme.faint).frame(maxWidth: .infinity)
            }
            Button { game.resumePlay(in: context) } label: { Label("Back to live table", systemImage: "arrow.uturn.backward") }
                .buttonStyle(QuietButton()).frame(maxWidth: .infinity).padding(.top, 4)
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showLog = true } label: { Image(systemName: "list.bullet.rectangle") }.accessibilityLabel("Audit log")
            }
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("Next") { advanceFocus() }
                Button("Done") { focused = nil }.bold()
            }
        }
        .sheet(isPresented: $forceClosing) { ForceCloseSheet(game: game) }
        .sheet(item: $actionSeat) { seat in PlayerActionSheet(game: game, seat: seat) }
        .sheet(isPresented: $editingChips) {
            ChipSetEditor(set: Binding(get: { game.chipSet ?? ChipSet.saved }, set: { game.chipSet = $0; context.saveQuietly() }),
                          unitLabel: game.ratio.isIdentity ? "in \(Fmt.symbol)" : "in chips")
        }
        .sheet(isPresented: $showLog) { AuditLogView(game: game) }
    }

    private func advanceFocus() {
        let ids = game.seats.filter { $0.cashedOutAt == nil }.map(\.id)
        guard let cur = focused, let i = ids.firstIndex(of: cur) else { focused = ids.first; return }
        focused = i + 1 < ids.count ? ids[i + 1] : nil
    }
}

struct StackRow: View {
    var game: GameSession
    @Bindable var seat: SessionParticipation
    var player: Player
    var totals: PlayerTotals
    var focused: FocusState<UUID?>.Binding
    var open: () -> Void = {}
    @Environment(\.modelContext) private var context
    @State private var text = ""
    @State private var counting = false

    var body: some View {
        let left = seat.cashedOutAt != nil
        let r = game.ratio
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Button(action: open) {
                    HStack(spacing: 12) {
                        Avatar(emoji: player.emoji, size: 42, dimmed: left)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 4) {
                                Text(player.displayName).font(.ui(17, .bold)).foregroundStyle(Theme.ink)
                                Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold)).foregroundStyle(Theme.faint)
                            }
                            Text("In for \(Fmt.money(totals.invested)) · \(totals.buyInCount)x · \(Fmt.duration(game.seatDuration(seat)))").font(.ui(13, .regular)).foregroundStyle(Theme.faint)
                        }
                    }
                }
                .buttonStyle(.plain)
                .accessibilityHint("Edit buy-ins and cash-outs")
                Spacer()
                if !totals.missingCount {
                    VStack(alignment: .trailing, spacing: 0) {
                        Text(Fmt.money(totals.countedNet, signed: true)).font(.display(20)).foregroundStyle(Theme.tone(totals.countedNet))
                            .contentTransition(.numericText())
                        Text("net").overline(Theme.faint, size: 10)
                    }
                }
            }
            if left {
                HStack {
                    Pill(text: "Cashed out early", color: Theme.faint)
                    Spacer()
                    Text(Fmt.money(totals.cashedOut)).font(.ui(16, .bold)).foregroundStyle(Theme.mute)
                }
            } else {
                HStack(spacing: 10) {
                    HStack(spacing: 8) {
                        if r.isIdentity { Text(Fmt.symbol).font(.ui(17, .semibold)).foregroundStyle(Theme.faint) }
                        TextField(r.isIdentity ? "Stack value" : "Chip count", text: $text)
                            .keyboardType(.decimalPad)
                            .font(.display(20)).foregroundStyle(Theme.ink)
                            .focused(focused, equals: seat.id)
                        if !r.isIdentity { Text("chips").font(.ui(14, .semibold)).foregroundStyle(Theme.faint) }
                    }
                    .field()
                    if let set = game.chipSet {
                        Button { counting = true } label: {
                            MiniChip(color: set.last?.color ?? .red, value: "", size: 30)
                                .overlay(Image(systemName: "plus.forwardslash.minus").font(.system(size: 11, weight: .heavy)).foregroundStyle((set.last?.color ?? .red).ink))
                                .padding(6).background(Theme.raise, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                        .accessibilityLabel("Count \(player.displayName)'s chips by colour")
                    }
                    if !r.isIdentity, let c = Money.parse(text) {
                        Text("= \(Fmt.money(r.money(forChips: c)))").font(.ui(15, .bold)).foregroundStyle(Theme.mute).fixedSize()
                    }
                }
                if totals.cashedOut > 0 {
                    Text("Plus \(Fmt.money(totals.cashedOut)) already taken off the table").font(.ui(12, .regular)).foregroundStyle(Theme.faint)
                }
            }
        }
        .panel(16)
        .sheet(isPresented: $counting) {
            if let set = game.chipSet {
                ChipCounter(title: "\(player.displayName)'s stack", set: set, ratio: r, counts: seat.chipCounts) { counts, total in
                    seat.chipCounts = counts
                    text = Money.string(total)
                }
            }
        }
        .onAppear { text = seat.endingChips ?? "" }
        .onChange(of: text) { _, v in
            let trimmed = v.trimmingCharacters(in: .whitespaces)
            let parsed = Money.parse(trimmed)
            let newValue = trimmed.isEmpty ? nil : parsed.map(Money.string)
            if seat.endingChips != newValue { seat.endingChips = newValue; context.saveQuietly() }
        }
    }
}

// MARK: Force close

struct ForceCloseSheet: View {
    @Bindable var game: GameSession
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var plan = ForceClosePlan(scope: .winners)
    @State private var ready = false

    var body: some View {
        let l = game.ledger
        let giving = l.delta < 0           // chips missing → bank holds spare cash to hand back
        let outcome = Result(catching: { try l.forceClose(plan) })
        SheetScaffold(title: "Force close",
                      subtitle: giving
                        ? "\(Fmt.money(-l.delta)) fewer chips were counted than were bought in, so the bank is holding \(Fmt.money(-l.delta)) spare. Who gets it?"
                        : "\(Fmt.money(l.delta)) more chips were counted than were bought in, so there isn't enough to pay everyone. Who takes less?") {
            VStack(spacing: 8) {
                ForEach(ForceCloseScope.allCases) { scope in
                    let reason = l.unavailableReason(scope)
                    let on = plan.scope == scope
                    Button {
                        haptic(.soft)
                        withAnimation(.snappy) { plan.scope = scope }
                    } label: {
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: on ? "largecircle.fill.circle" : "circle")
                                .font(.system(size: 20)).foregroundStyle(on ? Theme.accent : Theme.faint)
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(title(scope, giving: giving)).font(.ui(16, .bold)).foregroundStyle(Theme.ink)
                                    if scope == recommended(giving) { Pill(text: "Usual", color: Theme.profit) }
                                }
                                Text(reason ?? detail(scope, giving: giving)).font(.ui(13, .regular))
                                    .foregroundStyle(reason == nil ? Theme.mute : Theme.unbalanced)
                                    .multilineTextAlignment(.leading)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(14)
                        .background(on ? Theme.accent.opacity(0.14) : Theme.panel, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(on ? Theme.accent.opacity(0.7) : Theme.border, lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .disabled(reason != nil && scope != .everyone)
                    .opacity(reason != nil && scope != .everyone ? 0.5 : 1)
                }
            }

            if plan.scope.supportsWeighting {
                Picker("Split", selection: $plan.weighting) {
                    Text(plan.scope == .everyone ? "By buy-ins" : plan.scope == .winners ? "By winnings" : "By losses").tag(ForceCloseWeighting.proportional)
                    Text("Equally").tag(ForceCloseWeighting.equal)
                }
                .pickerStyle(.segmented)
            }
            if plan.scope == .specificPlayer {
                ScrollView(.horizontal) {
                    HStack(spacing: 8) {
                        ForEach(game.seats) { s in
                            if let p = s.player {
                                let on = plan.playerId == p.id
                                Button { plan.playerId = p.id } label: {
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
            }

            SectionHeader("Preview")
            switch outcome {
            case .success(let o):
                preview(l, o)
                Button {
                    game.applyForceClose(plan, outcome: o, summary: summary(o, giving: giving), in: context)
                    haptic(.heavy)
                    dismiss()
                } label: { Label("Force close game", systemImage: "lock.fill") }
                    .buttonStyle(PrimaryButton(tint: Theme.unbalanced))
                Text("Each player's real count is kept next to the adjustment. Reopen the game later and the adjustment is removed and checked again.")
                    .font(.ui(12, .regular)).foregroundStyle(Theme.faint)
            case .failure(let e):
                Text((e as? LocalizedError)?.errorDescription ?? e.localizedDescription)
                    .font(.ui(15, .regular)).foregroundStyle(Theme.unbalanced).panel(16)
            }
        }
        .onAppear {
            guard !ready else { return }
            ready = true
            if let prior = game.forceClose?.plan, l.unavailableReason(prior.scope) == nil { plan = prior }
            else { plan = ForceClosePlan(scope: l.unavailableReason(recommended(giving)) == nil ? recommended(giving) : .everyone) }
        }
    }

    private func recommended(_ giving: Bool) -> ForceCloseScope { giving ? .losers : .winners }

    private func title(_ s: ForceCloseScope, giving: Bool) -> String {
        switch s {
        case .winners: giving ? "Bonus to the winners" : "Winners take less"
        case .losers: giving ? "Refund the losers" : "Losers pay extra"
        case .everyone: giving ? "Share it with everyone" : "Everyone chips in"
        case .specificPlayer: giving ? "Give it to one player" : "One player covers it"
        case .house: giving ? "Keep it for the house" : "House covers it"
        }
    }

    private func detail(_ s: ForceCloseScope, giving: Bool) -> String {
        switch s {
        case .winners: giving ? "Winners get a little extra on top of their payout." : "Comes off the winners' payouts, so losers pay exactly what they lost. Nobody drops below break-even."
        case .losers: giving ? "Cuts what losers owe. Nobody is refunded past break-even." : "Added to what the losers owe."
        case .everyone: giving ? "Every seat gets a share." : "Every seat pays a share."
        case .specificPlayer: giving ? "For example, the player whose chips rolled under the couch." : "For example, someone who pocketed chips or missed logging a rebuy."
        case .house: giving ? "Logged as rake, food and drinks. Shows up in settle-up as \"House / Rake\"." : "The host tops up the difference. Shows up in settle-up as \"House / Rake\"."
        }
    }

    private func summary(_ o: ForceCloseOutcome, giving: Bool) -> String {
        var s = "Force close: \(Fmt.money(o.delta, signed: true)) · \(title(plan.scope, giving: giving))"
        if plan.scope.supportsWeighting { s += plan.weighting == .equal ? ", equally" : ", proportionally" }
        return s
    }

    private func preview(_ l: GameLedger, _ o: ForceCloseOutcome) -> some View {
        VStack(spacing: 0) {
            ForEach(l.playerTotals) { t in
                let adj = o.adjustments[t.id] ?? 0
                HStack {
                    Text(game.name(for: t.id)).font(.ui(15, .semibold)).foregroundStyle(Theme.ink).lineLimit(1)
                    Spacer()
                    Text(Fmt.money(t.countedNet, signed: true)).font(.ui(13, .medium)).foregroundStyle(Theme.faint)
                    if adj != 0 {
                        Text(Fmt.money(adj, signed: true)).font(.ui(13, .bold)).foregroundStyle(Theme.unbalanced)
                            .padding(.horizontal, 6).padding(.vertical, 2).background(Theme.unbalanced.opacity(0.14), in: Capsule())
                    }
                    Image(systemName: "arrow.right").font(.system(size: 10, weight: .bold)).foregroundStyle(Theme.faint)
                    Text(Fmt.money(t.countedNet + adj, signed: true)).font(.ui(15, .bold)).foregroundStyle(Theme.tone(t.countedNet + adj))
                        .frame(minWidth: 70, alignment: .trailing)
                }
                .padding(.horizontal, 14).padding(.vertical, 10)
                Divider().overlay(Theme.line)
            }
            if o.houseAmount != 0 {
                HStack {
                    Text("House / Rake").font(.ui(15, .semibold)).foregroundStyle(Theme.amber)
                    Spacer()
                    Text(Fmt.money(o.houseAmount, signed: true)).font(.ui(15, .bold)).foregroundStyle(Theme.amber)
                }
                .padding(.horizontal, 14).padding(.vertical, 10)
            }
        }
        .panel(4)
    }
}
