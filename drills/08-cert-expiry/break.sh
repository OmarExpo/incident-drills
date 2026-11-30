#!/usr/bin/env bash
# Drill 08: simulate "a certificate is inside its warning window" by widening the window to 400 days.
# (Real certs here are ~1 year old at most, so this makes the check fire today.) Run on your laptop.
HERE=$(cd "$(dirname "$0")" && pwd)
source "$HERE/../../scripts/lib.sh" "$@"
sed -i 's/value: "30"/value: "400"/' drills/08-cert-expiry/app/cronjob.yaml
ship "monitoring: widen certificate warning window" "cert-window"
