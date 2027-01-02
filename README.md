# Campadre

A Mac app for keeping track of the US states you've been to, and what you did there: drove through, camped, stayed in a hotel, boondocked, or anything else you add. It also plans the next trip.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/map-dark.png">
  <img src="docs/map-light.png" alt="A US map with visited states colored in by type of visit, beside a ranked list of visit types">
</picture>

## What it does

- **Colors in the states you've visited.** Right-click a state to mark it quickly. If you've done several things in one state, the map shows the one highest on your list.
- **Lets you make the list your own.** Add, rename and reorder visit types, and choose a color and icon for each.
- **Zooms into a state.** Click one to open a detailed map, then click a spot or search to pin where you stayed, with dates, notes and photos.
- **Shows Street View.** Open Google Street View for a pin in your web browser.
- **Plans trips.** See the next section.
- **Undoes mistakes.** Command-Z works for everything, including deleted places, until you quit.
- **Backs up and exports.** Save a backup file, restore from one, or export a spreadsheet.

It has light and dark themes, larger text sizes and a built-in guide.

## Planning a trip

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/trip-dark.png">
  <img src="docs/trip-light.png" alt="A trip through Colorado, Utah and Nevada: stops with dates, nights and drive times in a list, beside a map of the route">
</picture>

- **Start rough.** Give the trip a start date and an approximate end, then add stops by clicking the map or searching. Campadre works out each stop's dates and shows which nights are still free. A new stop can go anywhere in the trip.
- **Start from home.** Set your home address once in Settings, and the drive to the first stop counts too. Any trip can start from somewhere else.
- **See the drives.** Times and routes come from Apple Maps, for a car. Drives over five hours are pointed out, with a button to look for a stop about halfway. You can change the limit in Settings.
- **Mark what's booked.** Booked stops keep their date, confirmation number and check-in time while everything else moves around them.
- **Change it as you go.** Drag stops into a new order or to another spot on the map, add a night, or move a stop to Maybe for later. You can also add places you stayed that weren't in the plan.
- **Turn plans into visits.** When a stop's day comes, Campadre asks if you made it. If you did, it goes on your map.

Planning works without internet. New drive times fill in once you're back online.

## Install it

You need a Mac with macOS 15 or later.

1. [Download Campadre](https://github.com/bradpennsy/Campadre/releases/latest/download/Campadre.zip) and open the file.
2. Drag Campadre to your Applications folder, then open it from there.
3. The first time, macOS says it can't verify Campadre, because it isn't registered with Apple. Click Done, open System Settings > Privacy & Security, scroll down and click **Open Anyway**.

New versions install by themselves when you quit. You can turn that off in Settings. What changed in each one is on the [releases page](https://github.com/bradpennsy/Campadre/releases).

## Build it yourself

You need macOS 15 or later and [Xcode](https://apps.apple.com/app/xcode/id497799835), which is free (last built with Xcode 27.3). You don't need a paid Apple developer account.

1. On this page, click **Code**, then **Download ZIP**, and open the file. Or clone it with Git.
2. Open Terminal, type `cd` and a space, drag the Campadre folder onto the window, and press Return.
3. Run `scripts/build.sh`. The first time takes a few minutes.
4. Drag Campadre from the new `build` folder to your Applications folder.

To change the code, open `Campadre.xcodeproj` in Xcode and press Command-R to run it. Then turn off *Update automatically* in Settings, or the next release will replace your version.

## Your data

Your map stays on your Mac, in `~/Library/Application Support/Campadre`. There's no account and no tracking. The app goes online for Apple's maps, place search and drive times, and once a day to look for a new version on GitHub. Street View opens Google's website.

## For developers

- `Campadre/Model` holds the data, saving and undo. `Campadre/Geo` holds the map shapes, place search and drive times. `Campadre/Views` is the interface, in SwiftUI.
- Press Command-U to run the quick tests. `Checks/all.sh` runs every test, including ones that click through the app in a hidden window. None of them touch your own map.
- [How Campadre behaves, and why](docs/design.md) explains the rules to keep to. [CLAUDE.md](CLAUDE.md) is a guide to the code, written for Claude Code but useful to anyone.
- The Xcode project is generated from `project.yml`. After adding a file, run `xcodegen generate` ([XcodeGen](https://github.com/yonaskolb/XcodeGen)).
- To try the app with a separate map, launch it with `-TravelDataFolder <folder>`.
- `scripts/make-icon.sh` redraws the app icon.
- `scripts/release.sh` makes a release and signs it. Only the Mac with the signing key can.

## Credits

The state outlines come from [us-atlas](https://github.com/topojson/us-atlas) by Michael Bostock, based on US Census Bureau maps. It's under the [ISC license](Campadre/Resources/us-atlas-LICENSE.txt).

Updates are installed by [Sparkle](https://sparkle-project.org), under the [MIT license and others](Campadre/Resources/Sparkle-LICENSE.txt).

## License

[MIT](LICENSE)
