#!/bin/bash
set -eux
# 1 GB of RAM: add swap
fallocate -l 2G /swapfile && chmod 600 /swapfile && mkswap /swapfile && swapon /swapfile
echo '/swapfile none swap sw 0 0' >> /etc/fstab

iptables -D INPUT -j REJECT --reject-with icmp-host-prohibited || true
netfilter-persistent save

# Internet egress depends on the bastion being ready
until apt-get update && apt-get install -y nfs-kernel-server; do sleep 15; done

DEV=/dev/oracleoci/oraclevdb
until [ -b "$DEV" ]; do sleep 5; done
blkid "$DEV" || mkfs.ext4 "$DEV"   # only formats an empty disk
mkdir -p /srv/nfs
echo "$DEV /srv/nfs ext4 defaults,_netdev,nofail 0 2" >> /etc/fstab
mount /srv/nfs

echo '/srv/nfs ${private_cidr}(rw,sync,no_subtree_check,no_root_squash)' >> /etc/exports
exportfs -ra
systemctl enable --now nfs-server
