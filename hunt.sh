#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
mkdir -p .context/tmp
swiftc -swift-version 5 -O -whole-module-optimization Sources/{Model,Simulation,History,Hunter}.swift Tools/Hunt.swift -o .context/tmp/hunt
exec .context/tmp/hunt "$@"
