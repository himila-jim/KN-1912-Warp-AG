#!/bin/sh
iptables -t nat -C xkeen_out -m owner --gid-owner 65534 -j RETURN 2>/dev/null || iptables -t nat -I xkeen_out 1 -m owner --gid-owner 65534 -j RETURN 2>/dev/null
iptables -t mangle -C xkeen_out -m owner --gid-owner 65534 -j RETURN 2>/dev/null || iptables -t mangle -I xkeen_out 1 -m owner --gid-owner 65534 -j RETURN 2>/dev/null
exit 0
