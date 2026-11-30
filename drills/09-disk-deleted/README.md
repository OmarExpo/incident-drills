# Drill 09: disk full from a deleted-but-open file

**Runs in:** Killercoda Ubuntu · **Time:** 40 min · **You'll practise:** `df` vs `du`, `lsof +L1`, safe mitigation on a remote box, and configuration-as-code for servers with **ansible-pull**

## The story

`edge-gw-017`, a gateway at a remote customer site: **disk at 100%, local buffer writes failing.** Earlier today someone turned on debug logging and paused log rotation "while investigating". When the disk filled, a colleague deleted the 300 MB log file. The alert didn't clear.

## How this drill deploys: ansible-pull

Everything about telemetryd (the daemon, its systemd unit, its log level, its log rotation) is defined in `ansible/` in Git. The VM applies it to itself:

```
sudo scripts/apply.sh 09   =   ansible-pull: git clone/pull the repo, then run drills/09-disk-deleted/ansible/site.yml on this machine
```

It's the same pull model as Argo CD, for plain Linux servers. It suits remote fleets well: devices only need outbound access to Git, and nobody needs SSH into each one to change a setting.

## 1. Set up and deploy

**Killercoda Ubuntu** (after `sudo bash bootstrap/linux-lab.sh`, see [setup](../../docs/setup.md#part-c-each-linux-session-drills-0914)):

```bash
cd ~/incident-drills && git pull
sudo bash drills/09-disk-deleted/lab-setup.sh      # a small 300 MB disk for the logs
sudo scripts/apply.sh 09                            # deploy telemetryd from Git
systemctl status telemetryd --no-pager | head -5
df -h /var/log/telemetryd                           # almost empty
cat /etc/logrotate.d/telemetryd                     # rotation in place
```

## 2. Break it

**Laptop:** `drills/09-disk-deleted/break.sh`

**Killercoda:** the gateway picks up the change from Git, then the disk slowly fills:

```bash
sudo scripts/apply.sh 09
watch -n 5 df -h /var/log/telemetryd      # wait until Use% hits 100% (2–3 min), then Ctrl+C
sudo bash drills/09-disk-deleted/colleague-cleanup.sh
```

The pager is still going off. Over to you.

## 3. Investigate

| # | Command | Look for |
|---|---|---|
| 1 | `df -h /var/log/telemetryd` | How full, really? |
| 2 | `sudo du -sh /var/log/telemetryd` | What the **visible** files add up to. Does it match `df`? |
| 3 | `df -i /var/log/telemetryd` | Could it be inodes instead of space? |
| 4 | `sudo lsof +L1` | Files that are **deleted but still open** (link count 0) |
| 5 | `journalctl -u telemetryd -n 5 --no-pager` | What the daemon is suffering |
| 6 | `cat /etc/telemetryd.env; ls /etc/logrotate.d/` | Current config on the box |
| 7 | **Laptop:** `git log --oneline -3 -- drills/09-disk-deleted` and `git show <sha>` | What changed, and why |

Why `df` and `du` can disagree: `du` adds up the files it can **see** in directories. `df` asks the filesystem how many blocks are **used**. Deleting a file only removes its name. If a process still has it open, the blocks stay allocated until the process closes it.

**Stop. Write two things:** why the disk is still full *now*, and why it filled *in the first place*.

<details><summary>Answer</summary>

**Now:** telemetryd opened `telemetry.log` once at startup and still holds it open. `rm` removed the name, but the ~300 MB of data stays allocated. `lsof +L1` shows it as `(deleted)`. `du` sees almost nothing while `df` says 100%.

**In the first place:** the commit switched the log level to `debug` (~2 MB/s) and disabled log rotation. Nothing stopped the file growing until the disk was full.

</details>

## 4. Fix it in the right places: two fixes

**Mitigation, on the box, now.** Make the process let go of the deleted file:

```bash
sudo systemctl restart telemetryd     # the process closes the old file; the space comes back
```

(If you couldn't restart the service, you could truncate the open file through the process's file descriptor: `sudo truncate -s 0 /proc/<pid>/fd/<fd>`, using the PID and FD column from `lsof`.)

Don't reboot a remote gateway to fix a full disk. If it doesn't come back, someone drives to the site.

This mitigation is a runtime action, not configuration, so there's nothing for Git here. But it doesn't fix the cause: debug logging is still on and rotation is still off, so it will fill again in minutes.

**Root cause, in Git.** Laptop:

```bash
git pull && git log --oneline -3 -- drills/09-disk-deleted
git revert --no-edit <sha> && git push
```

**Killercoda:** `sudo scripts/apply.sh 09`

## 5. Verify

```bash
df -h /var/log/telemetryd            # low again
sudo lsof +L1                         # no telemetry.log (deleted)
cat /etc/telemetryd.env               # LOG_LEVEL=info
cat /etc/logrotate.d/telemetryd       # back, with copytruncate
```

Why `copytruncate`? Normal rotation renames the file and expects the program to reopen its log. telemetryd never reopens, so it would keep writing to the renamed file. `copytruncate` copies the content away and truncates the original in place, so the open file handle stays valid.

## 6. Prevent it: the CI guard

**Laptop:** `drills/09-disk-deleted/break.sh --pr`

The `policy` job (`drills/09-disk-deleted/ci/policy.sh`) fails: rotation disabled, and `debug` isn't an allowed level on gateways. `validate` also renders the logrotate template and runs `logrotate -d` on it, so a typo in the config fails before it reaches a device. Close the PR.

If debug logging is genuinely needed on a gateway, the safe version keeps rotation on, adds an expiry ("debug for 2 hours"), and goes through a PR so someone asks the question.

## 7. Postmortem

`cp postmortems/TEMPLATE.md postmortems/09-$(date +%F).md`. Two causes, two fixes: write both.

## Interview angle

"`df` said full, `du` said almost empty, so a deleted file was still held open. `lsof +L1` confirmed it was telemetryd's log. I restarted the service to release the space rather than rebooting a remote box. The underlying cause was a config change enabling debug logging with rotation off, so I reverted it in Git and the gateway pulled it. Prevention: a CI policy that keeps rotation on with copytruncate, and disk-usage alerts with enough warning to act."
