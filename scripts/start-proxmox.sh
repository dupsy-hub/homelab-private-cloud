#!/usr/bin/env bash
# Starts a Debian VM on this machine and turns it into a Proxmox server.
# Made for a GitHub runner: it installs packages and needs about 12 GB of memory.
set -euo pipefail
cd "$(dirname "$0")/.."

image=debian-13-genericcloud-amd64-20261217-2695.qcow2
image_url=https://cloud.debian.org/images/cloud/trixie/20261217-2695/$image
image_sha512=95353a3ba8480eb3560ccbb6cff82738d9d0fb066cc30fff9ce8d6978468f8cb82d5b935b8f150d3f481f33dba62be6b2236e7a79111e33569762269867a2e42

step() { echo "==> [$((SECONDS / 60))m$((SECONDS % 60))s] $*"; }

# Waits until a command succeeds: retry SECONDS COMMAND...
retry() {
  local deadline=$((SECONDS + $1))
  shift
  until "$@" 2>/dev/null; do
    ((SECONDS < deadline)) || { echo "Timed out: $*" >&2; return 1; }
    sleep 2
  done
}

boot_id() { scripts/on-proxmox.sh <(echo 'cat /proc/sys/kernel/random/boot_id'); }
rebooted_since() { local now; now=$(boot_id) && [ -n "$now" ] && [ "$now" != "$1" ]; }
api_answers() { curl -ksf -o /dev/null https://127.0.0.1:8006/; }

step "What this machine has"
grep -m1 'model name' /proc/cpuinfo
nproc
free -h
df -h . /mnt || true
ls -l /dev/kvm
# Machines differ in how well they run VMs inside VMs. This shows how.
virt_settings() { grep -H . /sys/module/kvm_intel/parameters/{nested,ept,enable_shadow_vmcs,unrestricted_guest} 2>/dev/null || true; }
virt_settings

step "Tools, and the Debian image"
# The device exists, but by default this user may not open it.
echo 'KERNEL=="kvm", GROUP="kvm", MODE="0666", OPTIONS+="static_node=kvm"' |
  sudo tee /etc/udev/rules.d/99-kvm.rules >/dev/null
sudo udevadm control --reload-rules
sudo udevadm trigger --name-match=kvm
mkdir -p work
curl -fsSL -o "work/$image" "$image_url" &
download=$!
sudo apt-get update -qq
sudo apt-get install -y -qq --no-install-recommends qemu-system-x86 qemu-utils cloud-image-utils >/dev/null
wait "$download"
echo "$image_sha512  work/$image" | sha512sum --check --quiet
qemu-img create -q -f qcow2 -F qcow2 -b "$image" work/disk.qcow2 40G

step "Start the VM"
ssh-keygen -q -t ed25519 -N '' -f work/id
# Everything here is new every time, so there are no known host keys to compare
# with. The servers inside Proxmox are reached through it.
cat >work/ssh_config <<CONFIG
Host proxmox
  HostName 127.0.0.1
  Port 2222
  User root

Host 10.10.10.*
  User debian
  ProxyCommand ssh -F $PWD/work/ssh_config -W %h:%p proxmox

Host *
  IdentityFile $PWD/work/id
  IdentitiesOnly yes
  BatchMode yes
  ConnectTimeout 5
  ServerAliveInterval 15
  LogLevel ERROR
  StrictHostKeyChecking no
  UserKnownHostsFile /dev/null
CONFIG
cat >work/user-data <<USERDATA
#cloud-config
hostname: pve
disable_root: false
ssh_authorized_keys:
  - $(cat work/id.pub)
USERDATA
cloud-localds work/seed.img work/user-data
# "-cpu host" passes virtualization on, so Proxmox can start VMs of its own.
qemu-system-x86_64 -enable-kvm -cpu host -smp "$(nproc)" -m 12G \
  -drive file=work/disk.qcow2,if=virtio,cache=unsafe \
  -drive file=work/seed.img,if=virtio,format=raw \
  -nic user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:2222-:22,hostfwd=tcp:127.0.0.1:8006-:8006 \
  -display none -serial file:work/console.log -daemonize
retry 180 boot_id

step "Install the Proxmox kernel, and restart with it"
before=$(boot_id)
scripts/on-proxmox.sh scripts/install-proxmox.sh kernel
scripts/on-proxmox.sh <(echo 'systemctl reboot') || true
retry 180 rebooted_since "$before"

step "Install Proxmox"
scripts/on-proxmox.sh scripts/install-proxmox.sh packages

step "Wait for its web page"
retry 120 api_answers
step "Proxmox is running"
scripts/on-proxmox.sh <(declare -f virt_settings; echo 'ls -l /dev/kvm; virt_settings')
