import Foundation

/// A poker variant your group could pick up. Rules are the common home-game versions;
/// every table tweaks them, so each card says what to agree on before the first deal.
struct Variant: Identifiable, Hashable {
    enum Family: String, CaseIterable {
        case holdem = "Hold'em", omaha = "Omaha", stud = "Stud", draw = "Draw", wild = "Wild & home"
        var suit: String {
            switch self { case .holdem: "♠"; case .omaha: "♥"; case .stud: "♣"; case .draw: "♦"; case .wild: "🃏" }
        }
    }

    var id: String
    var name: String
    var family: Family
    var oneLiner: String
    var players: String
    var cards: String
    var steps: [String]
    var winning: String
    var whyHome: String
    /// 1 = calm, 5 = chaos (big pots, lots of rebuys).
    var action: Int
    var agreeFirst: String? = nil
    var tags: [String] = []
}

enum VariantCatalog {
    /// What your group already plays, pre-ticked on first launch.
    static let yours: Set<String> = ["nlh", "pineapple", "plo4", "plo5"]

    static let all: [Variant] = [
        // MARK: Hold'em family
        Variant(id: "nlh", name: "No-Limit Hold'em", family: .holdem,
                oneLiner: "Two cards each, five shared, bet anything.",
                players: "2–10", cards: "2 hole · 5 board",
                steps: ["Post small and big blinds.", "Deal 2 cards face down to each player, then bet.", "Flop (3 cards), bet. Turn (1), bet. River (1), bet.", "Any bet size up to your whole stack."],
                winning: "Best five-card hand from any mix of your 2 and the 5 on the board.",
                whyHome: "Everyone knows it, so it's the default between stranger games.", action: 3),

        Variant(id: "pineapple", name: "Pineapple", family: .holdem,
                oneLiner: "Hold'em with three cards — throw one away before the flop.",
                players: "2–8", cards: "3 dealt, keep 2",
                steps: ["Deal 3 hole cards each.", "Bet pre-flop, then everyone discards one card face down.", "Play the rest exactly like Hold'em."],
                winning: "Best five from your 2 kept cards and the board.",
                whyHome: "Bigger starting hands mean more players see flops.", action: 3, tags: ["Discard"]),

        Variant(id: "crazypine", name: "Crazy Pineapple", family: .holdem,
                oneLiner: "Keep all three cards through the flop, then discard.",
                players: "2–8", cards: "3 dealt, keep 2 after flop",
                steps: ["Deal 3 hole cards each and bet.", "Deal the flop and bet with all 3 cards in hand.", "Everyone discards one card before the turn.", "Turn and river as Hold'em."],
                winning: "Best five from your 2 kept cards and the board.",
                whyHome: "The flop hits everyone harder — lots of draws and big turn bets.", action: 4, tags: ["Discard"]),

        Variant(id: "lazypine", name: "Lazy Pineapple", family: .holdem,
                oneLiner: "Keep all three to showdown, use at most two.",
                players: "2–8", cards: "3 hole, use 0–2",
                steps: ["Deal 3 hole cards each.", "Play Hold'em betting rounds with no discard.", "At showdown, use any two (or fewer) of your three cards."],
                winning: "Best five from up to 2 of your 3 cards plus the board.",
                whyHome: "No discard decisions — easy for newer players, still lots of action.", action: 3,
                tags: ["Also called Tahoe"]),

        Variant(id: "irish", name: "Irish", family: .holdem,
                oneLiner: "Starts like Omaha, finishes like Hold'em.",
                players: "2–9", cards: "4 dealt, keep 2 after flop",
                steps: ["Deal 4 hole cards and bet.", "Flop and bet.", "Everyone discards two cards.", "Turn and river; play the rest as Hold'em."],
                winning: "Best five from your 2 kept cards and the board, any combination.",
                whyHome: "A perfect bridge for players who like PLO but want Hold'em showdowns.", action: 4, tags: ["Discard"]),

        Variant(id: "shortdeck", name: "Short Deck (6+)", family: .holdem,
                oneLiner: "Hold'em with all 2s to 5s removed.",
                players: "2–6", cards: "36-card deck · 2 hole",
                steps: ["Remove every 2, 3, 4 and 5.", "Deal and bet like Hold'em, usually with antes and a button blind.", "A-6-7-8-9 counts as a straight."],
                winning: "Best five cards; a flush beats a full house because flushes are rarer.",
                whyHome: "Monster hands every few deals — great for 5–6 player nights.", action: 5,
                agreeFirst: "Does trips beat a straight? Most tables say yes.", tags: ["36 cards"]),

        Variant(id: "bomb", name: "Double Board Bomb Pot", family: .holdem,
                oneLiner: "Everyone antes big, no pre-flop betting, two boards.",
                players: "3–10", cards: "2 or 4 hole · 2 boards",
                steps: ["Everyone puts in the agreed ante (e.g. one big blind ×5).", "Deal hole cards and go straight to two separate flops.", "Bet once per street; both boards run together.", "Half the pot goes to each board's winner."],
                winning: "Best hand on board one takes half; best on board two takes half. Scoop both to win it all.",
                whyHome: "Run one an orbit to wake the table up — guaranteed big pot.", action: 5,
                agreeFirst: "Hold'em (2 cards) or PLO (4 cards) bomb pots? How often — once per orbit is common.", tags: ["Split pot", "Bomb pot"]),

        // MARK: Omaha family
        Variant(id: "plo4", name: "Pot-Limit Omaha", family: .omaha,
                oneLiner: "Four cards, use exactly two, bet up to the pot.",
                players: "2–9", cards: "4 hole · 5 board",
                steps: ["Blinds, then 4 hole cards each.", "Same streets as Hold'em.", "Max bet is the size of the pot."],
                winning: "Exactly 2 of your hole cards + exactly 3 from the board.",
                whyHome: "The action game — big draws, big pots.", action: 4, tags: ["PLO"]),

        Variant(id: "plo5", name: "Five-Card Omaha", family: .omaha,
                oneLiner: "PLO with five hole cards.",
                players: "2–8", cards: "5 hole · 5 board",
                steps: ["Blinds, then 5 hole cards each.", "Pot-limit betting through four streets."],
                winning: "Exactly 2 hole cards + exactly 3 board cards.",
                whyHome: "Even more equity runs close — fewer folds, wilder runouts.", action: 5, tags: ["PLO-5"]),

        Variant(id: "bigo", name: "Big O", family: .omaha,
                oneLiner: "Five-card Omaha, split high and low.",
                players: "2–8", cards: "5 hole · 5 board",
                steps: ["Deal 5 hole cards; pot-limit betting.", "At showdown, the pot splits between best high and best qualifying low."],
                winning: "High: best Omaha hand. Low: five unpaired cards 8 or lower (A-2-3-4-5 is best). No qualifying low? High scoops.",
                whyHome: "If you already play PLO-5, this is the next step — two ways to win every pot.", action: 5, tags: ["Split pot", "Hi-Lo"]),

        Variant(id: "plo6", name: "Six-Card Omaha", family: .omaha,
                oneLiner: "Six hole cards, use exactly two.",
                players: "2–7", cards: "6 hole · 5 board",
                steps: ["Deal 6 hole cards each.", "Pot-limit betting through four streets."],
                winning: "Exactly 2 hole cards + exactly 3 board cards.",
                whyHome: "Nuts change on every street. Keep it to 7 players or the deck runs out.", action: 5),

        Variant(id: "o8", name: "Omaha Hi-Lo", family: .omaha,
                oneLiner: "PLO where the best low takes half.",
                players: "2–9", cards: "4 hole · 5 board",
                steps: ["Play 4-card Omaha.", "At showdown split the pot: best high, best low (8 or better)."],
                winning: "Pick 2 hole + 3 board separately for high and for low — they can be different cards.",
                whyHome: "Teaches hand reading. Scooping both halves feels great.", action: 3, tags: ["Split pot", "Hi-Lo", "O8"]),

        Variant(id: "courchevel", name: "Courchevel", family: .omaha,
                oneLiner: "Five-card Omaha where the first flop card shows before you bet.",
                players: "2–8", cards: "5 hole · 5 board",
                steps: ["Deal 5 hole cards and turn the first flop card face up.", "Bet pre-flop knowing that card.", "Deal the other two flop cards, then turn and river as usual."],
                winning: "Exactly 2 hole cards + exactly 3 board cards. Often played hi-lo too.",
                whyHome: "That early card makes pre-flop decisions much more interesting.", action: 4),

        Variant(id: "drawmaha", name: "Drawmaha", family: .omaha,
                oneLiner: "Omaha plus a draw — half the pot to each.",
                players: "2–6", cards: "5 hole · 5 board",
                steps: ["Deal 5 hole cards, bet, flop, bet.", "Everyone may discard and redraw any number of hole cards.", "Turn and river as usual."],
                winning: "Half to the best Omaha hand, half to the best 5-card draw hand (your hole cards alone).",
                whyHome: "Two games in one — rewards people good at both.", action: 4, tags: ["Split pot"]),

        // MARK: Stud
        Variant(id: "stud7", name: "Seven-Card Stud", family: .stud,
                oneLiner: "No board — your cards are part up, part down.",
                players: "2–8", cards: "7 each · 4 face up",
                steps: ["Everyone antes. Deal 2 down, 1 up.", "Lowest up card makes the bring-in bet.", "Deal 3 more up cards and 1 final down card, betting after each.", "Highest showing hand acts first after 4th street."],
                winning: "Best five of your seven cards.",
                whyHome: "Reading exposed cards is a different skill — great for dealer's choice.", action: 2),

        Variant(id: "razz", name: "Razz", family: .stud,
                oneLiner: "Seven-card stud for the lowest hand.",
                players: "2–8", cards: "7 each · 4 face up",
                steps: ["Deal like Seven-Card Stud.", "Highest up card brings it in.", "Lowest showing hand acts first after 4th street."],
                winning: "Lowest five: aces low, straights and flushes don't count. A-2-3-4-5 is perfect.",
                whyHome: "Short, sweaty rounds — and anyone can win.", action: 2, tags: ["Lowball"]),

        Variant(id: "stud8", name: "Stud Hi-Lo", family: .stud,
                oneLiner: "Seven-card stud, split high and low.",
                players: "2–8", cards: "7 each",
                steps: ["Deal and bet as Seven-Card Stud."],
                winning: "Half to the best high, half to the best 8-or-better low. No low? High scoops.",
                whyHome: "Keeps more players in pots than straight stud.", action: 3, tags: ["Split pot", "Hi-Lo"]),

        Variant(id: "ftq", name: "Follow the Queen", family: .stud,
                oneLiner: "Stud where the wild card keeps changing.",
                players: "3–7", cards: "7 each",
                steps: ["Deal Seven-Card Stud.", "Queens are wild.", "The face-up card dealt right after a queen is also wild — until another queen shows."],
                winning: "Best five of seven, wild cards included. Five of a kind beats a straight flush.",
                whyHome: "Pure chaos and laughter. The wild card can flip on the last up card.", action: 5,
                agreeFirst: "If the last up card is a queen, are there no extra wilds? Most say yes.", tags: ["Wild cards"]),

        Variant(id: "baseball", name: "Baseball", family: .stud,
                oneLiner: "Stud with 3s and 9s wild and bonus 4s.",
                players: "3–7", cards: "7+ each",
                steps: ["Deal Seven-Card Stud.", "3s and 9s are wild.", "A face-up 4 earns an extra card.", "A face-up 3 means match the pot or fold (house rule)."],
                winning: "Best five cards, wilds included.",
                whyHome: "The classic kitchen-table game — huge hands, huge pots.", action: 5,
                agreeFirst: "Is the 'match the pot on a face-up 3' rule on?", tags: ["Wild cards"]),

        Variant(id: "anaconda", name: "Anaconda", family: .stud,
                oneLiner: "Pass the trash: 3 left, 2 left, 1 left, then roll out.",
                players: "3–7", cards: "7 each",
                steps: ["Deal 7 cards face down. Bet.", "Pass 3 cards left, bet. Pass 2, bet. Pass 1, bet.", "Choose your best 5 and stack them face down.", "Flip one card at a time, betting after each flip."],
                winning: "Best five-card high hand. Often played high-low with a declare.",
                whyHome: "The passing makes everyone's hands strong — trips are rubbish here.", action: 4, tags: ["Pass the trash"]),

        // MARK: Draw
        Variant(id: "draw5", name: "Five-Card Draw", family: .draw,
                oneLiner: "The original: five cards, one draw.",
                players: "2–6", cards: "5 each",
                steps: ["Antes or blinds. Deal 5 cards each, bet.", "Discard and redraw up to 5 cards (or 4 with an ace shown).", "Bet again and show down."],
                winning: "Best five-card hand.",
                whyHome: "Simple warm-up game for new players.", action: 2),

        Variant(id: "27td", name: "2-7 Triple Draw", family: .draw,
                oneLiner: "Make the worst hand in three draws.",
                players: "2–6", cards: "5 each",
                steps: ["Blinds, deal 5 cards, bet.", "Three draw rounds, betting after each."],
                winning: "Lowest hand: aces are high, straights and flushes count against you. 7-5-4-3-2 is the nuts.",
                whyHome: "Totally different instincts — great equaliser for Hold'em sharks.", action: 3, tags: ["Lowball"]),

        Variant(id: "badugi", name: "Badugi", family: .draw,
                oneLiner: "Four cards, lowest of four different suits.",
                players: "2–8", cards: "4 each",
                steps: ["Blinds, deal 4 cards, bet.", "Three draw rounds, betting after each."],
                winning: "A badugi is four cards of different suits and ranks. Lowest badugi wins (A-2-3-4 rainbow); otherwise best 3-card hand.",
                whyHome: "Easy to learn, surprisingly deep. Everyone loves saying 'badugi'.", action: 3, tags: ["Lowball"]),

        // MARK: Wild & home
        Variant(id: "guts", name: "Guts", family: .wild,
                oneLiner: "In or out at once — losers match the pot.",
                players: "3–10", cards: "2 or 3 each",
                steps: ["Everyone antes and gets 2 (or 3) cards.", "On a count of three, everyone holds a chip in their fist (in) or not (out).", "All 'in' players show; best hand takes the pot.", "Every losing 'in' player matches the pot, which carries to the next hand."],
                winning: "Highest hand among those who went in. Pairs beat high card.",
                whyHome: "Fast, loud, and pots snowball — set a cap!", action: 5,
                agreeFirst: "Cap the match (e.g. max 10× the ante) so nobody gets wiped out in one hand.", tags: ["Not strictly poker", "Pot grows"]),

        Variant(id: "ofc", name: "Open-Face Chinese", family: .wild,
                oneLiner: "Build three hands face up, scored by points.",
                players: "2–3", cards: "13 per player",
                steps: ["Deal 5 cards; place them face up into a top row (3), middle (5) and bottom (5).", "Then take one card at a time (or 3, keep 2) until all 13 are placed.", "Bottom must beat middle, middle must beat top, or you 'foul'."],
                winning: "1 point per row won, plus a bonus for sweeping. Royalties for big hands. Agree a ₹ value per point.",
                whyHome: "Perfect while waiting for more players, or heads-up at 3 am.", action: 2, tags: ["Points game"]),

        Variant(id: "chinese", name: "Chinese Poker", family: .wild,
                oneLiner: "Thirteen cards, split into three hands at once.",
                players: "2–4", cards: "13 each",
                steps: ["Deal 13 cards each.", "Secretly arrange 3 / 5 / 5 card hands (top weakest, bottom strongest).", "Reveal together and compare row by row."],
                winning: "Points per row against each opponent; bonus for a sweep.",
                whyHome: "No betting rounds — just puzzle-solving and settling points.", action: 2, tags: ["Points game"]),

        Variant(id: "indian", name: "Indian Poker", family: .wild,
                oneLiner: "One card on your forehead — everyone sees it but you.",
                players: "3–10", cards: "1 each",
                steps: ["Everyone antes and holds one card to their forehead, face out.", "One round of betting based on everyone else's cards (and their faces).", "Highest card wins."],
                winning: "Highest card. Ties split, or break by suit if agreed.",
                whyHome: "A party round between serious hands. Expect a lot of trash talk.", action: 3,
                agreeFirst: "Aces high or low?", tags: ["Blind man's bluff"]),

        Variant(id: "dealers", name: "Dealer's Choice", family: .wild,
                oneLiner: "The button picks the game each hand or orbit.",
                players: "4–8", cards: "Varies",
                steps: ["Agree a shortlist (you can tick 'We play this' on any game here).", "The dealer names the game and the stakes for that hand or orbit.", "Fixed blinds/antes keep the money consistent across games."],
                winning: "Whatever the chosen game says.",
                whyHome: "The most popular home format — everyone gets to play their favourite.", action: 4,
                agreeFirst: "Per hand or per orbit? Are wild-card games allowed?", tags: ["Format"]),
    ]

    static func find(_ id: String) -> Variant? { all.first { $0.id == id } }

    static let sources = [
        ("Pagat: Dealer's Choice and poker variants", "https://www.pagat.com/poker/variants/"),
        ("PokerNews: Best poker variants for home games", "https://www.pokernews.com/poker-home-games/best-poker-variants.htm"),
        ("Wikipedia: List of poker variants", "https://en.wikipedia.org/wiki/List_of_poker_variants"),
    ]
}
