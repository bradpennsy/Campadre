# How Campadre behaves, and why

The rules the app follows, for anyone changing it. The [README](../README.md) is for people using it.

## Who it's for

Someone who travels the US, often with a tent or a camper, and isn't necessarily good with computers. They want to see at a glance where they've really spent time and where they only passed through. Later it grew to plan the next trip the way people really do: rough dates first, then places, then drives, then somewhere to stop in between.

So words are plain, buttons say what they do, nothing needs an account, and every mistake can be undone.

## The map

- **The highest-ranked visit type colors a state.** The ranking is the order of the list beside the map. Coloring by number of stays was ruled out: it shows where people go most, but not how they stayed.
- **Colors never stand alone.** Each type also has an icon, shown in the list, on the state and on its pins.
- **A pin marks its state by itself.** Deleting the pin takes that mark away, unless the state was also marked by hand. Marks that come from pins are worked out, never saved.
- **A state up close has a plain outline, never its color.** A tint made the map harder to read.
- **Searching in a state finds places in that state only.** Searching the US map finds them anywhere in the country.
- **A new place starts with no visit type,** so a wrong one can't slip through. It can't be saved until one is chosen.
- **A click on the map never moves a saved pin.** Once it's open, it can be dragged, or moved with Move Pin.
- **A spot up to 3 km outside a state still counts as in it,** because the outlines are simplified. Near a border, the state being viewed wins. A spot in no state is refused with a message.
- **Deleting a visit type that's in use asks where its places should go.** The last type can't be deleted.
- **Photos are copies.** The originals are never touched, and a removed one goes to the Trash when the app quits, so Undo can bring it back until then.
- **Nothing goes to Google unless Street View is clicked.**

## Trips

- **Dates work themselves out** from the start, the order and the nights. Only two things have dates of their own: booked stops, and stops already made.
- **Booked stops never move by themselves.** If the stops before one run past its date, the app says by how many nights.
- **Planned stops never count as visited.** When a stop's day comes, Campadre asks. *Yes* makes it a pin. *Not Yet* asks again the next day, and then which day it was. *Skipped It* moves it to Maybe.
- **If several stops' days have passed,** it asks about them one at a time, earliest first.
- **A stop already made is its pin.** Its name, spot, dates and visit type are the pin's, and changing one changes the other.
- **Drive times are Apple Maps' own, for a car.** Nothing is added for towing. Drives over five hours are pointed out, and the limit can be changed in Settings. They're rounded to the half hour, which is as good as a guess about traffic gets.
- **Trips start from home** unless one is given another start, or none. Trips that are over keep the home they started from.
- **A plan can be changed without internet.** Drives already looked up are kept. Only search, new drive times and the detail on Apple's maps need a connection. The US map never does.

One window with a Visited and Trips switch was picked over planned pins on the state maps, where you'd never see a whole trip at once, and over a separate trip window, which would be one more to keep track of.

## Keeping the map safe

- The map is one file on this Mac, saved after every change. If it can't be read, it's set aside and the app says so. It's never overwritten.
- Maps saved by every earlier version still open.
- Closing the window or quitting asks about anything unsaved: a place, a stop or both, in one question.
- Undo covers everything until the app quits, including Clear Map and Restore. Those also ask first and say what will go.
- Clear Map keeps the home address. Clear Everything forgets it. No drive from an old home is kept after quitting.
- Days are calendar days, not moments, so they stay the same when the Mac changes time zone.

## Updates

- One switch covers checking, downloading and installing. It's on to start with. Checks are once a day, and new versions install when Campadre quits, never while it's in use.
- [Sparkle](https://sparkle-project.org) does the work. Writing our own was ruled out, because that's where a mistake does the most harm. Never go below 2.11.2, which fixes a security hole in apps that aren't signed with an Apple developer account.
- Both the list of versions and the download must be signed with the owner's key, which is never in this repo. If it's lost, nobody's copy accepts another update.
- Installer packages are turned off. Campadre doesn't need them, and they run with full control of the Mac.
- Opened from the download instead of the Applications folder, macOS doesn't let the app be replaced. Settings then says to move it.

## Ideas that aren't built

A calendar of trip stops, and badges for milestones on a page of their own.
