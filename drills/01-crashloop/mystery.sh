#!/usr/bin/env bash
# Drill 01, mystery mode: breaks checkout-api in one of four ways through Git. You don't know which.
# The answer is stored locally in .git/drill01-answer (not pushed). Run on your laptop.
HERE=$(cd "$(dirname "$0")" && pwd)
source "$HERE/../../scripts/lib.sh" "$@"
f=drills/01-crashloop
n=$((RANDOM % 4))
case $n in
  0) sed -i 's/- DATABASE_URL=/- DB_URL=/' $f/app/kustomization.yaml
     answer="ConfigMap key renamed DATABASE_URL -> DB_URL: app exits 1 (CrashLoopBackOff)" ;;
  1) sed -i 's/image: busybox:1.36$/image: busybox:1.36-tidy/' $f/app/deployment.yaml
     answer="Image tag busybox:1.36-tidy doesn't exist (ImagePullBackOff)" ;;
  2) python3 - "$f/app/kustomization.yaml" <<'PY'
import sys
p = sys.argv[1]
lines = open(p).read().split("\n")
out, skip = [], False
for line in lines:
    if line.startswith("configMapGenerator:"):
        skip = True
        continue
    if skip and (line.startswith(" ") or line.startswith("#") or line == ""):
        continue
    skip = False
    out.append(line)
open(p, "w").write("\n".join(out).rstrip("\n") + "\n")
PY
     answer="ConfigMap removed from Git; Argo pruned it: container can't be created (CreateContainerConfigError)" ;;
  3) sed -i 's/sleep 3600$/slep 3600/' $f/app/deployment.yaml
     answer="Typo in the container command 'slep': shell exits 127 'not found' (CrashLoopBackOff)" ;;
esac
echo "$answer" > "$ROOT/.git/drill01-answer"
ship "chore: small cleanups" "small-cleanups"
echo "When you've written your root cause: cat .git/drill01-answer"
