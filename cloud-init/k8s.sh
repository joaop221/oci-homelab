#!/bin/bash
set -eux
iptables -D INPUT -j REJECT --reject-with icmp-host-prohibited || true
iptables -D FORWARD -j REJECT --reject-with icmp-host-prohibited || true
netfilter-persistent save

until apt-get update && apt-get install -y nfs-common curl; do sleep 15; done

M=/var/lib/rancher/k3s/server/manifests
mkdir -p $M
umask 077

cat > $M/tailscale.yaml <<'YAML'
apiVersion: helm.cattle.io/v1
kind: HelmChart
metadata:
  name: tailscale-operator
  namespace: kube-system
spec:
  repo: https://pkgs.tailscale.com/helmcharts
  chart: tailscale-operator
  targetNamespace: tailscale
  createNamespace: true
  valuesContent: |-
    oauth:
      clientId: "${ts_client_id}"
      clientSecret: "${ts_client_secret}"
    operatorConfig:
      hostname: oci-k8s-operator
YAML

cat > $M/nfs.yaml <<'YAML'
apiVersion: helm.cattle.io/v1
kind: HelmChart
metadata:
  name: csi-driver-nfs
  namespace: kube-system
spec:
  repo: https://raw.githubusercontent.com/kubernetes-csi/csi-driver-nfs/master/charts
  chart: csi-driver-nfs
  targetNamespace: kube-system
---
apiVersion: storage.k8s.io/v1
kind: StorageClass
metadata:
  name: nfs
provisioner: nfs.csi.k8s.io
parameters:
  server: "${nfs_ip}"
  share: /srv/nfs
reclaimPolicy: Retain
mountOptions:
  - nfsvers=4.1
YAML

curl -sfL https://get.k3s.io | sh -s - server --tls-san ${k8s_ip} --disable traefik
