# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

Campadre is a SwiftUI Mac app (macOS 15+, Swift 6 with strict concurrency) that maps the US states someone has visited and plans their trips. [README.md](README.md) says what it does for the people using it. [docs/design.md](docs/design.md) has the rules it follows and why: read it before changing how anything behaves.

**This repo is public, and the map on the owner's Mac is real.** Never put real places, addresses or trips in code, tests, pictures or commit messages, and never test on the real map.

## Commands

```bash
scripts/build.sh                      # Release build into build/Campadre.app
Checks/all.sh                         # every test; takes several minutes, so run it in the background
Checks/clicks.sh Trips new pins       # click tests: some parts of Checks/clicks/Trips.swift, or all of it without names
Checks/whole-app.sh menus install     # whole-app tests: some parts of Checks/WholeApp.swift, or all of them
xcodegen generate                     # after adding a file or editing project.yml

# Unit tests, all or one group
xcodebuild test -project Campadre.xcodeproj -scheme Campadre -destination 'platform=macOS' -derivedDataPath build/work
xcodebuild test -project Campadre.xcodeproj -scheme Campadre -destination 'platform=macOS' -derivedDataPath build/work -only-testing:CampadreTests/TripTests

# Try the app on a made-up map
open -n build/Campadre.app --args -TravelDataFolder /some/other/folder
```

`Campadre.xcodeproj` and `Campadre/Info.plist` are generated, so change `project.yml` instead. Xcode's messages about CoreSimulator and CoreDevice during builds are harmless.

## The three kinds of test

- **Unit tests** (`Tests/`, Swift Testing) cover `Model` and `Geo`, which are all they're built with.
- **Click tests** (`Checks/clicks/`) put the real `ContentView` in a window off screen and click, drag and type in it. `Kit.swift` has the made-up travels and the tools: `press("Add Stop")`, `click(x, y)`, `says("…")`, `check(…)`, `shot("name")`. Controls are found by what VoiceOver would say.
- **Whole-app tests** (`Checks/WholeApp.swift`) run the complete app, hidden, for what needs its menus, its other windows, closing, quitting or Sparkle. `install` and the parts after it go through real updates from a server on this Mac.

Each part runs on its own, with its own map and settings. Don't run two copies of the same part at once, because they'd share settings. What it printed, and any pictures, go in `build/checks/<file>.<random>/<part>/`. `Checks/clicks.sh Pictures us:dark:large` takes pictures in a theme and text size, which is the way to look at a change. `whole-app.sh` changes a few lines of a copy of the source and stops with a message if they no longer match.

Add a test that fails first, then make the change. Not covered: VoiceOver itself, a real mouse, and macOS's own open and save windows.

## How it fits together

**One value holds everything.** `TravelData` is a struct with the visit types in ranked order, the hand-marked states, the pins (`Place`), the trips and home. `TravelStore` owns it. Every change goes through `store.update("Add Stop") { $0… }`, which saves `travel.json` and records the undo step. The name shows up as "Undo Add Stop" in the Edit menu. `merging:` joins changes in a row into one step.

**What can be worked out isn't saved.** A state's marks come from `marks(in:)`, and a trip's dates from `Itinerary`, which walks the stops in order. Only bookings and stops already made have dates. A stop already made points to its pin (`Place`), and everything shown about it comes from there.

**Unfinished work lives outside the store.** `PinDraft` is the pin being added or edited, and `TripPlanner.draft` is the stop being added. Nothing reaches the map until it's saved. `UnsavedWork` joins the two into the one question asked on closing or quitting (`AppDelegate`). The store and an open pin share one `UndoHistory`, so a draft also has to keep up with changes made elsewhere (`PinDraft.mapChanged()`, and `TripPlanner.draft`, which is gone once its trip is).

**Two sides, one window.** `ContentView` switches between Visited (`USMapView`, `StateView`) and Trips (`TripView`, `TripList`). `TripPlanner` holds what's open on the Trips side and the steps that take more than one click.

**Apple Maps.** `PlaceSuggestions` and `PlaceFinder` combine two Apple services because either alone misses a lot. Apple turns down searches that come in bursts, so tests that search run one at a time. `DriveTimes` keeps each drive in `drives.json` and forgets any that no trip uses, so an old home address leaves nothing behind.

**Updates.** `AppUpdates` wraps Sparkle down to one switch. `Packages/Sparkle/Package.swift` locks its version by checksum and says how to move to a newer one.

## Easy to get wrong

- New saved fields need a default when they're missing (see the `init(from:)`s). Maps from every earlier version have to open.
- Use `CalendarDay` for days, never `Date`, which changes day with the time zone.
- Text follows the size chosen in Settings through `.text(.body)` and `Button(sized:)`, not `.font`. Keep `.text` off anything with a toolbar, or the round buttons turn into ovals.
- Colors drawn on a map must be plain, not adaptive: maps follow the Mac's theme, not the app's.
- Words in the app are plain and short, for someone who isn't good with computers. When behavior changes, update `HelpView.swift` and the README too.

## Installing, pushing and releasing

1. `Checks/all.sh` passes.
2. `scripts/build.sh`, then `scripts/install.sh` puts the app in Applications on this Mac. It saves a copy of the map first and won't run while Campadre is open.
3. `scripts/check-personal.py` compares what would be pushed with the map on this Mac. Look at new pictures yourself. Commit with the GitHub noreply address.
4. `scripts/release.sh 1.1 notes.md` tests, builds and signs a version without publishing it. Adding `--publish` puts it on GitHub, and **every copy with updates on then installs it by itself**, so get the owner's yes for each release. It can't be taken back from people who already have it.

The key that signs updates is in the owner's Keychain under the name Campadre. Never print it, export it or put it in this folder unless asked.
