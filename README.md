# Keen-Warp-AG

Автономный интерактивный установщик отказоустойчивого VPN-шлюза для роутеров **Keenetic и Netcraze** (архитектуры **MIPS** и **ARM64**) на базе среды **Entware** без необходимости арендовать собственный VPS.

Установщик **автоматически** проверяет установленные компоненты, доустанавливает недостающее, регистрирует аккаунт **Cloudflare WARP** через `warpscout`, находит рабочие европейские узлы (`colo=ARN` Стокгольм с региональным профилем `loc=RU` для YouTube без рекламы на полной скорости по TCP), генерирует конфиг `Mihomo`, изолирует утечки `IPv6`, аппаратно блокирует `QUIC` и подключает `AdGuardVPN` (режим SOCKS5 через изолированный `agtun`) для сервисов искусственного интеллекта.

> Любой этап установки можно безопасно пропустить клавишей `s` (с автоматической проверкой наличия компонентов в системе).

---

## 1. Совместимость с роутерами

Шлюз поддерживает **любые модели Keenetic и Netcraze с USB-портом** и оперативной памятью от 128 МБ (рекомендуется 256–512 МБ+):

* **MIPS / Mipsel (256–512 МБ ОЗУ, 100% автоопределение):**
  * Keenetic Viva (KN-1910, KN-1912)
  * Keenetic Giga (KN-1010, KN-1011)
  * Keenetic Ultra (KN-1810)
  * Keenetic Hero 4G / 4G+ (KN-2310, KN-2311), Skipper 4G (KN-2910), Giant (KN-2610)
* **ARM64 / AArch64 и ARM32 (Флагманы Wi-Fi 6 / Wi-Fi 7):**
  * Netcraze Ultra (NC-1812), Netcraze Giga (NC-1012)
  * Keenetic Titan / Ultra (KN-1811, KN-1812)
  * Keenetic Giga (KN-1012), Hopper (KN-3810, KN-3811), Peak (KN-2710)
* **Младшие модели MIPS с USB (128 МБ ОЗУ — требуется Swap):**
  * Keenetic Extra (KN-1710, KN-1711, KN-1713), Omni (KN-1410), Carrier 4G (KN-2610)
* **Не поддерживаются:**
  * Модели *без USB-порта* (Lite, Start, Air, Speedster KN-3010..3013 / NC-3013, Buddy), так как на них невозможно штатно установить накопитель Entware.

---

## 2. Системные требования (ДО запуска скрипта)

1. **USB-накопитель:**
   * Отформатирован в файловую систему **`ext4`**.
   * Настоятельно рекомендуется раздел **`swap`** на 512–1024 МБ (если раздела нет — мастер сам предложит создать swap-файл `/opt/.swap` на 512 МБ).
2. **Компоненты в KeeneticOS:**
   В веб-панели роутера (`http://<IP_РОУТЕРА>` или `http://my.keenetic.net`) в разделе **Управление → Параметры системы → Изменить набор компонентов** установите:
   * **Поддержка открытых пакетов (OPKG)**
   * **Модули ядра подсистемы Netfilter** *(необходимо для перехвата трафика и работы `/dev/net/tun`)*
3. **Настройки сети:**
   * В разделе **Сетевые правила → Интернет** на основном подключении **снимите галочку IPv6** (исключает зависания плеера YouTube).
   * На **KeeneticOS 5.2+**: создайте RCI-токен доступа (согласно документации `XKeen`).
4. **SSH-клиент:**
   * Рекомендуется вводить команды через **Termius** (ПК / iOS / Android), **MobaXterm** или **PuTTY**.
   * Подключитесь к роутеру:

```sh
ssh root@192.168.1.1 -p 22
```

*(Замените IP на адрес вашего роутера — `192.168.1.1`, `192.168.2.1`, `192.168.8.1` и т.д.)*

---

## 3. Используемые компоненты (ссылки и ручная установка)

Скрипт `install.sh` проверяет и ставит всё сам, но компоненты можно установить и вручную:

