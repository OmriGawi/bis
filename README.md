# Bis (ביס)

A tiny iPhone meal companion. Bis is a little onigiri who reminds you to eat, gently.
Tap "I ate something" and Bis eats with you; skip a meal and Bis gets hungry.

- Platform: iOS (SwiftUI, iOS 26+ Liquid Glass)
- No backend: data lives on the device

## Project layout

| Path | What it is |
| --- | --- |
| `Bis.xcodeproj` | The Xcode project, checked in. Open this. |
| `Bis/` | App source (target `Bis`, bundle id `com.omrigawi.bis`, iOS 26 minimum) |
| `BisTests/` | Unit tests (target `BisTests`, Swift Testing) |
| `.github/workflows/ci.yml` | CI: builds and runs the unit tests on every PR and every push to `main` |

The project is a plain checked-in `.xcodeproj` (no XcodeGen, no third-party packages).
`Bis/` and `BisTests/` are *synchronized folders*: any file you add to those folders,
in Xcode or in Finder, joins its target automatically, so you rarely need to edit the project file.

## Requirements

- A Mac with Xcode 26 or newer (it must include the iOS 26 SDK or newer)
- For a real device: an iPhone on iOS 26 or newer and a free Apple ID

## Open and build

```sh
git clone https://github.com/OmriGawi/bis.git
cd bis
open Bis.xcodeproj
```

In Xcode, pick the `Bis` scheme and a destination in the toolbar, then:

- **Build:** ⌘B
- **Run:** ⌘R
- **Run the unit tests:** ⌘U

## Run on the simulator

In Xcode, choose any iPhone simulator (for example *iPhone 17*) as the destination and press ⌘R.

From the terminal:

```sh
# Run the unit tests on a simulator (equivalent to what CI runs)
xcodebuild test -project Bis.xcodeproj -scheme Bis \
  -destination 'platform=iOS Simulator,name=iPhone 17'

# Build, install and launch the app on a booted simulator
xcodebuild build -project Bis.xcodeproj -scheme Bis \
  -destination 'platform=iOS Simulator,name=iPhone 17' -derivedDataPath build
xcrun simctl boot 'iPhone 17' 2>/dev/null; open -a Simulator
xcrun simctl install booted build/Build/Products/Debug-iphonesimulator/Bis.app
xcrun simctl launch booted com.omrigawi.bis
```

Use any simulator name that `xcrun simctl list devices available` shows.

## Run on your own iPhone

No paid Apple Developer account is needed; a free Apple ID works (apps signed this way expire after 7 days, just run again).

1. Xcode → Settings → Accounts → **+** → sign in with your Apple ID.
2. Select the `Bis` target → **Signing & Capabilities** → keep *Automatically manage signing* on and
   choose your **(Personal Team)** under *Team*. If Xcode says the bundle id is taken, change
   `com.omrigawi.bis` to something unique for your local build (don't commit that change).
3. Connect the iPhone with a cable (or pair it over Wi-Fi), unlock it, and trust the Mac.
4. On the iPhone, turn on **Settings → Privacy & Security → Developer Mode** and restart when asked.
5. Pick the iPhone as the destination in Xcode and press ⌘R.
6. The first time, iOS blocks the app: go to **Settings → General → VPN & Device Management**,
   tap your Apple ID under *Developer App*, and trust it. Then launch Bis again.

The signing team is left empty in the project on purpose, so each developer picks their own in Xcode.

## CI

`.github/workflows/ci.yml` runs on every pull request and every push to `main`:
it uses the default Xcode on GitHub's newest macOS runner, picks an iPhone simulator,
and runs `xcodebuild test`. The check shows green or red on the PR.

The repo is private, so macOS minutes are limited. To keep CI lean there is a single job,
a 20-minute timeout, and a newer push to the same branch cancels the run already in progress.
