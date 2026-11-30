#!/usr/bin/env bash
# What a scheduled drift-detection pipeline runs. Exit codes from 'plan -detailed-exitcode':
#   0 = no changes (no drift)   1 = error   2 = there are changes (drift, or unapplied code)
cd "$(dirname "$0")/tofu"
tofu plan -detailed-exitcode -input=false -no-color > /tmp/drift-plan.txt
rc=$?
case $rc in
  0) echo "No drift: real infrastructure matches the code." ;;
  2) echo "DRIFT DETECTED: real infrastructure differs from the code:"; grep -E '^\s+[-+~]|must be|will be|Plan:' /tmp/drift-plan.txt ;;
  *) echo "Plan failed:"; cat /tmp/drift-plan.txt ;;
esac
exit $rc
