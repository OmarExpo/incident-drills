#!/usr/bin/env bash
# Killercoda Kubernetes playground: install Argo CD + CLI and log the CLI in ("core" mode, no password needed).
set -euo pipefail
kubectl create namespace argocd --dry-run=client -o yaml | kubectl apply -f -
kubectl apply -n argocd --server-side --force-conflicts \
  -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml >/dev/null
echo "Argo CD installing. Waiting for it to start (1-3 minutes)..."
kubectl -n argocd rollout status deploy/argocd-repo-server --timeout=300s
kubectl -n argocd rollout status deploy/argocd-server --timeout=300s
kubectl -n argocd rollout status statefulset/argocd-application-controller --timeout=300s

if ! command -v argocd >/dev/null; then
  curl -sSL -o /usr/local/bin/argocd https://github.com/argoproj/argo-cd/releases/latest/download/argocd-linux-amd64
  chmod +x /usr/local/bin/argocd
fi

# Lab only: check Git every 60s instead of ~3 minutes.
kubectl -n argocd patch configmap argocd-cm --type merge -p '{"data":{"timeout.reconciliation":"60s"}}'
kubectl -n argocd rollout restart statefulset/argocd-application-controller
kubectl -n argocd rollout status statefulset/argocd-application-controller --timeout=300s

# The CLI's core mode talks to the cluster directly and needs 'argocd' as the current namespace.
kubectl config set-context --current --namespace=argocd >/dev/null
argocd login --core >/dev/null
echo
echo "Argo CD is ready. Try: argocd app list"
echo "UI password (user admin), only needed for the optional web UI:"
argocd admin initial-password -n argocd | head -1
