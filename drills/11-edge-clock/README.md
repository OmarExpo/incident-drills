# Drill 11: edge device clock breaks TLS

**Runs in:** Killercoda Ubuntu · **Time:** 40 min · **You'll practise:** reading TLS errors precisely, time sync with chrony, and why a "quick fix" of turning TLS verification off is the wrong one

## The story

After a power outage, **23 devices at the Japan sites stopped uploading**. Every other site is fine. The upload endpoint's certificate was renewed a few days ago. Last week someone changed the Japan devices to use "the site NTP server only".

## Why time matters for TLS

A certificate is valid between `notBefore` and `notAfter`. The **client** checks this against **its own clock**. If a device thinks it's 2024, a certificate issued this year looks "not yet valid", and the connection fails even though nothing is wrong with the server.

Embedded devices keep time through a power cut with a small battery-backed clock (RTC). When that battery is flat, they boot with a default date. NTP (here, chrony) is what puts it right, **if it can reach a time source**.

## 1. Deploy

```bash
cd ~/incident-drills && git pull
sudo scripts/apply.sh 11
journalctl -u device-uploader -n 3 --no-pager      # upload ok
chronyc -n sources                                  # ^* = the source chrony is using
```

(The first source, `ntp.site-jp.local`, doesn't resolve in this lab. That's realistic, and fine while the public fallbacks are there.)

## 2. Break it

**Laptop:** `drills/11-edge-clock/break.sh`

**Killercoda:**

```bash
sudo scripts/apply.sh 11                              # the devices pick up the config change
sudo bash drills/11-edge-clock/power-outage.sh        # ...and then the site loses power
```

## 3. Investigate

| # | Command | Look for |
|---|---|---|
| 1 | `journalctl -u device-uploader -n 3 --no-pager` | The exact error, word for word. And the timestamps |
| 2 | `echo \| openssl s_client -connect example.com:443 2>/dev/null \| openssl x509 -noout -dates` | The server's certificate validity, seen from a machine with a correct clock |
| 3 | `faketime "$(cat /var/lib/device/rtc-reset)" date -u` | What time the device thinks it is (the lab simulates the device's clock with faketime) |
| 4 | `chronyc -n sources` | Any usable time source? `^*` = selected, `^?` = unreachable. No lines = nothing configured that resolves |
| 5 | `chronyc tracking \| head -4` | Is chrony synchronised at all? |
| 6 | `cat /etc/chrony/chrony.conf` | Which sources the device is told to use |
| 7 | **Laptop:** `git log --oneline -3 -- drills/11-edge-clock` | The change |

Reading TLS errors:
- **"certificate is not yet valid"** → the client's clock is behind (`notBefore` is in its future).
- **"certificate has expired"** → the cert really expired, *or* the client's clock is far ahead.
- **"unable to get local issuer certificate" / "self-signed"** → trust chain problem, not time.

**Stop. Write your root cause. Then ask: why did only the Japan sites fail?**

<details><summary>Answer</summary>

The power outage reset the devices' clocks to 2024. The endpoint's certificate is from this year, so curl reports "certificate is not yet valid". Normally chrony would fix the clock within seconds, but the commit left the Japan devices with only `ntp.site-jp.local`, which is unreachable, so nothing corrects the time. Other sites still have the public fallbacks, and their clocks were corrected after the outage.

</details>

## 4. Fix it in the right place

Restore the fallback time sources in Git. **Laptop**, in `drills/11-edge-clock/ansible/vars.yml`:

```bash
git pull && git log --oneline -3 -- drills/11-edge-clock
git revert --no-edit <sha> && git push
```

**Killercoda:** `sudo scripts/apply.sh 11`

What *not* to do:
- **`tls_verify: false`** makes uploads work again and hides the real problem, while exposing every device to man-in-the-middle attacks. It's the most tempting wrong fix in this whole repo.
- **Re-issuing the server certificate with an older `notBefore`** bends the server for a client problem.
- **Rebooting the devices** doesn't help: they come back with the same flat RTC and the same config.

Field action item: replace the RTC batteries on the affected units at the next site visit.

## 5. Verify

```bash
chronyc -n sources                                    # a ^* source again
journalctl -u device-uploader -n 3 --no-pager         # "clock synchronised by NTP", then "upload ok"
```

**Lab note:** if Killercoda blocks outbound NTP (UDP 123), `chronyc sources` will never show `^*`, even with the fix. Check with `chronyc -n sources` before the drill. If that's the case, simulate the sync after applying the fix: `sudo rm /var/lib/device/rtc-reset`.

## 6. Prevent it: the CI guard

**Laptop:** `scripts/reset-drill.sh 11`, then `drills/11-edge-clock/break.sh --pr`. `policy/edge-time` fails: only 1 NTP source, and none outside the site network.

Now try the tempting wrong fix as a PR: set `tls_verify: false` in `vars.yml` on a branch and open a PR. The same check blocks it. Close both PRs.

The fleet-level guard is monitoring: every device should report its clock offset and NTP sync state, with an alert when a device is unsynchronised.

## 7. Postmortem

`cp postmortems/TEMPLATE.md postmortems/11-$(date +%F).md`. Two contributing causes (single NTP source, flat RTC batteries) and one trigger (the power outage).

## Interview angle

"'Not yet valid' points at the client's clock, not the server. The devices thought it was 2024 after a power cut, and chrony couldn't correct them because a recent change left only the unreachable site NTP server. I restored the fallback sources in Git and the devices pulled the config. Turning off TLS verification would have hidden it and opened a security hole, so CI blocks that, along with any change that leaves fewer than two time sources."
