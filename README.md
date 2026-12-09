# KN-1912-Warp-AG

Интерактивный установщик отказоустойчивого VPN-шлюза для **Keenetic Viva (KN-1912, MIPS)** на базе чистой среды **Entware** без использования собственного VPS.

## Архитектура
* **XKeen + Mihomo (режим Hybrid):** маршрутизация трафика на ядре роутера.
* **AWG WARP (`AmneziaWG`):** скоростной выход в Стокгольм (`colo=ARN`, `loc=RU` — YouTube без рекламы и на максимальной скорости по TCP).
* **AdGuardVPN CLI (`SOCKS5` через `agtun`):** чистый европейский IP (`London` и др.) для Gemini, Google AI Studio, ChatGPT, Claude.
* **Защита от ТСПУ:** аппаратный сброс `QUIC (UDP/443)`, полное подавление утечек `IPv6`, шифрованный DoH-резолвер `#PROXY`, лёгкие бинарные базы `.mrs`.
* **Автономность:**
  * `ag-watchdog.sh` — контроль сокета `:10808`, маршрута `agtun` и реального трафика.
  * `warp-watchdog.sh` + `warp-discover` — автопоиск свежих узлов Cloudflare (14 `/24` подсетей × 54 порта) при блокировке старых эндпоинтов.

## Требования перед установкой
1. USB-флешка с разделом `ext4` и разделом подкачки `swap` (либо мастер сам создаст swap-файл).
2. В веб-панели Keenetic установлены компоненты **OPKG** и **Модули ядра подсистемы Netfilter**.
3. На WAN-подключении в веб-панели Keenetic отключён **IPv6**.
4. Под рукой: ваши данные **WARP (`PrivateKey`, `I1`, `Endpoint`)** и учётная запись **AdGuard VPN**.

## Запуск установки на чистом роутере (SSH)

```sh
curl -fsSL https://raw.githubusercontent.com/himila-jim/KN-1912-Warp-AG/main/install.sh -o /tmp/install.sh && sh /tmp/install.sh
