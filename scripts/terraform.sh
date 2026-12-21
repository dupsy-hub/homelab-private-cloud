#!/usr/bin/env bash
# Runs Terraform against the Proxmox of this test: terraform.sh COMMAND...
set -euo pipefail
cd "$(dirname "$0")/.."

PROXMOX_VE_API_TOKEN=$(cat work/token)
export PROXMOX_VE_API_TOKEN
export PROXMOX_VE_ENDPOINT=https://127.0.0.1:8006/
# Proxmox makes its own certificate, and this connection stays on this machine.
export PROXMOX_VE_INSECURE=true
export TF_IN_AUTOMATION=true

exec terraform -chdir=terraform "$@"
