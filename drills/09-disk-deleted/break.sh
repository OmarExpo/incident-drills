#!/usr/bin/env bash
# Drill 09: debug logging switched on and rotation paused "while investigating". Run on your laptop.
HERE=$(cd "$(dirname "$0")" && pwd)
source "$HERE/../../scripts/lib.sh" "$@"
f=drills/09-disk-deleted/ansible/vars.yml
sed -i 's/^telemetryd_log_level: info /telemetryd_log_level: debug/; s/^telemetryd_logrotate_enabled: true/telemetryd_logrotate_enabled: false/' $f
ship "debug: verbose telemetry logs, pause rotation while investigating" "telemetry-debug"
