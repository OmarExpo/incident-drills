# Drill 10: firewall hardening drops a service port

**Runs in:** Killercoda Ubuntu · **Time:** 40 min · **You'll practise:** proving where packets stop (`ss`, `tcpdump`, nft counters), firewalls as code, and service contracts in CI

## The story

Metrics from all 40 edge sites stopped arriving at the collector `vm-collect-01`. An Ansible change, "harden collector: tighten inbound", went out shortly before. SSH to the box still works, so "the firewall is fine"... right?

## The lab network

```
 this VM: site-sender ──► 10.200.0.1 ══veth══ 10.200.0.2  "collector" network namespace
          (stand-in for                         ├─ nftables firewall (from Git, via ansible-pull)
           the edge sites)                      └─ services listening on 22, 443, 4317
```

The collector is a Linux **network namespace**: its own network stack, own firewall, own ports. That keeps the drill safe. A firewall mistake inside it can't lock you out of the VM. Every collector command starts with `ip netns exec collector ...`.

## 1. Set up and deploy

```bash
cd ~/incident-drills && git pull
sudo bash drills/10-nftables-port/lab-setup.sh
sudo scripts/apply.sh 10
journalctl -u site-sender -n 3 --no-pager        # metrics batch sent to collector
sudo ip netns exec collector nft list ruleset     # the firewall Ansible rendered from Git
```

## 2. Break it

**Laptop:** `drills/10-nftables-port/break.sh` · **Killercoda:** `sudo scripts/apply.sh 10`

## 3. Investigate: find where the packets stop

Work from the service outwards: is it running, is it listening, do packets arrive, does anything answer?

| # | Command | Look for |
|---|---|---|
| 1 | `journalctl -u site-sender -n 5 --no-pager` | The symptom from the sender's side. Timeout or refused? |
| 2 | `sudo ip netns exec collector ss -tlnp` | Is something listening on 4317? |
| 3 | `sudo tcpdump -ni veth-host tcp port 4317 -c 4` | SYNs going in? Any SYN-ACK coming back? |
| 4 | `sudo ip netns exec collector nft list ruleset` | Which ports are allowed? What do the counters say? |
| 5 | `sudo ip netns exec collector nft list ruleset \| grep dropped` | Run it twice, 10 s apart. Is the drop counter climbing? |
| 6 | **Laptop:** `git log --oneline -3 -- drills/10-nftables-port` and `git show <sha>` | The change |

How to read the symptoms:
- **Timeout** (SYN sent, nothing back) → something **dropped** the packet: a firewall with policy drop.
- **Connection refused** (an RST comes back) → the packet arrived but **nothing is listening** on that port.
- Listening + SYNs arriving + no SYN-ACK = host firewall, almost every time.

**Stop. Write your root cause.**

<details><summary>Answer</summary>

The hardening commit removed 4317 from `collector_allowed_tcp`. The ruleset's input policy is `drop`, so OTLP connections from the sites are silently dropped (timeouts, a climbing "dropped by policy" counter). The service is fine and listening. SSH still works because 22 is still allowed, which is why "I can SSH in" proved nothing.

</details>

## 4. Fix it in the right place

The firewall is defined in Git (`ansible/vars.yml`), so fix it there. Hand-adding a rule (`nft add rule ...`) would vanish on the next `apply.sh`, because the template starts with `flush ruleset`.

The hardening intent was reasonable, so fix forward rather than revert: put 4317 back, and keep the rest. **Laptop**, in `drills/10-nftables-port/ansible/vars.yml`:

```yaml
collector_allowed_tcp:
  - 22
  - 443
  - 4317    # OTLP from edge sites - required, see required-ports.txt
```

```bash
git commit -am "collector: re-allow OTLP 4317 from edge sites" && git push
```

**Killercoda:** `sudo scripts/apply.sh 10`

A stronger version, for later: allow 4317 only from the sites' VPN address ranges, not from everywhere. Try extending the template with a source-address set.

## 5. Verify

```bash
journalctl -u site-sender -n 3 --no-pager                 # metrics batch sent
sudo tcpdump -ni veth-host tcp port 4317 -c 2              # SYN and SYN-ACK [S.]
```

## 6. Prevent it: two CI guards

**Laptop:** `scripts/reset-drill.sh 10`, then `drills/10-nftables-port/break.sh --pr`.

- `validate` renders the template and runs `nft -c` (check mode). A syntax error never reaches a server. The playbook does the same on the machine (`validate: nft -c -f %s`) before writing the file.
- `policy` compares the allowed ports with `required-ports.txt`, the collector's **service contract**, and fails: port 4317 (otlp-from-edge-sites) would be dropped.

The contract file is the key idea. The person hardening the firewall doesn't need to remember every consumer, because the contract lives next to the config and CI enforces it. Close the PR.

Also worth adding in real life: a post-deploy check (canary: apply to one collector first, check metrics still arrive, then roll out).

## 7. Postmortem

`cp postmortems/TEMPLATE.md postmortems/10-$(date +%F).md`. Note the "I can SSH in" trap.

## Interview angle

"I went from the service outwards: listening, yes. tcpdump showed SYNs arriving and no SYN-ACK, which is a firewall drop, not a dead service. The ruleset was missing 4317 after a hardening change. SSH working proved nothing, since 22 was still allowed. I fixed it in the Ansible vars in Git rather than with a hand rule that the next run would flush. I'd keep a list of required ports next to the firewall config and have CI fail any change that drops one."
