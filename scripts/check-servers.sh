#!/usr/bin/env bash
# Checks the servers (containers) Terraform made: each one can be logged in to, has the
# right name and reaches the internet. Then checks that Terraform is finished.
set -euo pipefail
cd "$(dirname "$0")/.."

on_server() { ssh -F work/ssh_config "$@" </dev/null; }

servers=$(scripts/terraform.sh output -json servers | jq -r 'to_entries[] | "\(.key) \(.value)"')
[ -n "$servers" ] || { echo "Terraform made no servers." >&2; exit 1; }

while read -r name address; do
  echo "==> $name ($address)"
  start=$SECONDS
  until on_server "$address" true 2>/dev/null; do
    if ((SECONDS - start >= 120)); then
      echo "No login after 120 seconds. What Proxmox shows:" >&2
      ssh -F work/ssh_config proxmox 'pct list; top -b -n 1 | head -n 15' </dev/null >&2 || true
      exit 1
    fi
    sleep 2
  done
  echo "Logged in after another $((SECONDS - start)) seconds"
  [ "$(on_server "$address" hostname)" = "$name" ]
  on_server "$address" curl -fsS -m 30 -o /dev/null https://deb.debian.org
  on_server "$address" free -h
  # GitHub's machines differ a lot in speed. This shows the disk's.
  on_server "$address" 'dd if=/dev/zero of=/var/tmp/speed bs=1M count=256 conv=fsync 2>&1 | tail -n 1; rm /var/tmp/speed'
done <<<"$servers"

echo "==> Running Terraform again changes nothing"
scripts/terraform.sh plan -input=false -detailed-exitcode
echo "==> All checks passed"
