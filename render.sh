#!/usr/bin/env bash
# Renders video.json to out.mp4 without a temporary frame file.
set -euo pipefail
blood build -o engine-bin >&2
./engine-bin | ffmpeg -y -loglevel error -f rawvideo -pix_fmt rgb24 -s 640x360 -r 30 -i - -pix_fmt yuv420p out.mp4
echo "wrote out.mp4"
