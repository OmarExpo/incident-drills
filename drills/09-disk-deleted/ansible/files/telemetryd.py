#!/usr/bin/env python3
"""Stand-in for a telemetry daemon on a remote site gateway.
Like many real daemons it opens its log file ONCE at start and keeps it open."""
import os
import time
from datetime import datetime, timezone

level = os.environ.get("LOG_LEVEL", "info")
log = open("/var/log/telemetryd/telemetry.log", "a", buffering=1)
print(f"telemetryd started, log level {level}", flush=True)
n = 0
while True:
    n += 1
    ts = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    try:
        if level == "debug":
            log.write(f"{ts} DEBUG sample {n} raw={'0' * 1000}\n" * 1000)   # ~1 MB
            time.sleep(0.5)
        else:
            log.write(f"{ts} INFO sample {n} ok\n")
            time.sleep(5)
    except OSError as e:
        print(f"ERROR buffer write failed: {e}", flush=True)
        time.sleep(5)
