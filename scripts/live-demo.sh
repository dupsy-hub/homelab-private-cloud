#!/usr/bin/env bash
# Keeps the test machine open for a live look: live-demo.sh MINUTES
# Opens a SOCKS proxy on this machine's Tailscale address. A browser that uses
# it reaches the servers through Proxmox, as the test does.
set -euo pipefail
cd "$(dirname "$0")/.."

minutes=${1:?usage: live-demo.sh MINUTES}
address=$(tailscale ip -4)
ssh -F work/ssh_config -o ExitOnForwardFailure=yes -f -N -D "$address:1080" proxmox

cat <<TEXT
The cloud is open for $minutes minutes. Cancel the run to close it sooner.

In your browser, use the SOCKS v5 proxy $address port 1080, with DNS through
the proxy. Then open:

  https://pve.home.arpa:8006   Proxmox: choose "Login (OpenID redirect)"
  https://auth.home.arpa       Authentik
  https://grafana.home.arpa    Grafana

Users: akadmin (admin everywhere) and demo (Grafana editor, no Proxmox).
Their password is the one in the DEMO_PASSWORD secret.
The certificates come from the test's own authority, so the browser warns.
TEXT

sleep $((minutes * 60))
