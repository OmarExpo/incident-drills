# Drill 05: DNS broken by a default-deny NetworkPolicy

**Runs in:** Killercoda Kubernetes · **Time:** 40 min · **You'll practise:** isolating a network problem by comparison, reading NetworkPolicies, fixing forward when reverting would undo a security control

## The story

Nightly reports are failing with `lookup postgres.data.svc.cluster.local: i/o timeout`. This morning the security team merged default-deny NetworkPolicies for the `reports` namespace. Other namespaces are fine.

## Before you start: does your cluster enforce NetworkPolicies?

NetworkPolicies are only enforced if the cluster's network plugin (CNI) supports them. **Killercoda:**

```bash
kubectl -n kube-system get pods | grep -Ei 'calico|canal|cilium'
```

If you see one of those, you're fine. If not, the policies will exist but do nothing, and the drill won't break.

## 1. Deploy

```bash
cd ~/incident-drills && git pull
kubectl apply -f drills/05-dns-netpol/argocd-app.yaml
argocd app get drill-05
kubectl -n reports logs deploy/reports-worker --tail=3     # INFO resolved ...
```

## 2. Break it

**Laptop:** `drills/05-dns-netpol/break.sh` · **Killercoda:** wait or `argocd app sync drill-05`.

## 3. Investigate

The trick with network problems: **compare** a place where it works with a place where it doesn't.

| # | Command | Look for |
|---|---|---|
| 1 | `kubectl -n reports logs deploy/reports-worker --tail=5` | The symptom |
| 2 | `kubectl -n kube-system get pods -l k8s-app=kube-dns` | Is DNS itself (CoreDNS) up? |
| 3 | `kubectl -n default run t1 --rm -i --restart=Never --image=busybox:1.36 -- nslookup postgres.data.svc.cluster.local` | Does DNS work from **another** namespace? |
| 4 | `kubectl -n reports run t2 --rm -i --restart=Never --image=busybox:1.36 -- nslookup postgres.data.svc.cluster.local` | ...and from **this** namespace? |
| 5 | `kubectl -n reports get networkpolicy` | What changed in this namespace? |
| 6 | `kubectl -n reports describe networkpolicy` | Exactly what traffic each policy allows |
| 7 | **Laptop:** `git log --oneline -3 -- drills/05-dns-netpol` | The change |

How NetworkPolicies work, in three rules:
1. If **no** policy selects a pod, all its traffic is allowed.
2. Once **any** policy with `Egress` selects a pod, that pod's outgoing traffic is denied **except** what some policy explicitly allows.
3. Allows add up across policies. There are no "deny" rules, only "not allowed".

So ask: what outgoing traffic does a `reports` pod need, and which policy allows each piece? Don't forget the traffic every app needs and nobody thinks about.

**Stop. Write your root cause.**

<details><summary>Answer</summary>

`default-deny-all` blocks all egress from `reports`, and `allow-postgres` only allows TCP 5432 to the `data` namespace. Every connection by name starts with a DNS lookup to CoreDNS in `kube-system` on **UDP/TCP 53**, which nothing allows. So lookups time out before the app ever tries to reach Postgres. CoreDNS is healthy: the same lookup works from `default`.

</details>

## 4. Fix it in the right place, and this time fix forward

A revert would work, but it would **remove a security control** that the security team deliberately added. That's not your call alone, mid-incident. The right fix keeps default-deny and adds the missing allow.

**Laptop:** create `drills/05-dns-netpol/app/allow-dns.yaml`:

```yaml
apiVersion: networking.k8s.io/v1
kind: NetworkPolicy
metadata:
  name: allow-dns
  namespace: reports
spec:
  podSelector: {}            # every pod in the namespace
  policyTypes: [Egress]
  egress:
    - to:
        - namespaceSelector:
            matchLabels:
              kubernetes.io/metadata.name: kube-system
          podSelector:
            matchLabels:
              k8s-app: kube-dns
      ports:
        - protocol: UDP
          port: 53
        - protocol: TCP      # DNS falls back to TCP for large answers
          port: 53
```

Add `  - allow-dns.yaml` to the `resources:` list in `app/kustomization.yaml`, then:

```bash
git add drills/05-dns-netpol && git commit -m "reports: allow DNS egress to kube-dns" && git push
```

In a real team this would be a PR with the security team as reviewers. Try it that way: it should pass `policy`.

Note the YAML detail: `namespaceSelector` and `podSelector` in the **same** list item means "pods labelled kube-dns *in* kube-system". As two separate items (each with its own `-`) it would mean "anything in kube-system *or* any pod labelled kube-dns anywhere", which is much wider.

## 5. Verify

```bash
kubectl -n reports logs deploy/reports-worker --tail=3      # INFO resolved ...
kubectl -n reports run t2 --rm -i --restart=Never --image=busybox:1.36 -- nslookup postgres.data.svc.cluster.local
kubectl -n reports run t3 --rm -i --restart=Never --image=busybox:1.36 -- wget -T 3 -qO- http://example.com || echo "still blocked - good"
```

The last line proves default-deny is still doing its job for everything else.

## 6. Prevent it: the CI guard

**Laptop:** `scripts/reset-drill.sh 05`, then `drills/05-dns-netpol/break.sh --pr`.

`policy/dns-egress` fails: the namespace restricts egress but no policy allows port 53. Better still: put `allow-dns.yaml` into the **template** the security team uses for every new default-deny, so DNS is allowed from day one. Close the PR afterwards.

## 7. Postmortem

`cp postmortems/TEMPLATE.md postmortems/05-$(date +%F).md`. Include why you fixed forward instead of reverting.

## Interview angle

"I compared: CoreDNS was healthy and the same lookup worked from another namespace, so the difference was in the reports namespace, where a default-deny policy had just landed. It allowed Postgres but not DNS on port 53. Reverting would have removed a security control, so I fixed forward with a narrow allow-dns policy, reviewed with the security team. I'd add a CI check that any egress-restricting policy set also allows DNS, and ship allow-dns as part of the default-deny template."
