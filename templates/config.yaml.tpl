mixed-port: 7890
tproxy-port: 1181
redir-port: 1182
allow-lan: true
bind-address: "*"
mode: rule
tcp-concurrent: true
unified-delay: true
log-level: warning
ipv6: false
find-process-mode: off
geodata-mode: true
geodata-loader: memconservative
geo-auto-update: false
external-controller: 0.0.0.0:9090
secret: "__MIHOMO_SECRET__"

profile:
  store-selected: true
  store-fake-ip: true

tun:
  enable: true
  device: agtun
  stack: gvisor
  mtu: 1400
  auto-route: false
  auto-detect-interface: false
  strict-route: false
  inet4-address:
    - 198.18.0.1/30
  dns-hijack:
    - any:53

dns:
  enable: true
  listen: 0.0.0.0:1053
  ipv6: false
  respect-rules: true
  enhanced-mode: fake-ip
  fake-ip-range: 198.19.0.0/16
  fake-ip-filter:
    - "*.lan"
    - "*.local"
    - "localhost.ptlogin2.qq.com"
    - "+.msftconnecttest.com"
    - "+.msftncsi.com"
    - "+.ru"
    - "*.su"
    - "*.рф"
    - "+.habr.com"
    - "+.habrastorage.org"
    - "rule-set:geosite-private"
    - "rule-set:geosite-ru"
  default-nameserver:
    - __DIRECT_DNS__
    - 8.8.8.8
  direct-nameserver:
    - __DIRECT_DNS__
    - 77.88.8.8
  proxy-server-nameserver:
    - __DIRECT_DNS__
    - 8.8.8.8
  nameserver-policy:
    "rule-set:geosite-ru":
      - __DIRECT_DNS__
      - 77.88.8.8
    "+.ru,+.su,+.рф,+.habr.com,+.habrastorage.org":
      - __DIRECT_DNS__
      - 77.88.8.8
    "+.youtube.com,+.googlevideo.com,+.ytimg.com,+.google.com,+.googleapis.com":
      - https://8.8.8.8/dns-query#PROXY
  nameserver:
    - https://8.8.8.8/dns-query#PROXY
    - https://1.1.1.1/dns-query#PROXY

sniffer:
  enable: true
  parse-pure-ip: true
  override-destination: false
  sniff:
    HTTP:
      ports: [80, 8080, 8880]
      override-destination: false
    TLS:
      ports: [443, 8443]
      override-destination: false
    QUIC:
      ports: [443, 8443]
      override-destination: false

proxies:
  - name: "AdGuard-VPN"
    type: socks5
    server: 127.0.0.1
    port: 10808
    udp: true

  - name: "WARP-1"
    type: wireguard
    private-key: "__WARP_PRIVKEY__"
    ip: __WARP_IP__
    mtu: 1280
    persistent-keepalive: 25
    udp: true
    remote-dns-resolve: true
    dns: ["1.1.1.1", "1.0.0.1"]
    peers:
      - server: __WARP1_IP__
        port: __WARP1_PORT__
        public-key: "__WARP_PUBKEY__"
        allowed-ips: ["0.0.0.0/0"]
    amnezia-wg-option: &awg_arn
      jc: __AWG_JC__
      jmin: __AWG_JMIN__
      jmax: __AWG_JMAX__
      s1: __AWG_S1__
      s2: __AWG_S2__
      s3: __AWG_S3__
      s4: __AWG_S4__
      h1: __AWG_H1__
      h2: __AWG_H2__
      h3: __AWG_H3__
      h4: __AWG_H4__
      i1: "__AWG_I1__"

  - name: "WARP-2"
    type: wireguard
    private-key: "__WARP_PRIVKEY__"
    ip: __WARP_IP__
    mtu: 1280
    persistent-keepalive: 25
    udp: true
    remote-dns-resolve: true
    dns: ["1.1.1.1", "1.0.0.1"]
    peers:
      - server: __WARP2_IP__
        port: __WARP2_PORT__
        public-key: "__WARP_PUBKEY__"
        allowed-ips: ["0.0.0.0/0"]
    amnezia-wg-option: *awg_arn

