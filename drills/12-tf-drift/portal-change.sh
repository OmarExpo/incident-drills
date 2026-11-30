#!/usr/bin/env bash
# Drill 12: during last week's incident, someone "temporarily" opened SSH to the world in the portal.
# Run in Killercoda (or wherever you ran 'tofu apply').
set -euo pipefail
cd "$(dirname "$0")/tofu"
f=out/nsg-prod-ssh-rule.json
[ -f "$f" ] || { echo "Run 'tofu apply' first (README step 1)."; exit 1; }
python3 - "$f" <<'PY'
import json, sys
p = sys.argv[1]
rule = json.load(open(p))
rule["sources"] = ["*"]
json.dump(rule, open(p, "w"))
PY
echo "2026-11-20T22:41:07Z  ops.jens@acme.dk  Microsoft.Network/networkSecurityGroups/securityRules/write  nsg-prod/ssh  source=*" >> out/activity.log
echo "A change was made outside Git a few days ago. Nobody mentioned it. Carry on with step 3."
