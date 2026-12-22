#!/usr/bin/env bash
# Lets Proxmox find the servers by name: add-names.sh NAME=ADDRESS ...
# Browsers that reach the servers through Proxmox use these names too.
set -euo pipefail

for pair in "$@"; do
  name=${pair%%=*} address=${pair#*=}
  sed -i "/ $name\$/d" /etc/hosts
  echo "$address $name" >>/etc/hosts
done
