#!/usr/bin/env bash
# Prepares the containers Terraform made, from Proxmox, the first time:
# prepare-servers.sh KEY_IN_BASE64 ID...
# This is the job cloud-init does for a virtual machine.
set -euo pipefail

key=$(base64 -d <<<"${1:?usage: prepare-servers.sh KEY_IN_BASE64 ID...}")
shift

# A container cannot load kernel modules, because it shares Proxmox's kernel.
# Docker and the firewall need these, so Proxmox loads them, now and at boot.
modules=(overlay br_netfilter nf_conntrack nf_nat nft_ct nft_chain_nat nft_compat
  nft_masq xt_conntrack xt_addrtype xt_MASQUERADE xt_nat)
modprobe -a "${modules[@]}"
printf '%s\n' "${modules[@]}" >/etc/modules-load.d/containers.conf

for id in "$@"; do
  echo "==> $id"
  start=$SECONDS
  until pct exec "$id" -- getent hosts deb.debian.org >/dev/null 2>&1; do
    ((SECONDS - start < 180)) || { echo "Container $id has no network." >&2; exit 1; }
    sleep 2
  done
  # The user Ansible logs in as, with the key only. Root cannot log in by SSH.
  # shellcheck disable=SC2016 # this runs inside the container, which expands it
  pct exec "$id" -- bash -euc '
    export DEBIAN_FRONTEND=noninteractive
    # The smallest set to be managed: sudo, Python for Ansible, and curl.
    if ! dpkg -s sudo python3 curl ca-certificates >/dev/null 2>&1; then
      apt-get update -qq
      apt-get install -y -qq --no-install-recommends sudo python3 curl ca-certificates >/dev/null
    fi
    id debian >/dev/null 2>&1 || useradd --create-home --shell /bin/bash debian
    install -d -m 700 -o debian -g debian /home/debian/.ssh
    printf "%s\n" "$1" >/home/debian/.ssh/authorized_keys
    chown debian:debian /home/debian/.ssh/authorized_keys
    echo "debian ALL=(ALL) NOPASSWD:ALL" >/etc/sudoers.d/debian
    chmod 440 /etc/sudoers.d/debian
    # Proxmox starts SSH through systemd (ssh.socket), which holds port 22. SSH
    # then cannot reload its settings, because it cannot take the port itself.
    # So SSH holds the port, as on a normal server.
    systemctl disable --now ssh.socket >/dev/null 2>&1 || true
    systemctl enable ssh.service >/dev/null 2>&1
    systemctl restart ssh.service
  ' prepare "$key"
done
