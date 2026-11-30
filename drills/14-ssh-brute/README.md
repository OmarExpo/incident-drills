# Drill 14: SSH brute force on a bastion

**Runs in:** Killercoda Ubuntu · **Time:** 40 min · **You'll practise:** security triage ("did anything succeed?"), reading sshd logs, the effective sshd config, and hardening as code

## The story

Suricata (the network intrusion detection system) alerts: **"ET SCAN Potential SSH Scan" against bastion-01**, and the bastion's CPU is high. The bastion is the jump host into the site network. Last week a commit re-enabled password login "for a vendor", and turned fail2ban off "because it kept banning them".

## 1. Deploy

**Killercoda Ubuntu:**

```bash
cd ~/incident-drills && git pull
sudo scripts/apply.sh 14
sudo sshd -T | grep -E '^(passwordauthentication|permitrootlogin|maxauthtries)'
sudo fail2ban-client status sshd
```

Keep this terminal open during the drill; don't rely on opening new tabs after you change sshd.

## 2. Break it

**Laptop:** `drills/14-ssh-brute/break.sh`

**Killercoda:**

```bash
sudo scripts/apply.sh 14                   # the bastion applies last week's change
bash drills/14-ssh-brute/attack.sh         # ...and the internet finds it
```

## 3. Investigate

In a security alert, the first question isn't "how do I stop it?". It's **"did anything succeed?"**

| # | Command | Look for |
|---|---|---|
| 1 | `sudo journalctl -u ssh --since -15min \| grep -c "Failed password"` | How many failed password attempts? |
| 2 | `sudo journalctl -u ssh --since -15min \| grep -E "Failed password\|Invalid user" \| grep -oE 'from [0-9.]+' \| sort \| uniq -c \| sort -rn` | From where? |
| 3 | `sudo journalctl -u ssh --since -7d \| grep Accepted` | **Any successful logins? By whom, from where, with which method?** |
| 4 | `last -n 5; who` | Who is or was logged in |
| 5 | `sudo sshd -T \| grep -E '^(passwordauthentication\|permitrootlogin\|maxauthtries)'` | The **effective** config: what sshd actually uses, after all files |
| 6 | `systemctl is-active fail2ban` | Is anything banning the attacker? |
| 7 | **Laptop:** `git log --oneline -3 -- drills/14-ssh-brute` and `git show <sha>` | The change |

Reading tips:
- On Ubuntu the SSH service is called `ssh`, so its logs are `journalctl -u ssh` (on other distros, `-u sshd`).
- `Failed password for invalid user X` = the user doesn't even exist: a bot guessing.
- `Accepted publickey for omar from 10.8.0.6` = a normal admin login. `Accepted password` from an unknown address = **escalate now**.
- Always use `sshd -T` rather than reading the config files. sshd takes the *first* value it finds, and files in `sshd_config.d/` are read in alphabetical order, so the file you edited may not be the one that wins.

**Stop. Write: was anything compromised, what is the cause, and what is the risk.**

<details><summary>Answer</summary>

No successful logins from the attacker: every attempt is "Failed password", and the only `Accepted` lines (if any) are your own. So this is an attempt, not a compromise. The cause is that the commit turned password authentication on and fail2ban off. The bot can guess passwords forever, and a single weak password on any account would let it in. The risk is real even though nothing has succeeded yet.

</details>

## 4. Fix it in the right place

Revert the change in Git. The vendor gets a **key** (or, better, short-lived SSH certificates) instead of a password. **Laptop:**

```bash
git pull && git log --oneline -3 -- drills/14-ssh-brute
git revert --no-edit <sha> && git push
```

**Killercoda:** `sudo scripts/apply.sh 14`

Why not just block the attacking IPs? Bots rotate addresses within minutes. Why not move SSH to port 2222? It reduces log noise, not risk. In real life the most effective step is one more layer: **don't expose 22 to the internet at all**. Allow it only from the VPN, at the cloud firewall or NSG (drill 13).

## 5. Verify

```bash
sudo sshd -T | grep passwordauthentication          # no
bash drills/14-ssh-brute/attack.sh
sudo journalctl -u ssh --since -2min | grep -c "Failed password"     # 0: password auth isn't even offered
sudo fail2ban-client status sshd                    # 127.0.0.2 banned after a few attempts
```

With password login off, the bot gets "Permission denied (publickey)" before it can guess anything. fail2ban then bans the address for repeatedly trying.

## 6. Prevent it: the CI guard

**Laptop:** `scripts/reset-drill.sh 14`, then `drills/14-ssh-brute/break.sh --pr`. `policy/ssh-hardening` fails twice: PasswordAuthentication must stay off, and fail2ban must stay enabled. The error messages say what to do instead. Close the PR.

Also worth knowing: the playbook runs `sshd -t` (config test) before reloading. A typo in the sshd config would otherwise lock everyone out of the bastion on the next restart.

## 7. Postmortem

`cp postmortems/TEMPLATE.md postmortems/14-$(date +%F).md`. Write the evidence that nothing was compromised; in a security postmortem that's the first thing people ask.

## Interview angle

"First question in a security alert: did anything succeed? I checked for `Accepted` logins and found only known admins using keys, so it was an attempt, not a breach. The cause was a change that re-enabled password authentication and disabled fail2ban for a vendor. I reverted it in Git, gave the vendor key-based access, and verified with `sshd -T`. CI now blocks password authentication on the bastion, and the stronger fix is not exposing 22 to the internet at all."
