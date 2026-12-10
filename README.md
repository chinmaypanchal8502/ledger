# Ledger

A free money ledger for home poker games, for iPhone. One phone runs the table: buy-ins, rebuys, players leaving or swapping seats mid-game, chip counts at the end, and who pays whom. Data stays on your phone, or in your own iCloud.

## What it does
- **Live table:** one tap per buy-in, with an undo. Shows each player's buy-ins, the pot and a game clock.
- **Mid-game changes:** a player can leave and cash out, someone new can take their seat (taking over their chips or buying in fresh), players can sell chips to each other, and any amount can be edited later.
- **Chips by colour:** set the chips before the game (usually red 10, green 20, blue 50, black 100, white 500) and count each stack colour by colour.
- **Cash-out:** checks the chips counted against the money in. If they don't match, **force close** spreads the difference in whole rupees.
- **Settle up:** the fewest payments needed. Each one has a UPI **Pay** button, and the summary can be shared to the group chat.
- **Players:** lifetime results, a leaderboard, and merging duplicate players.
- **Variants:** 28 home-game variants with their rules, plus your own house games.
- **Backup:** a JSON file you can export and restore, plus iCloud sync (which needs a paid Apple developer account; see below).

Money is calculated exactly: totals are always worked out again from the transaction log. The money logic has unit tests (`swift test`).

## Setting it up
You need a Mac with Xcode 26 or newer, an iPhone on iOS 18+, a USB cable, an Apple ID and Claude Code. Open **Claude Code** on the Mac and paste:

> Set up this app on my iPhone, following its CLAUDE.md: https://github.com/chinmaypanchal8502/ledger

If you use a free Apple ID, the app has to be reinstalled every 7 days. Your data stays on the phone.

Not affiliated with any casino or poker site. This app is for keeping track among friends, not for gambling.
