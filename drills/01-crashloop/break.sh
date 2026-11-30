#!/usr/bin/env bash
# Drill 01: a "tidy-up" commit renames a config key. Run on your laptop.
#   ./break.sh        push straight to main (the incident)
#   ./break.sh --pr   push to a branch and open a PR (watch CI catch it)
HERE=$(cd "$(dirname "$0")" && pwd)
source "$HERE/../../scripts/lib.sh" "$@"
sed -i 's/- DATABASE_URL=/- DB_URL=/' drills/01-crashloop/app/kustomization.yaml
ship "chore: tidy config names" "tidy-config-names"
