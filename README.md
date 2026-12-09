# KN-1912-Warp-AG

Полностью автономный, интерактивный установщик отказоустойчивого VPN-шлюза для роутера **Keenetic Viva (KN-1912, архитектура MIPS)** на базе чистой среды **Entware** без аренды VPS.

Установщик **сам** проверяет наличие установленных компонентов и доустанавливает недостающее, автоматически регистрирует новый аккаунт **Cloudflare WARP** через `warpscout`, находит европейские узлы (`colo=ARN` Стокгольм с выходом `loc=RU` для YouTube без рекламы), собирает рабочий `config.yaml`, настраивает отсек `QUIC` и `IPv6`, поднимает `AdGuardVPN` и ставит сторожей в `cron`.

> От пользователя в процессе требуется только **войти в аккаунт AdGuard VPN** и **выбрать город** (например, `London`). Если какие-то компоненты (`XKeen`, `XKeen-UI`, `config.yaml` и т.д.) уже стоят на флешке — любой этап можно пропустить с автоматической проверкой.

---

## 1. Системные требования и подготовка роутера (ДО запуска скрипта)

1. **Модель роутера:** Keenetic Viva (**KN-1912**, `mips` / `mipsel`, 256 МБ ОЗУ).
2. **USB-флешка (обязательно!):**
   * Основной раздел отформатирован в файловую систему **`ext4`** (на Windows удобно через *MiniTool Partition Wizard* или *Paragon Partition Manager*).
   * Желательно сразу создать второй раздел **`swap`** на **512–1024 МБ** (если его нет — установщик `install.sh` сам предложит создать swap-файл `/opt/.swap` на 512 МБ).
3. **Компоненты прошивки KeeneticOS:**
   Откройте веб-интерфейс вашего роутера (`http://<IP_РОУТЕРА>` — в зависимости от настроек сети это может быть `192.168.1.1`, `192.168.2.1`, `192.168.8.1` или `http://my.keenetic.net`) → **Управление → Параметры системы → Изменить набор компонентов**, отметьте и установите:
   * **Поддержка открытых пакетов (OPKG)**
   * **Модули ядра подсистемы Netfilter** *(критически важно для работы режима `Hybrid`/`TPROXY` в `XKeen` и виртуального интерфейса `/dev/net/tun`)*
4. **Настройки сети в KeeneticOS:**
   * В разделе **Сетевые правила → Интернет** на основном WAN-подключении **снимите галочку IPv6** (исключает утечку трафика YouTube мимо IPv4-туннеля).
   * На **KeeneticOS 5.2+**: если используете `XKeen 2.x`, предварительно создайте RCI-токен доступа в системе (согласно вики `XKeen`).
5. **Развёрнутый чистый Entware и SSH-клиент:**
   * В веб-панели Keenetic в разделе **Управление → OPKG** выберите вашу `ext4`-флешку.
   * **Рекомендация по терминалу:** все команды вводите через нормальный SSH-клиент — например, **Termius** (ПК / iOS / Android), **MobaXterm** или **PuTTY**, а не через встроенную консоль Windows CMD. Это исключит обрывы строк, проблемы с UTF-8 и сбои при интерактивных вопросах.
   * Подключитесь по SSH к роутеру (подставьте реальный IP вашего роутера, на некоторых сборках Entware порт `222`):

```sh
ssh root@192.168.1.1 -p 22
```

---

## 2. Используемые компоненты (ссылки и ручная установка)

Сам **`install.sh` проверяет наличие каждого компонента и предлагает доустановить то, чего не хватает**, но все официальные ссылки и команды для ручной установки собраны здесь:

