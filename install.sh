#!/bin/sh

export PATH=/opt/sbin:/opt/bin:/usr/sbin:/usr/bin:/sbin:/bin
export HOME=/opt/root

REPO_RAW="https://raw.githubusercontent.com/himila-jim/KN-1912-Warp-AG/main"
CFG="/opt/etc/mihomo/config.yaml"
WARP_ACCT="/opt/etc/warpscout-account.json"

find_mihomo() {
    if command -v mihomo >/dev/null 2>&1; then
        command -v mihomo
    elif [ -x /opt/sbin/mihomo ]; then
        printf "/opt/sbin/mihomo"
    elif [ -x /opt/bin/mihomo ]; then
        printf "/opt/bin/mihomo"
    else
        printf "/opt/sbin/mihomo"
    fi
}
MIHOMO_BIN="$(find_mihomo)"

c_green()  { printf "\033[1;32m%s\033[0m\n" "$1"; }
c_yellow() { printf "\033[1;33m%s\033[0m\n" "$1"; }
c_red()    { printf "\033[1;31m%s\033[0m\n" "$1"; }
c_cyan()   { printf "\033[1;36m%s\033[0m\n" "$1"; }

step_hdr() {
    printf "\n\033[1;36m============================================================\033[0m\n"
    printf "\033[1;36m  %s\033[0m\n" "$1"
    printf "\033[1;36m============================================================\033[0m\n"
}

ask_yn() {
    prompt="$1"
    def="${2:-Y}"
    if [ "$def" = "Y" ]; then
        hint="[Y/n]"
    else
        hint="[y/N]"
    fi
    while true; do
        printf "%s %s: " "$prompt" "$hint"
        read -r ans </dev/tty || return 1
        [ -z "$ans" ] && ans="$def"
        case "$ans" in
            y|Y|yes|YES|д|Д|да|ДА) return 0 ;;
            n|N|no|NO|н|Н|нет|НЕТ) return 1 ;;
            *) printf "Введите y (да) или n (нет).\n" ;;
        esac
    done
}

ask_step() {
    prompt="$1"
    def="${2:-Y}"
    if [ "$def" = "S" ]; then
        hint="[Enter/s - пропустить | y - выполнить | q - выйти]"
    else
        hint="[Enter/y - выполнить | s - пропустить | q - выйти]"
    fi
    while true; do
        printf "%s %s: " "$prompt" "$hint"
        read -r ans </dev/tty || return 1
        [ -z "$ans" ] && ans="$def"
        case "$ans" in
            y|Y|yes|YES|д|Д|да|ДА) return 0 ;;
            s|S|skip|SKIP|n|N|no|NO|п|П|н|Н) return 1 ;;
            q|Q|quit|QUIT|в|В)
                c_yellow "Установка прервана пользователем."
                exit 0
                ;;
            *) printf "Введите y (выполнить), s (пропустить) или q (выйти).\n" ;;
        esac
    done
}

ask_val() {
    prompt="$1"
    def="$2"
    if [ -n "$def" ]; then
        printf "%s [%s]: " "$prompt" "$def"
    else
        printf "%s: " "$prompt"
    fi
    read -r val </dev/tty || val=""
    [ -z "$val" ] && val="$def"
    printf "%s" "$val"
}

fetch_file() {
    rel="$1"
    dst="$2"
    url="${REPO_RAW}/${rel}"
    if command -v curl >/dev/null 2>&1; then
        curl -fsSL --max-time 25 "$url" -o "$dst" || return 1
    elif command -v wget >/dev/null 2>&1; then
        wget -qO "$dst" "$url" || return 1
    else
        return 1
    fi
    tr -d '\r' < "$dst" > "${dst}.lf" && mv "${dst}.lf" "$dst"
}

run_warpscout_scan() {
    extra_flag="$1"
    rm -f /tmp/ws_mihomo.json
    (
        cd /opt/etc && warpscout scan -p awg -P -jt 5 -exclude-node DME,SVX,LED $extra_flag -conf /tmp/ws_mihomo.json -conf-type mihomo-json </dev/tty
    )
    [ -s /tmp/ws_mihomo.json ]
}

clear 2>/dev/null || true
c_cyan "Keenetic / Netcraze — Универсальный установщик Cloudflare WARP + AdGuardVPN"
printf "Репозиторий: https://github.com/himila-jim/KN-1912-Warp-AG\n"

