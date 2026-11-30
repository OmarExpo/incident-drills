# Drill 12: Terraform drift from a manual change

**Runs in:** Killercoda Ubuntu (or WSL) with OpenTofu · **Time:** 30 min · **You'll practise:** reading a plan, finding who changed what outside code, and refusing the tempting "make the plan clean" fix

## The story

The nightly `tofu plan` for the prod network wants to change the SSH rule. Nobody changed the code. During last week's incident, someone made a change in the Azure portal "just for a minute".

OpenTofu is the open-source fork of Terraform. The commands and files are the same (`tofu` instead of `terraform`). This drill uses a local file as a stand-in for an Azure NSG rule, so it runs anywhere for free. Plan, apply and drift work exactly as with real cloud resources.

## How Terraform/OpenTofu thinks

```
 code (.tf + .tfvars in Git)  ──┐
                                ├──► tofu plan  =  "what must change so reality matches the code?"
 state (what tofu created)  ────┤
 reality (refreshed now)  ──────┘
```

**Drift** = reality changed without the code changing. The plan then proposes to change reality *back*.

## 1. Set up and apply

**Killercoda Ubuntu:**

```bash
sudo snap install --classic opentofu       # once per session (no snap? see opentofu.org/docs/intro/install)
cd ~/incident-drills && git pull
cd drills/12-tf-drift/tofu
tofu init
tofu apply                                  # review the plan, type yes
cat out/nsg-prod-ssh-rule.json              # "sources": ["198.51.100.10/32"]
bash ../drift-check.sh                       # No drift
```

## 2. Break it (outside Git, like a real portal change)

```bash
bash ../portal-change.sh
```

## 3. Investigate

| # | Command | Look for |
|---|---|---|
| 1 | `bash ../drift-check.sh; echo "exit code $?"` | Exit code 2 = drift. What exactly differs? |
| 2 | `tofu plan` | Read every line. First the "changed outside of OpenTofu" note, then what it will do to put it back |
| 3 | `tofu state show local_file.nsg_ssh_rule` | What tofu last wrote (the state) |
| 4 | `cat out/nsg-prod-ssh-rule.json` | What's there now (reality) |
| 5 | `cat out/activity.log` | **Who** changed it, and when (in Azure: the Activity log) |
| 6 | **Laptop:** `git log --oneline -3 -- drills/12-tf-drift` | Did the *code* change? |

A note on reading the plan here: the `local` provider treats a file whose content changed as **gone**, so the plan says the rule "has been deleted" outside OpenTofu and "will be created". A real Azure provider would show an in-place change instead:

```
  ~ source_address_prefix = "*" -> "198.51.100.10/32"
```

In that format, `old -> new` means **reality -> code**: the left side is what's there now, the right side is what the code wants. `~` = update in place, `-/+` = destroy and recreate, `+` = create.

**Stop. Write: what changed, who changed it, and whether the code or reality is right.**

<details><summary>Answer</summary>

Someone (ops.jens, according to the activity log) changed the SSH rule's source to `*` (the whole internet) outside Git. The code didn't change. The plan wants to recreate the rule to restore `198.51.100.10/32`. Reality is wrong: SSH to production has been open to the internet for a week. That's a security finding on top of the drift.

</details>

## 4. Fix it in the right place

The code is right, so let the code win, **after** a quick check that nothing still depends on the change: ask the person, and read the incident notes.

```bash
tofu apply            # the plan restores 198.51.100.10/32; type yes
```

In a real team this apply runs from the pipeline, not a laptop, and the drift goes in the postmortem.

If the manual change *had* been right (say, a new admin range), the fix would be the opposite direction: a PR that changes `terraform.tfvars`, reviewed, then applied, so the code catches up.

What not to do:
- **`tofu apply -refresh-only`**: accepts reality into the state. The plan goes quiet, and the hole stays open.
- **`tofu state rm`**: tofu stops managing the rule. The drift becomes invisible forever.
- **Changing the code to `*` so the plan is clean**: turns an emergency hack into the official design. That's step 6.

## 5. Verify

```bash
bash ../drift-check.sh        # No drift
cat out/nsg-prod-ssh-rule.json
```

## 6. Prevent it: two guards

**Guard 1: detect drift on a schedule.** `drift-check.sh` is exactly what a nightly pipeline runs: `plan -detailed-exitcode`, alert on exit code 2. In GitHub Actions it would be a workflow with `on: schedule: - cron: "0 5 * * *"` and remote state (an Azure Storage backend) so the runner sees the same state as everyone else. This lab keeps state local, so run it by hand.

**Guard 2: block the bad fix.** **Laptop:** `drills/12-tf-drift/break.sh --pr`. It opens a PR that changes the code to `0.0.0.0/0` "so the plan is clean". `validate` passes (fmt and validate are happy), and `policy/no-open-ssh` fails. Close the PR.

In Azure you'd add: **Azure Policy** denying NSG rules that open 22 to the internet, and limiting portal write access so changes go through code.

## 7. Postmortem

`cp postmortems/TEMPLATE.md postmortems/12-$(date +%F).md`. Note the week of exposure under Impact, and that nothing alerted on it: that's the action item.

## Interview angle

"A plan wanting changes when nobody touched the code means drift. I read the plan to see which side is reality, then checked the activity log for who changed it: someone had opened SSH to the internet during an incident. The code was right, so after checking with them I applied it to restore the restriction. I'd never make the plan clean by changing the code to match an emergency hack, and CI blocks that specific case. The real fix is scheduled drift detection, plus Azure Policy so it can't be opened in the portal at all."
