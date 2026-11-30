# Drill 13: Azure NSG rule priority

**Runs in:** anywhere with Python (offline simulation) · optional: a real Azure subscription · **Time:** 30 min · **You'll practise:** first-match firewall logic, Azure NSG priorities, and policy checks on infrastructure code

## The story

A new MQTT broker VM must accept MQTTS (TCP 8883) from the devices. The rule was added in Git and applied yesterday. **Devices still can't connect**, while SSH through Bastion works fine. The broker is running and listening.

## How NSG rules are evaluated

Azure checks inbound rules **from the lowest priority number to the highest**, and the **first match wins**. Every NSG also has built-in default rules at 65000–65500 that end with `DenyAllInBound`. So:

- A rule with a **lower number** beats one with a higher number, whatever their order in the file.
- Once a packet matches a rule, nothing below it is ever looked at.

Most firewalls work this way (nftables, iptables, AWS NACLs, cloud firewalls). The only difference is whether order comes from position or from a number.

## 1. Look at the healthy rules

**Anywhere (laptop or Killercoda):**

```bash
cd ~/labs/incident-drills && git pull        # or ~/incident-drills in Killercoda
cat drills/13-nsg-priority/tofu/nsg-rules.auto.tfvars.json
python3 drills/13-nsg-priority/simulate.py 22 10.1.1.10        # Bastion -> SSH: ALLOW
python3 drills/13-nsg-priority/simulate.py 22 198.51.100.7     # internet -> SSH: DENY
```

`simulate.py` reads the rules from Git and walks them the way Azure does. It's a teaching tool, not a replacement for Azure's own tools, but it makes first-match visible.

## 2. Break it

**Laptop:** `drills/13-nsg-priority/break.sh` (pushes the "open MQTTS" change to main).

## 3. Investigate

| # | Command | Look for |
|---|---|---|
| 1 | `git pull && cat drills/13-nsg-priority/tofu/nsg-rules.auto.tfvars.json` | The rules, with their numbers |
| 2 | `python3 drills/13-nsg-priority/simulate.py 8883 203.0.113.50` | Which rule matches a device's connection? |
| 3 | `git log --oneline -3 -- drills/13-nsg-priority` and `git show <sha>` | What the change added, and with which number |

With a real VM in Azure, the equivalent tools are:
- `az network nsg rule list -g <rg> --nsg-name <nsg> -o table`: rules and priorities.
- `az network watcher test-ip-flow --vm <vm> --direction Inbound --protocol TCP --local <vm-ip>:8883 --remote <device-ip>:50000`: Azure tells you **Allow/Deny and which rule matched**. That's the fastest answer to "is it the NSG?".
- On the VM: `ss -tlnp | grep 8883`, to rule out the service itself.

**Stop. Write your root cause.**

<details><summary>Answer</summary>

`allow-mqtts` was added with priority **300**, but `deny-all-inbound` has priority **200**. Azure checks 200 first, it matches everything, and the device traffic is denied. `allow-mqtts` is never reached. Bastion SSH works because `allow-bastion` is at 100, above the deny.

</details>

## 4. Fix it in the right place

The rules are defined in Git, so change the number there. Not in the portal, where the next `tofu apply` would silently put 300 back (drill 12).

**Laptop**, in `drills/13-nsg-priority/tofu/nsg-rules.auto.tfvars.json`, change `allow-mqtts` to priority **150**, then:

```bash
git commit -am "iot: allow-mqtts must be above deny-all (150)" && git push
python3 drills/13-nsg-priority/simulate.py 8883 203.0.113.50     # ALLOW by allow-mqtts
python3 drills/13-nsg-priority/simulate.py 8883 198.51.100.7     # random internet host: still DENY
```

Why not delete `deny-all-inbound`? It's your explicit statement of intent, and other rules may rely on it. Azure's default `DenyAllInBound` at 65500 would still deny internet traffic, but `AllowVnetInBound` at 65000 would then let **everything in the virtual network** reach the VM.

## 5. Verify

Both `simulate.py` checks above. With real Azure: `test-ip-flow` again, expecting `Allow ... allow-mqtts`.

## 6. Prevent it: the CI guard

**Laptop:** `scripts/reset-drill.sh 13`, then `drills/13-nsg-priority/break.sh --pr`.

- `validate` runs `tofu fmt -check` and `tofu validate`. It passes: the code is valid.
- `policy/nsg-order` fails: Allow rule 'allow-mqtts' (300) comes after Deny rule 'deny-all-inbound' (200). It also blocks SSH open to the internet and duplicate priority numbers.

A common team convention, which the check enforces: **allows in 100–999, explicit denies at 4000+**. Close the PR.

## Optional: apply it to real Azure

NSGs and resource groups cost nothing. Easiest is **Azure Cloud Shell** (portal → Cloud Shell → Bash), which already has `terraform` and `az` and is logged in:

```bash
git clone https://github.com/OmarExpo/incident-drills.git && cd incident-drills/drills/13-nsg-priority/tofu
export ARM_SUBSCRIPTION_ID=$(az account show --query id -o tsv)
terraform init && terraform apply
az network nsg rule list -g rg-drill13-iot --nsg-name nsg-mqtt -o table
terraform destroy          # clean up when done
```

## 7. Postmortem

`cp postmortems/TEMPLATE.md postmortems/13-$(date +%F).md`

## Interview angle

"NSGs are first-match by lowest priority number. The new allow for 8883 was at 300, below a deny-all at 200, so it could never match. `test-ip-flow` would show the deny rule as the match straight away. I fixed the priority in the Terraform code, not the portal, so the next apply doesn't revert it. CI now checks that every allow sits above every explicit deny, and blocks SSH from the internet."
