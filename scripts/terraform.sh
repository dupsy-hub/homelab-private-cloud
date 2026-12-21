#!/usr/bin/env bash
# Runs Terraform against the Proxmox of this test: terraform.sh COMMAND...
set -euo pipefail
cd "$(dirname "$0")/.."

PROXMOX_VE_API_TOKEN=$(cat work/token)
TF_VAR_ssh_public_key=$(cat work/id.pub)
export PROXMOX_VE_API_TOKEN TF_VAR_ssh_public_key
export PROXMOX_VE_ENDPOINT=https://127.0.0.1:8006/
# Proxmox makes its own certificate, and this connection stays on this machine.
export PROXMOX_VE_INSECURE=true
export TF_IN_AUTOMATION=true
# These servers are deleted after the test, so their disks may skip the safe,
# slow way of writing.
export TF_VAR_disk_cache=unsafe

exec terraform -chdir=terraform "$@"
