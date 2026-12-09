#!/bin/sh

export PATH=/opt/sbin:/opt/bin:/usr/sbin:/usr/bin:/sbin:/bin
export HOME=/opt/root
export SSL_CERT_FILE=/opt/etc/ssl/certs/ca-certificates.crt

LOC_FILE="/opt/etc/ag_location"
LOCK_FILE="/tmp/ag-watchdog.pid"
LOG_FILE="/tmp/ag-watchdog.log"
AG_DATA="/opt/root/.local/share/adguardvpn-cli"
SOCKS_PORT=10808

log_msg() {
    echo "$(date '+%Y-%m-%d %H:%M:%S') $1" >> "$LOG_FILE"
    if [ -f "$LOG_FILE" ] && [ "$(wc -c < "$LOG_FILE")" -gt 32768 ]; then
        tail -n 100 "$LOG_FILE" > "${LOG_FILE}.tmp" && mv "${LOG_FILE}.tmp" "$LOG_FILE"
    fi
}

trim_ag_logs() {
    for f in "$AG_DATA/app.log" "$AG_DATA/tunnel.log"; do
        if [ -f "$f" ] && [ "$(wc -c < "$f")" -gt 1048576 ]; then
            : > "$f"
            log_msg "[LOG] Truncated $f (>1MB)"
        fi
    done
}

ensure_agtun_route() {
    if ! ip link show agtun >/dev/null 2>&1; then
        return 1
    fi
    if ! ip route show | grep -q "^default.*dev agtun"; then
        ip route add default dev agtun metric 9999 2>/dev/null || ip route replace default dev agtun metric 9999 2>/dev/null
        log_msg "[ROUTE] Restored default dev agtun metric 9999"
    fi
    return 0
}

check_socket_listen() {
    netstat -tuln 2>/dev/null | grep -q "127.0.0.1:$SOCKS_PORT .*LISTEN"
}

check_traffic() {
    curl -fsS --max-time 15 --socks5-hostname 127.0.0.1:$SOCKS_PORT -o /dev/null "https://cp.cloudflare.com/generate_204" 2>/dev/null && return 0
    sleep 3
    curl -fsS --max-time 15 --socks5-hostname 127.0.0.1:$SOCKS_PORT -o /dev/null "https://ifconfig.me" 2>/dev/null && return 0
    return 1
}

if ! pidof mihomo >/dev/null 2>&1; then
    log_msg "[WARN] Mihomo is not running, skipping AdGuard check"
    exit 0
fi

if [ -f "$LOCK_FILE" ]; then
    OLD_PID="$(cat "$LOCK_FILE" 2>/dev/null)"
    if [ -n "$OLD_PID" ] && kill -0 "$OLD_PID" 2>/dev/null; then
        exit 0
    fi
fi
echo $$ > "$LOCK_FILE"
trap 'rm -f "$LOCK_FILE"' EXIT

trim_ag_logs

WAIT=0
while [ $WAIT -lt 45 ]; do
    if ip route show default 2>/dev/null | grep -qv "dev agtun" && ip link show agtun >/dev/null 2>&1; then
        break
    fi
    sleep 3
    WAIT=$((WAIT + 3))
done

if ! ensure_agtun_route; then
    log_msg "[WARN] agtun interface missing, skip"
    exit 0
fi

FORCE_RESTART="${1:-}"
if [ "$FORCE_RESTART" != "--force" ] && pidof adguardvpn-cli >/dev/null 2>&1 && check_socket_listen && check_traffic; then
    exit 0
fi

LOC="London"
[ -f "$LOC_FILE" ] && LOC="$(head -n 1 "$LOC_FILE" | tr -d '\r\n')"
[ -z "$LOC" ] && LOC="London"

log_msg "[RECOVER] Restarting AdGuardVPN on $LOC..."
adguardvpn-cli disconnect >/dev/null 2>&1
sleep 1
killall -9 adguardvpn-cli >/dev/null 2>&1
sleep 1
ensure_agtun_route

adguardvpn-cli connect -l "$LOC" >> "$LOG_FILE" 2>&1

READY=0
for i in $(seq 1 6); do
    sleep 2
    if check_socket_listen; then
        READY=1
        break
    fi
done

if [ $READY -eq 1 ] && check_traffic; then
    log_msg "[OK] Connected to $LOC, socket :$SOCKS_PORT active, traffic verified"
else
    log_msg "[FAIL] Failed to verify traffic on $LOC after restart"
fi
