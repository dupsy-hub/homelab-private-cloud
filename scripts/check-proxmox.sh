#!/usr/bin/env bash
# Checks that Proxmox can do its job: start a Debian server that can be logged
# in to and reaches the internet. Runs on the Proxmox VM.
set -euo pipefail

image=debian-13-genericcloud-amd64-20261217-2695.qcow2
image_url=https://cloud.debian.org/images/cloud/trixie/20261217-2695/$image
image_sha512=95353a3ba8480eb3560ccbb6cff82738d9d0fb066cc30fff9ce8d6978468f8cb82d5b935b8f150d3f481f33dba62be6b2236e7a79111e33569762269867a2e42
id=100
address=10.10.10.100
work=$(mktemp -d)

# The server is new every time, so there is no known host key to compare with.
on_guest() {
  ssh -i "$work/key" -o BatchMode=yes -o ConnectTimeout=3 -o LogLevel=ERROR \
    -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null "debian@$address" "$@"
}

echo "==> Proxmox"
pveversion
pvesh get /nodes --output-format json | grep -q '"status":"online"'
[ -e /dev/kvm ] || { echo "No hardware virtualization: servers would be very slow." >&2; exit 1; }

echo "==> Start a Debian server"
curl -fsSL -o "$work/$image" "$image_url"
echo "$image_sha512  $work/$image" | sha512sum --check --quiet
ssh-keygen -q -t ed25519 -N '' -f "$work/key"
qm create "$id" --name check --cores 2 --memory 1024 --cpu host --scsihw virtio-scsi-single \
  --scsi0 "local:0,import-from=$work/$image" --boot order=scsi0 --serial0 socket --vga serial0 \
  --net0 virtio,bridge=vmbr0 --ide2 local:cloudinit --ciuser debian --ciupgrade 0 \
  --sshkeys "$work/key.pub" --ipconfig0 "ip=$address/24,gw=10.10.10.1" --nameserver 10.0.2.3 >/dev/null
qm start "$id"
start=$SECONDS
until on_guest true 2>/dev/null; do
  ((SECONDS - start < 300)) || { echo "No login after 300 seconds." >&2; exit 1; }
  sleep 2
done
echo "Logged in after $((SECONDS - start)) seconds"

echo "==> It reaches the internet"
on_guest curl -fsS -m 30 -o /dev/null https://deb.debian.org

echo "==> Remove it"
qm stop "$id"
qm destroy "$id" --purge >/dev/null
rm -r "$work"
echo "==> All checks passed"
