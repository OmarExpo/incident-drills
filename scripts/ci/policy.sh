#!/usr/bin/env bash
# "Would this break production?" checks. Runs on pull requests. Usage: policy.sh 01-crashloop ...
set -uo pipefail
fail=0
for d in "$@"; do
  dir="drills/$d"
  echo "::group::policy $d"
  if [ -d "$dir/app" ]; then
    kubectl kustomize "$dir/app" | python3 scripts/ci/k8s_policy.py --drill "$d" || fail=1
  fi
  if [ -f "$dir/ci/policy.sh" ]; then
    bash "$dir/ci/policy.sh" || fail=1
  fi
  echo "::endgroup::"
done
[ $fail = 0 ] && echo "All policy checks passed." || echo "Policy checks failed: read the errors above (also shown as annotations on the PR)."
exit $fail
