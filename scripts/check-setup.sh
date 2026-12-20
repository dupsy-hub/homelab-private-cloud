#!/usr/bin/env bash
# Checks what Ansible did on each server, from the outside where possible.
set -euo pipefail
cd "$(dirname "$0")/.."

# A very small web server, only for this test.
image=traefik/whoami:v1.12.0@sha256:c4717a8d1f0134a7444e24f881160e033991f23027c6c5a9a3f8fd22e70d1d44

remote() { ssh -F work/ssh_config "$@" </dev/null; }
fail() { echo "FAILED: $*" >&2; exit 1; }

while read -r name address; do
  echo "==> $name ($address)"

  ssh_settings=$(remote "$address" sudo sshd -T)
  grep -qx 'permitrootlogin no' <<<"$ssh_settings" || fail "root may log in"
  grep -qx 'passwordauthentication no' <<<"$ssh_settings" || fail "passwords are allowed"
  echo "SSH: keys only, no root"

  remote "$address" apt-config dump APT::Periodic::Unattended-Upgrade | grep -q '"1"' || fail "no daily updates"
  remote "$address" systemctl is-enabled --quiet apt-daily-upgrade.timer || fail "the update timer is off"
  echo "Updates: every day"

  # Docker opens published ports to everybody. The firewall must stop that.
  remote "$address" sudo docker run -d --rm --name whoami -p 8080:80 "$image" >/dev/null
  remote "$address" curl -fsS -m 10 --retry 5 --retry-all-errors -o /dev/null http://localhost:8080 ||
    fail "the container does not answer on the server itself"
  if remote proxmox curl -s -m 5 -o /dev/null "http://$address:8080"; then fail "port 8080 is open"; fi
  remote "$address" sudo docker stop whoami >/dev/null
  echo "Docker works, and the firewall blocks a port that was not opened"
done < <(jq -r '.all.hosts | to_entries[] | "\(.key) \(.value.ansible_host)"' work/inventory.json)

echo "==> Running Ansible again changes nothing"
scripts/ansible.sh | tee work/second-run.log
if grep -qE 'changed=[1-9]' work/second-run.log; then fail "the second run changed something"; fi
echo "==> All checks passed"
