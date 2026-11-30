# incident-drills

Hands-on on-call drills that teach three things at once:

1. **Troubleshooting**: find the root cause from evidence, step by step.
2. **GitOps**: fix things in Git (the source of truth), not by hand in the cluster or on the server.
3. **CI/CD**: see which pipeline check would have stopped the bad change before it shipped.

Every drill is its own folder under `drills/`, in this one repo. Each has a healthy setup, a `break.sh` that delivers a realistic bad change, a README that walks you through it, and a CI guard in `.github/workflows/ci.yaml`.

## How it fits together

```
 YOUR LAPTOP (WSL)                GITHUB                         KILLERCODA
 ─────────────────                ──────                         ──────────
 edit, break.sh, git push ──────► repo: incident-drills
                                   │
                                   ├─ CI (GitHub Actions)
                                   │    validate on every push
                                   │    policy checks on every PR
                                   │    build + promote images (drill 02)
                                   │
                                   └──────── pulled by ─────────► Argo CD in the cluster  (drills 01–08)
                                   └──────── pulled by ─────────► ansible-pull on the VM  (drills 09–14)
```

Nothing in GitHub reaches into the cluster or the VM. The cluster and the VM **pull** their desired state from Git. That pull model is what GitOps means, and it's why the right place to fix almost everything is a Git commit.

You work in two terminals, like in real life:
- **Laptop terminal (WSL):** Git work, `break.sh`, fixes, PRs.
- **Killercoda terminal:** the "production" you investigate. It only reads from GitHub, so no credentials go there.

## Start here

1. [docs/setup.md](docs/setup.md): from zero to your first drill, step by step (about 30 minutes, once).
2. [docs/where-to-fix.md](docs/where-to-fix.md): the ideas behind every drill. Read it once now and again after drill 03.
3. Work through the drills in order. Each README has the same sections: story → deploy → break → investigate → fix in the right place → verify → prevent with CI → postmortem.

## The drills

| # | Drill | Runs in | The bad change arrives via | What the CI guard teaches |
|---|---|---|---|---|
| 01 | [CrashLoopBackOff from a renamed config key](drills/01-crashloop/) | Killercoda Kubernetes | Git commit | Check required env keys before merge |
| 02 | [ImagePullBackOff from a tag that was never built](drills/02-imagepull/) | Killercoda Kubernetes | The promote pipeline | Verify the image exists before promoting |
| 03 | [Argo CD OutOfSync from a hand-made change](drills/03-argo-drift/) | Killercoda Kubernetes | `kubectl` in the cluster | selfHeal as policy-as-code |
| 04 | [Service with no endpoints](drills/04-no-endpoints/) | Killercoda Kubernetes | Git commit | Service selector must match pods |
| 05 | [DNS broken by a default-deny NetworkPolicy](drills/05-dns-netpol/) | Killercoda Kubernetes | Git commit | Default-deny must still allow DNS |
| 06 | [502 Bad Gateway after a port change](drills/06-gateway-502/) | Killercoda Kubernetes | Git commit (release) | Service port must match container port |
| 07 | [OOMKilled after a workload change](drills/07-oomkilled/) | Killercoda Kubernetes | Git commit | What CI *can't* catch → alerting |
| 08 | [Control-plane certificates expiring](drills/08-cert-expiry/) | Killercoda Kubernetes (kubeadm) | Time | Expiry check as a CronJob, via GitOps |
| 09 | [Disk full from a deleted-but-open file](drills/09-disk-deleted/) | Killercoda Ubuntu | Git (rotation off) + a manual `rm` | Log rotation must stay on |
| 10 | [Firewall hardening drops a service port](drills/10-nftables-port/) | Killercoda Ubuntu | Git (Ansible firewall role) | Ruleset syntax + required ports |
| 11 | [Edge device clock breaks TLS](drills/11-edge-clock/) | Killercoda Ubuntu | Git (chrony config) | ≥2 time sources, TLS verification stays on |
| 12 | [Terraform drift from a manual change](drills/12-tf-drift/) | Killercoda Ubuntu + OpenTofu | Manual change | fmt/validate + never "fix" drift by widening |
| 13 | [Azure NSG rule priority](drills/13-nsg-priority/) | OpenTofu (Azure optional) | Git commit | Allow rules must come before deny |
| 14 | [SSH brute force on a bastion](drills/14-ssh-brute/) | Killercoda Ubuntu | Git (sshd config) | Key-only SSH is enforced |

Suggested order: 01 → 04 → 07 → 02 → 03 → 06 → 05 → 08, then 10 → 14 → 09 → 11 → 12 → 13.

## Rules of the game

- Before every command, say what you expect to see. After it, say what it ruled in or out.
- Write your root cause in one sentence **before** you fix anything.
- Every drill's answer is hidden in a `<details>` block. Open it only after you've written yours.
- Write a short postmortem for every drill in `postmortems/` (template included) and commit it. That folder becomes your interview evidence.
- Reset a drill at any time with `scripts/reset-drill.sh 01` from your laptop.