# ==================== ЭТАП 0. ПРЕДПРОВЕРКА СИСТЕМЫ ====================
step_hdr "ЭТАП 0. Проверка железа, Entware, TUN и Swap"

if [ ! -x /opt/bin/opkg ]; then
    c_red "ОШИБКА: Entware (/opt/bin/opkg) не найден! Сначала установите Entware на USB-флешку (ext4)."
    exit 1
fi
c_green "[OK] Entware найден"

ARCH="$(uname -m)"
case "$ARCH" in
    mips*|mipsel)
        c_green "[OK] Архитектура: $ARCH (MIPS — Keenetic Viva / Giga KN-1010/1011 / Ultra KN-1810)"
        ;;
    aarch64|arm64)
        c_green "[OK] Архитектура: $ARCH (ARM64 — Netcraze Ultra NC-1812 / Keenetic KN-1811/1812 / Titan / Peak)"
        ;;
    armv7*|arm)
        c_green "[OK] Архитектура: $ARCH (ARM32 — Keenetic Hopper / Giga KN-1012)"
        ;;
    *)
        c_yellow "[WARN] Необычная архитектура: $ARCH"
        ask_yn "Продолжить установку?" "Y" || exit 1
        ;;
esac

if [ -c /dev/net/tun ]; then
    c_green "[OK] Модуль ядра /dev/net/tun доступен"
else
    c_red "[CRITICAL] /dev/net/tun не найден! Без компонента 'Модули ядра подсистемы Netfilter' работа AdGuardVPN невозможна."
    ask_yn "Продолжить на свой страх и риск?" "N" || exit 1
fi

if ping -c 1 -W 3 77.88.8.8 >/dev/null 2>&1 || ping -c 1 -W 3 1.1.1.1 >/dev/null 2>&1; then
    c_green "[OK] Выход в интернет (WAN) есть"
else
    c_red "[WARN] Нет пинга до 77.88.8.8 / 1.1.1.1! Без интернета скачивание пакетов и файлов невозможно."
    ask_yn "Продолжить всё равно?" "N" || exit 1
fi

AVAIL_KB="$(df -k /opt | awk 'NR==2 {print $4}')"
c_green "[OK] Свободно на /opt: $((AVAIL_KB / 1024)) МБ"

SWAP_KB="$(free | awk '/Swap:/ {print $2}')"
if [ -n "$SWAP_KB" ] && [ "$SWAP_KB" -gt 0 ] 2>/dev/null; then
    c_green "[OK] Swap активен: $((SWAP_KB / 1024)) МБ"
else
    while true; do
        c_yellow "[WARN] Swap не обнаружен!"
        if ask_step "Создать и включить swap-файл /opt/.swap на 512 МБ?" "Y"; then
            if command -v mkswap >/dev/null 2>&1 && command -v swapon >/dev/null 2>&1; then
                dd if=/dev/zero of=/opt/.swap bs=1M count=512
                chmod 600 /opt/.swap
                mkswap /opt/.swap && swapon /opt/.swap
                cat << 'SWEOF' > /opt/etc/init.d/S01swap
#!/bin/sh
case "$1" in
    start) [ -f /opt/.swap ] && swapon /opt/.swap 2>/dev/null ;;
    stop)  [ -f /opt/.swap ] && swapoff /opt/.swap 2>/dev/null ;;
esac
exit 0
SWEOF
                chmod 755 /opt/etc/init.d/S01swap
                c_green "[OK] Swap-файл /opt/.swap (512 МБ) создан и включён"
            else
                c_red "[ERR] Утилиты mkswap/swapon не найдены — создайте swap вручную на флешке."
            fi
            break
        else
            c_yellow "[ПОСЛЕДСТВИЯ] Без Swap при пиковой нагрузке возможны аварийные падения процессов (OOM)!"
            ask_yn "Вы уверены, что хотите пропустить создание Swap?" "N" && break
        fi
    done
fi

# ==================== ЭТАП 1. ПАКЕТЫ ENTWARE ====================
step_hdr "ЭТАП 1. Проверка и доустановка пакетов Entware"

