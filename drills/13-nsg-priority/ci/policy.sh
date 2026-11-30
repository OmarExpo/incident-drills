#!/usr/bin/env bash
# Drill 13 guard: every Allow rule must sit above (lower number than) every explicit Deny rule,
# and SSH must never be allowed from the internet.
set -euo pipefail
python3 - <<'PY'
import json, sys
f = "drills/13-nsg-priority/tofu/nsg-rules.auto.tfvars.json"
rules = json.load(open(f))["nsg_rules"]
allows = [r for r in rules if r["access"] == "Allow"]
denies = [r for r in rules if r["access"] == "Deny"]
errors = []
if denies:
    first_deny = min(denies, key=lambda r: r["priority"])
    for a in allows:
        if a["priority"] > first_deny["priority"]:
            errors.append(f"Allow rule '{a['name']}' (priority {a['priority']}) comes after Deny rule "
                          f"'{first_deny['name']}' (priority {first_deny['priority']}). Azure checks the lowest "
                          f"number first, so '{a['name']}' can never match. Give it a number below {first_deny['priority']}.")
for a in allows:
    if a["port"] in ("22", "*") and a["source"] in ("*", "Internet", "0.0.0.0/0", "Any"):
        errors.append(f"Allow rule '{a['name']}' opens port {a['port']} to the whole internet")
names = [r["name"] for r in rules]
prios = [r["priority"] for r in rules]
if len(set(prios)) != len(prios):
    errors.append("two rules share a priority number - Azure rejects that")
for e in errors:
    print(f"::error file={f},title=policy/nsg-order [13-nsg-priority]::{e}")
if errors:
    sys.exit(1)
print(f"OK [13-nsg-priority]: {len(allows)} allow rules all above {len(denies)} deny rule(s)")
PY
