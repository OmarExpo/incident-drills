# Drill 07: OOMKilled after a workload change

**Runs in:** Killercoda Kubernetes · **Time:** 30 min · **You'll practise:** exit code 137, container limits vs node memory, and an honest lesson: **what CI can't catch**

## The story

`image-resizer` restarts every few minutes and the queue is backing up. Yesterday's change: "feat: process 4K images in a single batch". The node looks healthy.

## Requests and limits, in one paragraph

`requests.memory` is what the scheduler **reserves** for the pod when choosing a node. `limits.memory` is the **ceiling**: if the container's processes go over it, the Linux kernel kills the biggest process, and Kubernetes reports `OOMKilled`, exit code **137** (128 + signal 9). This happens even when the node has plenty of free memory. It's the container's own limit, not the node's.

## 1. Deploy

```bash
cd ~/incident-drills && git pull
kubectl apply -f drills/07-oomkilled/argocd-app.yaml
argocd app get drill-07
kubectl -n media logs deploy/image-resizer --tail=4     # batches complete
```

## 2. Break it

**Laptop:** `drills/07-oomkilled/break.sh` · **Killercoda:** wait or `argocd app sync drill-07`.

## 3. Investigate

| # | Command | Look for |
|---|---|---|
| 1 | `kubectl -n media get pods -w` (Ctrl+C after ~30s) | STATUS flipping, RESTARTS climbing |
| 2 | `kubectl -n media describe pod <pod>` | `Last State: Terminated`, **Reason** and **Exit Code**; `Limits` and `Requests` |
| 3 | `kubectl -n media logs <pod> --previous --tail=3` | The last thing it did before dying |
| 4 | `kubectl describe node <node> \| grep -A6 Conditions` | Is the *node* under memory pressure? |
| 5 | `kubectl top pod -n media` | Live usage vs limit (needs metrics-server; skip if it errors) |
| 6 | **Laptop:** `git log --oneline -3 -- drills/07-oomkilled` and `git show <sha>` | What changed in the workload |

**Stop. Write your root cause.**

<details><summary>Answer</summary>

The change raised `BATCH_MB` from 64 to 200, so each batch holds ~200 MB in memory, but the container's limit is 128Mi. The kernel kills the process (`OOMKilled`, exit 137) as soon as a batch is allocated; the last log line is always "processing batch". The node is fine (`MemoryPressure False`): it's the container limit. Nothing is wrong with the code; the resources didn't follow the workload change.

</details>

## 4. Fix it in the right place

Two valid fixes, both in Git. Choosing between them is the real decision:

- **The feature is wanted:** raise the memory to fit it. Measure first: 200 MB of data plus ~15 MB of Python, plus headroom.
- **The feature isn't worth the memory:** revert, or lower `BATCH_MB` to a size that fits.

**Laptop** (fix forward):

```bash
# in drills/07-oomkilled/app/image-resizer.yaml set:  requests.memory: 256Mi   limits.memory: 320Mi
git commit -am "image-resizer: memory for 200 MB batches (256Mi request, 320Mi limit)" && git push
```

Before raising limits in real life, check the node can actually fit it: `kubectl describe node <node> | grep -A8 "Allocated resources"`. Requests have to fit on some node, or the pod sits in Pending.

Why not delete the limit? Without one, a single runaway pod can eat the node's memory and take its neighbours down with it.

## 5. Verify

```bash
kubectl -n media get pods                               # RESTARTS stays put
kubectl -n media logs deploy/image-resizer --tail=4     # "batch N done" lines with 200 MB
```

Wait two or three batches (10 s each) before calling it fixed.

## 6. Prevent it: what CI can and can't do

**Laptop:** `scripts/reset-drill.sh 07`, then `drills/07-oomkilled/break.sh --pr`.

The `policy` check **passes**. That's the lesson. The change is valid, the limits are set (`policy/resources` checks that), and no static check can know how much memory 200 MB batches need at runtime. Close the PR.

Guards that do work for this class of problem:
1. **Monitoring as code:** `prevention/alert-rules.yaml` has two Prometheus alerts: one when a container is OOMKilled, one when it sits above 90% of its limit for 10 minutes. The second fires *before* the outage.
2. **A load test in staging** with production-sized inputs, before promoting.
3. **Review:** a change to a sizing parameter (`BATCH_MB`) should make the reviewer ask "and the memory limit?". A PR template checklist helps.

## 7. Postmortem

`cp postmortems/TEMPLATE.md postmortems/07-$(date +%F).md`. Be honest under "How it got through": CI had no way to know, so the action items are monitoring and load testing, not another policy rule.

## Interview angle

"Exit code 137 with reason OOMKilled, and the node not under pressure, means the container hit its own memory limit. The last log line was always the batch allocation, and the recent change raised the batch size threefold. I fixed it in Git by sizing memory for the new batch, after checking the node could fit the request. I'd be clear that CI can't catch this. The guard is an alert when usage stays above 90% of the limit, plus a load test with real input sizes."