REQ_PKGS="curl ca-bundle ca-certificates python3 jq iptables ipset ip-full conntrack wget-ssl tar htop bind-dig tcpdump"
while true; do
    MISSING_PKGS=""
    for p in $REQ_PKGS; do
        if ! opkg status "$p" 2>/dev/null | grep -q "Status: install"; then
            MISSING_PKGS="$MISSING_PKGS $p"
        fi
    done

    if [ -z "$MISSING_PKGS" ]; then
        c_green "[OK] Все базовые пакеты Entware уже установлены"
        break
    fi

    c_yellow "Отсутствуют пакеты:$MISSING_PKGS"
    if ask_step "Обновить списки opkg и доустановить недостающие пакеты?" "Y"; then
        opkg update && opkg install $MISSING_PKGS || {
            c_red "[ERR] Ошибка установки пакетов opkg!"
            exit 1
        }
        c_green "[OK] Пакеты установлены"
        break
    else
        c_red "[CRITICAL] Отсутствуют пакеты:$MISSING_PKGS"
        c_red "Без python3, curl и ca-certificates работа установщика, warpscout и сторожей НЕВОЗМОЖНА!"
        ask_yn "Всё равно пропустить (система почти наверняка не заработает)?" "N" && break
    fi
done

export SSL_CERT_FILE=/opt/etc/ssl/certs/ca-certificates.crt

# ==================== ЭТАП 2. XKEEN + MIHOMO + XKEEN-UI ====================
step_hdr "ЭТАП 2. Проверка и установка XKeen + Mihomo + XKeen-UI"

while true; do
    HAS_XK=1
    [ ! -x /opt/sbin/xkeen ] && HAS_XK=0
    MIHOMO_BIN="$(find_mihomo)"
    [ ! -x "$MIHOMO_BIN" ] && HAS_XK=0

    if [ "$HAS_XK" -eq 1 ]; then
        c_green "[OK] xkeen и mihomo ($MIHOMO_BIN) уже установлены на флешке"
        DEF_XK="S"
    else
        c_yellow "[MISSING] xkeen и/или mihomo не найдены"
        DEF_XK="Y"
    fi

    if ask_step "Установить / переустановить XKeen (в мастере выберите mihomo и Hybrid)?" "$DEF_XK"; then
        curl -fsSL https://raw.githubusercontent.com/jameszeroX/XKeen/main/install.sh -o /tmp/xkeen_install.sh || {
            c_red "Не удалось скачать установщик XKeen."
            exit 1
        }
        sh /tmp/xkeen_install.sh </dev/tty
        rm -f /tmp/xkeen_install.sh
        continue
    else
        if [ "$HAS_XK" -eq 1 ]; then
            c_green "[OK] Этап пропущен: xkeen и mihomo уже в системе"
            break
        else
            c_red "[CRITICAL] xkeen или mihomo НЕ установлены! Без них маршрутизация и обход блокировок НЕ РАБОТАЮТ."
            ask_yn "Всё равно пропустить (дальнейшая настройка бессмысленна)?" "N" && break
        fi
    fi
done

MIHOMO_BIN="$(find_mihomo)"

while true; do
    if [ -x /opt/bin/xkeen-ui ] || [ -f /opt/etc/init.d/S99xkeen-ui ]; then
        c_green "[OK] XKeen-UI уже установлен"
        DEF_UI="S"
        HAS_UI=1
    else
        c_yellow "[MISSING] XKeen-UI не найден"
        DEF_UI="Y"
        HAS_UI=0
    fi

    if ask_step "Установить / переустановить веб-панель XKeen-UI (zxc-rv/XKeen-UI)?" "$DEF_UI"; then
        curl -fsSL https://raw.githubusercontent.com/zxc-rv/XKeen-UI/main/setup.sh -o /tmp/xkui_setup.sh || {
            c_yellow "[WARN] Не удалось скачать установщик XKeen-UI"
        }
        if [ -f /tmp/xkui_setup.sh ]; then
            sh /tmp/xkui_setup.sh </dev/tty
            rm -f /tmp/xkui_setup.sh
        fi
        break
    else
        if [ "$HAS_UI" -eq 1 ]; then
            c_green "[OK] Этап пропущен: XKeen-UI уже установлен"
            break
        else
            c_yellow "[ПОСЛЕДСТВИЯ] XKeen-UI не установлен — шлюз будет работать, но без веб-панели управления на порту :1000 (управление только через SSH)."
            ask_yn "Пропустить установку XKeen-UI?" "Y" && break
        fi
    fi
done