proxy-groups:
  # 1. Основной селектор для остального зарубежного интернета
  - name: "PROXY"
    type: select
    proxies:
      - "WARP-Auto"
      - "AdGuard-VPN"
      - "DIRECT"

  # 2. Селектор для YouTube (без DIRECT, принудительный обход)
  - name: "YOUTUBE"
    type: select
    proxies:
      - "WARP-Auto"
      - "AdGuard-VPN"

  # 3. Чистый европейский IP для нейросетей
  - name: "CLEAN-IP"
    type: select
    proxies:
      - "AdGuard-VPN"
      - "WARP-Auto"

  # 4. Технический отказоустойчивый пул WARP
  - name: "WARP-Auto"
    type: fallback
    proxies:
      - "WARP-1"
      - "WARP-2"
    url: "https://www.gstatic.com/generate_204"
    interval: 60
    tolerance: 150

rule-providers:
  geosite-private:
    type: http
    behavior: domain
    format: mrs
    proxy: "WARP-Auto"
    url: "https://github.com/MetaCubeX/meta-rules-dat/raw/meta/geo/geosite/private.mrs"
    path: ./ruleset/geosite-private.mrs
    interval: 86400

  geoip-private:
    type: http
    behavior: ipcidr
    format: mrs
    proxy: "WARP-Auto"
    url: "https://github.com/MetaCubeX/meta-rules-dat/raw/meta/geo/geoip/private.mrs"
    path: ./ruleset/geoip-private.mrs
    interval: 86400

  geosite-ru:
    type: http
    behavior: domain
    format: mrs
    proxy: "WARP-Auto"
    url: "https://github.com/MetaCubeX/meta-rules-dat/raw/meta/geo/geosite/category-ru.mrs"
    path: ./ruleset/geosite-ru.mrs
    interval: 86400

  geoip-ru:
    type: http
    behavior: ipcidr
    format: mrs
    proxy: "WARP-Auto"
    url: "https://github.com/MetaCubeX/meta-rules-dat/raw/meta/geo/geoip/ru.mrs"
    path: ./ruleset/geoip-ru.mrs
    interval: 86400

  geosite-youtube:
    type: http
    behavior: domain
    format: mrs
    proxy: "WARP-Auto"
    url: "https://github.com/MetaCubeX/meta-rules-dat/raw/meta/geo/geosite/youtube.mrs"
    path: ./ruleset/geosite-youtube.mrs
    interval: 86400

  geosite-google-gemini:
    type: http
    behavior: domain
    format: mrs
    proxy: "WARP-Auto"
    url: "https://github.com/MetaCubeX/meta-rules-dat/raw/meta/geo/geosite/google-gemini.mrs"
    path: ./ruleset/geosite-google-gemini.mrs
    interval: 86400

