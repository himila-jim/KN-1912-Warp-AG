# KN-1912-Warp-AG

Полностью автономный, интерактивный установщик отказоустойчивого VPN-шлюза для роутера **Keenetic Viva (KN-1912, архитектура MIPS)** на базе чистой среды **Entware** без аренды VPS.

Установщик **сам** проверяет и доустанавливает недостающие пакеты, ставит `XKeen` + `Mihomo` + `XKeen-UI`, автоматически регистрирует новый аккаунт Cloudflare WARP через `warpscout`, находит европейские узлы (`colo=ARN` Стокгольм с выходом `loc=RU` для YouTube без рекламы), собирает рабочий `config.yaml`, настраивает отсек `QUIC` и `IPv6`, поднимает `AdGuardVPN` и ставит сторожей в `cron`.

> От пользователя в процессе требуется только **войти в аккаунт AdGuard VPN** и **выбрать город** (например, `London`).

---

## 1. Системные требования и подготовка роутера (ДО запуска скрипта)

1. **Модель роутера:** Keenetic Viva (**KN-1912**, `mips` / `mipsel`, 256 МБ ОЗУ).
2. **USB-флешка (обязательно!):**
   * Основной раздел отформатирован в файловую систему **`ext4`** (на Windows удобно сделать через *MiniTool Partition Wizard* или *Paragon Partition Manager*).
   * Желательно сразу создать второй раздел **`swap`** на **512–1024 МБ** (если его нет — установщик `install.sh` сам предложит создать swap-файл `/opt/.swap` на 512 МБ).
3. **Компоненты прошивки KeeneticOS:**
   Откройте веб-интерфейс вашего роутера (`http://<IP_РОУТЕРА>` — в зависимости от настроек сети это может быть `192.168.1.1`, `192.168.2.1`, `192.168.8.1` или адрес `http://my.keenetic.net`) → **Управление → Параметры системы → Изменить набор компонентов**, отметьте и установите:
   * **Поддержка открытых пакетов (OPKG)**
   * **Модули ядра подсистемы Netfilter** *(критически важно для работы режима `Hybrid`/`TPROXY` в `XKeen` и виртуального интерфейса `/dev/net/tun`)*
4. **Настройки сети в KeeneticOS:**
   * В разделе **Сетевые правила → Интернет** на основном WAN-подключении **снимите галочку IPv6** (исключает утечку трафика YouTube мимо IPv4-туннеля).
   * На **KeeneticOS 5.2+**: если используете `XKeen 2.x`, предварительно создайте RCI-токен доступа в системе (согласно вики `XKeen`).
5. **Развёрнутый чистый Entware и SSH-клиент:**
   * В веб-панели Keenetic в разделе **Управление → OPKG** выберите вашу `ext4`-флешку.
   * **Рекомендация по терминалу:** все команды вводите через нормальный SSH-клиент — например, **Termius** (ПК / iOS / Android), **MobaXterm** или **PuTTY**, а не через встроенную консоль Windows CMD. Это исключит обрывы строк, проблемы с кодировкой UTF-8 и сбои при интерактивных вопросах.
   * Подключитесь по SSH к роутеру (`ssh root@<IP_РОУТЕРА> -p 22`, для некоторых сборок Entware порт `222`).

---

## 2. Используемые компоненты (ссылки и ручная установка)

Сам **`install.sh` проверяет наличие всех компонентов и сам предлагает их установить**, но все официальные ссылки и команды собраны здесь в одном месте:

| Компонент | Назначение | Ссылка / Ручная установка |
|---|---|---|
| **XKeen** (`jameszeroX/XKeen`) | Прокси-обвязка, перехват трафика (`Hybrid`), ядро **Mihomo** | [GitHub: jameszeroX/XKeen](https://github.com/jameszeroX/XKeen)<br>`sh -c "$(curl -sSL https://raw.githubusercontent.com/jameszeroX/XKeen/main/install.sh)"` |
| **XKeen-UI** (`zxc-rv/XKeen-UI`) | Веб-панель управления на Go (порт `1000`) + дашборд MetaCubeX | [GitHub: zxc-rv/XKeen-UI](https://github.com/zxc-rv/XKeen-UI)<br>`curl -fsSL https://raw.githubusercontent.com/zxc-rv/XKeen-UI/main/setup.sh \| sh` |
| **WARPSCOUT** (`vernette/warpscout`) | Авторегистрация ключей Cloudflare WARP и сканер эндпоинтов `AWG` | [GitHub: vernette/warpscout](https://github.com/vernette/warpscout)<br>`INSTALL_DIR=/opt/bin sh -c "$(curl -fsSL https://raw.githubusercontent.com/vernette/warpscout/master/install.sh)"` |
| **AdGuard VPN CLI** | Клиент `TrustTunnel` в режиме `SOCKS5` (`127.0.0.1:10808`) для AI | [GitHub: AdguardTeam/AdGuardVPNCLI](https://github.com/AdguardTeam/AdGuardVPNCLI)<br>`curl -fsSL https://raw.githubusercontent.com/AdguardTeam/AdGuardVPNCLI/master/scripts/release/install.sh -o /tmp/ag.sh && sh /tmp/ag.sh -v` |

---

## 3. Быстрая установка «под ключ»

Подключитесь к роутеру через **Termius** (или другой SSH-клиент) и выполните:

```sh
opkg update && opkg install curl tar
curl -fsSL https://raw.githubusercontent.com/himila-jim/KN-1912-Warp-AG/main/install.sh -o /tmp/install.sh && sh /tmp/install.sh
```

### Что сделает мастер установки:
1. Проверит `mips`, `/dev/net/tun`, интернет, место на флешке, автоопределит подсеть роутера и при необходимости создаст `swap`-файл на 512 МБ.
2. Доустановит недостающие пакеты Entware (`python3`, `ca-certificates`, `iptables`, `ipset`, `bind-dig`, `tcpdump` и др.).
3. Проверит/установит **`XKeen`**, **`Mihomo`** (в мастере XKeen выберите ядро `mihomo` и режим `Hybrid`) и **`XKeen-UI`**.
4. Установит **`warpscout`**, сам сгенерирует ваш уникальный аккаунт WARP (`/opt/etc/warpscout-account.json`), найдёт европейские узлы (`-exclude-node DME,SVX,LED`) и соберёт `/opt/etc/mihomo/config.yaml`.
5. Поставит хуки фаервола (`01_block_quic.sh` — сброс QUIC `UDP/443` + блок IPv6; `z99_adguard.sh` — защита группы `nobody`).
6. Поставит **`warp-discover`** и доукомплектует второй резервный узел WARP из другой подсети.
7. Поставит **`AdGuardVPN CLI`**, попросит вас войти (`adguardvpn-cli login` — ссылку открываете прямо в браузере по Wi-Fi этого роутера, так как WARP уже работает) и выбрать город выхода (например, `London`).
8. Настроит автозапуск `S98adguardvpn`, сторожей и `cron`, после чего прогонит финальный тест пролива `2 МБ` через оба канала.

---

### Веб-интерфейс XKeen-UI и селекторы прокси

После завершения установки управление роутером доступно в браузере по локальному адресу вашего роутера:

* **Панель XKeen-UI:** `http://<IP_РОУТЕРА>:1000`
  *(Примеры для разных сетей: `http://192.168.1.1:1000`, `http://192.168.2.1:1000`, `http://192.168.8.1:1000` или `http://my.keenetic.net:1000` — точный адрес с вашим текущим IP скрипт выведет в конце установки.)*
* **RESTful API Mihomo (для встроенного дашборда MetaCubeX / Yacd):** `http://<IP_РОУТЕРА>:9090` (пароль `secret`, который вы задали при установке; по умолчанию `keenetic`).

#### Логика селекторов в панели «Прокси»:
* **`PROXY`** — весь остальной зарубежный трафик (`WARP-Auto` / `AdGuard-VPN` / `DIRECT`).
* **`YOUTUBE`** — выделенный контур YouTube без рекламы по чистому TCP (`WARP-Auto` / `AdGuard-VPN`).
* **`CLEAN-IP`** — сервисы, требующие чистый не-Cloudflare IP (Gemini, Google AI Studio, ChatGPT, Claude, Perplexity → `AdGuard-VPN` / `WARP-Auto`).
* **`WARP-Auto`** — технический пул автопереключения между `WARP-1` и `WARP-2` (находится внизу списка).

---

## 4. Полезные команды (эксплуатация и диагностика)

Все команды выполняются в SSH-клиенте (**Termius** / PuTTY):

* **Принудительный поиск и замена WARP-нод** (14 подсетей `/24` × 54 порта CF):
  ```sh
  warp-discover
  ```
  *(Глубокое сканирование с увеличенным числом пакетов: `warp-discover --batches 12`)*

* **Смена локации AdGuardVPN** (ТОП-5 для AI: `London`, `Amsterdam`, `Prague`, `Madrid`, `New York`, резерв `Stockholm`):
  ```sh
  echo "Amsterdam" > /opt/etc/ag_location && /opt/etc/init.d/S98adguardvpn restart
  ```

* **Управление службами:**
  ```sh
  xkeen -status                                 # статус Mihomo и режима перехвата
  xkeen -restart                                # перезапуск XKeen и Mihomo
  /opt/etc/init.d/S98adguardvpn status          # статус подключения AdGuardVPN
  /opt/etc/init.d/S98adguardvpn restart         # принудительный переподъём AdGuardVPN
  /opt/sbin/mihomo -t -d /opt/etc/mihomo        # проверка синтаксиса config.yaml
  ```

* **Просмотр логов и cron:**
  ```sh
  cat /tmp/ag-watchdog.log                      # журнал сторожа AdGuardVPN
  cat /tmp/warp-watchdog.log                    # журнал сторожа WARP
  crontab -l                                    # расписание фоновых проверок
  ```

* **Проверка реального пролива трафика (а не просто статуса `Connected`):**
  ```sh
  curl -sS --max-time 8 -x http://127.0.0.1:7890 "https://cloudflare.com/cdn-cgi/trace" | grep -E 'ip=|colo=|loc='
  curl -sS -o /dev/null -w "WARP_2MB=%{http_code}/%{size_download}B/%{time_total}s\n" --max-time 20 -x http://127.0.0.1:7890 "https://speed.cloudflare.com/__down?bytes=2000000"
  curl -sSL -A "Mozilla/5.0" -o /dev/null -w "YouTube=%{http_code}/%{size_download}B/%{time_total}s\n" --max-time 15 -x http://127.0.0.1:7890 "https://www.youtube.com/"
  curl -sS -o /dev/null -w "AdGuard_2MB=%{http_code}/%{size_download}B/%{time_total}s\n" --max-time 20 --socks5-hostname 127.0.0.1:10808 "https://speed.cloudflare.com/__down?bytes=2000000"
  ```

---

## 5. Решение частых проблем (Troubleshooting)

* **Не скачивается `install.sh` (`raw.githubusercontent.com` не отвечает):**
  Ваш провайдер блокирует/душит `raw.githubusercontent.com`. Скачайте файл `install.sh` с ПК (через браузер/расширение) и загрузите его на роутер в `/tmp/install.sh` через SFTP (встроен прямо в **Termius**).
* **YouTube перестал открываться, хотя `WARP` работает:**
  Проверьте `colo=` командой из раздела 4. Если `colo=DME` (Москва), провайдер завернул маршрут через ТСПУ — выполните `warp-discover --force` для переключения на `ARN`/`HEL`.
* **Падает или зависает `AdGuardVPN` (порт `:10808` не отвечает):**
  Подождите до 1 минуты — `ag-watchdog.sh` по `cron` сам восстановит маршрут `agtun` и переподнимет клиент, либо выполните `/opt/bin/ag-watchdog.sh --force`.

---

## 6. Безопасность и отказ от ответственности (Security & Disclaimer)

* **Безопасность:** Репозиторий **не содержит** приватных ключей, токенов, паролей или персональных конфигов. Ключи Cloudflare WARP генерируются локально на вашем роутере утилитой `warpscout`, а вход в AdGuardVPN выполняется напрямую через официальный CLI.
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
