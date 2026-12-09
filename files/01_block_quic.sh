#!/bin/sh
iptables -C FORWARD -p udp --dport 443 -j REJECT --reject-with icmp-port-unreachable 2>/dev/null || \
iptables -I FORWARD 1 -p udp --dport 443 -j REJECT --reject-with icmp-port-unreachable

iptables -C OUTPUT -p udp --dport 443 -j REJECT --reject-with icmp-port-unreachable 2>/dev/null || \
iptables -I OUTPUT 1 -p udp --dport 443 -j REJECT --reject-with icmp-port-unreachable

for p in /proc/sys/net/ipv6/conf/*/disable_ipv6; do
    case "$p" in
        */lo/disable_ipv6) continue ;;
    esac
    [ -w "$p" ] && echo 1 > "$p"
done

ip6tables -C FORWARD -j DROP 2>/dev/null || ip6tables -I FORWARD 1 -j DROP 2>/dev/null
exit 0
