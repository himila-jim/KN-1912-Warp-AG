#!/bin/sh
# 1. Жёсткий аппаратный сброс QUIC (UDP:443) на уровне фаервола роутера
iptables -C FORWARD -p udp --dport 443 -j REJECT --reject-with icmp-port-unreachable 2>/dev/null || \
iptables -I FORWARD 1 -p udp --dport 443 -j REJECT --reject-with icmp-port-unreachable

iptables -C OUTPUT -p udp --dport 443 -j REJECT --reject-with icmp-port-unreachable 2>/dev/null || \
iptables -I OUTPUT 1 -p udp --dport 443 -j REJECT --reject-with icmp-port-unreachable

# 2. Постоянное подавление утечек IPv6 через /proc
for iface in default br0 eth2 eth2.2 ra0 rai0 agtun; do
    [ -w "/proc/sys/net/ipv6/conf/${iface}/disable_ipv6" ] && echo 1 > "/proc/sys/net/ipv6/conf/${iface}/disable_ipv6"
done

# 3. Блокировка транзита IPv6
ip6tables -C FORWARD -j DROP 2>/dev/null || ip6tables -I FORWARD 1 -j DROP 2>/dev/null
exit 0
