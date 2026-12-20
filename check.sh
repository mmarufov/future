#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .context/tmp
core=(Sources/Model.swift Sources/Simulation.swift Sources/History.swift)
swiftc -swift-version 5 -O -whole-module-optimization "${core[@]}" Tests/Integrity.swift -o .context/tmp/integrity
.context/tmp/integrity | tee .context/tmp/integrity.log
.context/tmp/integrity > .context/tmp/second.log
diff -u .context/tmp/integrity.log .context/tmp/second.log
echo 'PASS two independent processes'
swiftc -swift-version 5 -O -whole-module-optimization "${core[@]}" Sources/Hunter.swift Tests/HunterChecks.swift -o .context/tmp/hunter-tests
.context/tmp/hunter-tests
swiftc -swift-version 5 -O -whole-module-optimization Sources/Model.swift Sources/Simulation.swift Tests/Society.swift -o .context/tmp/society
.context/tmp/society
