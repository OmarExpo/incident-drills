#!/usr/bin/env bash
# Tools the CI checks need, on a GitHub-hosted ubuntu runner.
set -euo pipefail
if ! command -v kubeconform >/dev/null; then
  curl -sSL https://github.com/yannh/kubeconform/releases/latest/download/kubeconform-linux-amd64.tar.gz | sudo tar -xz -C /usr/local/bin kubeconform
fi
python3 -c "import yaml, jinja2" 2>/dev/null || pip install --quiet pyyaml jinja2
command -v ansible-playbook >/dev/null || pipx install ansible-core
command -v nft >/dev/null || { sudo apt-get update -qq && sudo apt-get install -yqq nftables >/dev/null; }
echo "kubectl $(kubectl version --client -o json | python3 -c 'import json,sys;print(json.load(sys.stdin)["clientVersion"]["gitVersion"])')"
echo "kubeconform $(kubeconform -v)"
ansible-playbook --version | head -1
