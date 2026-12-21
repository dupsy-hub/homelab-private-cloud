#!/usr/bin/env bash
# Checks the logins from outside the servers, the way a browser uses them.
set -euo pipefail
cd "$(dirname "$0")/.."

fail() { echo "FAILED: $*" >&2; exit 1; }
secret() { sed -n "s/^$1: //p" work/secrets/passwords.yml; }

auth=https://auth.home.arpa
grafana=https://grafana.home.arpa
servers=$(scripts/terraform.sh output -json servers)
address() { jq -r --arg name "$1" '.[$name]' <<<"$servers"; }

# The servers are reached through Proxmox, so send the requests that way.
tmp=$(mktemp -d)
ssh -F work/ssh_config -o ExitOnForwardFailure=yes -S "$tmp/ssh" -M -f -N -D 127.0.0.1:1080 proxmox
trap 'ssh -F work/ssh_config -S "$tmp/ssh" -O exit proxmox 2>/dev/null; rm -rf "$tmp"' EXIT

web() {
  curl -sS -m 60 --proxy socks5://127.0.0.1:1080 --cacert work/secrets/ca.crt \
    --resolve "auth.home.arpa:443:$(address identity)" \
    --resolve "grafana.home.arpa:443:$(address apps)" \
    -b "$tmp/cookies" -c "$tmp/cookies" "$@"
}

# Answers one step of an Authentik flow, the way its login page does, until
# the flow sends the browser on. Prints where to. After each answer, Authentik
# redirects to the next step, so the requests follow redirects (-L).
run_flow() {
  local slug=$1 query=$2 user=$3 password=$4 api answer component tried_password=
  api="$auth/api/v3/flows/executor/$slug/?query=$(jq -rn --arg q "$query" '$q|@uri')"
  answer=$(web -L "$api")
  for _ in 1 2 3 4 5; do
    component=$(jq -r .component <<<"$answer")
    case $component in
      ak-stage-identification)
        answer=$(jq -n --arg u "$user" '{uid_field: $u}' | web -L -H 'Content-Type: application/json' -d @- "$api") ;;
      ak-stage-password)
        [ -z "$tried_password" ] || { echo "refused"; return; }
        tried_password=1
        answer=$(jq -n --arg p "$password" '{password: $p}' | web -L -H 'Content-Type: application/json' -d @- "$api") ;;
      xak-flow-redirect)
        jq -r .to <<<"$answer"; return ;;
      *) echo "unexpected: $answer" >&2; echo "error"; return ;;
    esac
  done
}

# Opens Grafana as a new visitor, and logs in on the way. Prints the Grafana
# role it ends with, or "refused".
grafana_log_in() {
  local user=$1 password=$2 url=$grafana/login/generic_oauth headers location
  rm -f "$tmp/cookies"
  for _ in $(seq 20); do
    headers=$(web -o /dev/null -D - "$url" | tr -d '\r')
    location=$(sed -n 's/^location: //Ip' <<<"$headers")
    [ -n "$location" ] || break
    case $location in /*) location=$(sed -E 's#^(https://[^/]+).*#\1#' <<<"$url")$location ;; esac
    if [[ $location =~ ^$auth/if/flow/([^/]+)/\?(.*)$ ]]; then
      location=$(run_flow "${BASH_REMATCH[1]}" "${BASH_REMATCH[2]}" "$user" "$password")
      case $location in refused | error) echo "$location"; return ;; esac
      case $location in /*) location=$auth$location ;; esac
    fi
    url=$location
  done
  web -f "$grafana/api/user/orgs" | jq -r '.[0].role'
}

web -f -o /dev/null "$auth/-/health/ready/" || fail "Authentik does not answer"
web -f -o /dev/null "$grafana/api/health" || fail "Grafana does not answer"
echo "HTTPS works on both, with certificates from our own authority"

status=$(web -o /dev/null -w '%{http_code}' "$auth/api/v3/core/users/")
[ "$status" = 401 ] || [ "$status" = 403 ] || fail "the list of users is open: $status"
status=$(web -o /dev/null -w '%{http_code}' "$grafana/api/search")
[ "$status" = 401 ] || fail "Grafana is open without logging in: $status"
echo "Nothing is open without logging in"

role=$(grafana_log_in demo wrong-password)
[ "$role" = refused ] || fail "a wrong password was not refused: $role"
echo "A wrong password is refused"

role=$(grafana_log_in demo "$(secret authentik_demo_password)")
[ "$role" = Editor ] || fail "demo should be an Editor in Grafana, but is: $role"
echo "demo logs in to Grafana through Authentik, and is an Editor"

role=$(grafana_log_in akadmin "$(secret authentik_admin_password)")
[ "$role" = Admin ] || fail "akadmin should be an Admin in Grafana, but is: $role"
echo "akadmin logs in to Grafana through Authentik, and is an Admin"
echo "==> All checks passed"