# ==================== ЭТАП 3. АВТОПОДБОР WARP + СБОРКА CONFIG.YAML ====================
step_hdr "ЭТАП 3. Встроенный поиск ключей/нод Cloudflare WARP и сборка config.yaml"

MIHOMO_SECRET="keenetic"
while true; do
    if [ -f "$CFG" ]; then
        c_yellow "[INFO] Найден существующий конфиг $CFG"
        DEF_CFG="S"
    else
        c_yellow "[MISSING] Конфиг $CFG не найден"
        DEF_CFG="Y"
    fi

    if ask_step "Сгенерировать $CFG заново с автопоиском ключей/узлов Cloudflare WARP?" "$DEF_CFG"; then
        [ -f "$CFG" ] && cp "$CFG" "${CFG}.bak" && c_green "[OK] Бэкап сохранён в ${CFG}.bak"

        MIHOMO_SECRET="$(ask_val "Пароль (secret) для API Mihomo и XKeen-UI" "keenetic")"

        if [ ! -x /opt/bin/warpscout ]; then
            c_cyan "Устанавливаем warpscout (vernette/warpscout) в /opt/bin..."
            curl -fsSL https://raw.githubusercontent.com/vernette/warpscout/master/install.sh -o /tmp/ws_install.sh || {
                c_red "Не удалось скачать установщик warpscout!"
                exit 1
            }
            INSTALL_DIR=/opt/bin sh /tmp/ws_install.sh
            rm -f /tmp/ws_install.sh
        fi
        [ ! -x /opt/bin/warpscout ] && { c_red "[FAIL] /opt/bin/warpscout не установлен!"; exit 1; }
        c_green "[OK] warpscout готов"

        DO_REG=1
        if [ -s "$WARP_ACCT" ]; then
            c_green "[OK] Найден сохранённый аккаунт WARP: $WARP_ACCT"
            ask_yn "Зарегистрировать новый аккаунт WARP поверх старого?" "N" || DO_REG=0
        fi
        if [ "$DO_REG" -eq 1 ]; then
            c_cyan "Регистрируем новый аккаунт Cloudflare WARP (X25519)..."
            (cd /opt/etc && warpscout register) || {
                c_red "[FAIL] Ошибка регистрации WARP."
                exit 1
            }
            c_green "[OK] Ключи и аккаунт сохранены в $WARP_ACCT"
        fi

        c_cyan "Ищем рабочие европейские узлы Cloudflare WARP (30–60 сек)..."
        if ! run_warpscout_scan ""; then
            c_yellow "Базовый скан не прошёл, пробуем -gen-i1 quic..."
            if ! run_warpscout_scan "-gen-i1 quic"; then
                c_yellow "Пробуем -gen-i1 random..."
                if ! run_warpscout_scan "-gen-i1 random"; then
                    c_yellow "Запускаем глубокий подбор find-junk -gen-i1 random..."
                    (cd /opt/etc && warpscout find-junk -gen-i1 random </dev/tty)
                    run_warpscout_scan "-gen-i1 random" || {
                        c_red "[FAIL] Не удалось подобрать узел Cloudflare WARP."
                        exit 1
                    }
                fi
            fi
        fi

        mkdir -p /opt/etc/mihomo /opt/etc/mihomo/ruleset
        fetch_file "templates/config.yaml.tpl" "/tmp/config.yaml.tpl" || {
            c_red "Ошибка скачивания templates/config.yaml.tpl!"
            exit 1
        }

        WAN_GW="$(ip route show default 2>/dev/null | awk '{for(i=1;i<=NF;i++) if($i=="via") {print $(i+1); exit}}')"
        case "$WAN_GW" in
            192.168.*|10.*|172.1[6-9].*|172.2[0-9].*|172.3[0-1].*) DIRECT_DNS="$WAN_GW" ;;
            *) DIRECT_DNS="77.88.8.1" ;;
        esac

        export MIHOMO_SECRET DIRECT_DNS
        python3 - << 'PYEOF'
import json
import os

with open("/tmp/ws_mihomo.json", "r", encoding="utf-8") as f:
    raw = json.load(f)

p = raw[0] if isinstance(raw, list) else (raw["proxies"][0] if isinstance(raw, dict) and "proxies" in raw else raw)
priv = p.get("private-key", "")
ip = str(p.get("ip", "172.16.0.2")).split("/")[0]
peers = p.get("peers") or [{}]
srv = peers[0].get("server") or p.get("server", "")
port = str(peers[0].get("port") or p.get("port", 2408))
pub = peers[0].get("public-key") or p.get("public-key", "bmXOC+F1FxEMF9dyiK2H5/1SUtzH0JuVo51h2wPfgyo=")
awg = p.get("amnezia-wg-option") or {}
i1 = str(awg.get("i1", "")).strip('"')

