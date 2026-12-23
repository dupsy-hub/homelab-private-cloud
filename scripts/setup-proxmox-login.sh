#!/usr/bin/env bash
# Lets Proxmox use the Authentik login. Runs on Proxmox, as root:
# setup-proxmox-login.sh CA_IN_BASE64 CLIENT_SECRET
# Members of Authentik's group proxmox-admins become Proxmox administrators.
set -euo pipefail

ca=${1:?usage: setup-proxmox-login.sh CA_IN_BASE64 CLIENT_SECRET}
secret=${2:?usage: setup-proxmox-login.sh CA_IN_BASE64 CLIENT_SECRET}
realm=authentik
group=proxmox-admins-$realm # Proxmox adds the realm to the group's name

# Proxmox must find Authentik, and trust its certificate.
grep -q ' auth.home.arpa$' /etc/hosts || echo '10.10.10.10 auth.home.arpa' >>/etc/hosts
base64 -d <<<"$ca" >/usr/local/share/ca-certificates/homelab-ca.crt
update-ca-certificates >/dev/null

# The group exists before anyone logs in, so it can have its rights already.
pveum group list --output-format json | grep -q "\"groupid\":\"$group\"" ||
  pveum group add "$group" --comment "Members of proxmox-admins in Authentik"
pveum acl modify / --groups "$group" --roles Administrator

settings=(
  --issuer-url https://auth.home.arpa/application/o/proxmox/
  --client-id proxmox --client-key "$secret"
  --scopes "openid email profile"
  --autocreate 1
  # Groups come from Authentik at every login, but only existing ones count.
  --groups-claim groups --groups-autocreate 0 --groups-overwrite 1
  --comment "Log in with Authentik"
  --default 1 # the login page offers Authentik first; root stays a choice
)
if pveum realm list --output-format json | grep -q "\"realm\":\"$realm\""; then
  pveum realm modify "$realm" "${settings[@]}"
else
  # The user name comes from Authentik's username. This cannot change later.
  pveum realm add "$realm" --type openid --username-claim username "${settings[@]}"
fi
echo "Proxmox can use the login of Authentik"