* **XKeen** ([GitHub: jameszeroX/XKeen](https://github.com/jameszeroX/XKeen)) — прокси-обвязка (`Hybrid`), ядро **Mihomo**:

```sh
sh -c "$(curl -sSL https://raw.githubusercontent.com/jameszeroX/XKeen/main/install.sh)"
```

* **XKeen-UI** ([GitHub: zxc-rv/XKeen-UI](https://github.com/zxc-rv/XKeen-UI)) — панель управления на Go (порт `1000`) + дашборд MetaCubeX:

```sh
curl -fsSL https://raw.githubusercontent.com/zxc-rv/XKeen-UI/main/setup.sh | sh
```

* **WARPSCOUT** ([GitHub: vernette/warpscout](https://github.com/vernette/warpscout)) — генератор аккаунтов **Cloudflare WARP** и сканер `AWG`:

```sh
INSTALL_DIR=/opt/bin sh -c "$(curl -fsSL https://raw.githubusercontent.com/vernette/warpscout/master/install.sh)"
```

* **AdGuard VPN CLI** ([GitHub: AdguardTeam/AdGuardVPNCLI](https://github.com/AdguardTeam/AdGuardVPNCLI)) — клиент `TrustTunnel` в режиме `SOCKS5`:

```sh
curl -fsSL https://raw.githubusercontent.com/AdguardTeam/AdGuardVPNCLI/master/scripts/release/install.sh -o /tmp/ag.sh && sh /tmp/ag.sh -v
```

---

## 4. Быстрая установка «под ключ»

Выполните в консоли роутера (**Termius**):

1. Обновите репозиторий Entware:

```sh
opkg update && opkg install curl tar
```

2. Запустите интерактивный установщик:

```sh
curl -fsSL https://raw.githubusercontent.com/himila-jim/Keen-Warp-AG/main/install.sh -o /tmp/install.sh && sh /tmp/install.sh
```

### Возможности мастера установки:
* **Интеллектуальная проверка:** определяет архитектуру (`MIPS` / `ARM64`), подсеть шлюза, проверяет установленные пакеты и предлагает пропустить уже настроенные шаги клавишей `s`.
* **Встроенный подбор WARP:** сам регистрирует X25519-ключи, ищет европейские эндпоинты через `warpscout` и генерирует `config.yaml`.
* **Удобный вход в AdGuard:** к моменту шага авторизации туннель WARP уже активен — ссылку входа можно открыть прямо в браузере по Wi-Fi роутера.

---

### Веб-панель XKeen-UI и селекторы

* **Панель XKeen-UI:** `http://<IP_РОУТЕРА>:1000` *(точный адрес скрипт выведет в конце)*
* **API Mihomo:** `http://<IP_РОУТЕРА>:9090` (пароль `secret`, по умолчанию `keenetic`).

#### Структура селекторов:
* **`PROXY`** — весь зарубежный трафик (`WARP-Auto` / `AdGuard-VPN` / `DIRECT`).
* **`YOUTUBE`** — видео без рекламы по чистому TCP (`WARP-Auto` / `AdGuard-VPN`).
* **`CLEAN-IP`** — чистый европейский IP для нейросетей (Gemini, Google AI Studio, ChatGPT, Claude, Perplexity → `AdGuard-VPN` / `WARP-Auto`).
* **`WARP-Auto`** — автопереключение между нодами `WARP-1` и `WARP-2`.

---

## 5. Полезные команды (эксплуатация и диагностика)

Каждая команда оформлена отдельным блоком для удобного копирования в **Termius**:

### Поиск и обновление узлов Cloudflare WARP
* Автопоиск и замена двух лучших узлов (14 подсетей `/24` × 54 порта **Cloudflare WARP**):

```sh
warp-discover
```

* Глубокое сканирование (12 пакетов = до 192 эндпоинтов):

```sh
warp-discover --batches 12
```

* Принудительная перезапись узлов:

```sh
warp-discover --force
```

### Смена локации AdGuardVPN
*(Проверенный ТОП для AI: `London`, `Amsterdam`, `Prague`, `Madrid`, `New York`, резерв `Stockholm`)*

* Переключить выход на Амстердам:

```sh
echo "Amsterdam" > /opt/etc/ag_location && /opt/etc/init.d/S98adguardvpn restart
```

### Управление службами
* Проверить статус перехвата `XKeen`:

```sh
xkeen -status
```

* Перезапустить `XKeen` и `Mihomo`:

```sh
xkeen -restart
```

* Проверить статус `AdGuardVPN`:

```sh
/opt/etc/init.d/S98adguardvpn status
```

* Переподнять `AdGuardVPN`:

```sh
/opt/etc/init.d/S98adguardvpn restart
```

* Проверить синтаксис `config.yaml`:

```sh
/opt/sbin/mihomo -t -d /opt/etc/mihomo
```

### Просмотр логов и расписания
* Журнал сторожа `AdGuardVPN`:

```sh
cat /tmp/ag-watchdog.log
```

* Журнал сторожа `Cloudflare WARP`:

```sh
cat /tmp/warp-watchdog.log
```

* Проверить расписание `cron`:

```sh
crontab -l
```

### Проверка реального пролива трафика
* Дата-центр и регион **Cloudflare WARP** (`colo=ARN` — Стокгольм, `loc=RU` — без рекламы):

```sh
curl -sS --max-time 8 -x http://127.0.0.1:7890 "https://cloudflare.com/cdn-cgi/trace" | grep -E 'ip=|colo=|loc='
```

* Пролив **2 МБ** через **Cloudflare WARP**:

```sh
curl -sS -o /dev/null -w "WARP_2MB=%{http_code}/%{size_download}B/%{time_total}s\n" --max-time 20 -x http://127.0.0.1:7890 "https://speed.cloudflare.com/__down?bytes=2000000"
```

* Пролив главной **YouTube** по TCP:

```sh
curl -sSL -A "Mozilla/5.0" -o /dev/null -w "YouTube=%{http_code}/%{size_download}B/%{time_total}s\n" --max-time 15 -x http://127.0.0.1:7890 "https://www.youtube.com/"
```

* Пролив **2 МБ** через **AdGuardVPN** (`127.0.0.1:10808`):

```sh
curl -sS -o /dev/null -w "AdGuard_2MB=%{http_code}/%{size_download}B/%{time_total}s\n" --max-time 20 --socks5-hostname 127.0.0.1:10808 "https://speed.cloudflare.com/__down?bytes=2000000"
```

---

## 6. Решение частых проблем (Troubleshooting)

* **Не скачивается `install.sh` (`raw.githubusercontent.com` недоступен):**
  Скачайте `install.sh` на ПК через браузер и закиньте на роутер в `/tmp/install.sh` по SFTP (встроен в **Termius**).
* **YouTube перестал открываться, хотя `Cloudflare WARP` подключён:**
  Проверьте `colo=`. Если там `colo=DME` (Москва), провайдер завернул маршрут через ТСПУ — выполните `warp-discover --force` для переключения на Стокгольм (`ARN`).
* **Завис `AdGuardVPN` (порт `:10808` не отвечает):**
  Подождите 1 минуту — `ag-watchdog.sh` по `cron` сам восстановит маршрут `agtun` и переподнимет клиент, либо перезапустите вручную: `/opt/bin/ag-watchdog.sh --force`.

---

## 7. Безопасность и отказ от ответственности (Security & Disclaimer)

* **Безопасность:** Репозиторий **не содержит** приватных ключей, токенов или персональных конфигураций. Ключи генерируются локально на вашем роутере, а авторизация в AdGuardVPN выполняется напрямую через официальный CLI.
* **Disclaimer:** Скрипты предоставляются «как есть» (`AS IS`) в ознакомительных целях. Автор не несёт ответственности за действия провайдеров, третьих лиц или потерю данных на накопителях.

---

## Благодарности (Credits)
* [MetaCubeX / Mihomo](https://github.com/MetaCubeX/mihomo) и [MetaCubeX / meta-rules-dat](https://github.com/MetaCubeX/meta-rules-dat)
* [jameszeroX / XKeen](https://github.com/jameszeroX/XKeen) и [zxc-rv / XKeen-UI](https://github.com/zxc-rv/XKeen-UI)
* [vernette / warpscout](https://github.com/vernette/warpscout)
* [AdguardTeam / AdGuardVPNCLI](https://github.com/AdguardTeam/AdGuardVPNCLI)

## Лицензия (License)
Распространяется под лицензией **MIT**.
