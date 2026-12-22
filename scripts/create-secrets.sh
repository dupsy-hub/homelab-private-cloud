#!/usr/bin/env bash
# Makes new passwords and certificates in work/secrets, which Git ignores.
# Does nothing if they exist already.
set -euo pipefail
cd "$(dirname "$0")/.."
umask 077

[ ! -e work/secrets ] || exit 0
new=$(mktemp -d work/secrets.XXXXXX)

for name in authentik_secret_key authentik_database_password authentik_admin_password authentik_admin_token \
  authentik_demo_password grafana_client_secret proxmox_client_secret; do
  echo "$name: $(openssl rand -hex 32)"
done >"$new/passwords.yml"

# Our own certificate authority. Whoever trusts ca.crt trusts our servers.
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -days 365 \
  -subj "/CN=Homelab CA" -keyout "$new/ca.key" -out "$new/ca.crt" \
  -addext "keyUsage=critical,keyCertSign,cRLSign" 2>/dev/null

for name in auth.home.arpa grafana.home.arpa; do
  openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes -days 90 \
    -CA "$new/ca.crt" -CAkey "$new/ca.key" -subj "/CN=$name" \
    -addext "subjectAltName=DNS:$name" -addext "basicConstraints=critical,CA:FALSE" \
    -addext "extendedKeyUsage=serverAuth" \
    -keyout "$new/$name.key" -out "$new/$name.crt" 2>/dev/null
done

mv "$new" work/secrets
