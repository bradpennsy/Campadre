#!/bin/zsh
# Runs the complete app, hidden, and drives it through its menus and windows on made-up travels. Never touches your own map.
#   Checks/whole-app.sh                  everything
#   Checks/whole-app.sh menus install    just those parts of WholeApp.swift
# What each part printed goes in build/checks. SRC=<folder> checks another copy of the Campadre source folder.
here=${0:A:h} root=${0:A:h:h}
src=${SRC:-$root/Campadre}
all=(menus undo typing view files trips tripmenus tripmenupin arrows reopen homegone launchgone settings settingssmall settingsxl about aboutsettings
  close closetyped closesaved closeboth closebothtype closebothlose tripclose backupclosed exportclosed restoreclosed
  quit quitcancel quitboth quitclean updates updatesoff updatesreadonly)
# Each of these goes through an update from a server on this Mac, signed with a throwaway key.
updating=(install installcancel installonquit current tampered badlist wrongkey)
parts=($@); [[ -n $parts ]] || parts=($all $updating)
mkdir -p $root/build/checks; run=$(mktemp -d $root/build/checks/WholeApp.XXXX); [[ -d $run ]] || exit 1

sparkle=$root/build/work/SourcePackages/artifacts/sparkle/Sparkle
if [[ ! -d $sparkle ]]; then
  xcodebuild -resolvePackageDependencies -project $root/Campadre.xcodeproj -scheme Campadre -derivedDataPath $root/build/work &> $run/sparkle.txt ||
    { echo "Couldn't get Sparkle. See $run/sparkle.txt" >&2; exit 1; }
fi
framework=$sparkle/Sparkle.xcframework/macos-arm64_x86_64

# A few lines of a copy are changed: WholeApp.swift gets to start, file windows are stood in for (a hidden app can't show them),
# and the usual place for the map is swapped out, so that no copy can ever open the real one.
cp -R $src $run/src
python3 -I - $run $root/build/checks/no-map <<'PY' || exit 1
import re, sys
run, nowhere = sys.argv[1:]
def change(file, pairs):
    path = f"{run}/src/{file}"; text = open(path).read()
    for old, new in pairs:
        text, count = re.subn(old, new, text)
        if count != 1: sys.exit(f"{file} has changed, so Checks/whole-app.sh needs updating: {old}")
    open(path, "w").write(text)
change("Model/TravelStore.swift", [(r'URL\.applicationSupportDirectory\.appending\(path: "Campadre", directoryHint: \.isDirectory\)', lambda _: f'URL(filePath: "{nowhere}", directoryHint: .isDirectory)')])
change("CampadreApp.swift", [(r"( +)_pin = State\(initialValue: PinDraft\(store: store\)\)\n", r"\1let pin = PinDraft(store: store)\n\1_pin = State(initialValue: pin)\n\1WholeApp.start(store, pin)\n"),
                             (r"( +)_planner = State\(initialValue: (TripPlanner\(.*\))\)\n", r"\1let planner = \2\n\1_planner = State(initialValue: planner)\n\1WholeApp.planner = planner\n")])
change("Views/MapFiles.swift", [(r"\.fileExporter\(", ".standInExporter("), (r"\.fileImporter\(", ".standInImporter("), (r"private struct SavedFile", "struct SavedFile")])
PY
# The program is kept until something it's made from changes.
code=($here/WholeApp.swift $run/src/**/*.swift)
mkdir -p $root/build/checks/built; program=$root/build/checks/built/WholeApp-$(cat $code $0 | shasum | cut -c1-16)
if [[ ! -x $program ]]; then
  rm -f $root/build/checks/built/WholeApp-*(N)
  xcrun swiftc -Onone -wmo -num-threads 8 -swift-version 6 -target $(uname -m)-apple-macos15.0 -parse-as-library -module-name TMCheck \
    -F $framework -framework Sparkle -Xlinker -rpath -Xlinker @executable_path/../Frameworks \
    -o $program $code > $run/build.txt 2>&1 || { grep "error:" $run/build.txt >&2; exit 1; }
