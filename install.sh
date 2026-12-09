#!/bin/sh

export PATH=/opt/sbin:/opt/bin:/usr/sbin:/usr/bin:/sbin:/bin
export HOME=/opt/root

REPO_RAW="https://raw.githubusercontent.com/himila-jim/KN-1912-Warp-AG/main"
CFG="/opt/etc/mihomo/config.yaml"
MIHOMO_BIN="/opt/sbin/mihomo"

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

ask_required() {
    prompt="$1"
    while true; do
        printf "%s: " "$prompt"
        read -r val </dev/tty || val=""
        if [ -n "$val" ]; then
            printf "%s" "$val"
            return 0
        fi
        c_yellow "Значение не может быть пустым."
    done
}

ask_ep() {
    prompt="$1"
    def="$2"
    while true; do
        ep="$(ask_val "$prompt (формат IP:PORT)" "$def")"
        ip_p="${ep%:*}"
        port_p="${ep##*:}"
        case "$port_p" in
            ''|*[!0-9]*)
                c_yellow "Неверный формат! Укажите IP:PORT (например 162.159.192.1:500)."
                continue
                ;;
        esac
        if [ -z "$ip_p" ] || [ "$ip_p" = "$ep" ]; then
            c_yellow "Неверный формат! Укажите IP:PORT."
            continue
        fi
        printf "%s" "$ep"
        return 0
    done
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

clear 2>/dev/null || true
c_cyan "KN-1912 VIVA (MIPS) — Полный интерактивный установщик WARP + AdGuardVPN"
printf "Репозиторий: https://github.com/himila-jim/KN-1912-Warp-AG\n"

# ==================== ЭТАП 0. ПРЕДПРОВЕРКА СИСТЕМЫ ====================
step_hdr "ЭТАП 0. Проверка железа, Entware, TUN и Swap"

if [ ! -x /opt/bin/opkg ]; then
    c_red "ОШИБКА: Entware (/opt/bin/opkg) не найден! Сначала установите Entware на USB-флешку."
    exit 1
fi
c_green "[OK] Entware найден"

ARCH="$(uname -m)"
case "$ARCH" in
    mips*) c_green "[OK] Архитектура: $ARCH (совместима с KN-1912 VIVA)" ;;
    *)
        c_yellow "[WARN] Архитектура $ARCH не похожа на KN-1912 VIVA (ожидалась mips)."
        ask_yn "Всё равно продолжить установку?" "N" || exit 1
        ;;
esac

if [ -c /dev/net/tun ]; then
    c_green "[OK] Модуль ядра /dev/net/tun доступен"
else
    c_red "[FAIL] /dev/net/tun не найден! Установите компонент 'Модули ядра подсистемы Netfilter' в веб-панели Keenetic."
    ask_yn "Продолжить на свой страх и риск?" "N" || exit 1
fi

if ping -c 1 -W 3 77.88.8.8 >/dev/null 2>&1 || ping -c 1 -W 3 1.1.1.1 >/dev/null 2>&1; then
    c_green "[OK] Выход в интернет (WAN) есть"
else
    c_red "[FAIL] Нет пинга до 77.88.8.8 / 1.1.1.1! Проверьте подключение роутера к интернету."
    ask_yn "Продолжить всё равно?" "N" || exit 1
fi

AVAIL_KB="$(df -k /opt | awk 'NR==2 {print $4}')"
c_green "[OK] Свободно на /opt: $((AVAIL_KB / 1024)) МБ"

SWAP_KB="$(free | awk '/Swap:/ {print $2}')"
if [ -n "$SWAP_KB" ] && [ "$SWAP_KB" -gt 0 ] 2>/dev/null; then
    c_green "[OK] Swap активен: $((SWAP_KB / 1024)) МБ"
else
    c_yellow "[WARN] Раздел/файл Swap отсутствует! На 256 МБ ОЗУ без Swap возможны сбои при нагрузке."
    if ask_yn "Создать и подключить swap-файл /opt/.swap на 512 МБ?" "Y"; then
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
    fi
fi

# ==================== ЭТАП 1. ПАКЕТЫ ENTWARE ====================
step_hdr "ЭТАП 1. Проверка и доустановка пакетов Entware"

