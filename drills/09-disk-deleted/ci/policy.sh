#!/usr/bin/env bash
# Drill 09 guard: a long-running daemon's logs must always be rotated, safely, at a sane level.
set -euo pipefail
python3 - <<'PY'
import sys, yaml
f = "drills/09-disk-deleted/ansible/vars.yml"
v = yaml.safe_load(open(f))
errors = []
if not v.get("telemetryd_logrotate_enabled"):
    errors.append("log rotation is disabled - the log will grow until the disk is full")
if not v.get("telemetryd_copytruncate"):
    errors.append("copytruncate is off - telemetryd keeps its log open, so a rename-style rotation would not free space")
if v.get("telemetryd_log_level") not in ("info", "warn", "error"):
    errors.append(f"log level '{v.get('telemetryd_log_level')}' is not allowed on site gateways (use info, warn or error)")
for e in errors:
    print(f"::error file={f},title=policy/log-rotation [09-disk-deleted]::{e}")
if errors:
    sys.exit(1)
print("OK [09-disk-deleted]: rotation on, copytruncate on, level", v["telemetryd_log_level"])
PY
