# Drill 03: Argo CD OutOfSync from a hand-made change

**Runs in:** Killercoda Kubernetes · **Time:** 30 min · **You'll practise:** reading drift, finding *who* changed a field, deciding whether Git or the cluster is right

## The story

The `payments` app has been **OutOfSync** in Argo CD for 45 minutes. Nobody merged anything to it today. It's still Healthy, so nobody's shouting, but production no longer matches Git, and nobody knows why.

This drill is different: the bad change didn't come through Git at all. That's exactly the problem.

## 1. Deploy

**Killercoda:**

```bash
cd ~/incident-drills && git pull
kubectl apply -f drills/03-argo-drift/argocd-app.yaml
argocd app get drill-03                # Synced, Healthy
kubectl -n payments get deploy         # 2/2
```

Note `selfHeal: false` in `argocd-app.yaml`. Argo CD applies changes that arrive in Git, but leaves hand-made changes alone and only reports them.

## 2. Break it

**Killercoda** (this break happens in the cluster, the way a real one would):

```bash
bash drills/03-argo-drift/break.sh
```

## 3. Investigate

| # | Command | Look for |
|---|---|---|
| 1 | `argocd app get drill-03` | Sync status vs health. Which resource is OutOfSync? |
| 2 | `argocd app diff drill-03` | Exactly which fields differ between Git and the cluster |
| 3 | `kubectl -n payments get hpa` | Could an autoscaler explain the replica count? |
| 4 | `kubectl -n payments get deploy payments --show-managed-fields -o jsonpath='{range .metadata.managedFields[*]}{.manager}{"\t"}{.operation}{"\t"}{.subresource}{"\t"}{.time}{"\n"}{end}'` | **Who** changed fields, and when |
| 5 | `kubectl -n payments get events --sort-by=.lastTimestamp \| tail -5` | When the scaling happened |
| 6 | **Laptop:** `git log --oneline -3 -- drills/03-argo-drift` | Was there a Git change? (There wasn't.) |

How to read `managedFields`: every field in a Kubernetes object remembers which client last set it. `argocd-controller` = Argo CD applying Git. `kube-controller-manager` = Kubernetes itself. **`kubectl` (or `kubectl-edit`, `kubectl-client-side-apply`) = a human at a terminal.** `subresource: scale` means someone ran `kubectl scale`.

**Stop. Write: what changed, who/what changed it, and whether Git or the cluster is right.**

<details><summary>Answer</summary>

Someone ran `kubectl scale --replicas=6` and `kubectl set env LOADTEST=true` by hand (manager `kubectl`, no HPA, no Git commit). Argo CD reports OutOfSync but doesn't undo it, because `selfHeal: false`.

Whether it's "wrong" depends on what the team needs, and that's the point. Git is supposed to be the source of truth. You decide which state is right, then make Git say it.

</details>

## 4. Fix it in the right place

This is the one drill where you might not need a commit, because **Git may already be right**.

**Option A: Git is right (2 replicas, no LOADTEST).** Make the cluster match Git again. Killercoda:

```bash
argocd app sync drill-03
```

**Option B: the cluster is right (6 replicas were needed).** Make Git say so, through a PR. Laptop:

```bash
git switch -c payments-6-replicas
sed -i 's/replicas: 2/replicas: 6/' drills/03-argo-drift/app/deployment.yaml
git commit -am "payments: 6 replicas for peak load" && git push -u origin payments-6-replicas
```

Open the PR. Notice that its `policy` check **fails**, and not because of the replicas. It fails because this app has `selfHeal: false` (`drills/03-argo-drift/ci/policy.sh`). Real teams introduce policies this way: once a rule exists, you can't change an app without bringing it into line. Add the selfHeal fix from step 6 to the same branch and the check goes green.

Either way, the bad option is leaving it OutOfSync. Every future sync, rollback or rebuild from Git silently undoes whatever the person intended.

## 5. Verify

```bash
argocd app get drill-03          # Synced, Healthy
argocd app diff drill-03         # no output = no drift
kubectl -n payments get deploy   # the replica count you chose
```

## 6. Prevent it: selfHeal, as code

**Laptop:** turn on selfHeal in Git, via a PR (watch `policy` pass), and merge it:

```bash
git switch main && git pull && git switch -c payments-selfheal
sed -i 's/selfHeal: false.*/selfHeal: true/' drills/03-argo-drift/argocd-app.yaml
git commit -am "payments: enable selfHeal" && git push -u origin payments-selfheal
```

**Killercoda**, after merging: Argo CD doesn't manage its own Application objects in this lab, so apply it:

```bash
git pull && kubectl apply -f drills/03-argo-drift/argocd-app.yaml
bash drills/03-argo-drift/break.sh      # try to drift it again...
kubectl -n payments get deploy -w       # ...Argo puts it back within seconds (Ctrl+C)
```

Next steps a real team would take:
- **App of apps:** one parent Argo CD app that manages all the `argocd-app.yaml` files from Git, so even these are GitOps.
- **RBAC:** humans get read-only `kubectl` in production. Writes go through Git; break-glass access is audited.
- **Alerting:** alert when any app is OutOfSync for more than 15 minutes.

## 7. Postmortem

The interesting part: no Git commit caused this. Under "How the change got through", the answer is that humans had write access and Argo wasn't set to self-heal.

## Interview angle

"OutOfSync but Healthy means production drifted from Git. I used `argocd app diff` to see what changed, and `managedFields` to see who changed it: the manager was `kubectl`, with no HPA, so a person did it by hand. Then I decided which state was correct and made Git say that, either by syncing or by a PR. To prevent it: enable selfHeal, restrict write access in the cluster, and alert on drift."
