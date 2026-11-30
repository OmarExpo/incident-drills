#!/bin/sh
# Checks the kubeadm control-plane certificates. Exits 1 (Job fails) if any expire within THRESHOLD_DAYS.
apk add --no-cache openssl >/dev/null 2>&1
fail=0
for cert in apiserver apiserver-kubelet-client apiserver-etcd-client front-proxy-client ca; do
  f=/pki/$cert.crt
  [ -f "$f" ] || continue
  end=$(openssl x509 -in "$f" -noout -enddate | cut -d= -f2)
  if openssl x509 -in "$f" -noout -checkend $((THRESHOLD_DAYS * 86400)) >/dev/null; then
    echo "OK     $cert expires $end"
  else
    echo "ALERT  $cert expires $end - within $THRESHOLD_DAYS days"
    fail=1
  fi
done
exit $fail
