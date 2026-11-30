# Drill 08: control-plane certificates expiring

**Runs in:** Killercoda Kubernetes (it's a kubeadm cluster, so this is real) · **Time:** 40 min · **You'll practise:** kubeadm certificate management, static pods, and building the alert *as code* so this never surprises you

## The story

kubeadm issues the control plane's certificates (API server, etcd client, front proxy) with **one-year** lifetimes. The CA lasts ten years. Upgrading the cluster renews them, so clusters that get upgraded never notice. Clusters that are left alone for a year wake up to:

```
Unable to connect to the server: x509: certificate has expired or is not yet valid
```

kubectl and every CI deploy fail, while running workloads keep serving (the kubelets and pods don't need the API server to keep running). On a real on-prem cluster at a remote site, that's a P1.

You can't safely make real certificates expire in a lab, so this drill does two things:
- **Part A, the runbook:** inspect and renew the real certificates on Killercoda's control plane.
- **Part B, prevention as code:** a CronJob, deployed by Argo CD from Git, checks expiry every 5 minutes. You'll make it fire and handle the alert.

## 1. Deploy the check

```bash
cd ~/incident-drills && git pull
kubectl apply -f drills/08-cert-expiry/argocd-app.yaml
argocd app get drill-08
kubectl -n cert-check create job --from=cronjob/cert-check manual-1     # run it now
kubectl -n cert-check logs job/manual-1                                  # OK ... expires <date>
```

The CronJob reads the certificates from the node's disk (`hostPath: /etc/kubernetes/pki`, read-only), so it has to run on the control-plane node. That's what the `nodeSelector` and `tolerations` are for.

## Part A: the runbook (Killercoda, on the control-plane node)

### A1. Inspect

```bash
date -u                                   # always check the clock first: a wrong clock looks like an expired cert
sudo kubeadm certs check-expiration
```

Read the table: **RESIDUAL TIME** per certificate, and the CA's at the bottom. If the leaf certs say `<invalid>` but the CA is fine, renewing fixes it. If the **CA** expired, it's a much bigger job: new CA, new certs everywhere, every kubeconfig re-issued.

### A2. Renew

```bash
sudo cp -a /etc/kubernetes /root/kubernetes-backup-$(date +%F)    # always back up first
sudo kubeadm certs renew all
```

### A3. Restart the control plane so it loads the new certs

The control-plane components are **static pods**: the kubelet runs whatever YAML is in `/etc/kubernetes/manifests`. Moving a file out stops the pod; moving it back starts it.

```bash
cd /etc/kubernetes/manifests
for c in kube-apiserver kube-controller-manager kube-scheduler etcd; do
  sudo mv $c.yaml /tmp/ && sleep 20 && sudo mv /tmp/$c.yaml . && sleep 20
done
cd ~/incident-drills
```

Expect `kubectl` to fail for about 20 seconds while the API server restarts. That's normal.

### A4. Update kubeconfigs

`admin.conf` contains a client certificate and was renewed too. Your `~/.kube/config` is an old copy:

```bash
sudo cp /etc/kubernetes/admin.conf ~/.kube/config
kubectl config set-context --current --namespace=argocd     # the install script set this before
```

### A5. Verify

```bash
sudo kubeadm certs check-expiration | head -8     # RESIDUAL TIME ~364d
kubectl get nodes
```

## Part B: the alert fires

### 2. "Break" it

**Laptop:** `drills/08-cert-expiry/break.sh`. It widens the warning window to 400 days, so any 1-year certificate is "expiring soon". That's the closest you can get to time passing.

### 3. Investigate the alert

| # | Command | Look for |
|---|---|---|
| 1 | `kubectl -n cert-check get cronjob,jobs` | Jobs failing (COMPLETIONS 0/1) |
| 2 | `kubectl -n cert-check create job --from=cronjob/cert-check manual-2 && sleep 20 && kubectl -n cert-check logs job/manual-2` | Which certs, which dates |
| 3 | `sudo kubeadm certs check-expiration` | Does kubeadm agree? |
| 4 | **Laptop:** `git log --oneline -3 -- drills/08-cert-expiry` | Did the *threshold* change, or did time pass? |

That last step is the real skill: when an alert fires, check whether **the world changed or the alert changed**.

<details><summary>Answer</summary>

The certificates are fine. The alert fired because a commit widened `THRESHOLD_DAYS` from 30 to 400. In a real incident, the certificates would have genuinely entered the 30-day window, and the fix would be Part A (renew, or better, upgrade the cluster) well before the deadline.

</details>

### 4. Fix in the right place

The threshold lives in Git, so revert it there. **Laptop:**

```bash
git pull && git log --oneline -3 -- drills/08-cert-expiry
git revert --no-edit <sha> && git push
```

### 5. Verify

```bash
argocd app sync drill-08
kubectl -n cert-check create job --from=cronjob/cert-check manual-3 && sleep 20 && kubectl -n cert-check logs job/manual-3
```

## 6. Prevent it

- **The CronJob in this folder is the guard.** It's in Git, deployed by Argo CD, and checked on every PR like everything else. In a real setup, an alert on failed Jobs (or an exporter such as x509-certificate-exporter feeding Prometheus) turns it into a page 30 days ahead.
- **Upgrade kubeadm clusters at least yearly.** `kubeadm upgrade` renews the certificates as a side effect.
- **CI's role here:** `validate` and `policy` check the CronJob's manifests like any other change. Try `break.sh --pr`: policy passes, because a threshold value isn't wrong YAML. Changing an alert threshold is a review question ("why 400 days?"), which is why alert rules belong in Git with PRs.

## 7. Postmortem

`cp postmortems/TEMPLATE.md postmortems/08-$(date +%F).md`. Write it as if Part A had been a real expiry at a remote site: impact (no deploys, workloads unaffected), detection (how would you have known?), and the CronJob plus upgrade cadence as action items.

## Interview angle

"With x509 errors I check the clock first, then `kubeadm certs check-expiration`. If only the leaf certs have expired, I back up `/etc/kubernetes`, run `kubeadm certs renew all`, restart the static control-plane pods and redistribute `admin.conf`. Workloads keep running during this; only the API is affected. To prevent it, I'd upgrade at least yearly and monitor certificate expiry as code, alerting 30 days out."
