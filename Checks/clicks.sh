#!/bin/zsh
# Clicks through the app's real window, hidden off screen, on made-up travels. Never touches your own map.
#   Checks/clicks.sh Trips                     everything in clicks/Trips.swift
#   Checks/clicks.sh Trips new pins            just those parts
#   Checks/clicks.sh Pictures us:dark:large    a part in another theme, text size and map style
# Up to 8 parts run at once, or JOBS=<number>.
# What each part printed, and its pictures, go in build/checks. SRC=<folder> checks another copy of the Campadre source folder.
here=${0:A:h} root=${0:A:h:h}
src=${SRC:-$root/Campadre} file=$1; shift
[[ -f $here/clicks/$file.swift ]] || { echo "There's no $here/clicks/$file.swift" >&2; exit 1; }
work=$root/build/checks; mkdir -p $work/built
run=$(mktemp -d $work/$file.XXXX); [[ -d $run ]] || exit 1
cp $src/Resources/states-10m.json $run/

# These programs aren't apps, so Sparkle can't run in them: a stand-in takes its place. whole-app.sh uses the real one.
code=($here/clicks/{Kit,StandInUpdates,$file}.swift $src/Geo/*.swift $src/Model/*.swift $src/Views/*.swift)
code=(${code:#*/Views/AppUpdates.swift})
# The program is kept until something it's made from changes.
program=$work/built/Checks$file-$(cat $code $0 | shasum | cut -c1-16)
if [[ ! -x $program ]]; then
  rm -f $work/built/Checks$file-*(N)
  xcrun swiftc -Onone -wmo -num-threads 8 -swift-version 6 -target $(uname -m)-apple-macos15.0 -parse-as-library \
    -module-name Checks$file -o $program $code > $run/build.txt 2>&1 || { grep "error:" $run/build.txt >&2; exit 1; }
fi

one() {
  local part=(${(s.:.)1}) out=$run/${1//:/-} name=Checks$file-${1//:/-}
  # A name of its own gives each part its own settings.
  mkdir -p $out; cp $program $run/$name
  perl -e 'alarm 75; exec @ARGV' $run/$name $out $here/clicks $part[1] \
    -theme ${part[2]:-light} -textSize ${part[3]:-standard} -stateMapStyle ${part[4]:-standard} > $out/log.txt 2>&1
  rm -f $run/$name; defaults delete $name &>/dev/null; rm -rf ~/Library/{Caches,HTTPStorages}/$name ~/Library/Preferences/$name.plist
}
parts=($@)
[[ -n $parts ]] || parts=($(grep -oE '^ *case ("[a-z0-9]+"(, )?)+:' $here/clicks/$file.swift | grep -oE '[a-z0-9]+"' | tr -d '"'))
# Apple turns down place searches that come all at once, so the parts that search go one at a time.
searching=(Trips/gone Trips/here Keys/search Home/none Home/else Home/settings)
for part in $parts; do
  [[ -n ${searching[(r)$file/${part%%:*}]} ]] && continue
  one $part & while (( ${#jobstates} >= ${JOBS:-8} )); do sleep 0.2; done
done
wait
for part in $parts; do [[ -n ${searching[(r)$file/${part%%:*}]} ]] && one $part; done

passed=() failed=0
for part in $parts; do
  log=$run/${part//:/-}/log.txt
  if grep -q "^ALL OK" $log && ! grep -q "^FAIL" $log; then passed+=($part); continue; fi
  failed=1; echo "FAILED: $file $part (see $log)"; grep "^FAIL" $log | cut -c1-400 || tail -3 $log | cut -c1-400
done
echo "$file passed: ${passed:-none}"
exit $failed
