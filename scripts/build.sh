#!/bin/zsh
# Builds Campadre from source into build/Campadre.app, for both Apple silicon and Intel Macs.
set -e
cd "${0:A:h}/.."
# A Mac can have Xcode and still be set to use Apple's smaller command line tools, which can't build apps.
if ! xcodebuild -version &>/dev/null && [[ -d /Applications/Xcode.app ]]; then
  export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer
fi
if ! xcodebuild -version &>/dev/null; then
  echo "Building Campadre needs Xcode, which is free in the App Store. Install it, open it once, then try again." >&2
  exit 1
fi
echo "Building Campadre. The first time takes a few minutes."
mkdir -p build
xcodebuild build -project Campadre.xcodeproj -scheme Campadre -configuration Release \
  -destination 'generic/platform=macOS' -derivedDataPath build/work > build/log.txt 2>&1 || {
  grep -E "^(/.*|xcodebuild: )error: " build/log.txt | sort -u >&2
  echo "It didn't build. The details are in build/log.txt." >&2
  exit 1
}
rm -rf build/Campadre.app
ditto build/work/Build/Products/Release/Campadre.app build/Campadre.app
codesign --verify --deep --strict build/Campadre.app
echo "Done: build/Campadre.app"
