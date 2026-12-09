# KN-1912-Warp-AG

Полностью автономный, интерактивный установщик отказоустойчивого VPN-шлюза для роутера **Keenetic Viva (KN-1912, архитектура MIPS)** на базе чистой среды **Entware** без аренды VPS.

Установщик **сам** доустанавливает недостающие пакеты, ставит `XKeen` + `Mihomo` + `XKeen-UI`, автоматически регистрирует новый аккаунт Cloudflare WARP через `warpscout`, находит европейские узлы (`colo=ARN` Стокгольм с выходом `loc=RU` для YouTube без рекламы), собирает рабочий `config.yaml`, настраивает отсек `QUIC` и `IPv6`, поднимает `AdGuardVPN` и ставит два сторожа в `cron`.

> От пользователя в процессе требуется только **войти в аккаунт AdGuard VPN** и **выбрать город** (например, `London`).

---

## 1. Системные требования и подготовка роутера (ДО запуска скрипта)

1. **Модель роутера:** Keenetic Viva (**KN-1912**, `mips` / `mipsel`, 256 МБ ОЗУ).
2. **USB-флешка (обязательно!):**
   * Раздел под Entware отформатирован в файловую систему **`ext4`** (на Windows удобно через бесплатный *Paragon Partition Manager* или *MiniTool Partition Wizard*).
   * Желательно сразу создать на флешке второй раздел **`swap`** на **512–1024 МБ** (если его нет — установщик `install.sh` сам предложит создать swap-файл `/opt/.swap` на 512 МБ).
3. **Компоненты прошивки KeeneticOS:**
   Откройте веб-интерфейс роутера (`http://192.168.2.1` или `192.168.1.1`) → **Управление → Параметры системы → Изменить набор компонентов**, отметьте и установите:
   * **Поддержка открытых пакетов (OPKG)**
   * **Модули ядра подсистемы Netfilter** *(критически важно для работы режима `Hybrid`/`TPROXY` в `XKeen` и виртуального адаптера `/dev/net/tun`)*
4. **Настройки сети в KeeneticOS:**
   * В разделе **Сетевые правила → Интернет** на основном WAN-подключении **снимите галочку IPv6** (предотвращает утечку трафика YouTube в обход `XKeen`).
   * На **KeeneticOS 5.2+**: если используете `XKeen 2.x`, предварительно создайте RCI-токен доступа в системе (согласно вики `XKeen`).
5. **Развёрнутый чистый Entware:**
   * В веб-панели Keenetic в разделе **Управление → OPKG** выберите вашу `ext4`-флешку.
   * Подключитесь к роутеру по SSH (`ssh root@192.168.2.1 -p 22`, для некоторых сборок порт `222`).

---

## 2. Используемые компоненты (ссылки и ручная установка)

Сам **`install.sh` проверяет наличие всех компонентов и сам предлагает их установить**, но все официальные ссылки собраны здесь в одном месте:

| Компонент | Назначение | Ссылка / Команда установки |
|---|---|---|
| **XKeen** (`jameszeroX/XKeen`) | Прокси-обвязка и перехват трафика (`Hybrid`), ядро **Mihomo** | [GitHub: jameszeroX/XKeen](https://github.com/jameszeroX/XKeen)<br>`sh -c "$(curl -sSL https://raw.githubusercontent.com/jameszeroX/XKeen/main/install.sh)"` |
| **XKeen-UI** (`zxc-rv/XKeen-UI`) | Лёгкая веб-панель на Go (порт `1000`) + дашборд MetaCubeX | [GitHub: zxc-rv/XKeen-UI](https://github.com/zxc-rv/XKeen-UI)<br>`curl -fsSL https://raw.githubusercontent.com/zxc-rv/XKeen-UI/main/setup.sh \| sh` |
| **WARPSCOUT** (`vernette/warpscout`) | Авторегистрация ключей Cloudflare WARP и сканер эндпоинтов `AWG` | [GitHub: vernette/warpscout](https://github.com/vernette/warpscout)<br>`INSTALL_DIR=/opt/bin sh -c "$(curl -fsSL https://raw.githubusercontent.com/vernette/warpscout/master/install.sh)"` |
| **AdGuard VPN CLI** | Клиент `TrustTunnel` в режиме `SOCKS5` (`127.0.0.1:10808`) для ИИ | [GitHub: AdguardTeam/AdGuardVPNCLI](https://github.com/AdguardTeam/AdGuardVPNCLI)<br>`curl -fsSL https://raw.githubusercontent.com/AdguardTeam/AdGuardVPNCLI/master/scripts/release/install.sh -o /tmp/ag.sh && sh /tmp/ag.sh -v` |

---

## 3. Быстрая установка «под ключ»

Подключитесь по SSH к роутеру с чистым Entware и выполните:

```sh
opkg update && opkg install curl tar
curl -fsSL https://raw.githubusercontent.com/himila-jim/KN-1912-Warp-AG/main/install.sh -o /tmp/install.sh && sh /tmp/install.sh