REQ_PKGS="curl ca-bundle ca-certificates python3 jq iptables ipset ip-full conntrack wget-ssl tar htop bind-dig tcpdump"
MISSING_PKGS=""
for p in $REQ_PKGS; do
    if ! opkg status "$p" 2>/dev/null | grep -q "Status: install"; then
        MISSING_PKGS="$MISSING_PKGS $p"
    fi
done

if [ -z "$MISSING_PKGS" ]; then
    c_green "[OK] Все базовые пакеты Entware уже установлены"
else
    c_yellow "Не хватает пакетов:$MISSING_PKGS"
    if ask_yn "Обновить списки opkg и доустановить недостающие пакеты?" "Y"; then
        opkg update && opkg install $MISSING_PKGS || {
            c_red "Ошибка установки пакетов opkg!"
            exit 1
        }
        c_green "[OK] Недостающие пакеты установлены"
    else
        c_red "Без базовых пакетов продолжение невозможно."
        exit 1
    fi
fi

export SSL_CERT_FILE=/opt/etc/ssl/certs/ca-certificates.crt

# ==================== ЭТАП 2. XKEEN + MIHOMO + XKEEN-UI ====================
step_hdr "ЭТАП 2. Проверка и установка XKeen + Mihomo + xkeen-ui"

NEED_XKEEN=0
[ ! -x /opt/sbin/xkeen ] && NEED_XKEEN=1 && c_yellow "[MISSING] xkeen не найден"
[ ! -x "$MIHOMO_BIN" ] && NEED_XKEEN=1 && c_yellow "[MISSING] mihomo не найден"

if [ "$NEED_XKEEN" -eq 0 ]; then
    c_green "[OK] xkeen и mihomo уже установлены"
    if ask_yn "Запустить установщик XKeen повторно для переустановки/обновления?" "N"; then
        NEED_XKEEN=1
    fi
fi

if [ "$NEED_XKEEN" -eq 1 ]; then
    if ask_yn "Запустить официальный установщик XKeen сейчас? (в мастере выберите mihomo и Hybrid)" "Y"; then
        curl -fsSL https://raw.githubusercontent.com/skrashevich/xkeen/main/install.sh -o /tmp/xkeen_install.sh || {
            c_red "Не удалось скачать установщик XKeen (проверьте доступ к raw.githubusercontent.com)."
            exit 1
        }
        sh /tmp/xkeen_install.sh </dev/tty
        rm -f /tmp/xkeen_install.sh
    fi
fi

if [ ! -x /opt/sbin/xkeen ] || [ ! -x "$MIHOMO_BIN" ]; then
    c_red "[FAIL] xkeen или mihomo отсутствуют после установки. Завершаем."
    exit 1
fi
c_green "[OK] xkeen и mihomo готовы"

if [ -x /opt/bin/xkeen-ui ] || [ -f /opt/etc/init.d/S99xkeen-ui ]; then
    c_green "[OK] xkeen-ui обнаружен"
else
    c_yellow "[WARN] xkeen-ui не обнаружен (управлять ядром можно через SSH или доустановить xkeen-ui отдельно)."
fi

# ==================== ЭТАП 3. НАСТРОЙКА WARP И CONFIG.YAML ====================
step_hdr "ЭТАП 3. Интерактивная сборка /opt/etc/mihomo/config.yaml"

MIHOMO_SECRET="keenetic"
WARP_OK=0

if [ -f "$CFG" ]; then
    c_yellow "Обнаружен существующий файл $CFG"
fi

