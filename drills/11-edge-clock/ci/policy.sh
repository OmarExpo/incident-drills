#!/usr/bin/env bash
# Drill 11 guard: devices need more than one time source, at least one reachable from anywhere,
# and TLS verification must never be switched off.
set -euo pipefail
python3 - <<'PY'
import sys, yaml
f = "drills/11-edge-clock/ansible/vars.yml"
v = yaml.safe_load(open(f))
src = v.get("ntp_sources") or []
errors = []
if len(src) < 2:
    errors.append(f"only {len(src)} NTP source(s): one unreachable server leaves devices with no time at all")
if not any(not s["host"].endswith(".local") for s in src):
    errors.append("no NTP source outside the site network: if the site server is down, nothing corrects the clock")
if v.get("tls_verify") is not True:
    errors.append("tls_verify must be true: turning it off hides clock problems and opens devices to man-in-the-middle")
for e in errors:
    print(f"::error file={f},title=policy/edge-time [11-edge-clock]::{e}")
if errors:
    sys.exit(1)
print(f"OK [11-edge-clock]: {len(src)} time sources, TLS verification on")
PY
