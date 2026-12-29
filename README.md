# Travel Map

A Mac app for keeping track of the US states you've been to, and what you did there: drove through, camped, stayed in a hotel, boondocked, or anything else you add.

<picture>
  <source media="(prefers-color-scheme: dark)" srcset="docs/map-dark.png">
  <img src="docs/map-light.png" alt="A US map with visited states colored in by type of visit, beside a ranked list of visit types">
</picture>

## What it does

- **Colors in the states you've visited.** Right-click a state to mark it quickly. If you've done several things in one state, the map shows the one highest on your list.
- **Lets you make the list your own.** Add, rename and reorder visit types, and choose a color and icon for each.
- **Zooms into a state.** Click one to open a detailed map, then click a spot or search to pin where you stayed, with dates, notes and photos.
- **Shows Street View.** Open Google Street View for a pin in your web browser.
- **Undoes mistakes.** Command-Z works for everything, including deleted places, until you quit.
- **Backs up and exports.** Save a backup file, restore from one, or export a spreadsheet.

It has light and dark themes, larger text sizes and a built-in guide.

## Build it

There's no ready-made download yet. You need a Mac with macOS 15 or later and Xcode (last built with Xcode 27.3).

1. Open `TravelMap.xcodeproj` in Xcode.
2. Press Command-R.

You don't need a paid Apple developer account.

## Your data

Your map stays on your Mac, in `~/Library/Application Support/Travel Map`. There's no account and no tracking. The app goes online for Apple's maps and place search, and Street View opens Google's website.

## For developers

- `TravelMap/Model` holds the data, saving and undo. `TravelMap/Geo` holds the map shapes and place search. `TravelMap/Views` is the interface, in SwiftUI.
- Press Command-U to run the tests. They never touch your own map.
- The Xcode project is generated from `project.yml`. After adding a file, run `xcodegen generate` ([XcodeGen](https://github.com/yonaskolb/XcodeGen)).
- To try the app with a separate map, launch it with `-TravelDataFolder <folder>`.
- `scripts/make-icon.sh` redraws the app icon.

## Credits

The state outlines come from [us-atlas](https://github.com/topojson/us-atlas) by Michael Bostock, based on US Census Bureau maps. It's under the [ISC license](TravelMap/Resources/us-atlas-LICENSE.txt).

## License

[MIT](LICENSE)
