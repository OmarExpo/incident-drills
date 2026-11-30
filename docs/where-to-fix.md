# Where to fix: the ideas behind every drill

## 1. Git is the source of truth. The cluster is a copy.

In a GitOps setup, the Git repo describes what *should* run. Argo CD (for Kubernetes) or ansible-pull (for servers) keeps making the real system match it.

So if you fix something by hand (`kubectl edit`, `nft add rule`, a change in the Azure portal):

- it can be **undone** on the next sync, sometimes within seconds (drill 03);
- or worse, it **stays**, and now Git lies about production. The broken version is still in Git, waiting to come back on the next deploy, rebuild or disaster recovery.

**Rule:** the fix goes where the problem is *defined*. Almost always that's a Git commit.

## 2. Where exactly? Ask "where was this decided?"

| What's wrong | Where it's defined | The fix |
|---|---|---|
| A config value, label, port, NetworkPolicy, resource limit | Manifests in Git (`drills/NN/app/`) | Revert the bad commit, or a PR that fixes it forward |
| Which image version runs | The image tag in Git, written by the promote pipeline | Promote a good tag (or revert the promote commit) |
| A bug in the app itself | Application code | Code fix → CI builds a new image → promote that tag |
| Firewall, sshd, chrony, log rotation on servers | Ansible vars/templates in Git | Change the vars, ansible-pull applies them |
| Cloud resources (NSG, VNet) | OpenTofu/Terraform code in Git | Change the code, plan, apply. Never just in the portal |
| Things that expire or drift with time (certs, clocks, disk) | Nowhere: they're runtime | Fix by runbook, then add monitoring/automation **as code** so it can't surprise you again |

## 3. Revert or fix forward?

- **Revert** (`git revert <sha>`) when the bad change is recent and clearly the cause. It's fast, safe and reviewable. It's the default during an incident.
- **Fix forward** (a new commit that corrects it) when reverting would be riskier, for example when the bad change was bundled with a database migration or other changes you need to keep.

Either way, the change goes through Git so the history shows what happened.

## 4. Emergencies: break-glass, then backport

Sometimes production is down and a hand fix is faster than a PR. That's allowed, as long as you do it on purpose:

1. **Pause automation** so it doesn't fight you: `argocd app set <app> --sync-policy none`.
2. Make the hand fix and confirm service is restored.
3. **Backport** the same fix to Git as a PR, merge it, and turn automation back on.
4. Write it in the postmortem: what you changed by hand, and when Git caught up.

A hand fix that never reaches Git is how drift starts (drills 03 and 12).

## 5. CI vs CD, and why a check after merge is too late

- **CI (continuous integration)** runs on every change: checks it, tests it, builds artifacts (container images).
- **CD (continuous delivery/deployment)** gets the change running. In GitOps, CD is *pull*: the pipeline never runs `kubectl apply` against production. It writes to Git, and Argo CD pulls.

```
 PR opened ──► CI: validate + policy ──► review ──► merge to main ──► Argo CD pulls ──► running
                     ▲                                  ▲
         stops bad changes here                 a check here only tells you
         (if it's a required check)             it's already broken
```

That's why this repo runs **policy checks on pull requests**, and why branch protection makes them **required**. In every drill you first see the incident happen (the change bypassed review), then open the same change as a PR and watch the guard stop it.

## 6. Push vs pull deployment

| | Push (classic pipeline) | Pull (GitOps) |
|---|---|---|
| Who deploys | The CI runner runs `kubectl`/`ssh` against prod | An agent inside prod (Argo CD, ansible-pull) pulls from Git |
| Credentials | CI holds cluster/server credentials | Nothing outside needs prod credentials |
| Drift | Unnoticed until the next deploy | Detected and shown continuously (OutOfSync) |
| Rollback | Re-run an old pipeline | `git revert` |

This repo uses pull everywhere, which also suits fleets of remote devices behind firewalls: they only need outbound access to Git.

## 7. What CI can't catch

CI checks the *change*. It can't see:

- how much memory a real workload needs under real traffic (drill 07);
- things that change with time: certificates, clocks, disks filling up (drills 08, 09, 11);
- changes made outside Git (drills 03, 12).

For those, the guard is **monitoring and alerts, also kept as code**: an alert rule in Git, a CronJob that checks expiry, a scheduled drift check. A good postmortem says which kind of guard fits.

## 8. The troubleshooting method used in every drill

1. **Triage:** what's broken, for whom, since when? What changed recently?
2. **Observe:** gather evidence, starting with the cheapest, broadest command.
3. **Hypothesise:** one cause, in one sentence, that explains *all* the evidence.
4. **Fix** in the right place (above).
5. **Verify** with evidence, not hope.
6. **Postmortem:** timeline, root cause, why it got through, and the guard that stops it next time.