rules:
  # 1. Мост для AdGuardVPN CLI
  - "IN-TYPE,TUN,WARP-Auto"

  # 2. Локальные сети и эндпоинты WARP — строго DIRECT
  __WARP_DIRECT_RULES__
  - "RULE-SET,geosite-private,DIRECT"
  - "RULE-SET,geoip-private,DIRECT,no-resolve"
  - "IP-CIDR,127.0.0.0/8,DIRECT,no-resolve"
  - "IP-CIDR,10.0.0.0/8,DIRECT,no-resolve"
  - "IP-CIDR,172.16.0.0/12,DIRECT,no-resolve"
  - "IP-CIDR,192.168.0.0/16,DIRECT,no-resolve"

  # 3. Аппаратный сброс QUIC и WebRTC STUN портов
  - "AND,((NETWORK,UDP),(DST-PORT,443)),REJECT"
  - "AND,((NETWORK,UDP),(DST-PORT,19302)),REJECT"
  - "AND,((NETWORK,UDP),(DST-PORT,3478)),REJECT"
  - "AND,((NETWORK,UDP),(DOMAIN-SUFFIX,googlevideo.com)),REJECT"
  - "AND,((NETWORK,UDP),(DOMAIN-SUFFIX,youtube.com)),REJECT"
  - "AND,((NETWORK,UDP),(DOMAIN-SUFFIX,youtu.be)),REJECT"
  - "AND,((NETWORK,UDP),(DOMAIN-SUFFIX,ytimg.com)),REJECT"
  - "AND,((NETWORK,UDP),(DOMAIN-SUFFIX,ggpht.com)),REJECT"
  - "AND,((NETWORK,UDP),(DOMAIN-SUFFIX,youtubei.googleapis.com)),REJECT"
  - "AND,((NETWORK,UDP),(RULE-SET,geosite-youtube)),REJECT"

  # 4. YouTube контур -> строго в группу YOUTUBE по TCP
  - "RULE-SET,geosite-youtube,YOUTUBE"
  - "DOMAIN-SUFFIX,googlevideo.com,YOUTUBE"
  - "DOMAIN-SUFFIX,youtube.com,YOUTUBE"
  - "DOMAIN-SUFFIX,youtu.be,YOUTUBE"
  - "DOMAIN-SUFFIX,ytimg.com,YOUTUBE"
  - "DOMAIN-SUFFIX,ggpht.com,YOUTUBE"
  - "DOMAIN-SUFFIX,youtube-nocookie.com,YOUTUBE"
  - "DOMAIN-SUFFIX,youtubei.googleapis.com,YOUTUBE"
  - "DOMAIN-KEYWORD,youtube,YOUTUBE"

  # 5. ИИ и сервисы чистого IP -> в группу CLEAN-IP (AdGuardVPN)
  - "RULE-SET,geosite-google-gemini,CLEAN-IP"
  - "DOMAIN-SUFFIX,gemini.google.com,CLEAN-IP"
  - "DOMAIN-SUFFIX,gemini.google,CLEAN-IP"
  - "DOMAIN-SUFFIX,generativeai.google,CLEAN-IP"
  - "DOMAIN-SUFFIX,generativelanguage.googleapis.com,CLEAN-IP"
  - "DOMAIN-SUFFIX,aistudio.google.com,CLEAN-IP"
  - "DOMAIN-SUFFIX,alkalimakersuite-pa.clients6.google.com,CLEAN-IP"
  - "DOMAIN-SUFFIX,alkalimining-pa.clients6.google.com,CLEAN-IP"
  - "DOMAIN-SUFFIX,geminiweb-pa.clients6.google.com,CLEAN-IP"
  - "DOMAIN-SUFFIX,robinfrontend-pa.googleapis.com,CLEAN-IP"
  - "DOMAIN-SUFFIX,geller-pa.googleapis.com,CLEAN-IP"
  - "DOMAIN-SUFFIX,aisandbox-pa.googleapis.com,CLEAN-IP"
  - "DOMAIN-SUFFIX,openai.com,CLEAN-IP"
  - "DOMAIN-SUFFIX,chatgpt.com,CLEAN-IP"
  - "DOMAIN-SUFFIX,oaistatic.com,CLEAN-IP"
  - "DOMAIN-SUFFIX,oaiusercontent.com,CLEAN-IP"
  - "DOMAIN-SUFFIX,anthropic.com,CLEAN-IP"
  - "DOMAIN-SUFFIX,claude.ai,CLEAN-IP"
  - "DOMAIN-SUFFIX,perplexity.ai,CLEAN-IP"

  # 6. Российские ресурсы — напрямую
  - "DOMAIN-SUFFIX,ru,DIRECT"
  - "DOMAIN-SUFFIX,su,DIRECT"
  - "DOMAIN-SUFFIX,рф,DIRECT"
  - "DOMAIN-SUFFIX,habr.com,DIRECT"
  - "DOMAIN-SUFFIX,habrastorage.org,DIRECT"
  - "RULE-SET,geosite-ru,DIRECT"
  - "RULE-SET,geoip-ru,DIRECT,no-resolve"

  # 7. Весь остальной внешний интернет — через PROXY
  - "MATCH,PROXY"
