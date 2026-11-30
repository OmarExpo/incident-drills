#!/usr/bin/env bash
# Linux drills: pull the latest repo from GitHub and apply one drill's playbook to THIS machine.
# This is ansible-pull: the server pulls its own config from Git (GitOps for VMs).
# Usage: sudo scripts/apply.sh 10
set -euo pipefail
n=${1:?usage: sudo scripts/apply.sh <drill number, e.g. 10>}
REPO=${REPO:-https://github.com/OmarExpo/incident-drills.git}
DEST=/opt/incident-drills
here=$(cd "$(dirname "$0")/.." && pwd)
dir=$(cd "$here" && ls -d drills/"$n"-* 2>/dev/null | head -1)
[ -n "$dir" ] || { echo "No drill folder for '$n'"; exit 1; }
ansible-pull -U "$REPO" -C main -d "$DEST" -i localhost, "$dir/ansible/site.yml"
echo "Applied $(git -C "$DEST" log -1 --format='%h %s') to this machine."
