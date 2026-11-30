#!/usr/bin/env bash
# Render the logrotate template and let logrotate itself check it (debug mode changes nothing).
set -euo pipefail
d=drills/09-disk-deleted/ansible
python3 - "$d" <<'PY' > /tmp/telemetryd.logrotate
import sys, yaml, jinja2
d = sys.argv[1]
v = yaml.safe_load(open(f"{d}/vars.yml"))
print(jinja2.Template(open(f"{d}/templates/logrotate.j2").read(), trim_blocks=True).render(**v))
PY
cat /tmp/telemetryd.logrotate
if command -v logrotate >/dev/null; then logrotate -d -s /tmp/logrotate.state /tmp/telemetryd.logrotate 2>&1 | tail -3; fi
