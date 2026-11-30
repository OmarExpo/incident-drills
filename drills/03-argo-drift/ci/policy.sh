#!/usr/bin/env bash
# Drill 03 guard: Argo CD apps for production must self-heal, so hand-made changes are undone.
set -euo pipefail
python3 - <<'PY'
import sys, yaml
f = "drills/03-argo-drift/argocd-app.yaml"
app = yaml.safe_load(open(f))
auto = (app["spec"].get("syncPolicy") or {}).get("automated") or {}
if not auto.get("selfHeal"):
    print(f"::error file={f},title=policy/self-heal [03-argo-drift]::Argo CD app '{app['metadata']['name']}' "
          "must set syncPolicy.automated.selfHeal: true, so changes made outside Git are reverted")
    sys.exit(1)
print("OK [03-argo-drift]: selfHeal is on")
PY