with open("/tmp/config.yaml.tpl", "r", encoding="utf-8") as f:
    tpl = f.read()

repl = {
    "__MIHOMO_SECRET__": os.environ["MIHOMO_SECRET"],
    "__DIRECT_DNS__": os.environ["DIRECT_DNS"],
    "__WARP_PRIVKEY__": priv,
    "__WARP_IP__": ip,
    "__WARP_PUBKEY__": pub,
    "__WARP1_IP__": srv,
    "__WARP1_PORT__": port,
    "__WARP2_IP__": srv,
    "__WARP2_PORT__": port,
    "__AWG_JC__": str(awg.get("jc", 6)),
    "__AWG_JMIN__": str(awg.get("jmin", 10)),
    "__AWG_JMAX__": str(awg.get("jmax", 50)),
    "__AWG_S1__": str(awg.get("s1", 0)),
    "__AWG_S2__": str(awg.get("s2", 0)),
    "__AWG_S3__": str(awg.get("s3", 0)),
    "__AWG_S4__": str(awg.get("s4", 0)),
    "__AWG_H1__": str(awg.get("h1", 1)),
    "__AWG_H2__": str(awg.get("h2", 2)),
    "__AWG_H3__": str(awg.get("h3", 3)),
    "__AWG_H4__": str(awg.get("h4", 4)),
    "__AWG_I1__": i1,
    "  __WARP_DIRECT_RULES__": f'  - "IP-CIDR,{srv}/32,DIRECT,no-resolve"',
}
for k, v in repl.items():
    tpl = tpl.replace(k, v)

with open("/opt/etc/mihomo/config.yaml", "w", encoding="utf-8") as f:
    f.write(tpl)
print(f"Собран конфиг: WARP={srv}:{port}, DirectDNS={os.environ['DIRECT_DNS']}")
PYEOF
        rm -f /tmp/ws_mihomo.json /tmp/config.yaml.tpl
        break
    else
        if [ -f "$CFG" ]; then
            c_green "[OK] Используется существующий $CFG"
            MIHOMO_SECRET="$(ask_val "Укажите текущий secret из вашего $CFG (для сторожей)" "keenetic")"
            break
        else
            c_red "[CRITICAL] Файл $CFG отсутствует! Без config.yaml ядро Mihomo НЕ сможет запуститься!"
            ask_yn "Всё равно пропустить (далее установка оборвётся)?" "N" && break
        fi
    fi
done

if [ -x "$MIHOMO_BIN" ] && [ -f "$CFG" ]; then
    "$MIHOMO_BIN" -t -d /opt/etc/mihomo || {
        c_red "[FAIL] Ошибка синтаксиса в $CFG!"
        exit 1
    }
    c_green "[OK] Синтаксис config.yaml валиден"
    c_cyan "Запуск/перезапуск XKeen..."
    xkeen -restart >/dev/null 2>&1 || xkeen -start >/dev/null 2>&1
    sleep 4
    pidof mihomo >/dev/null 2>&1 && c_green "[OK] Ядро Mihomo запущено" || c_red "[FAIL] Mihomo не запустился!"
fi

# ==================== ЭТАП 4. ХУКИ ФАЕРВОЛА (QUIC + IPV6) ====================
step_hdr "ЭТАП 4. Установка системных хуков фаервола (QUIC + IPv6 + защита GID)"

