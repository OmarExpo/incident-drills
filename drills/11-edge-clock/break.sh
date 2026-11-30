#!/usr/bin/env bash
# Drill 11: Japan devices are pointed at the site NTP server only. Run on your laptop.
HERE=$(cd "$(dirname "$0")" && pwd)
source "$HERE/../../scripts/lib.sh" "$@"
sed -i '/2.pool.ntp.org/d; /time.cloudflare.com/d' drills/11-edge-clock/ansible/vars.yml
ship "jp sites: use the site NTP server only" "jp-site-ntp"
