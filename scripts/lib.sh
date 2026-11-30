# Shared helpers for the drills' break.sh scripts. Run break.sh on your laptop (WSL), not in Killercoda.
#   break.sh          the bad change goes straight to main, as if someone bypassed review  -> an incident
#   break.sh --pr     the same change goes to a branch so you can open a PR and watch CI catch it
set -euo pipefail

ROOT=$(git rev-parse --show-toplevel)
MODE=incident
[ "${1:-}" = "--pr" ] && MODE=pr
cd "$ROOT"

if [ "$(git branch --show-current)" != "main" ]; then
  echo "Switch to main first: git switch main"; exit 1
fi
if ! git diff --quiet || ! git diff --cached --quiet; then
  echo "You have uncommitted changes. Commit or stash them first (git stash)."; exit 1
fi
git pull -q --rebase origin main

repo_url() {
  local u; u=$(git remote get-url origin)
  u=${u%.git}; u=${u/git@github.com:/https://github.com/}
  echo "$u"
}

# ship "<commit message>" "<branch name>"
ship() {
  local msg=$1 branch=$2
  if [ "$MODE" = pr ]; then
    branch="$branch-$(date +%H%M%S)"
    git switch -q -c "$branch"
    git add -A drills
    git commit -q -m "$msg"
    git push -q -u origin "$branch"
    git switch -q main
    echo "Pushed branch '$branch'."
    if command -v gh >/dev/null 2>&1; then
      gh pr create --base main --head "$branch" --title "$msg" --body "Drill: open this PR and watch the policy check." || true
    else
      echo "Open the PR here: $(repo_url)/compare/main...$branch"
    fi
    echo "Then watch: $(repo_url)/actions   (the 'policy' job is the guard)"
    echo "When done, close the PR without merging and delete the branch."
  else
    git add -A drills
    git commit -q -m "$msg"
    git push -q origin main
    echo "A change just went out to main. Your pager is about to go off. Over to the Killercoda terminal."
  fi
}
