#!/usr/bin/env bash
# Runs a script on the Proxmox VM, as root: on-proxmox.sh SCRIPT [ARGUMENTS]
set -euo pipefail

script=${1:?usage: on-proxmox.sh SCRIPT [ARGUMENTS]}
shift
work=$(dirname "$0")/../work

# The whole script is read first, so that nothing it starts can swallow the rest.
#
# The VM is new every time and only reachable from this machine, so there is no
# known host key to compare with.
# shellcheck disable=SC2029 # the arguments are meant to expand here
ssh -i "$work/id" -p 2222 -o BatchMode=yes -o ConnectTimeout=5 -o ServerAliveInterval=15 -o LogLevel=ERROR \
  -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
  root@127.0.0.1 "bash -c \"\$(cat)\" script $*" <"$script"
