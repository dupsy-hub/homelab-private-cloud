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

# Start the service instead of calling ifup. It has not run since it was
# installed, and until then ifup only says "Another instance of this program is
# already running", because the folder for its lock file does not exist.
systemctl start networking
ip -brief address show vmbr0 | grep 10.10.10.1/24
