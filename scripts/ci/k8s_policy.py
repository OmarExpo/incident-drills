#!/usr/bin/env python3
"""Policy checks for rendered Kubernetes manifests (the output of `kubectl kustomize`, on stdin).

Each rule catches a class of change that is valid YAML, passes schema validation,
and still breaks production. Every rule maps to a drill:

  required-env       01  app needs an env var that nothing provides
  image-exists       02  image tag not found in its registry
  service-selector   04  Service selects no pods -> no endpoints
  dns-egress         05  NetworkPolicy restricts egress but doesn't allow DNS
  service-port       06  Service targetPort doesn't match any container port
  resources          07  container without memory request/limit
"""
import argparse
import shutil
import subprocess
import sys

import yaml

ap = argparse.ArgumentParser()
ap.add_argument("--drill", default="")
ap.add_argument("--no-image-check", action="store_true", help="skip registry lookups (offline use)")
args = ap.parse_args()

docs = [d for d in yaml.safe_load_all(sys.stdin) if isinstance(d, dict) and d.get("kind")]
errors = []


def err(rule, msg):
    errors.append((rule, msg))


def ns(o):
    return o.get("metadata", {}).get("namespace", "default")


def ident(o):
    return f"{o['kind']}/{o['metadata']['name']}"


WORKLOAD_KINDS = {"Deployment", "StatefulSet", "DaemonSet", "Job", "CronJob"}


def template(o):
    if o["kind"] == "CronJob":
        return o["spec"]["jobTemplate"]["spec"]["template"]
    return o["spec"]["template"]


def containers(o, init=True):
    spec = template(o)["spec"]
    return spec.get("containers", []) + (spec.get("initContainers", []) if init else [])


workloads = [d for d in docs if d["kind"] in WORKLOAD_KINDS]
configmaps = {(ns(d), d["metadata"]["name"]): (d.get("data") or {}) for d in docs if d["kind"] == "ConfigMap"}
secrets = {(ns(d), d["metadata"]["name"]): {**(d.get("data") or {}), **(d.get("stringData") or {})}
           for d in docs if d["kind"] == "Secret"}

# --- required-env (drill 01) -------------------------------------------------
for w in workloads:
    for c in containers(w):
        provided = set()
        for e in c.get("env", []):
            ref = (e.get("valueFrom") or {}).get("configMapKeyRef")
            if ref and not ref.get("optional"):
                keys = configmaps.get((ns(w), ref["name"]))
                if keys is not None and ref["key"] not in keys:
                    err("required-env", f"{ident(w)} container '{c['name']}': env {e['name']} reads key "
                        f"'{ref['key']}' from ConfigMap '{ref['name']}', but that key doesn't exist "
                        f"(keys: {', '.join(sorted(keys)) or 'none'})")
            provided.add(e["name"])
        for ef in c.get("envFrom", []):
            is_cm = "configMapRef" in ef
            ref = ef.get("configMapRef") or ef.get("secretRef")
            keys = (configmaps if is_cm else secrets).get((ns(w), ref["name"]))
            if keys is None:
                continue  # defined elsewhere; can't check
            provided |= {ef.get("prefix", "") + k for k in keys}
        wanted = (w["metadata"].get("annotations") or {}).get("drills/required-env", "")
        for var in [v.strip() for v in wanted.split(",") if v.strip()]:
            if var not in provided:
                err("required-env", f"{ident(w)} container '{c['name']}' needs env var {var} (see its "
                    f"drills/required-env annotation), but nothing provides it. Provided: "
                    f"{', '.join(sorted(provided)) or 'none'}")

# --- service-selector + service-port (drills 04, 06) -------------------------
def matches(selector, labels):
    return all(labels.get(k) == v for k, v in selector.items())


for s in [d for d in docs if d["kind"] == "Service"]:
    sel = s["spec"].get("selector")
    if not sel or s["spec"].get("type") == "ExternalName":
        continue  # selector-less Services are managed by hand on purpose
    matched = [w for w in workloads if ns(w) == ns(s) and matches(sel, template(w)["metadata"].get("labels", {}))]
    if not matched:
        pods = [f"{ident(w)} {template(w)['metadata'].get('labels', {})}" for w in workloads if ns(w) == ns(s)]
        err("service-selector", f"{ident(s)} in namespace '{ns(s)}' selects {sel}, but no pods in this change "
            f"have those labels, so it will have NO endpoints. Pods here: {'; '.join(pods) or 'none'}")
        continue
    for p in s["spec"].get("ports", []):
        target = p.get("targetPort", p["port"])
        for w in matched:
            ports = [cp for c in containers(w, init=False) for cp in c.get("ports", [])]
            if not ports:
                continue  # nothing declared; can't check
            numbers = [cp["containerPort"] for cp in ports]
            names = [cp.get("name") for cp in ports if cp.get("name")]
            if isinstance(target, int) and target not in numbers:
                err("service-port", f"{ident(s)} port {p['port']} forwards to targetPort {target}, but "
                    f"{ident(w)} listens on {numbers}. Tip: name the port (e.g. 'http') and use the name.")
            if isinstance(target, str) and target not in names:
                err("service-port", f"{ident(s)} port {p['port']} forwards to named port '{target}', but "
                    f"{ident(w)} has named ports {names or 'none'}")

# --- dns-egress (drill 05) ---------------------------------------------------
policies = {}
for p in [d for d in docs if d["kind"] == "NetworkPolicy"]:
    policies.setdefault(ns(p), []).append(p)
for namespace, pols in policies.items():
    if not any("Egress" in (p["spec"].get("policyTypes") or []) for p in pols):
        continue
    rules = [r for p in pols for r in (p["spec"].get("egress") or [])]
    allows_dns = any(str(port.get("port")) == "53" for r in rules for port in (r.get("ports") or []))
    allows_all = any(not r.get("ports") and not r.get("to") for r in rules)
    if not (allows_dns or allows_all):
        err("dns-egress", f"namespace '{namespace}': NetworkPolicies restrict egress "
            f"({', '.join(p['metadata']['name'] for p in pols)}) but none allows port 53 to kube-dns. "
            f"Every DNS lookup from these pods will time out.")

# --- resources (drill 07) ----------------------------------------------------
for w in workloads:
    for c in containers(w):
        r = c.get("resources") or {}
        if not (r.get("requests") or {}).get("memory") or not (r.get("limits") or {}).get("memory"):
            err("resources", f"{ident(w)} container '{c['name']}' must set memory requests and limits")

# --- image-exists (drill 02) -------------------------------------------------
if not args.no_image_check and shutil.which("docker"):
    for image in sorted({c["image"] for w in workloads for c in containers(w)}):
        r = subprocess.run(["docker", "manifest", "inspect", image], capture_output=True, text=True, timeout=90)
        if r.returncode != 0:
            err("image-exists", f"image {image} was not found in its registry "
                f"({(r.stderr or r.stdout).strip()[:150]}). Was it built and pushed?")

# --- report ------------------------------------------------------------------
label = f" [{args.drill}]" if args.drill else ""
for rule, msg in errors:
    print(f"::error title=policy/{rule}{label}::{msg}")
if errors:
    print(f"FAIL{label}: {len(errors)} policy problem(s)")
    sys.exit(1)
print(f"OK{label}: {len(workloads)} workloads, "
      f"{len([d for d in docs if d['kind'] == 'Service'])} services checked")
