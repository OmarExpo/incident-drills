#!/usr/bin/env bash
# Drill 10 guard: the firewall must accept every port in the collector's service contract.
set -euo pipefail
python3 - <<'PY'
import sys, yaml
d = "drills/10-nftables-port"
allowed = set(yaml.safe_load(open(f"{d}/ansible/vars.yml"))["collector_allowed_tcp"] or [])
required = {}
for line in open(f"{d}/required-ports.txt"):
    line = line.split("#")[0].strip()
    if line:
        port, name = line.split(None, 1)
        required[int(port)] = name
missing = {p: n for p, n in required.items() if p not in allowed}
for p, n in missing.items():
    print(f"::error file={d}/ansible/vars.yml,title=policy/required-ports [10-nftables-port]::"
          f"port {p} ({n}) is in required-ports.txt but the firewall would drop it")
if missing:
    sys.exit(1)
print(f"OK [10-nftables-port]: all required ports allowed: {sorted(required)}")
PY