while true; do
    HAS_HOOKS=0
    [ -x /opt/etc/ndm/netfilter.d/01_block_quic.sh ] && [ -x /opt/etc/ndm/netfilter.d/z99_adguard.sh ] && HAS_HOOKS=1
    [ "$HAS_HOOKS" -eq 1 ] && c_green "[OK] Оба хука фаервола уже присутствуют" && DEF_HK="S" || DEF_HK="Y"

    if ask_step "Установить / обновить и применить хуки 01_block_quic.sh и z99_adguard.sh?" "$DEF_HK"; then
        mkdir -p /opt/etc/ndm/netfilter.d
        fetch_file "files/01_block_quic.sh" "/opt/etc/ndm/netfilter.d/01_block_quic.sh" || exit 1
        fetch_file "files/z99_adguard.sh" "/opt/etc/ndm/netfilter.d/z99_adguard.sh" || exit 1
        chmod 755 /opt/etc/ndm/netfilter.d/01_block_quic.sh /opt/etc/ndm/netfilter.d/z99_adguard.sh
        /opt/etc/ndm/netfilter.d/01_block_quic.sh
        /opt/etc/ndm/netfilter.d/z99_adguard.sh
        c_green "[OK] Хуки установлены и активированы"
        break
    else
        if [ "$HAS_HOOKS" -eq 1 ]; then
            /opt/etc/ndm/netfilter.d/01_block_quic.sh
            /opt/etc/ndm/netfilter.d/z99_adguard.sh
            c_green "[OK] Этап пропущен: имеющиеся хуки применены"
            break
        else
            c_yellow "[ПОСЛЕДСТВИЯ] Без 01_block_quic.sh и z99_adguard.sh браузеры будут зависать на YouTube в QUIC (UDP:443), а утечки IPv6 сломают обход."
            ask_yn "Точно пропустить установку хуков?" "N" && break
        fi
    fi
done

# ==================== ЭТАП 5. СТОРОЖА И АВТОПОИСК WARP ====================
step_hdr "ЭТАП 5. Установка сторожей, warp-discover и проверка Cloudflare WARP"

while true; do
    HAS_SCRIPTS=0
    [ -x /opt/bin/ag-watchdog.sh ] && [ -x /opt/bin/warp-watchdog.sh ] && [ -x /opt/bin/warp-discover.py ] && [ -x /opt/etc/init.d/S98adguardvpn ] && HAS_SCRIPTS=1
    [ "$HAS_SCRIPTS" -eq 1 ] && c_green "[OK] Скрипты сторожей и warp-discover уже установлены" && DEF_SC="S" || DEF_SC="Y"

    if ask_step "Установить / обновить скрипты ag-watchdog, warp-watchdog, warp-discover и S98adguardvpn?" "$DEF_SC"; then
        fetch_file "files/ag-watchdog.sh" "/opt/bin/ag-watchdog.sh" || exit 1
        fetch_file "files/warp-watchdog.sh" "/opt/bin/warp-watchdog.sh" || exit 1
        fetch_file "files/warp-discover.py" "/opt/bin/warp-discover.py" || exit 1
        fetch_file "files/S98adguardvpn" "/opt/etc/init.d/S98adguardvpn" || exit 1

        export MIHOMO_SECRET
        python3 - << 'PYEOF'
import os
sec = os.environ["MIHOMO_SECRET"]
with open("/opt/bin/warp-watchdog.sh", "r", encoding="utf-8") as f:
    s1 = f.read().replace('SECRET="keenetic"', f'SECRET="{sec}"')
with open("/opt/bin/warp-watchdog.sh", "w", encoding="utf-8") as f:
    f.write(s1)

with open("/opt/bin/warp-discover.py", "r", encoding="utf-8") as f:
    s2 = f.read().replace('LIVE_SECRET = "keenetic"', f'LIVE_SECRET = "{sec}"')
with open("/opt/bin/warp-discover.py", "w", encoding="utf-8") as f:
    f.write(s2)
PYEOF

        chmod 755 /opt/bin/ag-watchdog.sh /opt/bin/warp-watchdog.sh /opt/bin/warp-discover.py /opt/etc/init.d/S98adguardvpn
        ln -sf /opt/bin/warp-discover.py /opt/bin/warp-discover
        c_green "[OK] Скрипты установлены"

        if [ -x /opt/bin/warp-discover.py ] && pidof mihomo >/dev/null 2>&1; then
            c_cyan "Подбираем второй резервный узел Cloudflare WARP из другой подсети..."
            /opt/bin/warp-discover.py --force || true
        fi
        break
    else
        if [ "$HAS_SCRIPTS" -eq 1 ]; then
            c_green "[OK] Этап пропущен: скрипты уже на месте"
            break
        else
            c_yellow "[ПОСЛЕДСТВИЯ] Без сторожей и warp-discover роутер НЕ сможет сам восстанавливать AdGuardVPN и менять забаненные узлы Cloudflare WARP!"
            ask_yn "Точно пропустить установку сторожей?" "N" && break
        fi
    fi
done

