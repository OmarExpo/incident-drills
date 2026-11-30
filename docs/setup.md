# Setup: from zero to your first drill

About 30 minutes, once. After that, each lab session takes about 5 minutes to start.

## Part A: the repo (laptop, WSL), once

### 1. Unpack and enter the repo

```bash
mkdir -p ~/labs && cd ~/labs
unzip ~/Downloads/incident-drills.zip     # or wherever you saved it
cd incident-drills
find . -name "*.sh" -exec chmod +x {} +     # make sure the scripts are executable
```

### 2. Check your GitHub username in the repo

Argo CD and ansible-pull read the repo from `https://github.com/OmarExpo/incident-drills.git`, and container images go to `ghcr.io/omarexpo/...` (GHCR needs lowercase). If your username or repo name differ, replace them everywhere:

```bash
grep -rIl --exclude-dir=.git 'OmarExpo\|omarexpo' .     # see where it's used
```

### 3. Create the GitHub repo and push

The repo must be **public**: Argo CD and Killercoda read it without credentials. Never commit secrets to it.

With the GitHub CLI:

```bash
git init -b main
git add .
git commit -m "Initial drills"
gh repo create OmarExpo/incident-drills --public --source=. --remote=origin --push
```

Or without `gh`: create an empty public repo called `incident-drills` on github.com (no README), then:

```bash
git init -b main
git add .
git commit -m "Initial drills"
git remote add origin git@github.com:OmarExpo/incident-drills.git
git push -u origin main
```

### 4. Tag the healthy state

`scripts/reset-drill.sh` uses this tag to put a drill back to healthy.

```bash
git tag baseline
git push origin baseline
```

### 5. Let the pipelines write to the repo

Drill 02's promote pipeline commits the new image tag to Git, exactly as real GitOps pipelines do. Allow it:

GitHub → your repo → **Settings → Actions → General → Workflow permissions → Read and write permissions → Save**.

### 6. Check that CI runs

GitHub → **Actions**. You should see a `ci` run for your first push. Open it and look at the three jobs:

- **changes**: works out which drill folders changed.
- **validate**: schema and syntax checks. Runs on every push.
- **policy**: the "would this break production?" checks. Runs on pull requests only.

That split is deliberate: a check that runs only after a merge to main is too late to stop anything. Each drill shows you why.

### 7. Optional, realistic: protect `main`

Settings → **Rules → Rulesets → New branch ruleset**:

- Target: the default branch.
- Turn on **Require a pull request before merging** and **Require status checks to pass**, and add the check `policy`.
- Under **Bypass list**, add **Repository admin**.

The bypass is the "break-glass" route. It lets the `break.sh` scripts push straight to main to simulate an incident, while every normal change has to pass a PR. Real teams keep the same thing for emergencies.

If the drill 02 promote workflow then fails with a "protected branch" error, add **GitHub Actions** to the bypass list too (it commits the new image tag to main), or skip the ruleset for now.

## Part B: each Kubernetes session (drills 01–08)

1. Open **Killercoda → Playgrounds → Kubernetes** (killercoda.com/playgrounds). Sessions are temporary, about an hour, so finish a drill per session.
2. Clone your repo (read-only, no credentials needed) and install Argo CD:

```bash
git clone https://github.com/OmarExpo/incident-drills.git
cd incident-drills
bash bootstrap/install-argocd.sh
```

The script installs Argo CD and its CLI, tells Argo to check Git every 60 seconds (instead of ~3 minutes), and logs the CLI in. It also switches your current kubectl namespace to `argocd`, because the CLI's "core" mode needs that. All drill commands use `-n <namespace>` explicitly, so this doesn't get in the way.

3. Open the drill's README and follow it. Every drill starts with:

```bash
kubectl apply -f drills/01-crashloop/argocd-app.yaml
argocd app get drill-01
```

**Optional: the Argo CD web UI.** `kubectl -n argocd patch svc argocd-server -p '{"spec":{"type":"NodePort"}}'`, then `kubectl -n argocd get svc argocd-server` to see the HTTPS NodePort, then open that port from Killercoda's **Traffic / Ports** menu. Log in as `admin` with the password the install script printed.

**Speeding Argo up:** after you push to GitHub, Argo notices within about 60 seconds. To make it look now: `argocd app get drill-01 --refresh`. To deploy now: `argocd app sync drill-01`.

## Part C: each Linux session (drills 09–14)

1. Open **Killercoda → Playgrounds → Ubuntu**.
2. Run:

```bash
git clone https://github.com/OmarExpo/incident-drills.git
cd incident-drills
sudo bash bootstrap/linux-lab.sh
```

This installs Ansible and the tools the drills use (`lsof`, `tcpdump`, `nftables`, `faketime`, `sshpass`).

These drills use **ansible-pull**: the VM pulls the repo from GitHub and applies the playbook to itself. It's the same pull model as Argo CD, for plain Linux servers. Deploying is always:

```bash
sudo scripts/apply.sh 10      # pull the latest Git and apply drill 10's playbook to this VM
```

## Part D: your daily loop

```
laptop:      git pull                              # always start in sync
laptop:      drills/NN-*/break.sh                  # the bad change goes out
killercoda:  investigate (README section 3)
laptop:      fix in Git, git push                  # README section 4
killercoda:  argocd app sync drill-NN / sudo scripts/apply.sh NN
killercoda:  verify (README section 5)
laptop:      drills/NN-*/break.sh --pr             # see the CI guard catch it (section 6)
laptop:      write postmortems/NN-<date>.md, commit
laptop:      scripts/reset-drill.sh NN             # back to healthy, if you want to repeat
```
