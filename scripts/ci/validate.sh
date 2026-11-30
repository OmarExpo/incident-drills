#!/usr/bin/env bash
# "Is it well-formed?" checks. Runs on every push and PR. Usage: validate.sh 01-crashloop 04-no-endpoints ...
set -uo pipefail
fail=0
for d in "$@"; do
  dir="drills/$d"
  echo "::group::validate $d"
  if [ -d "$dir/app" ]; then
    echo "-> Kubernetes manifests: render with kustomize, check against the Kubernetes schemas"
    kubectl kustomize "$dir/app" > "/tmp/$d.yaml" && kubeconform -strict -summary -ignore-missing-schemas "/tmp/$d.yaml" || fail=1
  fi
  if [ -d "$dir/tofu" ]; then
    echo "-> OpenTofu: format and validate"
    ( cd "$dir/tofu" && tofu fmt -check -diff && tofu init -backend=false -input=false >/dev/null && tofu validate ) || fail=1
  fi
  if [ -f "$dir/ansible/site.yml" ]; then
    echo "-> Ansible: playbook syntax"
    ansible-playbook --syntax-check -i localhost, "$dir/ansible/site.yml" || fail=1
  fi
  if [ -f "$dir/ci/validate.sh" ]; then
    echo "-> Drill-specific validation"
    bash "$dir/ci/validate.sh" || fail=1
  fi
  echo "::endgroup::"
done
exit $fail