if curl -fsS --max-time 10 -x http://127.0.0.1:7890 -o /dev/null "https://www.youtube.com/generate_204" 2>/dev/null; then
    c_green "[OK] Туннель Cloudflare WARP работает (ссылки в браузере по Wi-Fi уже идут через WARP)"
else
    c_yellow "[WARN] Cloudflare WARP пока не пропустил YouTube 204 — при ошибке входа в AdGuard запустите warp-discover."
fi

# ==================== ЭТАП 6. ADGUARDVPN CLI (ПОВЕРХ ЖИВОГО WARP) ====================
step_hdr "ЭТАП 6. Установка, вход и выбор локации AdGuardVPN CLI"

while true; do
    HAS_AG=0
    [ -x /opt/adguardvpn_cli/adguardvpn-cli ] || [ -x /opt/bin/adguardvpn-cli ] && HAS_AG=1
    AG_LOGGED=0
    [ "$HAS_AG" -eq 1 ] && adguardvpn-cli license >/dev/null 2>&1 && AG_LOGGED=1

    if [ "$AG_LOGGED" -eq 1 ]; then
        c_green "[OK] AdGuardVPN CLI установлен и авторизован"
        DEF_AG="S"
    else
        [ "$HAS_AG" -eq 1 ] && c_yellow "[INFO] AdGuardVPN CLI установлен, но требуется вход" || c_yellow "[MISSING] AdGuardVPN CLI не найден"
        DEF_AG="Y"
    fi

    if ask_step "Установить / настроить AdGuardVPN CLI и проверить вход?" "$DEF_AG"; then
        if [ "$HAS_AG" -eq 0 ]; then
            curl -fsSL https://raw.githubusercontent.com/AdguardTeam/AdGuardVPNCLI/master/scripts/release/install.sh -o /tmp/ag_install.sh || exit 1
            printf "\nНа вопрос о ссылке в /usr/local/bin отвечайте 'n'!\n"
            sh /tmp/ag_install.sh -v </dev/tty
            rm -f /tmp/ag_install.sh
        fi
        [ -x /opt/adguardvpn_cli/adguardvpn-cli ] && ln -sf /opt/adguardvpn_cli/adguardvpn-cli /opt/bin/adguardvpn-cli

        if ip link show agtun >/dev/null 2>&1; then
            ip route add default dev agtun metric 9999 2>/dev/null || ip route replace default dev agtun metric 9999 2>/dev/null || true
        fi

        adguardvpn-cli config set-mode socks >/dev/null
        adguardvpn-cli config set-socks-port 10808 >/dev/null
        adguardvpn-cli config set-protocol http2 >/dev/null
        adguardvpn-cli config set-tun-routing-mode none >/dev/null
        adguardvpn-cli config set-change-system-dns off >/dev/null
        adguardvpn-cli config set-crash-reporting off >/dev/null
        adguardvpn-cli config set-telemetry off >/dev/null
        adguardvpn-cli config set-debug-logging off >/dev/null
        adguardvpn-cli config set-bound-if-override agtun >/dev/null
        c_green "[OK] Параметры AdGuardVPN применены (через agtun -> WARP)"

        if ! adguardvpn-cli license >/dev/null 2>&1; then
            c_cyan "Требуется вход в AdGuardVPN. Туннель WARP уже работает — откройте ссылку прямо в браузере по Wi-Fi этого роутера!"
            adguardvpn-cli login </dev/tty
        fi

        CUR_LOC="London"
        [ -f /opt/etc/ag_location ] && CUR_LOC="$(head -n 1 /opt/etc/ag_location | tr -d '\r\n')"
        AG_LOC="$(ask_val "Выберите город для AdGuardVPN (London, Amsterdam, Prague, Madrid, New York, Stockholm)" "$CUR_LOC")"
        echo "$AG_LOC" > /opt/etc/ag_location
        chmod 644 /opt/etc/ag_location
        c_green "[OK] Локация сохранена: $AG_LOC"

        [ -x /opt/bin/ag-watchdog.sh ] && /opt/bin/ag-watchdog.sh --force
        break
    else
        if [ "$AG_LOGGED" -eq 1 ]; then
            c_green "[OK] Этап пропущен: AdGuardVPN уже готов"
            [ -x /opt/bin/ag-watchdog.sh ] && /opt/bin/ag-watchdog.sh --force
            break
        else
            c_yellow "[ПОСЛЕДСТВИЯ] Без авторизованного AdGuardVPN CLI группа CLEAN-IP (Gemini, AI Studio, ChatGPT, Claude) работать НЕ будет!"
            ask_yn "Точно пропустить настройку AdGuardVPN?" "N" && break
        fi
    fi
