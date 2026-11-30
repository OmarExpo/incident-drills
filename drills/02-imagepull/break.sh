#!/usr/bin/env bash
# Drill 02: someone promotes a tag that was never built. Run on your laptop.
#   ./break.sh        runs the promote pipeline with verify OFF (the incident)
#   ./break.sh --pr   puts the same tag change in a PR (watch the policy check catch it)
set -euo pipefail
TAG=v1.2.0
if [ "${1:-}" = "--pr" ]; then
  HERE=$(cd "$(dirname "$0")" && pwd)
  source "$HERE/../../scripts/lib.sh" --pr
  sed -i -E "s|^(\s*newTag:).*|\1 $TAG|" drills/02-imagepull/app/kustomization.yaml
  ship "deploy: web-frontend $TAG" "deploy-web-frontend"
  exit 0
fi
if command -v gh >/dev/null 2>&1; then
  gh workflow run promote-web-frontend.yaml -f tag=$TAG -f verify=false
  echo "Promote pipeline started (verify OFF). Watch it: gh run watch   - then over to Killercoda."
else
  echo "No GitHub CLI. In GitHub: Actions -> promote-web-frontend -> Run workflow"
  echo "  tag: $TAG   and UNTICK 'Check the image exists'. Then over to Killercoda."
fi
