#!/usr/bin/env bash
# Drill 13: MQTTS is opened for the devices, but the new rule is added at the end. Run on your laptop.
HERE=$(cd "$(dirname "$0")" && pwd)
source "$HERE/../../scripts/lib.sh" "$@"
python3 - <<'PY'
import json
p = "drills/13-nsg-priority/tofu/nsg-rules.auto.tfvars.json"
data = json.load(open(p))
data["nsg_rules"].append({"name": "allow-mqtts", "priority": 300, "access": "Allow", "protocol": "Tcp",
                          "port": "8883", "source": "203.0.113.0/24"})
with open(p, "w") as f:
    f.write('{\n  "nsg_rules": [\n')
    f.write(",\n".join("    " + json.dumps(r) for r in data["nsg_rules"]))
    f.write("\n  ]\n}\n")
PY
ship "iot: open MQTTS 8883 for devices" "open-mqtts"