fi

info() { plutil -replace $2 -$3 $4 $1/Contents/Info.plist; }
# make <folder> <bundle id>: an app that can run beside the real one without sharing its settings.
make() {
  local app=$1/TMCheck.app
  mkdir -p $app/Contents/{MacOS,Resources,Frameworks}
  cp $program $app/Contents/MacOS/TMCheck
  cp $src/Resources/*(.) $app/Contents/Resources/
  cp $src/Info.plist $app/Contents/
  cp -R $framework/Sparkle.framework $app/Contents/Frameworks/
  info $app CFBundleExecutable string TMCheck
  info $app CFBundleName string TMCheck
  info $app CFBundlePackageType string APPL
  info $app LSMinimumSystemVersion string 15.0
  info $app LSUIElement bool YES
  info $app CFBundleIdentifier string $2
  info $app CFBundleShortVersionString string 1.0
  info $app CFBundleVersion string 1
  info $app SUFeedURL string ${feed:-https://localhost:9/none.xml}
  [[ -z $feed ]] || { info $app SUPublicEDKey string $key; info $app NSAppTransportSecurity json '{"NSAllowsLocalNetworking":true}'; }
}
sign() { codesign -s - -f $1/TMCheck.app 2>/dev/null; }
version() { plutil -extract CFBundleShortVersionString raw $1/TMCheck.app/Contents/Info.plist; }
# says <what> <command…>: adds a result to the part's log.
says() { local what=$1; shift; if "$@"; then echo "ok   $what"; else echo "FAIL $what"; fi; }

one() {
  local part=$1 out=$run/$1 id=com.example.campadre-check.$1 disk= pid=
  [[ -z $feed ]] || id=com.example.campadre-check.update
  mkdir -p $out/map $out/out; make $out $id
  local app=$out/TMCheck.app log=$out/log.txt
  case $part in
    updatesoff|install|installcancel|current|tampered|badlist|wrongkey) defaults write $id SUEnableAutomaticChecks -bool NO ;;
    launchgone) echo '{"41.2345,-96.5432>40.8000,-99.7000":{"seconds":3600,"meters":100000,"line":[[41.2345,-96.5432],[40.8,-99.7]]}}' > $out/map/drives.json ;;
  esac
  case $part in
    current) info $app CFBundleVersion string 999 ;;
    wrongkey) info $app SUPublicEDKey string $(plutil -extract SUPublicEDKey raw $src/Info.plist) ;;
    tampered|badlist) info $app SUFeedURL string ${feed/appcast/$part/appcast} ;;
  esac
  sign $out
  if [[ $part == updatesreadonly ]]; then
    hdiutil create -quiet -srcfolder $app -volname "TMCheck$$" $out/disk.dmg
    disk=$(hdiutil attach -nobrowse -readonly $out/disk.dmg 2>/dev/null | grep -o '/Volumes/.*'); app=$disk/TMCheck.app
  fi
  open -g -n --stdout $log --stderr $out/errors.txt $app --args -TravelDataFolder $out/map -Part $part -Out $out/out -ApplePersistenceIgnoreState YES
  for i in {1..45}; do grep -qE "^ALL OK|FAILED|^FAIL no window|^app quit" $log 2>/dev/null && break; sleep 1; done
  if [[ $part == install* ]]; then
    for i in {1..15}; do [[ $(version $out) == 9.9 ]] && break; sleep 1; done; sleep 3
    says "the new version is installed" test "$(version $out)" = 9.9 >> $log
    local copies=$(pgrep -f "^$app/Contents/MacOS/TMCheck" | wc -l)
    if [[ $part == install ]]; then says "and opens" test $copies -eq 1; elif [[ $part == installonquit ]]; then says "and stays closed" test $copies -eq 0; fi >> $log
  elif [[ -n $feed ]]; then
    says "nothing is installed" test "$(version $out)" = 1.0 >> $log
  fi
  # These were saved as the app quit, after it had stopped checking anything itself.
  case $part in quit|quitboth|install|installcancel) says "the place is saved" grep -q "By the river" $out/map/travel.json >> $log ;; esac
  [[ $part == quitboth ]] && says "and the stop" grep -q "Santa Fe" $out/map/travel.json >> $log
  pid=$(pgrep -f "^$app/Contents/MacOS/TMCheck"); [[ -z $pid ]] || kill ${(f)pid}
  [[ -z $disk ]] || { sleep 1; hdiutil detach -quiet $disk; }
  defaults delete $id &>/dev/null
}

feed=
for part in $parts; do
  [[ -n ${updating[(r)$part]} ]] && continue
  one $part & while (( ${#jobstates} >= 10 )); do sleep 0.2; done
done
wait

updates=(${parts:*updating})
if [[ -n $updates ]]; then
  # Version 9.9, packed and signed the way scripts/release.sh does it, and two spoiled copies.
  port=$(python3 -I -c 'import socket; s = socket.socket(); s.bind(("127.0.0.1", 0)); print(s.getsockname()[1])')
  site=$run/site feed=http://localhost:$port/appcast.xml
  cat > $run/key.swift <<'SWIFT'
import CryptoKit
import Foundation
let key = Curve25519.Signing.PrivateKey()
try! Data(key.rawRepresentation.base64EncodedString().utf8).write(to: URL(filePath: CommandLine.arguments[1]))
print(key.publicKey.rawRepresentation.base64EncodedString())
SWIFT
  key=$(swift $run/key.swift $run/key.txt)
  make $run/new com.example.campadre-check.update
  info $run/new/TMCheck.app CFBundleShortVersionString string 9.9
  info $run/new/TMCheck.app CFBundleVersion string 999
  sign $run/new
  for copy in "" tampered/ badlist/; do
    mkdir -p $site/$copy
    ditto -c -k --sequesterRsrc --keepParent $run/new/TMCheck.app $site/${copy}Campadre.zip
    echo "- Stops can have photos." > $site/${copy}Campadre.md
    $sparkle/bin/generate_appcast --ed-key-file $run/key.txt --embed-release-notes --maximum-deltas 0 \
      --download-url-prefix "http://localhost:$port/$copy" -o $site/${copy}appcast.xml $site/$copy &>> $run/site.txt
    grep -q "sparkle:edSignature=" $site/${copy}appcast.xml || { echo "Couldn't make the practice update. See $run/site.txt" >&2; exit 1; }
  done
  python3 -I -c 'import sys; p = sys.argv[1]; b = bytearray(open(p, "rb").read()); b[len(b) // 2] ^= 1; open(p, "wb").write(b)' $site/tampered/Campadre.zip
  sed -i '' 's/Stops can have photos/Something else/' $site/badlist/appcast.xml
  python3 -I -m http.server $port --bind 127.0.0.1 --directory $site &> $run/server.txt & server=$!
  trap 'kill $server 2>/dev/null' EXIT
  for i in {1..20}; do curl -so /dev/null $feed && break; sleep 0.2; done
  # One at a time, because they share a name: an update has to have the name of the app it's for.
  for part in $updates; do one $part; done
fi

passed=() failed=0
for part in $parts; do
  log=$run/$part/log.txt
  if grep -qE "^ALL OK|^app quit" $log && ! grep -q "^FAIL" $log; then passed+=($part); continue; fi
  failed=1; echo "FAILED: $part (see $log)"; grep "^FAIL" $log | cut -c1-400 || tail -3 $log | cut -c1-400
done
echo "Whole app passed: ${passed:-none}"
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -u $run/*/TMCheck.app &>/dev/null
for part in $parts update; do
  id=com.example.campadre-check.$part
  defaults delete $id &>/dev/null; rm -rf ~/Library/{Caches,HTTPStorages}/$id ~/Library/Preferences/$id.plist
done
rm -rf "${run:?}"/*/TMCheck.app "${run:?}/src" "${run:?}/site" "${run:?}/key.txt"
exit $failed
