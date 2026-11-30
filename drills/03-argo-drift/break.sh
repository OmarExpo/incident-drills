#!/usr/bin/env bash
# Drill 03: someone changes production by hand. Run this one in KILLERCODA (not on your laptop).
set -euo pipefail
kubectl -n payments scale deploy/payments --replicas=6 >/dev/null
kubectl -n payments set env deploy/payments LOADTEST=true >/dev/null
echo "Someone did something in the payments namespace. Over to you."
