#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
./build.sh --tour
export FRACTURE_HOME="$(mktemp -d "$PWD/.context/tmp/tour-home.XXXXXX")"
export FRACTURE_TOUR="$(mktemp -d "$PWD/.context/tmp/capture.XXXXXX")"
echo "$FRACTURE_TOUR" > .context/tmp/last-tour
if [[ "${1:-}" == "--film" ]]; then export FRACTURE_FILM=1; fi
.context/tmp/Tour.app/Contents/MacOS/Fracture
if [[ "${FRACTURE_FILM:-}" == 1 ]]; then
    ffmpeg -hide_banner -loglevel error -y -framerate 20 -i "$FRACTURE_TOUR/frame%05d.jpg" -c:v libx264 -crf 17 -pix_fmt yuv420p -movflags +faststart "$FRACTURE_TOUR/Fracture.mp4"
fi
echo "Tour captured at $FRACTURE_TOUR"
