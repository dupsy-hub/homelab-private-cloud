#!/usr/bin/env bash
# Runs a script on the Proxmox VM, as root: on-proxmox.sh SCRIPT [ARGUMENTS]
set -euo pipefail

script=${1:?usage: on-proxmox.sh SCRIPT [ARGUMENTS]}
shift
config=$(dirname "$0")/../work/ssh_config

# The whole script is read first, so that nothing it starts can swallow the rest.
# shellcheck disable=SC2029 # the arguments are meant to expand here
ssh -F "$config" proxmox "bash -c \"\$(cat)\" script $*" <"$script"