if ask_yn "Сгенерировать новый $CFG с вводом ваших данных WARP?" "Y"; then
    [ -f "$CFG" ] && cp "$CFG" "${CFG}.bak" && c_green "[OK] Старый конфиг сохранён в ${CFG}.bak"

    printf "\nВведите ваши параметры (данные никуда не отправляются и остаются только на роутере):\n"
    MIHOMO_SECRET="$(ask_val "Пароль (secret) для API Mihomo и xkeen-ui" "keenetic")"
    WARP_PRIVKEY="$(ask_required "Ваш WARP PrivateKey")"
    WARP_IP="$(ask_val "Внутренний IP клиента WARP" "172.16.0.2")"
    WARP_PUBKEY="$(ask_val "PublicKey сервера Cloudflare WARP" "bmXOC+F1FxEMF9dyiK2H5/1SUtzH0JuVo51h2wPfgyo=")"

    EP1="$(ask_ep "Endpoint #1 (основной узел WARP)" "162.159.192.1:500")"
    WARP1_IP="${EP1%:*}"
    WARP1_PORT="${EP1##*:}"

    EP2="$(ask_ep "Endpoint #2 (резервный узел WARP)" "188.114.97.159:864")"
    WARP2_IP="${EP2%:*}"
    WARP2_PORT="${EP2##*:}"

    if ask_yn "Использовать стандартные параметры AmneziaWG (Jc=6, Jmin=10, Jmax=50, S=0, H=1..4)?" "Y"; then
        AWG_JC="6"; AWG_JMIN="10"; AWG_JMAX="50"
        AWG_S1="0"; AWG_S2="0"; AWG_S3="0"; AWG_S4="0"
        AWG_H1="1"; AWG_H2="2"; AWG_H3="3"; AWG_H4="4"
    else
        AWG_JC="$(ask_val "Jc" "6")"
        AWG_JMIN="$(ask_val "Jmin" "10")"
        AWG_JMAX="$(ask_val "Jmax" "50")"
        AWG_S1="$(ask_val "S1" "0")"
        AWG_S2="$(ask_val "S2" "0")"
        AWG_S3="$(ask_val "S3" "0")"
        AWG_S4="$(ask_val "S4" "0")"
        AWG_H1="$(ask_val "H1" "1")"
        AWG_H2="$(ask_val "H2" "2")"
        AWG_H3="$(ask_val "H3" "3")"
        AWG_H4="$(ask_val "H4" "4")"
    fi

    RAW_I1="$(ask_required "Строка I1 из warpscout (вида <b 0xc1...>)")"
    # Убираем случайные внешние кавычки, если пользователь скопировал с ними
    AWG_I1="$(printf "%s" "$RAW_I1" | sed 's/^"//; s/"$//')"

    mkdir -p /opt/etc/mihomo /opt/etc/mihomo/ruleset
    fetch_file "templates/config.yaml.tpl" "/tmp/config.yaml.tpl" || {
        c_red "Ошибка скачивания templates/config.yaml.tpl!"
        exit 1
    }

    export MIHOMO_SECRET WARP_PRIVKEY WARP_IP WARP_PUBKEY WARP1_IP WARP1_PORT WARP2_IP WARP2_PORT
    export AWG_JC AWG_JMIN AWG_JMAX AWG_S1 AWG_S2 AWG_S3 AWG_S4 AWG_H1 AWG_H2 AWG_H3 AWG_H4 AWG_I1

    python3 - << 'PYEOF'
import os

with open("/tmp/config.yaml.tpl", "r", encoding="utf-8") as f:
    tpl = f.read()

w1_ip = os.environ["WARP1_IP"]
w2_ip = os.environ["WARP2_IP"]
rules = [f'  - "IP-CIDR,{w1_ip}/32,DIRECT,no-resolve"']
if w2_ip != w1_ip:
    rules.append(f'  - "IP-CIDR,{w2_ip}/32,DIRECT,no-resolve"')

repl = {
    "__MIHOMO_SECRET__": os.environ["MIHOMO_SECRET"],
    "__WARP_PRIVKEY__": os.environ["WARP_PRIVKEY"],
    "__WARP_IP__": os.environ["WARP_IP"],
    "__WARP_PUBKEY__": os.environ["WARP_PUBKEY"],
    "__WARP1_IP__": w1_ip,
    "__WARP1_PORT__": os.environ["WARP1_PORT"],
    "__WARP2_IP__": w2_ip,
    "__WARP2_PORT__": os.environ["WARP2_PORT"],
    "__AWG_JC__": os.environ["AWG_JC"],
    "__AWG_JMIN__": os.environ["AWG_JMIN"],
    "__AWG_JMAX__": os.environ["AWG_JMAX"],
    "__AWG_S1__": os.environ["AWG_S1"],
    "__AWG_S2__": os.environ["AWG_S2"],
    "__AWG_S3__": os.environ["AWG_S3"],
    "__AWG_S4__": os.environ["AWG_S4"],
    "__AWG_H1__": os.environ["AWG_H1"],
    "__AWG_H2__": os.environ["AWG_H2"],
    "__AWG_H3__": os.environ["AWG_H3"],
    "__AWG_H4__": os.environ["AWG_H4"],
    "__AWG_I1__": os.environ["AWG_I1"],
    "  __WARP_DIRECT_RULES__": "\n".join(rules),
}

