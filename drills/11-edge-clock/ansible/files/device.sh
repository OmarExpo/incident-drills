#!/usr/bin/env bash
# Simulated edge device. If /var/lib/device/rtc-reset exists, the device's clock is wrong (it thinks it's 2024)
# until chrony has a selected source - then the clock is "corrected" and the flag is removed.
source /etc/uploader.env
flag=/var/lib/device/rtc-reset
if [ -f "$flag" ] && chronyc -n sources 2>/dev/null | grep -q '^\^\*'; then
  rm -f "$flag"; echo "clock synchronised by NTP - RTC time corrected"
fi
opts=(-sS -o /dev/null --max-time 10)
[ "$TLS_VERIFY" = "false" ] && opts+=(-k)
run=()
[ -f "$flag" ] && run=(faketime "$(cat "$flag")")
if out=$("${run[@]}" curl "${opts[@]}" "$UPLOAD_URL" 2>&1); then
  echo "$("${run[@]}" date -u +%FT%TZ) upload ok"
else
  echo "$("${run[@]}" date -u +%FT%TZ) upload FAILED: $out"
fi
