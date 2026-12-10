import SwiftUI
import SwiftData

@main
struct PokerLedgerApp: App {
    @State private var router = Router()
    @State private var showSplash = true

    var body: some Scene {
        WindowGroup {
            ZStack {
                Theme.bg.ignoresSafeArea()
                RootView()
                if showSplash { SplashView().transition(.opacity.combined(with: .scale(scale: 1.12))).zIndex(10) }
            }
            .environment(router)
            .preferredColorScheme(.dark)
            .tint(Theme.accent)
            .task {
                try? await Task.sleep(for: .seconds(1.6))
                withAnimation(.easeOut(duration: 0.5)) { showSplash = false }
            }
        }
        .modelContainer(Self.container)
    }

    static let cloudContainerID = "iCloud.com.chinmay.pokerledger"

    /// Syncs through the user's private iCloud database. Falls back to on-device only if CloudKit
    /// can't start (no entitlement, e.g. a free signing team), so the app always opens.
    static let container: ModelContainer = {
        let schema = Schema([Player.self, GameSession.self, SessionParticipation.self, LedgerTransaction.self, HouseGame.self])
        #if ICLOUD
        let local = ProcessInfo.processInfo.arguments.contains("-noCloud")
        #else
        let local = true   // built without the iCloud entitlement (see README: "Turning on iCloud sync")
        #endif
        if !local, let c = try? ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, cloudKitDatabase: .private(cloudContainerID))) {
            SyncState.cloudEnabled = true
            return c
        }
        SyncState.cloudEnabled = false
        return try! ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, cloudKitDatabase: .none))
    }()
}

enum SyncState {
    nonisolated(unsafe) static var cloudEnabled = false
}

@Observable final class Router {
    var tab: AppTab = .games
    var games = NavigationPath()
    var players = NavigationPath()
    var showsBar: Bool { games.isEmpty && players.isEmpty }
}

enum AppTab: String, CaseIterable {
    case games, players, variants, settings
    var icon: String {
        switch self {
        case .games: "suit.spade.fill"
        case .variants: "suit.diamond.fill"
        case .players: "suit.heart.fill"
        case .settings: "suit.club.fill"
        }
    }
    var label: String { rawValue.capitalized }
}

struct RootView: View {
    @Environment(Router.self) private var router
    @Environment(\.modelContext) private var context
    var body: some View {
        ZStack(alignment: .bottom) {
            Group {
                switch router.tab {
                case .games: GamesTab()
                case .variants: VariantsTab()
                case .players: PlayersTab()
                case .settings: SettingsTab()
                }
            }
            .id(router.tab)
            .transition(.asymmetric(insertion: .opacity.combined(with: .offset(y: 10)), removal: .opacity))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            if router.showsBar {
                LinearGradient(colors: [Theme.bg.opacity(0), Theme.bg.opacity(0.85)], startPoint: .top, endPoint: .bottom)
                    .frame(height: 130).ignoresSafeArea().allowsHitTesting(false)
                FloatingBar().transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.spring(response: 0.38, dampingFraction: 0.85), value: router.showsBar)
        #if DEBUG
        .task { if ProcessInfo.processInfo.arguments.contains("-demo") { DemoData.load(into: context) } }
        #endif
    }
}

struct FloatingBar: View {
    @Environment(Router.self) private var router
    @Namespace private var ns
    var body: some View {
        let items = HStack(spacing: 0) {
            ForEach(AppTab.allCases, id: \.self) { t in
                let on = router.tab == t
                Button {
                    haptic(.soft)
                    withAnimation(.spring(response: 0.38, dampingFraction: 0.82)) { router.tab = t }
                } label: {
                    VStack(spacing: 3) {
                        Image(systemName: t.icon).font(.system(size: 19, weight: on ? .semibold : .regular)).frame(height: 22)
                        Text(t.label).font(.ui(10.5, on ? .bold : .medium))
                    }
                    .foregroundStyle(on ? Color.white : Theme.mute.opacity(0.85))
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background {
                        if on {
                            Capsule().fill(LinearGradient(colors: [Theme.red, Theme.redDeep], startPoint: .top, endPoint: .bottom))
                                .overlay(Capsule().strokeBorder(Color.white.opacity(0.2), lineWidth: 1))
                                .matchedGeometryEffect(id: "sel", in: ns)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(t.label)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(5)
        Group {
            items
                .background(Color(hex: 0x111114).opacity(0.94), in: Capsule())
                .overlay(Capsule().strokeBorder(Color.white.opacity(0.12), lineWidth: 1))
                .shadow(color: .black.opacity(0.6), radius: 20, y: 10)
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 4)
    }
}

struct SplashView: View {
    @State private var drop = false
    @State private var textIn = false
    var body: some View {
        ZStack {
            FeltBackground()
            VStack(spacing: 30) {
                HStack(spacing: -18) {
                    PokerChip(value: "♠", color: Theme.chipBlack, size: 84).rotationEffect(.degrees(drop ? -12 : -40))
                    PokerChip(value: "♥", color: Theme.chipRed, size: 96).offset(y: drop ? -10 : -40).zIndex(1)
                    PokerChip(value: "♣", color: Theme.chipGray, size: 84).rotationEffect(.degrees(drop ? 12 : 40))
                }
                .scaleEffect(drop ? 1 : 0.7).opacity(drop ? 1 : 0)
                VStack(spacing: 10) {
                    Text("LEDGER").font(.system(size: 34, weight: .bold, design: .serif)).tracking(12)
                    Text("Every buy-in. Every chip. Settled.").font(.ui(17, .regular)).foregroundStyle(Theme.ink.opacity(0.8))
                }
                .opacity(textIn ? 1 : 0).offset(y: textIn ? 0 : 8)
            }
        }
        .onAppear {
            withAnimation(.spring(response: 0.9, dampingFraction: 0.7)) { drop = true }
            withAnimation(.easeOut(duration: 0.6).delay(0.5)) { textIn = true }
        }
        .accessibilityHidden(true)
    }
}