for k, v in repl.items():
    tpl = tpl.replace(k, v)

with open("/opt/etc/mihomo/config.yaml", "w", encoding="utf-8") as f:
    f.write(tpl)
PYEOF
    rm -f /tmp/config.yaml.tpl
else
    MIHOMO_SECRET="$(ask_val "Укажите ваш текущий secret из $CFG для сторожей" "keenetic")"
fi

if [ ! -f "$CFG" ]; then
    c_red "[FAIL] Файл $CFG отсутствует!"
    exit 1
fi

"$MIHOMO_BIN" -t -d /opt/etc/mihomo || {
    c_red "[FAIL] Ошибка синтаксиса в $CFG!"
    exit 1
}
c_green "[OK] Синтаксис config.yaml валиден"

c_cyan "Запуск/перезапуск XKeen..."
xkeen -restart >/dev/null 2>&1 || xkeen -start >/dev/null 2>&1
sleep 4
if pidof mihomo >/dev/null 2>&1; then
    c_green "[OK] Ядро Mihomo запущено"
else
    c_red "[FAIL] Mihomo не запустился! Проверьте логи XKeen."
    exit 1
fi

if curl -fsS --max-time 8 -x http://127.0.0.1:7890 -o /dev/null "https://www.youtube.com/generate_204" 2>/dev/null; then
    WARP_OK=1
    c_green "[OK] WARP отвечает и пропускает YouTube!"
else
    c_yellow "[WARN] Текущие узлы WARP не ответили на YouTube (возможно, IP устарели — после установки скриптов предложим запустить warp-discover)."
fi

# ==================== ЭТАП 4. ХУКИ ФАЕРВОЛА (QUIC + IPV6) ====================
step_hdr "ЭТАП 4. Установка системных хуков фаервола (QUIC + IPv6 + защита GID)"

if ask_yn "Установить и применить хуки 01_block_quic.sh и z99_adguard.sh?" "Y"; then
    mkdir -p /opt/etc/ndm/netfilter.d
    fetch_file "files/01_block_quic.sh" "/opt/etc/ndm/netfilter.d/01_block_quic.sh" || exit 1
    fetch_file "files/z99_adguard.sh" "/opt/etc/ndm/netfilter.d/z99_adguard.sh" || exit 1
    chmod 755 /opt/etc/ndm/netfilter.d/01_block_quic.sh /opt/etc/ndm/netfilter.d/z99_adguard.sh
    /opt/etc/ndm/netfilter.d/01_block_quic.sh
    /opt/etc/ndm/netfilter.d/z99_adguard.sh
    c_green "[OK] Хуки установлены и активированы (IPv6 br0: $(cat /proc/sys/net/ipv6/conf/br0/disable_ipv6 2>/dev/null))"
fi

# ==================== ЭТАП 5. ADGUARDVPN CLI ====================
step_hdr "ЭТАП 5. Проверка, установка и авторизация AdGuardVPN CLI"

