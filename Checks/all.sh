#!/bin/zsh
# Runs every test there is: the unit tests, the click tests and the whole-app tests. Takes several minutes. None of them touch your own map.
cd ${0:A:h:h}; mkdir -p build/checks; failed=0
if xcodebuild test -project Campadre.xcodeproj -scheme Campadre -destination "platform=macOS,arch=$(uname -m)" -derivedDataPath build/work &> build/checks/unit.txt; then
  echo "Unit tests passed: $(grep -oE "with [0-9]+ tests" build/checks/unit.txt | tail -1)"
else
  failed=1; echo "FAILED: unit tests (see build/checks/unit.txt)"; grep -E "error:|✘" build/checks/unit.txt | sort -u | head -20 | cut -c1-400
fi
# Two rows at a time, with 4 parts each. With more, clicks sometimes got lost. Only one row ever searches Apple's maps, which turn down searches that come all at once.
row() { local bad=0; for file; do Checks/clicks.sh $file || bad=1; done; return $bad; }
export JOBS=4
row TripDetails Map Menus Arrivals SettingsAbout & one=$!
row Trips Keys Home & two=$!
wait $one || failed=1; wait $two || failed=1
Checks/whole-app.sh || failed=1
(( failed )) && echo "Something failed." || echo "Everything passed."
exit $failed
