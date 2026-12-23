#!/usr/bin/env bash
# Sets the passwords of akadmin and demo to DEMO_PASSWORD, so a person can log
# in during a live look. Run after create-secrets.sh, before ansible.sh.
set -euo pipefail
cd "$(dirname "$0")/.."

password=${DEMO_PASSWORD:-}
if ! [[ $password =~ ^[A-Za-z0-9]{16,64}$ ]]; then
  echo "DEMO_PASSWORD must be 16 to 64 letters and digits" >&2
  exit 1
fi
sed -i -E "s/^(authentik_admin_password|authentik_demo_password): .*/\1: $password/" work/secrets/passwords.yml
echo "akadmin and demo use the password in DEMO_PASSWORD"
