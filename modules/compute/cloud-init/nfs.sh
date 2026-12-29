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
chown root:nogroup /srv/nfs
chmod 1770 /srv/nfs

export_rule="/srv/nfs ${worker_subnet_cidr}(rw,sync,no_subtree_check,root_squash,anonuid=65534,anongid=65534)"
if ! grep -qFx "$export_rule" /etc/exports; then
  sed -i '\|^/srv/nfs |d' /etc/exports
  echo "$export_rule" >> /etc/exports
fi
exportfs -ra
systemctl enable --now nfs-kernel-server
