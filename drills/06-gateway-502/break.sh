#!/usr/bin/env bash
# Drill 06: release v2 of the api moves it to port 3000. Run on your laptop.
HERE=$(cd "$(dirname "$0")" && pwd)
source "$HERE/../../scripts/lib.sh" "$@"
f=drills/06-gateway-502/app/api.yaml
sed -i 's/-listen=:8080/-listen=:3000/; s/hello from api v1/hello from api v2/; s/containerPort: 8080/containerPort: 3000/' $f
ship "release: api v2 (listens on :3000)" "api-v2"
