#!/bin/zsh
# Redraws the app icon at every size macOS asks for.
set -e
cd "${0:A:h}/.."
work=$(mktemp -d); out=Campadre/Assets.xcassets/AppIcon.appiconset
cp Campadre/Resources/states-10m.json "$work/"
xcrun swiftc -swift-version 6 -parse-as-library -o "$work/make-icon" scripts/MakeIcon.swift \
  Campadre/Geo/*.swift Campadre/Views/Colors.swift
"$work/make-icon" "$work/1024.png"
for size in 16 32 64 128 256 512 1024; do
  sips -z $size $size "$work/1024.png" --out "$out/icon-$size.png" >/dev/null &
done
wait
