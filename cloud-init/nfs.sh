#!/bin/bash
set -euxo pipefail

until apt-get update && DEBIAN_FRONTEND=noninteractive apt-get install -y nfs-kernel-server; do
  sleep 15
done

device=/dev/oracleoci/oraclevdb
until [ -b "$device" ]; do
  sleep 5
done

if ! blkid "$device"; then
  mkfs.ext4 "$device"
fi

mkdir -p /srv/nfs
grep -qF "$device /srv/nfs " /etc/fstab || \
  echo "$device /srv/nfs ext4 defaults,_netdev,nofail 0 2" >> /etc/fstab
mount /srv/nfs

grep -qF "/srv/nfs ${worker_subnet_cidr}(" /etc/exports || \
  echo "/srv/nfs ${worker_subnet_cidr}(rw,sync,no_subtree_check,no_root_squash)" >> /etc/exports
exportfs -ra
systemctl enable --now nfs-kernel-server