done

# ==================== ЭТАП 7. CRON И ФИНАЛЬНАЯ ПРОВЕРКА ====================
step_hdr "ЭТАП 7. Настройка Cron и финальный тест пролива трафика"

while true; do
    HAS_CRON=0
    crontab -l 2>/dev/null | grep -q "ag-watchdog.sh" && crontab -l 2>/dev/null | grep -q "warp-watchdog.sh" && HAS_CRON=1
    [ "$HAS_CRON" -eq 1 ] && c_green "[OK] Задания cron уже прописаны" && DEF_CR="S" || DEF_CR="Y"

    if ask_step "Настроить и запустить планировщик cron (проверки каждые 1/3 мин + автообновление WARP)?" "$DEF_CR"; then
        /opt/etc/init.d/S05crond start 2>/dev/null || true
        (crontab -l 2>/dev/null | grep -v 'ag-watchdog.sh' | grep -v 'warp-watchdog.sh' | grep -v 'warp-discover'; \
         echo "* * * * * /opt/bin/ag-watchdog.sh >/dev/null 2>&1"; \
         echo "*/3 * * * * /opt/bin/warp-watchdog.sh >/dev/null 2>&1"; \
         echo "0 4 * * 1 /opt/bin/warp-discover.py >> /tmp/warp-discover.log 2>&1") | crontab -
        c_green "[OK] Задания cron добавлены"
        break
    else
        if [ "$HAS_CRON" -eq 1 ]; then
            c_green "[OK] Этап пропущен: cron уже настроен"
            break
        else
            c_yellow "[ПОСЛЕДСТВИЯ] Без cron сторожа не будут работать автоматически в фоне — при падении туннелей их придётся перезапускать вручную."
            ask_yn "Точно пропустить настройку cron?" "N" && break
        fi
    fi
done

for p in mihomo adguardvpn-cli crond; do
    if pidof "$p" >/dev/null 2>&1; then
        c_green "[PASS] Процесс $p запущен"
    else
        c_red "[FAIL] Процесс $p НЕ найден!"
    fi
done

printf "\n--- Проверка реального пролива (не просто статусов) ---\n"
W_RES="$(curl -sS -o /dev/null -w "code=%{http_code} size=%{size_download}B time=%{time_total}s" --max-time 20 -x http://127.0.0.1:7890 "https://speed.cloudflare.com/__down?bytes=2000000" 2>/dev/null)"
YT_RES="$(curl -sSL -A "Mozilla/5.0" -o /dev/null -w "code=%{http_code} size=%{size_download}B time=%{time_total}s" --max-time 15 -x http://127.0.0.1:7890 "https://www.youtube.com/" 2>/dev/null)"
AG_RES="$(curl -sS -o /dev/null -w "code=%{http_code} size=%{size_download}B time=%{time_total}s" --max-time 20 --socks5-hostname 127.0.0.1:10808 "https://speed.cloudflare.com/__down?bytes=2000000" 2>/dev/null)"
RU_RES="$(curl -sSL -o /dev/null -w "code=%{http_code} size=%{size_download}B time=%{time_total}s" --max-time 12 -x http://127.0.0.1:7890 "https://ya.ru/" 2>/dev/null)"

printf "  Cloudflare WARP 2MB -> %s\n" "$W_RES"
printf "  YouTube             -> %s\n" "$YT_RES"
printf "  AdGuardVPN 2MB      -> %s\n" "$AG_RES"
printf "  DIRECT ya.ru        -> %s\n" "$RU_RES"

LAN_IP="$(ip -4 addr show br0 2>/dev/null | awk '/inet / {print $2}' | cut -d/ -f1 | head -n 1)"
[ -z "$LAN_IP" ] && LAN_IP="<IP_РОУТЕРА>"

printf "\n"
c_green "Установка успешно завершена!"
printf "Веб-панель XKeen-UI:  http://%s:1000\n" "$LAN_IP"
printf "API Mihomo:           http://%s:9090 (secret: %s)\n" "$LAN_IP" "$MIHOMO_SECRET"
printf "Поиск нод WARP:       warp-discover\n"
