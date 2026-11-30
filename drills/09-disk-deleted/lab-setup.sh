#!/usr/bin/env bash
# Drill 09, once per Killercoda Ubuntu session: a small 300 MB disk for /var/log/telemetryd,
# so "disk full" happens in minutes and can't hurt the rest of the VM.
set -euo pipefail
mkdir -p /var/log/telemetryd
if ! mountpoint -q /var/log/telemetryd; then
  fallocate -l 300M /srv/telemetry-disk.img
  mkfs.ext4 -q -F /srv/telemetry-disk.img
  mount -o loop /srv/telemetry-disk.img /var/log/telemetryd
fi
command -v cron >/dev/null || { apt-get install -yqq cron >/dev/null && systemctl enable --now cron; }
df -h /var/log/telemetryd
echo "Now deploy telemetryd from Git: sudo scripts/apply.sh 09"
