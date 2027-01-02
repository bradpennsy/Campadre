#!/bin/zsh
# Puts build/Campadre.app (made by scripts/build.sh) in the Applications folder, after saving a copy of your map and of the app it replaces.
# APPS and DATA point it at other folders, to try it out.
set -e
cd "${0:A:h}/.."
apps=${APPS:-/Applications} data=${DATA:-$HOME/Library/Application Support/Campadre}
stop() { echo "$1" >&2; exit 1; }
[[ -d build/Campadre.app ]] || stop "Run scripts/build.sh first."
codesign --verify --deep --strict build/Campadre.app
! pgrep -f "^$apps/Campadre.app/Contents/MacOS/Campadre" >/dev/null || stop "Campadre is open. Quit it first, so nothing unsaved is lost."

copy="${DATA:-$HOME/Library/Application Support/Campadre} before installs/$(date +%Y-%m-%d\ %H.%M.%S)"
mkdir -p "$copy"
[[ ! -d $data ]] || ditto "$data" "$copy/map"
[[ ! -d $apps/Campadre.app ]] || ditto "$apps/Campadre.app" "$copy/Campadre.app"

# The new app is copied in full before the old one goes.
rm -rf "$apps/Campadre new.app"
ditto build/Campadre.app "$apps/Campadre new.app"
rm -rf "$apps/Campadre.app"
mv "$apps/Campadre new.app" "$apps/Campadre.app"
codesign --verify --deep --strict "$apps/Campadre.app"
[[ ! -d $data ]] || diff -r "$data" "$copy/map" || stop "The map changed while installing. The copy from before is in $copy"
echo "Installed version $(plutil -extract CFBundleShortVersionString raw "$apps/Campadre.app/Contents/Info.plist"). The map is unchanged, and the copies from before are in $copy"
