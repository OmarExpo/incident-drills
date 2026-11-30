# Drill 04: Service with no endpoints

**Runs in:** Killercoda Kubernetes · **Time:** 30 min · **You'll practise:** following traffic hop by hop (client → Service → endpoints → pods), labels and selectors

## The story

The shop's frontend can't reach the orders service: **every call fails**. The orders pods look perfectly healthy. An hour ago, someone merged "chore: standardise labels to app.kubernetes.io/name".

## How traffic reaches a pod

```
frontend ──► Service "orders" (a stable virtual IP + DNS name)
                 │  selector: which pod labels to send traffic to
                 ▼
             EndpointSlices (the list of Ready pod IPs that match the selector)
                 │
                 ▼
             pods with matching labels
```

A Service doesn't point at a Deployment. It points at **whichever Ready pods have the labels in its selector**. If nothing matches, the endpoint list is empty and traffic has nowhere to go.

## 1. Deploy

**Killercoda:**

```bash
cd ~/incident-drills && git pull
kubectl apply -f drills/04-no-endpoints/argocd-app.yaml
argocd app get drill-04
kubectl -n orders logs deploy/frontend --tail=3      # GET /orders -> 200
```

## 2. Break it

**Laptop:** `drills/04-no-endpoints/break.sh` · **Killercoda:** wait a minute or `argocd app sync drill-04`.

## 3. Investigate: walk the path from the client

| # | Command | Look for |
|---|---|---|
| 1 | `kubectl -n orders logs deploy/frontend --tail=5` | The symptom, from the caller's side. What kind of error? |
| 2 | `kubectl -n orders get pods -o wide` | Are the orders pods Running *and* Ready? |
| 3 | `kubectl -n orders get svc orders` | Does the Service exist, with an IP and port? |
| 4 | `kubectl -n orders get endpointslices -l kubernetes.io/service-name=orders` | **Does the Service have any pod IPs behind it?** |
| 5 | `kubectl -n orders get svc orders -o jsonpath='{.spec.selector}'` | What the Service looks for |
| 6 | `kubectl -n orders get pods --show-labels` | What the pods actually have |
| 7 | `kubectl -n orders get pods -l app.kubernetes.io/name=orders` | Test the selector directly: does it match anything? |
| 8 | **Laptop:** `git log --oneline -3 -- drills/04-no-endpoints` and `git show <sha>` | The change |

Reading tips:
- curl exit 7 = connection refused. With no endpoints, kube-proxy rejects the connection immediately. (Through an ingress controller like ingress-nginx you'd see **503 Service Unavailable** instead.)
- Pods Ready but endpoints empty → selector problem. Pods *not* Ready → readiness problem: look at the probe instead.

**Stop. Write your root cause.**

<details><summary>Answer</summary>

The commit changed the Service selector to `app.kubernetes.io/name: orders`, but the pods are still labelled `app: orders`. The selector matches no pods, so there are no endpoints and every connection is refused. The pods themselves are fine.

</details>

## 4. Fix it in the right place

**Quick, safe fix: revert.** Laptop:

```bash
git pull && git log --oneline -3 -- drills/04-no-endpoints
git revert --no-edit <sha> && git push
```

Why not `kubectl label pods ... app.kubernetes.io/name=orders`? It works for a few minutes. Then the next rollout creates new pods from the template in Git without that label, and the outage comes back. Argo CD also reverts the Service.

**How to do the label migration properly (fix forward, try it as a PR):**
1. Add the new label to the **pod template** alongside the old one. Don't touch the Deployment's `spec.selector`: it's immutable, and changing it makes Argo CD's sync fail.
2. Once the new pods are running with both labels, switch the Service selector.
3. Old label removal, if ever, comes much later.

## 5. Verify

```bash
kubectl -n orders get endpointslices -l kubernetes.io/service-name=orders   # two pod IPs
kubectl -n orders logs deploy/frontend --tail=3                             # -> 200
```

## 6. Prevent it: the CI guard

**Laptop:** `drills/04-no-endpoints/break.sh --pr`

The `policy` job fails with `policy/service-selector`: the Service selects `{'app.kubernetes.io/name': 'orders'}`, but no pods in the change have those labels. It also lists the labels the pods do have. The check renders the manifests and matches every Service selector against the pod templates: a cheap check that catches a whole class of outage. Close the PR afterwards.

## 7. Postmortem

`cp postmortems/TEMPLATE.md postmortems/04-$(date +%F).md`

## Interview angle

"I follow the request path: client error, Service, endpoints, pods. The pods were Ready but the Service had no endpoints, so it had to be the selector. Comparing it with the pod labels showed a rename that only touched the Service. I reverted in Git, and for the real migration I'd add the new label to the pods first and switch the selector second. A CI check that matches selectors against pod labels would have blocked the PR."
