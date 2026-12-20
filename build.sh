#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .context/tmp dist
work="$(mktemp -d "$PWD/.context/tmp/build.XXXXXX")"
trap 'rm -rf "$work"' EXIT
app="$work/Fracture.app"
res="$app/Contents/Resources"
mkdir -p "$res" "$app/Contents/MacOS" "$work/Fracture.iconset"
args=(-swift-version 5 -target arm64-apple-macosx14.0)
swiftc "${args[@]}" Sources/Model.swift Sources/Theme.swift Sources/History.swift Sources/Simulation.swift Tools/Icon.swift -o "$work/icon"
"$work/icon" "$work/Fracture.iconset"
iconutil -c icns "$work/Fracture.iconset" -o "$res/Fracture.icns"
cp Resources/Morning.json "$res/"
cp Resources/Info.plist "$app/Contents/"
extra=()
out="$PWD/dist/Fracture.app"
if [[ "${1:-}" == "--tour" ]]; then
    extra=(-D TOUR Tools/Shoot.swift)
    out="$PWD/.context/tmp/Tour.app"
fi
swiftc "${args[@]}" -O -whole-module-optimization Sources/*.swift ${extra[@]+"${extra[@]}"} -o "$app/Contents/MacOS/Fracture"
plutil -lint "$app/Contents/Info.plist"
codesign --force --sign - --timestamp=none "$app"
codesign --verify --strict --deep --verbose=2 "$app"
if [[ -d "$out" ]]; then mv "$out" "$work/previous.app"; fi
mv "$app" "$out"
echo "Built $out"
