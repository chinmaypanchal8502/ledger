# Setting up Ledger for a new person (instructions for Claude)

Ledger is a SwiftUI home-poker ledger for iPhone (iOS 18+). It needs a Mac, Xcode 26 or newer, an iPhone, a USB cable and any Apple ID. Claude chat on the web or on a phone can't do this, so use Claude Code on the Mac.

Work through these steps with the user, one at a time. The user does every sign-in, Trust and Developer Mode step themselves. Never ask for a password.

0. `git clone` this repo and work inside it.
1. Check that Xcode is installed (`xcodebuild -version`). If it isn't, the user installs it from the App Store, opens it once and lets it install the iOS platform. If a build says the platform is missing, run `xcodebuild -downloadPlatform iOS`.
2. The user adds their Apple ID in Xcode > Settings > Accounts, plugs in the iPhone, taps Trust, and turns on Settings > Privacy & Security > Developer Mode on the phone.
3. Find their team ID: `defaults read com.apple.dt.Xcode | grep -B3 -A3 teamID`.
4. Find the phone: `xcrun devicectl list devices`. Then build, using their team and a bundle ID of their own:
   `xcodebuild -project PokerLedger.xcodeproj -scheme PokerLedger -configuration Release -destination 'generic/platform=iOS' -derivedDataPath build DEVELOPMENT_TEAM=<TEAM_ID> PRODUCT_BUNDLE_IDENTIFIER=com.<name>.ledger -allowProvisioningUpdates -allowProvisioningDeviceRegistration build`
5. Install the app: `xcrun devicectl device install app --device <UDID> build/Build/Products/Release-iphoneos/PokerLedger.app`
6. Launch it. On first launch the user may need to go to Settings > General > VPN & Device Management > Trust. Then run `xcrun devicectl device process launch --device <UDID> <bundle id>`.
7. Tell the user: an app installed with a free Apple ID expires after 7 days, and running steps 4–5 again renews it. Their data stays on the phone.

## Turning on iCloud sync (paid Apple Developer account only)
Apple doesn't allow personal (free) teams to use iCloud. With a paid account, add these two settings to the build in step 4:
`CODE_SIGN_ENTITLEMENTS=PokerLedger.entitlements SWIFT_ACTIVE_COMPILATION_CONDITIONS='$(inherited) ICLOUD'`
and change the container in `PokerLedger.entitlements` and `PokerLedgerApp.cloudContainerID` to `iCloud.<their bundle id>`. Settings > iCloud sync in the app then shows "Syncing with iCloud".

## Developing
- Engine tests: `swift test` (the pure money engine in `PokerLedger/Engine` is also a Swift package).
- Simulator with demo data: build for a simulator and launch with the `-demo` argument.

If something fails:
- "Signing requires a development team": the Apple ID isn't added in Xcode, or `DEVELOPMENT_TEAM` is wrong.
- "Bundle identifier is not available": choose a more unique bundle ID.
- "Maximum number of apps": a free Apple ID can only have 3 sideloaded apps on a phone at once, so the user removes one.
