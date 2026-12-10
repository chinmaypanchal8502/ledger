// swift-tools-version:5.9
// Lets the ledger engine (the same files the app compiles) run under `swift test` on the Mac.
import PackageDescription

let package = Package(
    name: "LedgerCore",
    platforms: [.macOS(.v14), .iOS(.v17)],
    targets: [
        .target(name: "LedgerCore", path: "PokerLedger/Engine"),
        .testTarget(name: "LedgerCoreTests", dependencies: ["LedgerCore"], path: "Tests/LedgerCoreTests"),
    ]
)
