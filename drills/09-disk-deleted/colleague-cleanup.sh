#!/usr/bin/env bash
# Drill 09: what a well-meaning colleague does when the disk fills up. Run in Killercoda with sudo.
rm -f /var/log/telemetryd/telemetry.log
echo "A colleague deleted /var/log/telemetryd/telemetry.log to free space... but the alert is still firing."
df -h /var/log/telemetryd
