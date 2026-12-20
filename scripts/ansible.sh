#!/usr/bin/env bash
# Runs the playbook on the servers Terraform made: ansible.sh [OPTIONS]
set -euo pipefail
cd "$(dirname "$0")/.."

# The list of servers comes from Terraform, so it is written in one place only.
scripts/terraform.sh output -json servers |
  jq '{all: {hosts: map_values({ansible_host: .})}}' >work/inventory.json

scripts/create-secrets.sh

export ANSIBLE_SSH_COMMON_ARGS="-F $PWD/work/ssh_config"
cd ansible
exec ansible-playbook -i ../work/inventory.json site.yml \
  -e @../work/secrets/passwords.yml -e "secrets_dir=$PWD/../work/secrets" "$@"
