#!/usr/bin/env bash
# Creates the login Terraform uses, and prints its token. Runs on the Proxmox
# VM. Terraform does not get root: it may manage virtual machines, storage and
# their network, and let Proxmox download the image.
set -euo pipefail

user=terraform@pve
pveum role add ImageDownload --privs "Sys.Audit Sys.AccessNetwork"
pveum user add "$user" --comment "Used by Terraform"
pveum acl modify /vms --users "$user" --roles PVEVMAdmin
pveum acl modify /storage --users "$user" --roles PVEDatastoreAdmin
pveum acl modify /sdn --users "$user" --roles PVESDNUser
pveum acl modify /nodes --users "$user" --roles ImageDownload

secret=$(pveum user token add "$user" ci --privsep 0 --output-format json | sed -E 's/.*"value" *: *"([^"]+)".*/\1/')
echo "$user!ci=$secret"
