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
      ak-stage-access-denied)
        echo "denied"; return ;;
      *) echo "unexpected: $answer" >&2; echo "error"; return ;;
    esac
  done
}

# Goes through a login the way a browser does: follows each redirect, and
# answers Authentik's login steps. Stops at the first address that starts with
# STOP, or where nothing redirects any more. Prints that address, or "refused"
# (wrong password) or "denied" (not allowed to use the application).
follow_login() {
  local url=$1 stop=$2 user=$3 password=$4 headers location
  rm -f "$tmp/cookies"
  for _ in $(seq 20); do
    if [ -n "$stop" ] && [[ $url == "$stop"* ]]; then break; fi
    headers=$(web -o "$tmp/page" -D - "$url" | tr -d '\r')
    location=$(sed -n 's/^location: //Ip' <<<"$headers")
    if [ -z "$location" ]; then
      # Authentik refuses an application with a normal page, not a redirect.
      if [[ $url == "$auth"/* ]] && grep -q 'Request has been denied' "$tmp/page"; then
        echo "denied"
        return
      fi
      break
    fi
    case $location in /*) location=$(sed -E 's#^(https://[^/]+).*#\1#' <<<"$url")$location ;; esac
    if [[ $location =~ ^$auth/if/flow/([^/]+)/\?(.*)$ ]]; then
      location=$(run_flow "${BASH_REMATCH[1]}" "${BASH_REMATCH[2]}" "$user" "$password")
      case $location in refused | denied | error) echo "$location"; return ;; esac
      case $location in /*) location=$auth$location ;; esac
    fi
    url=$location
  done
  echo "$url"
}

# Opens Grafana as a new visitor, and logs in on the way. Prints the Grafana
# role it ends with, or why it could not log in.
grafana_log_in() {
  local result
  result=$(follow_login "$grafana/login/generic_oauth" "" "$1" "$2")
  case $result in refused | denied | error) echo "$result"; return ;; esac
  web -f "$grafana/api/user/orgs" | jq -r '.[0].role'
}

# Proxmox's API is reached directly on this machine, like Terraform does.
proxmox=https://127.0.0.1:8006/api2/json
proxmox_url=https://pve.home.arpa:8006
pve() { curl -sS -m 60 -k "$@"; }

# Logs in to Proxmox with Authentik, as its login page does. Prints whether the
# user is a Proxmox administrator ("admin" or "no rights"), or why it could not
# log in.
proxmox_log_in() {
  local start result code state answer ticket
  start=$(pve -f -d realm=authentik --data-urlencode "redirect-url=$proxmox_url" \
    "$proxmox/access/openid/auth-url" | jq -r .data)
  result=$(follow_login "$start" "$proxmox_url" "$1" "$2")
  case $result in refused | denied | error) echo "$result"; return ;; esac
  # Authentik sends the browser back with a one-time code. Proxmox swaps it.
  code=$(python3 -c 'import sys, urllib.parse as u; print(u.parse_qs(u.urlsplit(sys.argv[1]).query)["code"][0])' "$result")
  state=$(python3 -c 'import sys, urllib.parse as u; print(u.parse_qs(u.urlsplit(sys.argv[1]).query)["state"][0])' "$result")
  answer=$(pve -f --data-urlencode "code=$code" --data-urlencode "state=$state" \
    --data-urlencode "redirect-url=$proxmox_url" "$proxmox/access/openid/login")
  [ "$(jq -r .data.username <<<"$answer")" = "$1@authentik" ] || { echo "error"; return; }
  ticket=$(jq -r .data.ticket <<<"$answer")
  if pve -f -b "PVEAuthCookie=$ticket" "$proxmox/access/permissions" |
    jq -e '.data["/"]["Sys.Modify"] == 1' >/dev/null; then
    echo "admin"
  else
    echo "no rights"
  fi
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

result=$(proxmox_log_in akadmin "$(secret authentik_admin_password)")
[ "$result" = admin ] || fail "akadmin should be a Proxmox administrator, but got: $result"
echo "akadmin logs in to Proxmox through Authentik, and is an administrator"

result=$(proxmox_log_in demo "$(secret authentik_demo_password)")
[ "$result" = denied ] || fail "demo should not be let in to Proxmox, but got: $result"
echo "demo is not let in to Proxmox: only proxmox-admins may use it"
echo "==> All checks passed"
