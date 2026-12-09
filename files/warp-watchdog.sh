#!/bin/sh

export PATH=/opt/sbin:/opt/bin:/usr/sbin:/usr/bin:/sbin:/bin
export SSL_CERT_FILE=/opt/etc/ssl/certs/ca-certificates.crt

LOCK_FILE="/tmp/warp-watchdog.pid"
LOG_FILE="/tmp/warp-watchdog.log"
API="http://127.0.0.1:9090"
SECRET="keenetic"

log_msg() {
    echo "$(date '+%Y-%m-%d %H:%M:%S') $1" >> "$LOG_FILE"
    if [ -f "$LOG_FILE" ] && [ "$(wc -c < "$LOG_FILE")" -gt 32768 ]; then
        tail -n 100 "$LOG_FILE" > "${LOG_FILE}.tmp" && mv "${LOG_FILE}.tmp" "$LOG_FILE"
    fi
}

if ! pidof mihomo >/dev/null 2>&1; then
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

check_warp_auto() {
    curl -fsS --max-time 6 -H "Authorization: Bearer $SECRET" \
        "$API/proxies/WARP-Auto/delay?timeout=4000&url=https://www.youtube.com/generate_204" 2>/dev/null | grep -q '"delay":'
}

if check_warp_auto; then
    exit 0
fi

sleep 5
if check_warp_auto; then
    exit 0
fi

if ! curl -fsS --max-time 5 -o /dev/null "https://ya.ru/" 2>/dev/null; then
    log_msg "[WARN] WAN offline, skipping WARP recovery"
    exit 0
fi

log_msg "[RECOVER] WARP-Auto down while WAN online -> restarting xkeen..."
xkeen -restart >/dev/null 2>&1
sleep 8
/opt/bin/ag-watchdog.sh --force >/dev/null 2>&1

if check_warp_auto; then
    log_msg "[OK] WARP-Auto recovered after xkeen restart"
    exit 0
fi

log_msg "[DISCOVER] WARP-Auto still dead -> running warp-discover --auto..."
/opt/bin/warp-discover.py --auto >> "$LOG_FILE" 2>&1
