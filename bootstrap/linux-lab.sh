#!/usr/bin/env bash
# Killercoda Ubuntu playground: tools for drills 09-14.
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq
apt-get install -yqq ansible git lsof tcpdump nftables faketime sshpass python3-jinja2 curl jq >/dev/null
echo "Linux lab ready: $(ansible --version | head -1)"
