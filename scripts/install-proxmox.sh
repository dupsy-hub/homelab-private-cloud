#!/usr/bin/env bash
# Turns Debian 13 into a Proxmox server. Runs on the VM, in two parts with a
# restart in between: install-proxmox.sh kernel|packages
# Follows https://pve.proxmox.com/wiki/Install_Proxmox_VE_on_Debian_13_Trixie
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive

install() {
  apt-get install -y -qq -o Dpkg::Options::=--force-confold "$@" </dev/null >/root/apt.log 2>&1 ||
    { tail -n 40 /root/apt.log; return 1; }
}

case ${1:?usage: install-proxmox.sh kernel|packages} in
  kernel)
    cloud-init status --wait >/dev/null || true
    # Proxmox needs its own name to lead to a real address, not to 127.0.0.1.
    address=$(ip -4 -o address show scope global | awk '{sub("/.*", "", $4); print $4; exit}')
    printf '127.0.0.1 localhost\n%s pve.homelab.internal pve\n' "$address" >/etc/hosts
    hostname --ip-address

    key=/usr/share/keyrings/proxmox-archive-keyring.gpg
    curl -fsSL -o "$key" https://enterprise.proxmox.com/debian/proxmox-archive-keyring-trixie.gpg
    echo "136673be77aba35dcce385b28737689ad64fd785a797e57897589aed08db6e45  $key" | sha256sum --check --quiet
    cat >/etc/apt/sources.list.d/pve-install-repo.sources <<SOURCE
Types: deb
URIs: http://download.proxmox.com/debian/pve
Suites: trixie
Components: pve-no-subscription
Signed-By: $key
SOURCE
    # The boot loader asks which disk to install itself on.
    disk=/dev/$(lsblk -no PKNAME "$(findmnt -no SOURCE /)" | head -1)
    echo "Boot disk: $disk"
    echo "grub-pc grub-pc/install_devices multiselect $disk" | debconf-set-selections
    apt-get update -qq
    apt-get full-upgrade -y -qq -o Dpkg::Options::=--force-confold </dev/null >/dev/null
    install proxmox-default-kernel
    ;;
  packages)
    uname -r
    uname -r | grep -q pve || { echo "The Proxmox kernel did not start." >&2; exit 1; }
    echo "postfix postfix/main_mailer_type select Local only" | debconf-set-selections
    install proxmox-ve postfix open-iscsi chrony
    # Allow disks of virtual machines and containers on the only disk there is.
    pvesm set local --content images,rootdir,import,iso,snippets,vztmpl,backup
    pveversion
    ;;
  *)
    echo "Unknown part: $1" >&2
    exit 1
    ;;
esac
