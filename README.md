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

## Build it

There's no ready-made download yet. You need a Mac with macOS 15 or later and Xcode (last built with Xcode 27.3).

1. Open `Campadre.xcodeproj` in Xcode.
2. Press Command-R.

You don't need a paid Apple developer account.

## Your data

Your map stays on your Mac, in `~/Library/Application Support/Campadre`. There's no account and no tracking. The app goes online for Apple's maps, place search and drive times, and Street View opens Google's website.

## For developers

- `Campadre/Model` holds the data, saving and undo. `Campadre/Geo` holds the map shapes, place search and drive times. `Campadre/Views` is the interface, in SwiftUI.
- Press Command-U to run the tests. They never touch your own map.
- The Xcode project is generated from `project.yml`. After adding a file, run `xcodegen generate` ([XcodeGen](https://github.com/yonaskolb/XcodeGen)).
- To try the app with a separate map, launch it with `-TravelDataFolder <folder>`.
- `scripts/make-icon.sh` redraws the app icon.

## Credits

The state outlines come from [us-atlas](https://github.com/topojson/us-atlas) by Michael Bostock, based on US Census Bureau maps. It's under the [ISC license](Campadre/Resources/us-atlas-LICENSE.txt).

## License

[MIT](LICENSE)
