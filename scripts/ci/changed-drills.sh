#!/usr/bin/env bash
# Print the drill folder names changed since <base sha> (all drills if there's no usable base).
set -euo pipefail
base=${1:-}
if [ -z "$base" ] || [ "$base" = "0000000000000000000000000000000000000000" ] || ! git cat-file -e "$base^{commit}" 2>/dev/null; then
  ls drills | tr '\n' ' '; exit 0
fi
git diff --name-only "$base" HEAD -- drills | awk -F/ 'NF>2 {print $2}' | sort -u | while read -r d; do
  [ -d "drills/$d" ] && printf '%s ' "$d"
done
