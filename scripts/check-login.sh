#!/usr/bin/env bash
# Checks Authentik from outside its server, the way a browser would use it.
set -euo pipefail
cd "$(dirname "$0")/.."

fail() { echo "FAILED: $*" >&2; exit 1; }
secret() { sed -n "s/^$1: //p" work/secrets/passwords.yml; }

# The servers are reached through Proxmox, so send the requests that way.
tmp=$(mktemp -d)
ssh -F work/ssh_config -o ExitOnForwardFailure=yes -S "$tmp/ssh" -M -f -N -D 127.0.0.1:1080 proxmox
trap 'ssh -F work/ssh_config -S "$tmp/ssh" -O exit proxmox 2>/dev/null; rm -rf "$tmp"' EXIT

web() {
  curl -sS -m 60 --proxy socks5://127.0.0.1:1080 --cacert work/secrets/ca.crt \
    --resolve auth.home.arpa:443:10.10.10.10 "$@"
}
url=https://auth.home.arpa

# Logs in as a person does: first the name, then the password.
# Prints what Authentik answers. "xak-flow-redirect" means logged in.
log_in() {
  local flow="$url/api/v3/flows/executor/default-authentication-flow/?query="
  local cookies=$tmp/cookies-$RANDOM
  web -L -c "$cookies" -b "$cookies" -o /dev/null "$flow"
  jq -n --arg name "$1" '{uid_field: $name}' |
    web -L -c "$cookies" -b "$cookies" -H 'Content-Type: application/json' -d @- -o /dev/null "$flow"
  jq -n --arg password "$2" '{password: $password}' |
    web -L -c "$cookies" -b "$cookies" -H 'Content-Type: application/json' -d @- "$flow" | jq -r .component
}

web -f -o /dev/null "$url/-/health/ready/" || fail "Authentik does not answer"
echo "HTTPS works, with a certificate from our own authority"

answer=$(log_in akadmin "$(secret authentik_admin_password)")
[ "$answer" = xak-flow-redirect ] || fail "the administrator cannot log in: $answer"
echo "The administrator can log in"

answer=$(log_in akadmin wrong-password)
[ "$answer" = ak-stage-password ] || fail "a wrong password was not refused: $answer"
echo "A wrong password is refused"

status=$(web -o /dev/null -w '%{http_code}' "$url/api/v3/core/users/")
[ "$status" = 401 ] || [ "$status" = 403 ] || fail "the list of users is open: $status"
echo "Nobody can read the users without logging in"
echo "==> All checks passed"
