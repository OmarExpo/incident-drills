#!/usr/bin/env bash
# Drill 14: a password-guessing bot. Connects from 127.0.0.2 so it looks like a different machine.
# Run in Killercoda. Uses sshpass (installed by bootstrap/linux-lab.sh).
users=(admin root test oracle ubuntu deploy git postgres support)
echo "Bot started: 40 login attempts from 127.0.0.2..."
for i in $(seq 1 40); do
  u=${users[$((RANDOM % ${#users[@]}))]}
  timeout 5 sshpass -p "Winter2026!" ssh -b 127.0.0.2 -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
    -o PubkeyAuthentication=no -o PreferredAuthentications=password,keyboard-interactive \
    -o ConnectTimeout=3 -o LogLevel=ERROR "$u@127.0.0.1" true 2>/dev/null
done
echo "Bot finished."
