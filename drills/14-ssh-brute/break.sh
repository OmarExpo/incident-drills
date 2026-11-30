#!/usr/bin/env bash
# Drill 14: password login is re-enabled "for a vendor", and fail2ban turned off "because it banned them".
HERE=$(cd "$(dirname "$0")" && pwd)
source "$HERE/../../scripts/lib.sh" "$@"
f=drills/14-ssh-brute/ansible/vars.yml
sed -i 's/^ssh_password_authentication: false/ssh_password_authentication: true/; s/^fail2ban_enabled: true/fail2ban_enabled: false/' $f
ship "vendor access: allow password login for vendor-support" "vendor-password-login"