if ask_yn "Настроить AdGuardVPN CLI (режим SOCKS5 через agtun)?" "Y"; then
    if [ ! -x /opt/bin/adguardvpn-cli ] && [ ! -x /opt/adguardvpn_cli/adguardvpn-cli ]; then
        c_yellow "AdGuardVPN CLI не найден. Скачиваем официальный установщик..."
        curl -fsSL https://raw.githubusercontent.com/AdguardTeam/AdGuardVPNCLI/master/scripts/release/install.sh -o /tmp/ag_install.sh || exit 1
        printf "\nНа вопрос о ссылке в /usr/local/bin отвечайте 'n'!\n"
        sh /tmp/ag_install.sh -v </dev/tty
        rm -f /tmp/ag_install.sh
    fi
    ln -sf /opt/adguardvpn_cli/adguardvpn-cli /opt/bin/adguardvpn-cli

    if ip link show agtun >/dev/null 2>&1; then
        ip route add default dev agtun metric 9999 2>/dev/null || true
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
    c_green "[OK] Базовые параметры AdGuardVPN применены"

    if adguardvpn-cli license >/dev/null 2>&1; then
        c_green "[OK] Аккаунт AdGuardVPN уже авторизован"
    else
        c_yellow "Требуется вход в AdGuardVPN. Скопируйте ссылку из терминала и откройте её на телефоне с включённым VPN."
        adguardvpn-cli login </dev/tty
    fi

    AG_LOC="$(ask_val "Город по умолчанию для AdGuardVPN (London, Amsterdam, Prague, Madrid, New York, Stockholm)" "London")"
    echo "$AG_LOC" > /opt/etc/ag_location
    chmod 644 /opt/etc/ag_location
    c_green "[OK] Локация сохранена: $AG_LOC"
fi

# ==================== ЭТАП 6. СТОРОЖА, WARP-DISCOVER И CRON ====================
step_hdr "ЭТАП 6. Установка автозапуска, сторожей, warp-discover и Cron"

if ask_yn "Установить S98adguardvpn, ag-watchdog, warp-watchdog и warp-discover?" "Y"; then
    fetch_file "files/ag-watchdog.sh" "/opt/bin/ag-watchdog.sh" || exit 1
    fetch_file "files/warp-watchdog.sh" "/opt/bin/warp-watchdog.sh" || exit 1
    fetch_file "files/warp-discover.py" "/opt/bin/warp-discover.py" || exit 1
    fetch_file "files/S98adguardvpn" "/opt/etc/init.d/S98adguardvpn" || exit 1

    # Подставляем пароль API пользователя в оба скрипта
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
    c_green "[OK] Все скрипты и автозапуск установлены"

    if ask_yn "Включить планировщик cron (проверки каждые 1/3 мин + автообновление WARP по понедельникам)?" "Y"; then
        /opt/etc/init.d/S05crond start 2>/dev/null || true
        if ! pidof crond >/dev/null 2>&1; then
            c_yellow "[WARN] crond не запущен — проверьте наличие /opt/etc/init.d/S05crond"
        fi
        (crontab -l 2>/dev/null | grep -v 'ag-watchdog.sh' | grep -v 'warp-watchdog.sh' | grep -v 'warp-discover'; \
         echo "* * * * * /opt/bin/ag-watchdog.sh >/dev/null 2>&1"; \
         echo "*/3 * * * * /opt/bin/warp-watchdog.sh >/dev/null 2>&1"; \
         echo "0 4 * * 1 /opt/bin/warp-discover.py >> /tmp/warp-discover.log 2>&1") | crontab -
        c_green "[OK] Задания cron добавлены"
    fi

    if [ "$WARP_OK" -eq 0 ]; then
        if ask_yn "WARP ранее не отвечал. Запустить warp-discover прямо сейчас для поиска живых узлов?" "Y"; then
            /opt/bin/warp-discover.py
        fi
    fi

    c_cyan "Запускаем AdGuardVPN через сторожа..."
    /opt/bin/ag-watchdog.sh --force
fi

# ==================== ЭТАП 7. ФИНАЛЬНАЯ ПРОВЕРКА ПРОЛИВОМ ТРАФИКА ====================
step_hdr "ЭТАП 7. Финальный тест всех служб и пролива трафика"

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

printf "  WARP 2MB     -> %s\n" "$W_RES"
printf "  YouTube      -> %s\n" "$YT_RES"
printf "  AdGuard 2MB  -> %s\n" "$AG_RES"
printf "  DIRECT ya.ru -> %s\n" "$RU_RES"

printf "\n"
c_green "Установка на KN-1912 VIVA завершена!"
printf "Полезные команды:\n"
printf "  warp-discover                                  # поиск свежих узлов WARP\n"
printf "  cat /tmp/ag-watchdog.log                       # журнал сторожа AdGuard\n"
printf "  cat /tmp/warp-watchdog.log                     # журнал сторожа WARP\n"
printf "  /opt/etc/init.d/S98adguardvpn restart          # перезапуск AdGuardVPN\n"
