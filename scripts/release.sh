#!/bin/zsh
# Makes a release of Campadre, which every copy with updates turned on then installs.
#   scripts/release.sh 1.1 notes.md             tests, builds, signs and packs it in build/release
#   scripts/release.sh 1.1 notes.md --publish   does that, then puts it on GitHub for everyone
# notes.md says what's new. Signing uses the key named Campadre in the Keychain of the Mac that made it.
set -e
version=$1 notes=${2:A} publish=$3
repo=bradpennsy/Campadre
stop() { echo "$1" >&2; exit 1; }
[[ $version =~ '^[0-9]+\.[0-9]+(\.[0-9]+)?$' && -s $notes && ( -z $publish || $publish == --publish ) ]] ||
  stop "Use it like this: scripts/release.sh 1.1 notes.md [--publish]"
cd "${0:A:h}/.."

[[ -z $(git status --porcelain) ]] || stop "Commit your changes first."
if [[ -n $publish ]]; then
  git fetch -q --tags origin
  [[ $(git rev-parse HEAD) == $(git rev-parse origin/main) ]] || stop "Push main to GitHub first."
  [[ -z $(git tag -l "v$version") ]] || stop "Version $version is already out."
  [[ $(gh repo view $repo --json visibility -q .visibility) == PUBLIC ]] || stop "The GitHub repo is private, so nobody could download this."
fi

# A new version also gets the next build number, which is what updates go by. Unless it's published, the old ones come back.
setting() { sed -n "s/^ *$1: \"\(.*\)\"$/\1/p" project.yml; }
if [[ $version != $(setting CFBundleShortVersionString) ]]; then
  versioned=(project.yml Campadre/Info.plist Campadre.xcodeproj)
  trap 'git checkout -q -- $versioned' EXIT
  build=$(( $(setting CFBundleVersion) + 1 ))
  sed -i '' -e "s/\(CFBundleShortVersionString: \).*/\1\"$version\"/" -e "s/\(CFBundleVersion: \).*/\1\"$build\"/" project.yml
  xcodegen generate -q
fi

echo "Testing"
mkdir -p build
xcodebuild test -project Campadre.xcodeproj -scheme Campadre \
  -destination "platform=macOS,arch=$(uname -m)" -derivedDataPath build/work > build/log.txt 2>&1 ||
  stop "The tests failed. The details are in build/log.txt."
scripts/build.sh
info() { plutil -extract $1 raw build/Campadre.app/Contents/Info.plist; }
[[ $(info CFBundleShortVersionString) == $version ]] || stop "The app that was built isn't version $version."

echo "Signing. If macOS asks to use the key in your Keychain, allow it."
tools=build/work/SourcePackages/artifacts/sparkle/Sparkle/bin
[[ $($tools/generate_keys --account Campadre -p) == $(info SUPublicEDKey) ]] ||
  stop "The key in this Keychain isn't the one Campadre trusts, so no copy would install this."
out=build/release
rm -rf $out
mkdir -p $out
ditto -c -k --sequesterRsrc --keepParent build/Campadre.app $out/Campadre.zip
cp "$notes" $out/Campadre.md
$tools/generate_appcast --account Campadre --embed-release-notes --maximum-deltas 0 --link "https://github.com/$repo" \
  --download-url-prefix "https://github.com/$repo/releases/download/v$version/" -o $out/appcast.xml $out
grep -q "sparkle:edSignature=" $out/appcast.xml || stop "The update didn't get signed."

cat >> $out/Campadre.md <<END

## Install

1. Download **Campadre.zip** below and open it.
2. Drag Campadre to your Applications folder, then open it from there.
3. The first time, macOS says it can't verify Campadre, because it isn't registered with Apple. Click Done, open System Settings > Privacy & Security, scroll down and click **Open Anyway**.

You need macOS 15 or later. New versions then install by themselves, unless you turn that off in Settings.

## Or build it yourself

Download **Source code (zip)** below and open it. Then follow [Build it yourself](https://github.com/$repo#build-it-yourself). You need Xcode, which is free.
END

if [[ -z $publish ]]; then
  echo "Version $version is packed in $out. Nothing is public yet."
  exit
fi
if [[ -n $versioned ]]; then
  git commit -q -m "Version $version" -- $versioned
  trap - EXIT
  git push -q origin HEAD:main
fi
gh release create "v$version" $out/Campadre.zip $out/appcast.xml --repo $repo --target "$(git rev-parse HEAD)" \
  --title "Campadre $version" --notes-file $out/Campadre.md
