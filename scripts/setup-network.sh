#!/usr/bin/env bash
# Gives the virtual machines a private network, 10.10.10.0/24, with internet.
# Runs on the Proxmox VM. The server's own network card is left alone.
set -euo pipefail

cat >/etc/network/interfaces <<'INTERFACES'
auto lo
iface lo inet loopback

auto vmbr0
iface vmbr0 inet static
  address 10.10.10.1/24
  bridge-ports none
  bridge-stp off
  bridge-fd 0
  post-up sysctl -q -w net.ipv4.ip_forward=1
  post-up iptables -t nat -A POSTROUTING -s 10.10.10.0/24 ! -o vmbr0 -j MASQUERADE
  post-down iptables -t nat -D POSTROUTING -s 10.10.10.0/24 ! -o vmbr0 -j MASQUERADE
INTERFACES

# Only one network command can run at a time, and the installation may have just
# started one. Wait for it to finish.
start=$SECONDS
until output=$(ifup vmbr0 2>&1); do
  if ((SECONDS - start > 60)); then
    echo "The network did not start: $output" >&2
    pgrep -af 'ifup|ifreload|ifquery' >&2 || true
    systemctl status networking --no-pager >&2 || true
    exit 1
  fi
  sleep 1
done
echo "Ready after $((SECONDS - start)) seconds"
ip -brief address show vmbr0
