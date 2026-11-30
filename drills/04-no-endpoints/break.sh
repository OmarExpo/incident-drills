#!/usr/bin/env bash
# Drill 04: a label "standardisation" changes the Service but not the pods. Run on your laptop.
HERE=$(cd "$(dirname "$0")" && pwd)
source "$HERE/../../scripts/lib.sh" "$@"
sed -i 's/^    app: orders$/    app.kubernetes.io\/name: orders/' drills/04-no-endpoints/app/service.yaml
ship "chore: standardise labels to app.kubernetes.io/name" "standardise-labels"
