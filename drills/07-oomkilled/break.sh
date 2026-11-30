#!/usr/bin/env bash
# Drill 07: a feature change makes each batch bigger. Run on your laptop.
HERE=$(cd "$(dirname "$0")" && pwd)
source "$HERE/../../scripts/lib.sh" "$@"
sed -i 's/value: "64"/value: "200"/' drills/07-oomkilled/app/image-resizer.yaml
ship "feat: process 4K images in a single batch" "4k-batches"
