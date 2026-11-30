#!/usr/bin/env bash
# Drill 05: the security team adds default-deny NetworkPolicies. Run on your laptop.
HERE=$(cd "$(dirname "$0")" && pwd)
source "$HERE/../../scripts/lib.sh" "$@"
cat > drills/05-dns-netpol/app/security.yaml <<'YAML'
# Zero-trust for the reports namespace: deny everything, then allow only what reports needs.
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: default-deny-all
  namespace: reports
spec:
  podSelector: {}
  policyTypes: [Ingress, Egress]
---
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: allow-postgres
  namespace: reports
spec:
  podSelector:
    matchLabels:
      app: reports
  policyTypes: [Egress]
  egress:
    - to:
        - namespaceSelector:
            matchLabels:
              kubernetes.io/metadata.name: data
      ports:
        - protocol: TCP
          port: 5432
YAML
grep -q 'security.yaml' drills/05-dns-netpol/app/kustomization.yaml || echo "  - security.yaml" >> drills/05-dns-netpol/app/kustomization.yaml
ship "security: default-deny NetworkPolicies for reports" "reports-default-deny"
