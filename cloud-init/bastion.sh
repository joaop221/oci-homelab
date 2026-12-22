#!/bin/bash
set -eux
echo 'net.ipv4.ip_forward=1' > /etc/sysctl.d/99-nat.conf
sysctl --system
IFACE=$(ip route show default | awk '{print $5; exit}')

# Oracle's Ubuntu images ship with REJECT rules
iptables -D FORWARD -j REJECT --reject-with icmp-host-prohibited || true
iptables -D INPUT -j REJECT --reject-with icmp-host-prohibited || true

iptables -t nat -A POSTROUTING -s ${private_cidr} -o "$IFACE" -j MASQUERADE
%{ for p in udp_ports ~}
iptables -t nat -A PREROUTING -i "$IFACE" -p udp --dport ${p} -j DNAT --to-destination ${k8s_ip}:${p}
%{ endfor ~}
netfilter-persistent save
