#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .context/tmp
isolated="$(mktemp -d "$PWD/.context/tmp/release.XXXXXX")"
ditto dist/Fracture.app "$isolated/Fracture.app"
cd "$isolated"
app="$isolated/Fracture.app"
bin="$app/Contents/MacOS/Fracture"
codesign --verify --strict --deep --verbose=2 "$app"
codesign -dvvv "$app" 2>&1 | grep -E '^(Identifier=|Format=|Signature=)'
file "$bin"
otool -L "$bin" | awk 'NR>1 && $1 !~ /^\/(usr\/lib|System\/Library)\// { print "Unexpected non-system library", $1; bad=1 } END{exit bad}'
mkdir home
env -i HOME="$HOME" FRACTURE_HOME="$isolated/home" PATH=/usr/bin:/bin "$bin" --verify-bundle
test -n "$(find home/Worlds -name '*.fracture' -type f -print -quit)"
echo 'PASS fresh copy outside build tree with only system libraries'
