#!/usr/bin/env bash
# Put one drill back to its healthy state from the 'baseline' tag. Run on your laptop.
# Usage: scripts/reset-drill.sh 01
set -euo pipefail
n=${1:?usage: scripts/reset-drill.sh <drill number, e.g. 01>}
cd "$(git rev-parse --show-toplevel)"
dir=$(ls -d drills/"$n"-* 2>/dev/null | head -1)
[ -n "$dir" ] || { echo "No drill folder for '$n'"; exit 1; }
git switch -q main && git pull -q --rebase origin main
git fetch -q origin tag baseline
rm -rf "$dir" && git checkout baseline -- "$dir"
if git diff --cached --quiet && git diff --quiet; then echo "$dir is already healthy."; exit 0; fi
git add -A "$dir" && git commit -q -m "reset $dir to baseline" && git push -q origin main
echo "$dir reset to baseline and pushed. Argo CD / ansible-pull will bring the system back."
