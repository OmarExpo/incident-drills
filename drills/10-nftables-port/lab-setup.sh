#!/usr/bin/env bash
# Drill 10, once per Killercoda Ubuntu session. Builds a tiny "network":
#   this VM (10.200.0.1)  <--veth-->  collector namespace (10.200.0.2) running services on 22, 443, 4317
# plus 'site-sender', a stand-in for the 40 edge sites, posting metrics to 10.200.0.2:4317 every 5 s.
set -euo pipefail
if ! ip netns list | grep -q '^collector'; then
  ip netns add collector
  ip link add veth-host type veth peer name veth-col
  ip link set veth-col netns collector
  ip addr add 10.200.0.1/24 dev veth-host && ip link set veth-host up
  ip netns exec collector ip addr add 10.200.0.2/24 dev veth-col
  ip netns exec collector ip link set veth-col up
  ip netns exec collector ip link set lo up
fi
for port in 22 443 4317; do
  systemctl is-active --quiet "fake-svc-$port" || \
    systemd-run --quiet --unit "fake-svc-$port" ip netns exec collector python3 -m http.server "$port" --bind 10.200.0.2
done
systemctl is-active --quiet site-sender || systemd-run --quiet --unit site-sender bash -c '
  while true; do
    if curl -s -o /dev/null --max-time 3 http://10.200.0.2:4317/; then echo "metrics batch sent to collector"
    else echo "ERROR sending metrics to 10.200.0.2:4317: timeout"; fi
    sleep 5
  done'
sleep 2
echo "Collector namespace ready. Services listening inside it:"
ip netns exec collector ss -tln
echo "Now deploy the firewall from Git: sudo scripts/apply.sh 10"
