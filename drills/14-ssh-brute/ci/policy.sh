#!/usr/bin/env bash
# Drill 14 guard: the bastion is key-only, root can't log in with a password, and brute force gets banned.
set -euo pipefail
python3 - <<'PY'
import sys, yaml
f = "drills/14-ssh-brute/ansible/vars.yml"
v = yaml.safe_load(open(f))
errors = []
if v.get("ssh_password_authentication") is not False:
    errors.append("PasswordAuthentication must stay off on the bastion - give vendors a key (or short-lived certificates) instead")
if v.get("ssh_permit_root_login") not in ("no", "prohibit-password"):
    errors.append(f"PermitRootLogin '{v.get('ssh_permit_root_login')}' allows root password logins")
if int(v.get("ssh_max_auth_tries", 6)) > 4:
    errors.append("MaxAuthTries should be 4 or lower")
if not v.get("fail2ban_enabled"):
    errors.append("fail2ban must stay enabled on internet-facing SSH")
for e in errors:
    print(f"::error file={f},title=policy/ssh-hardening [14-ssh-brute]::{e}")
if errors:
    sys.exit(1)
print("OK [14-ssh-brute]: key-only SSH, fail2ban on")
PY
