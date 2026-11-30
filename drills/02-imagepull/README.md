# Drill 02: ImagePullBackOff from a tag that was never built

**Runs in:** Killercoda Kubernetes + GitHub Actions · **Time:** 45 min (first time, including the one-off setup) · **You'll practise:** the full CI/CD loop (build → promote → Argo CD rolls out), reading pull errors, rolling back through the pipeline

## The story

Releases of `web-frontend` work in two steps, like many GitOps teams:

1. **CI builds** an image and pushes it to GHCR (`build-web-frontend` workflow). Building doesn't deploy anything.
2. **Promote** writes the chosen tag into Git (`promote-web-frontend` workflow edits `app/kustomization.yaml` and commits). Argo CD sees the commit and rolls the new version out.

Someone was in a hurry: they promoted `v1.2.0`, unticked "check the image exists" because it was "slow", and went to lunch. Ten minutes later: **rollout stuck, one new pod not ready**.

```
 code ──► build-web-frontend ──► image in GHCR      (CI: makes an artifact)
                                      │
 promote-web-frontend ──► commit "newTag: v1.x" ──► Git ──► Argo CD ──► cluster   (CD: GitOps)
```

## 0. One-off setup: build the first images

**Laptop** (or GitHub → Actions → build-web-frontend → Run workflow):

```bash
gh workflow run build-web-frontend.yaml -f version=v1.0.0
gh run watch                    # wait for it to finish
gh workflow run build-web-frontend.yaml -f version=v1.1.0
```

New GHCR packages are **private**, and Killercoda can't pull private images without credentials. Make the package public: GitHub → your profile → **Packages → web-frontend → Package settings → Change visibility → Public**.

## 1. Deploy, then do a proper release

**Killercoda:**

```bash
cd ~/incident-drills && git pull
kubectl apply -f drills/02-imagepull/argocd-app.yaml
argocd app get drill-02                     # Synced, Healthy
kubectl -n web get pods                     # 3/3 Running
kubectl -n web run curl --rm -i --restart=Never --image=curlimages/curl -- curl -s web-frontend
#  -> <h1>web-frontend v1.0.0</h1>
```

Now a good release. **Laptop:**

```bash
gh workflow run promote-web-frontend.yaml -f tag=v1.1.0     # verify is on by default
git pull && git log --oneline -1                            # "deploy: web-frontend v1.1.0" by github-actions[bot]
```

**Killercoda**, watch the rolling update happen:

```bash
kubectl -n web get pods -w        # one new pod starts, becomes Ready, one old pod stops... (Ctrl+C)
kubectl -n web run curl --rm -i --restart=Never --image=curlimages/curl -- curl -s web-frontend
#  -> v1.1.0
```

That's GitOps CD: the pipeline only wrote to Git. Nothing in GitHub has credentials for your cluster.

## 2. Break it

**Laptop:** `drills/02-imagepull/break.sh`

**Killercoda:** wait a minute, or `argocd app sync drill-02`.

## 3. Investigate

| # | Command | Look for |
|---|---|---|
| 1 | `kubectl -n web get pods` | How many pods are healthy, and what state is the new one in? |
| 2 | `argocd app get drill-02` | Sync vs Health. What does Argo think? |
| 3 | `kubectl -n web describe pod <the not-ready pod>` | Events at the bottom: the exact pull error |
| 4 | `kubectl -n web rollout status deploy/web-frontend --timeout=10s` | Is the rollout progressing or stuck? |
| 5 | `kubectl -n web run curl --rm -i --restart=Never --image=curlimages/curl -- curl -s web-frontend` | Are users affected? |
| 6 | **Laptop:** `git pull && git log --oneline -3 -- drills/02-imagepull` | Who changed what? |
| 7 | **Laptop:** `gh run list --workflow promote-web-frontend.yaml -L 3` and `gh run list --workflow build-web-frontend.yaml -L 3` | Was the tag ever built? Was verify on? |
| 8 | GitHub → Packages → web-frontend | Which tags actually exist |

Reading the pull error:
- `not found` / `manifest unknown` → the tag doesn't exist.
- `401 Unauthorized` / `403 Forbidden` / `denied` → credentials or a private package.
- `toomanyrequests` → registry rate limit.

**Stop. Write the root cause and the user impact in one sentence each.**

<details><summary>Answer</summary>

Root cause: the promote pipeline wrote `newTag: v1.2.0` to Git with verification off, but `v1.2.0` was never built, so the kubelet gets `not found` from GHCR → ErrImagePull → ImagePullBackOff.

Impact: **none for users**. `maxUnavailable: 0` means Kubernetes never removes an old pod until a new one is Ready, so 3 × v1.1.0 keep serving. The release is blocked, but there's no outage. The rollout strategy did its job, and it's worth saying so in the postmortem.

</details>

## 4. Fix it in the right place

The desired state in Git points at an image that doesn't exist. Change the desired state, through the same pipeline that made the change, so the audit trail stays in one place.

**Roll back by promoting the last good tag. Laptop:**

```bash
gh workflow run promote-web-frontend.yaml -f tag=v1.1.0
```

(A `git revert` of the bot's commit is equally valid. Both are Git changes that Argo CD deploys.)

If you actually want v1.2.0, roll forward properly instead: build it, then promote it with verify on.

```bash
gh workflow run build-web-frontend.yaml -f version=v1.2.0 && gh run watch
gh workflow run promote-web-frontend.yaml -f tag=v1.2.0
```

Why not `kubectl rollout undo`? It changes the cluster, not Git. Argo CD (selfHeal on) puts `v1.2.0` straight back, and you're fighting your own automation.

## 5. Verify

```bash
kubectl -n web get pods                        # 3/3 Running, no ImagePullBackOff pod
kubectl -n web rollout status deploy/web-frontend
argocd app get drill-02                        # Synced, Healthy
kubectl -n web run curl --rm -i --restart=Never --image=curlimages/curl -- curl -s web-frontend
```

## 6. Prevent it: two guards

**Guard 1, in the pipeline.** Promote `v9.9.9` with verify on (the default):

```bash
gh workflow run promote-web-frontend.yaml -f tag=v9.9.9
gh run watch           # fails: "promote blocked ... does not exist in GHCR"
```

Nothing reaches Git, so nothing reaches the cluster. The real lesson: **a safety check that someone can untick will get unticked.** The better fix is to delete the `verify` input from the workflow so the check always runs. Try it as a PR.

**Guard 2, on pull requests.** If someone edits the tag by hand in a PR:

```bash
drills/02-imagepull/break.sh --pr
```

The `policy` job runs `policy/image-exists`, which looks up every image in the manifests with `docker manifest inspect` and fails on `v1.2.0`. Close the PR afterwards.

## 7. Postmortem

`cp postmortems/TEMPLATE.md postmortems/02-$(date +%F).md`. Include the "what went well" (the rolling update protected users) as well as the action items (make verification mandatory).

## Interview angle

"I separate build from deploy: CI builds and pushes an immutable tag, and deployment is a commit that changes the tag in Git, which Argo CD pulls. When a rollout stuck on ImagePullBackOff, the event said `not found`, which rules out credentials and points to the tag. The pipeline history showed it was promoted with verification skipped. I rolled back by promoting the last good tag through the same pipeline. Users weren't affected because `maxUnavailable: 0` kept the old pods serving. Action item: make the image-exists check non-optional."
