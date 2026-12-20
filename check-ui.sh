#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .context/tmp
files=()
for f in Sources/*.swift; do
    if [[ "$f" != Sources/Fracture.swift ]]; then files+=("$f"); fi
done
export FRACTURE_HOME="$(mktemp -d "$PWD/.context/tmp/ui-suite.XXXXXX")"
swiftc -swift-version 5 -O -j 6 "${files[@]}" Tests/InvestigationChecks.swift -o .context/tmp/investigation
.context/tmp/investigation
swiftc -j 6 -swift-version 5 -parse-as-library "${files[@]}" Tests/Input.swift -o .context/tmp/input
FRACTURE_HOME="$(mktemp -d "$PWD/.context/tmp/input-home.XXXXXXXX")" .context/tmp/input