* **XKeen** ([GitHub: jameszeroX/XKeen](https://github.com/jameszeroX/XKeen)) — прокси-обвязка и перехват трафика (`Hybrid`), ядро **Mihomo** (в мастере выбрать `mihomo` и режим `Hybrid`):

```sh
sh -c "$(curl -sSL https://raw.githubusercontent.com/jameszeroX/XKeen/main/install.sh)"
```

* **XKeen-UI** ([GitHub: zxc-rv/XKeen-UI](https://github.com/zxc-rv/XKeen-UI)) — лёгкая веб-панель управления на Go (порт `1000`) + дашборд MetaCubeX:

```sh
curl -fsSL https://raw.githubusercontent.com/zxc-rv/XKeen-UI/main/setup.sh | sh
```

* **WARPSCOUT** ([GitHub: vernette/warpscout](https://github.com/vernette/warpscout)) — авторегистрация ключей **Cloudflare WARP** и сканер эндпоинтов `AWG`:

```sh
INSTALL_DIR=/opt/bin sh -c "$(curl -fsSL https://raw.githubusercontent.com/vernette/warpscout/master/install.sh)"
```

* **AdGuard VPN CLI** ([GitHub: AdguardTeam/AdGuardVPNCLI](https://github.com/AdguardTeam/AdGuardVPNCLI)) — клиент `TrustTunnel` в режиме `SOCKS5` (`127.0.0.1:10808`) для ИИ-сервисов:

```sh
curl -fsSL https://raw.githubusercontent.com/AdguardTeam/AdGuardVPNCLI/master/scripts/release/install.sh -o /tmp/ag.sh && sh /tmp/ag.sh -v
```

---

## 3. Быстрая установка «под ключ»

Подключитесь к роутеру через **Termius** (или другой SSH-клиент) и выполните по очереди:

1. Установите базовые `curl` и `tar` (если система только что с нуля):

```sh
opkg update && opkg install curl tar
```

2. Скачайте и запустите интерактивный мастер установки:

```sh
curl -fsSL https://raw.githubusercontent.com/himila-jim/KN-1912-Warp-AG/main/install.sh -o /tmp/install.sh && sh /tmp/install.sh
```

### Что сделает мастер установки:
1. Проверит `mips`, `/dev/net/tun`, интернет, место на флешке, автоопределит вашу подсеть и при отсутствии `swap` предложит создать swap-файл на 512 МБ.
2. Доустановит недостающие пакеты Entware (`python3`, `ca-certificates`, `iptables`, `ipset`, `bind-dig`, `tcpdump` и др.).
3. Проверит/установит **`XKeen`**, **`Mihomo`** и **`XKeen-UI`** (если уже стоят — можно пропустить этап).
4. Установит **`warpscout`**, сам сгенерирует ваш уникальный аккаунт **Cloudflare WARP** (`/opt/etc/warpscout-account.json`), найдёт европейские узлы (`-exclude-node DME,SVX,LED`) и соберёт `/opt/etc/mihomo/config.yaml`.
5. Поставит хуки фаервола (`01_block_quic.sh` — сброс QUIC `UDP/443` + блок IPv6; `z99_adguard.sh` — защита группы `nobody`).
6. Поставит **`warp-discover`** и подберёт второй резервный узел **Cloudflare WARP** из другой подсети.
7. Поставит **`AdGuardVPN CLI`**, попросит вас войти (`adguardvpn-cli login` — ссылку открываете прямо в браузере по Wi-Fi этого роутера, так как WARP уже активен!) и выбрать город выхода (например, `London`).
8. Настроит автозапуск `S98adguardvpn`, сторожей и `cron`, после чего прогонит финальный тест пролива `2 МБ` через оба канала.

---

### Веб-интерфейс XKeen-UI и селекторы прокси

После завершения установки управление роутером доступно в браузере по локальному адресу вашего роутера:

* **Панель XKeen-UI:** `http://<IP_РОУТЕРА>:1000`
  *(Примеры для разных сетей: `http://192.168.1.1:1000`, `http://192.168.2.1:1000`, `http://192.168.8.1:1000` или `http://my.keenetic.net:1000` — точный адрес с вашим текущим IP скрипт выведет в самом конце установки.)*
* **RESTful API Mihomo (для дашборда MetaCubeX / Yacd):** `http://<IP_РОУТЕРА>:9090` (пароль `secret`, который вы задали при установке; по умолчанию `keenetic`).

#### Логика селекторов в панели «Прокси»:
* **`PROXY`** — весь остальной зарубежный трафик (`WARP-Auto` / `AdGuard-VPN` / `DIRECT`).
* **`YOUTUBE`** — выделенный контур YouTube без рекламы по чистому TCP (`WARP-Auto` / `AdGuard-VPN`).
* **`CLEAN-IP`** — сервисы, требующие чистый не-Cloudflare IP (Gemini, Google AI Studio, ChatGPT, Claude, Perplexity → `AdGuard-VPN` / `WARP-Auto`).
* **`WARP-Auto`** — технический пул автопереключения между `WARP-1` и `WARP-2` (находится внизу списка).

---

## 4. Полезные команды (эксплуатация и диагностика)

Все команды выполняются в SSH-клиенте (**Termius** / PuTTY). Каждая команда — в отдельном блоке для удобного копирования.

### Поиск и обновление узлов Cloudflare WARP
* Обычный поиск и автозамена лучших узлов (14 подсетей `/24` × 54 порта **Cloudflare WARP**):

```sh
warp-discover
```

* Глубокий скан (12 пакетов = до 192 эндпоинтов):

```sh
warp-discover --batches 12
```

* Принудительная перезапись обоих узлов WARP, даже если текущие отвечают:

```sh
warp-discover --force
```

### Смена локации AdGuardVPN
*(Рекомендуемый ТОП-5 для AI: `London`, `Amsterdam`, `Prague`, `Madrid`, `New York`, резерв `Stockholm`)*

* Например, переключить выход на Амстердам:

```sh
echo "Amsterdam" > /opt/etc/ag_location && /opt/etc/init.d/S98adguardvpn restart
```

### Управление службами
* Проверить статус `XKeen` / `Mihomo` и режим перехвата:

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

* Принудительно переподнять `AdGuardVPN` (через сторожа):

```sh
/opt/etc/init.d/S98adguardvpn restart
```

* Проверить синтаксис файла `config.yaml`:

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

* Посмотреть активные задания `cron`:

```sh
crontab -l
```

### Проверка реального пролива трафика (не просто статуса `Connected`)
* Узнать текущий дата-центр и регион **Cloudflare WARP** (`colo=ARN` — Стокгольм, `loc=RU` — без рекламы на YouTube):

```sh
curl -sS --max-time 8 -x http://127.0.0.1:7890 "https://cloudflare.com/cdn-cgi/trace" | grep -E 'ip=|colo=|loc='
```

* Пролив **2 МБ** через **Cloudflare WARP**:

```sh
curl -sS -o /dev/null -w "WARP_2MB=%{http_code}/%{size_download}B/%{time_total}s\n" --max-time 20 -x http://127.0.0.1:7890 "https://speed.cloudflare.com/__down?bytes=2000000"
```

* Пролив главной **YouTube** по чистому TCP:

```sh
curl -sSL -A "Mozilla/5.0" -o /dev/null -w "YouTube=%{http_code}/%{size_download}B/%{time_total}s\n" --max-time 15 -x http://127.0.0.1:7890 "https://www.youtube.com/"
```

* Пролив **2 МБ** через **AdGuardVPN** (`127.0.0.1:10808`):

```sh
curl -sS -o /dev/null -w "AdGuard_2MB=%{http_code}/%{size_download}B/%{time_total}s\n" --max-time 20 --socks5-hostname 127.0.0.1:10808 "https://speed.cloudflare.com/__down?bytes=2000000"
```

---

## 5. Решение частых проблем (Troubleshooting)

* **Не скачивается `install.sh` (`raw.githubusercontent.com` не отвечает):**
  Ваш провайдер блокирует/замедляет `raw.githubusercontent.com`. Скачайте файл `install.sh` на ПК через браузер и закиньте на роутер в `/tmp/install.sh` по SFTP (встроен в **Termius**).
* **YouTube перестал открываться, хотя `Cloudflare WARP` работает:**
  Проверьте `colo=` командой из раздела 4. Если там `colo=DME` (Москва), провайдер завернул маршрут через ТСПУ — выполните `warp-discover --force` для переключения на `ARN`/`HEL`.
* **Зависает `AdGuardVPN` (порт `:10808` не отвечает):**
  Подождите до 1 минуты — `ag-watchdog.sh` по `cron` сам восстановит маршрут `agtun` и переподнимет клиент, либо выполните `/opt/bin/ag-watchdog.sh --force`.

---

## 6. Безопасность и отказ от ответственности (Security & Disclaimer)

* **Безопасность:** Репозиторий **не содержит** приватных ключей, токенов, паролей или персональных конфигов. Ключи **Cloudflare WARP** генерируются локально на вашем роутере утилитой `warpscout`, а вход в AdGuardVPN выполняется напрямую через официальный CLI.
* **Отказ от ответственности:** Все скрипты и конфигурации предоставляются «как есть» (`AS IS`) в ознакомительных и образовательных целях для настройки собственной домашней сети. Автор не несёт ответственности за сбои оборудования, потерю данных на USB-накопителе или действия третьих лиц.

---

## Благодарности и источники (Credits)

Проект объединяет наработки открытых инструментов сообщества:
* [MetaCubeX / Mihomo](https://github.com/MetaCubeX/mihomo) и [MetaCubeX / meta-rules-dat](https://github.com/MetaCubeX/meta-rules-dat)
* [jameszeroX / XKeen](https://github.com/jameszeroX/XKeen) и [zxc-rv / XKeen-UI](https://github.com/zxc-rv/XKeen-UI)
* [vernette / warpscout](https://github.com/vernette/warpscout)
* [AdguardTeam / AdGuardVPNCLI](https://github.com/AdguardTeam/AdGuardVPNCLI)

## Лицензия (License)

Распространяется под лицензией **MIT** — вы можете свободно использовать, модифицировать и адаптировать код для своих устройств.
