#!/usr/bin/env bash
# Render the nftables template and let nft check the syntax (check mode loads nothing).
set -euo pipefail
d=drills/10-nftables-port/ansible
python3 - "$d" <<'PY' > /tmp/collector-nftables.conf
import sys, yaml, jinja2
d = sys.argv[1]
v = yaml.safe_load(open(f"{d}/vars.yml"))
print(jinja2.Template(open(f"{d}/templates/nftables.conf.j2").read()).render(**v))
PY
cat /tmp/collector-nftables.conf
sudo nft -c -f /tmp/collector-nftables.conf && echo "nft syntax OK"
