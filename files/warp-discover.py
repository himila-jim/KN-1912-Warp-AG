#!/opt/bin/python3
import concurrent.futures
import json
import os
import random
import re
import shutil
import subprocess
import sys
import time
import urllib.error
import urllib.parse
import urllib.request

CFG = "/opt/etc/mihomo/config.yaml"
BAK = "/opt/etc/mihomo/config.yaml.bak.auto_warp"
MIHOMO_BIN = shutil.which("mihomo") or ("/opt/sbin/mihomo" if os.path.exists("/opt/sbin/mihomo") else "/opt/bin/mihomo")
LIVE_API = "http://127.0.0.1:9090"
LIVE_SECRET = "keenetic"
PROBE_DIR = "/tmp/warp_probe"
PROBE_SECRET = "probe"

ENV = os.environ.copy()
ENV["SSL_CERT_FILE"] = "/opt/etc/ssl/certs/ca-certificates.crt"

# Полный пул /24 подсетей Cloudflare WARP (исключая 188.114.98, уходящую в DME)
CF_SUBNETS = [
    "188.114.97",
    "188.114.99",
    "188.114.96",
    "162.159.192",
    "162.159.193",
    "162.159.195",
    "8.39.204",
    "8.39.125",
    "8.39.214",
    "8.34.70",
    "8.34.146",
    "8.35.211",
    "8.47.69",
    "8.6.112",
]

# Официальные UDP-порты Cloudflare WARP
PORTS_PRIMARY = [500, 2408, 4500, 1701, 854, 859, 864, 878, 880, 890, 908, 939, 987, 1002, 2371, 3138, 4198, 7156, 8854]
PORTS_EXTRA = [891, 894, 903, 928, 934, 942, 943, 945, 946, 955, 968, 988, 1010, 1014, 1018, 1070, 1074, 1180, 1387, 1843, 2506, 3476, 3581, 3854, 4177, 4233, 5279, 5956, 7103, 7152, 7281, 7559, 8319, 8742, 8886]
ALL_PORTS = PORTS_PRIMARY + PORTS_EXTRA

SEED_ENDPOINTS = [
    ("162.159.192.1",   500),
    ("188.114.97.250",  500),
    ("188.114.97.1",    2408),
    ("188.114.99.61",   2408),
    ("162.159.195.127", 2408),
    ("8.39.204.199",    2408),
    ("8.39.125.37",     2408),
    ("8.34.70.3",       500),
    ("8.47.69.8",       2408),
    ("8.35.211.161",    2408),
    ("8.6.112.143",     500),
    ("162.159.192.3",   500),
    ("188.114.96.18",   500),
    ("162.159.193.10",  500),
    ("8.39.214.34",     2408),
    ("8.34.146.40",     500),
]

GOOD_COLOS = {"ARN", "HEL", "TLL", "WAW", "FRA", "AMS"}


def log(msg):
    print(f"[{time.strftime('%H:%M:%S')}] {msg}", flush=True)


def api_req(base, secret, path, method="GET", body=None, timeout=5):
    headers = {"Authorization": f"Bearer {secret}", "Content-Type": "application/json"}
    data = json.dumps(body).encode() if body is not None else None
    req = urllib.request.Request(f"{base}{path}", data=data, headers=headers, method=method)
    with urllib.request.urlopen(req, timeout=timeout) as r:
        raw = r.read().decode(errors="ignore")
        return json.loads(raw) if raw else {}


def check_colo_via_proxy(proxy_port):
    r = subprocess.run(
        ["curl", "-sS", "--max-time", "4", "-x", f"http://127.0.0.1:{proxy_port}",
         "https://www.cloudflare.com/cdn-cgi/trace"],
        env=ENV, capture_output=True, text=True, timeout=6
    )
    colo, loc = "FAIL", "?"
    for line in r.stdout.splitlines():
        if line.startswith("colo="):
            colo = line.split("=", 1)[1].strip()
        elif line.startswith("loc="):
            loc = line.split("=", 1)[1].strip()
    return colo, loc


def parse_current_warps(txt):
    found = []
    for idx in (1, 2):
        m = re.search(
            rf'(?ms)^  - name: "(WARP-{idx}[^"]*)"\n.*?'
            rf'^\s*-\s*server:\s*(\S+)\n\s*port:\s*(\d+)',
            txt
        )
        if m:
            found.append((idx, m.group(1), m.group(2), int(m.group(3))))
    return found


def build_probe_config(txt, candidates, mixed_port, api_port, dns_port):
    m = re.search(r'(?ms)(^  - name: "WARP-1[^"]*"\n.*?)(?=^  - name: |\nproxy-groups:)', txt)
    if not m:
        raise RuntimeError("Не найден блок WARP-1 в config.yaml")
    tpl = m.group(1).replace("amnezia-wg-option: &awg_arn", "amnezia-wg-option:")

    if "*awg_arn" in tpl:
        am = re.search(r'(?ms)(amnezia-wg-option:\s*&awg_arn\n(?:      [^\n]+\n)+)', txt)
        if am:
            awg_body = am.group(1).replace("&awg_arn", "").rstrip()
            tpl = re.sub(r'amnezia-wg-option:\s*\*awg_arn', awg_body, tpl)

    proxies_yaml = ""
    probe_names = []
    for ip, port in candidates:
        pname = f"P-{ip}-{port}"
        probe_names.append((pname, ip, port))
        blk = tpl
        blk = re.sub(r'(?m)^  - name: .*$', f'  - name: "{pname}"', blk, count=1)
        blk = re.sub(r'(?m)^(\s*-\s*server:\s*)\S+', rf'\g<1>{ip}', blk, count=1)
        blk = re.sub(r'(?m)^(\s*port:\s*)\d+', rf'\g<1>{port}', blk, count=1)
        proxies_yaml += blk.rstrip() + "\n\n"

    names_yaml = "\n".join(f'      - "{p[0]}"' for p in probe_names)
    probe_cfg = f"""mixed-port: {mixed_port}
allow-lan: false
bind-address: "127.0.0.1"
mode: rule
log-level: silent
ipv6: false
find-process-mode: off
external-controller: 127.0.0.1:{api_port}
secret: "{PROBE_SECRET}"

dns:
  enable: true
  listen: 127.0.0.1:{dns_port}
  ipv6: false
  nameserver:
    - 77.88.8.8
    - 8.8.8.8
    - 1.1.1.1

proxies:
{proxies_yaml}
proxy-groups:
  - name: "PROBE"
    type: select
    proxies:
{names_yaml}

rules:
  - "MATCH,PROBE"
"""
    return probe_cfg, probe_names


def test_live_warps(current_warps):
    results = []
    enc_url = urllib.parse.quote("https://www.youtube.com/generate_204", safe="")
    for idx, name, ip, port in current_warps:
        try:
            enc = urllib.parse.quote(name, safe="")
            d = api_req(
                LIVE_API, LIVE_SECRET,
                f"/proxies/{enc}/delay?timeout=3000&url={enc_url}",
                timeout=4.5
            ).get("delay")
            if not d:
                continue
            prev = api_req(LIVE_API, LIVE_SECRET, "/proxies/PROXY", timeout=3).get("now", "WARP-Auto")
            colo, loc = "?", "?"
            if "WARP" in prev:
                colo, loc = check_colo_via_proxy(7890)
            if colo in GOOD_COLOS:
                subnet = ".".join(ip.split(".")[:3])
                results.append({"ip": ip, "port": port, "delay": d, "colo": colo, "loc": loc, "subnet": subnet})
                log(f"  [LIVE] {name:<24} ({ip}:{port}) -> colo={colo}/{loc} | YT={d}ms")
            else:
                log(f"  [LIVE] {name:<24} ({ip}:{port}) -> colo={colo} (не подходит)")
        except Exception:
            log(f"  [LIVE] {name:<24} ({ip}:{port}) -> YouTube timeout/dead")
    return results


def test_batch(txt, batch, batch_num):
    mixed_port = 17890 + batch_num
    api_port = 19090 + batch_num
    dns_port = 11053 + batch_num
    probe_api = f"http://127.0.0.1:{api_port}"

    shutil.rmtree(PROBE_DIR, ignore_errors=True)
    os.makedirs(PROBE_DIR, exist_ok=True)
    probe_cfg, probe_names = build_probe_config(txt, batch, mixed_port, api_port, dns_port)
    cfg_path = os.path.join(PROBE_DIR, "config.yaml")
    with open(cfg_path, "w", encoding="utf-8") as f:
        f.write(probe_cfg)

    tchk = subprocess.run([MIHOMO_BIN, "-d", PROBE_DIR, "-f", cfg_path, "-t"], capture_output=True, text=True)
    if tchk.returncode != 0:
        log(f"ОШИБКА тестового конфига в пакете {batch_num}: {tchk.stdout.strip()} {tchk.stderr.strip()}")
        shutil.rmtree(PROBE_DIR, ignore_errors=True)
        return []

    proc = subprocess.Popen(
        [MIHOMO_BIN, "-d", PROBE_DIR, "-f", cfg_path],
        env=ENV, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL
    )
    alive = []
    enc_url = urllib.parse.quote("https://www.youtube.com/generate_204", safe="")
    first_err = None

    def probe_one(item):
        pname, ip, port = item
        enc = urllib.parse.quote(pname, safe="")
        d = api_req(
            probe_api, PROBE_SECRET,
            f"/proxies/{enc}/delay?timeout=3200&url={enc_url}",
            timeout=4.5
        ).get("delay")
        return pname, ip, port, d

    try:
        ready = False
        for _ in range(20):
            time.sleep(0.3)
            try:
                p_info = api_req(probe_api, PROBE_SECRET, "/proxies/PROBE", timeout=1.5)
                if p_info.get("all"):
                    ready = True
                    break
            except Exception:
                pass
        if not ready:
            log(f"ОШИБКА: Скан-процесс Mihomo не поднялся на пакете {batch_num}")
            return []

        passed_yt = []
        with concurrent.futures.ThreadPoolExecutor(max_workers=8) as ex:
            futs = [ex.submit(probe_one, it) for it in probe_names]
            for fut in concurrent.futures.as_completed(futs):
                try:
                    pname, ip, port, d = fut.result()
                    if d:
                        passed_yt.append((pname, ip, port, d))
                except urllib.error.HTTPError as e:
                    if first_err is None:
                        body = e.read().decode(errors="ignore").strip()
                        first_err = f"HTTP {e.code}: {body[:120]}"
                except Exception as e:
                    if first_err is None:
                        first_err = str(e)

        if not passed_yt and first_err:
            log(f"  [DEBUG пакет {batch_num}] ни один из {len(batch)} узлов не ответил ({first_err})")

        for pname, ip, port, d in sorted(passed_yt, key=lambda x: x[3]):
            try:
                api_req(probe_api, PROBE_SECRET, "/proxies/PROBE", method="PUT", body={"name": pname}, timeout=2)
                time.sleep(0.15)
                colo, loc = check_colo_via_proxy(mixed_port)
                if colo in GOOD_COLOS:
                    subnet = ".".join(ip.split(".")[:3])
                    alive.append({"ip": ip, "port": port, "delay": d, "colo": colo, "loc": loc, "subnet": subnet})
                    log(f"  ✓ {ip:<15}:{port:<4} -> colo={colo}/{loc} | YouTube={d}ms")
                else:
                    log(f"  ✗ {ip:<15}:{port:<4} -> colo={colo}/{loc} (отсеян, не Европа)")
            except Exception as e:
                log(f"  ✗ {ip:<15}:{port:<4} -> ошибка проверки colo: {e}")
    finally:
        proc.terminate()
        try:
            proc.wait(timeout=4)
        except Exception:
            proc.kill()
        shutil.rmtree(PROBE_DIR, ignore_errors=True)
    return alive


def make_batches(skip_ips, max_batches):
    seen = set((ip, port) for ip in skip_ips for port in ALL_PORTS)
    batches = []

    b1 = []
    for ip, port in SEED_ENDPOINTS:
        if ip not in skip_ips:
            b1.append((ip, port))
            seen.add((ip, port))
    if b1:
        batches.append(b1[:16])

    while len(batches) < max_batches:
        b = []
        subnets = CF_SUBNETS[:]
        random.shuffle(subnets)
        port_pool = PORTS_PRIMARY if len(batches) < 3 else ALL_PORTS
        for sub in subnets:
            if len(b) >= 16:
                break
            for _ in range(10):
                ip = f"{sub}.{random.randint(2, 253)}"
                port = random.choice(port_pool)
                if (ip, port) not in seen:
                    seen.add((ip, port))
                    b.append((ip, port))
                    break
        while len(b) < 16:
            sub = random.choice(CF_SUBNETS)
            ip = f"{sub}.{random.randint(2, 253)}"
            port = random.choice(ALL_PORTS)
            if (ip, port) not in seen:
                seen.add((ip, port))
                b.append((ip, port))
        batches.append(b)
    return batches


def apply_winners(txt, current_warps, w1, w2):
    old_ips = {w[2] for w in current_warps}

    txt, n1 = re.subn(
        r'(?ms)(^  - name: "WARP-1[^"]*"\n.*?^\s*-\s*server:\s*)\S+(\n\s*port:\s*)\d+',
        rf'\g<1>{w1["ip"]}\g<2>{w1["port"]}', txt, count=1
    )
    txt, n2 = re.subn(
        r'(?ms)(^  - name: "WARP-2[^"]*"\n.*?^\s*-\s*server:\s*)\S+(\n\s*port:\s*)\d+',
        rf'\g<1>{w2["ip"]}\g<2>{w2["port"]}', txt, count=1
    )
    if n1 != 1 or n2 != 1:
        raise RuntimeError(f"Не удалось обновить блоки WARP (n1={n1}, n2={n2})")

    if "\nrules:\n" not in txt:
        raise RuntimeError("В config.yaml не найдена секция rules:")
    head_part, rules_part = txt.split("\nrules:\n", 1)

    new_ips = {w1["ip"], w2["ip"]}
    for old_ip in old_ips - new_ips:
        rules_part = re.sub(rf'(?m)^  - "IP-CIDR,{re.escape(old_ip)}/32,DIRECT,no-resolve"\n', '', rules_part)

    for w in (w2, w1):
        rule_line = f'  - "IP-CIDR,{w["ip"]}/32,DIRECT,no-resolve"'
        if rule_line not in rules_part:
            rules_part, cnt = re.subn(r'(?m)^(\s*# 2\..*)$', rf'\1\n{rule_line}', rules_part, count=1)
            if cnt == 0:
                rules_part = f"{rule_line}\n{rules_part}"

    return head_part + "\nrules:\n" + rules_part


def main():
    auto_mode = "--auto" in sys.argv
    max_batches = 6
    if "--batches" in sys.argv:
        try:
            max_batches = int(sys.argv[sys.argv.index("--batches") + 1])
        except Exception:
            pass

    log(f"Запуск расширенного WARP Discover (14 /24 подсетей x 54 порта Cloudflare WARP, до {max_batches} пакетов)...")

    if not os.path.exists(CFG):
        log(f"ОШИБКА: {CFG} не найден")
        return 1

    orig_txt = open(CFG, "r", encoding="utf-8").read()
    current_warps = parse_current_warps(orig_txt)
    if len(current_warps) < 2:
        log("ОШИБКА: Не найдены оба блока WARP-1 и WARP-2 в config.yaml")
        return 1

    results = []
    alive_live_ips = set()
    if not auto_mode:
        log("Этап 1: проверка текущих нод в живом Mihomo...")
        live_res = test_live_warps(current_warps)
        results.extend(live_res)
        alive_live_ips = {r["ip"] for r in live_res}

    batches = make_batches(alive_live_ips, max_batches)
    for b_idx, batch in enumerate(batches, 1):
        log(f"Этап 2.{b_idx}: скан {len(batch)} эндпоинтов (пакет {b_idx}/{len(batches)})...")
        found = test_batch(orig_txt, batch, b_idx)
        results.extend(found)
        subnets_found = {r["subnet"] for r in results}
        if b_idx >= 2 and len(results) >= 3 and len(subnets_found) >= 2:
            log(f"  -> Найдено {len(results)} живых нод в {len(subnets_found)} подсетях, завершаем досрочно.")
            break

    if len(results) < 2:
        log("ОШИБКА: Найдено меньше 2 рабочих европейских узлов. Попробуйте: warp-discover --batches 12")
        return 1

    results.sort(key=lambda x: x["delay"])
    w1 = results[0]
    w2 = next((c for c in results[1:] if c["subnet"] != w1["subnet"]), results[1])

    log("\nПОБЕДИТЕЛИ:")
    log(f"  WARP-1 -> {w1['ip']}:{w1['port']} (colo={w1['colo']}/{w1['loc']}, YouTube={w1['delay']}ms)")
    log(f"  WARP-2 -> {w2['ip']}:{w2['port']} (colo={w2['colo']}/{w2['loc']}, YouTube={w2['delay']}ms)")

    cur_pair = {(w[2], w[3]) for w in current_warps}
    new_pair = {(w1["ip"], w1["port"]), (w2["ip"], w2["port"])}
    if cur_pair == new_pair and "--force" not in sys.argv:
        log("✓ Текущие эндпоинты и так лучшие — перезапуск Mihomo не требуется.")
        return 0

    shutil.copy2(CFG, BAK)
    try:
        new_txt = apply_winners(orig_txt, current_warps, w1, w2)
        with open(CFG, "w", encoding="utf-8") as f:
            f.write(new_txt)

        chk = subprocess.run([MIHOMO_BIN, "-d", "/opt/etc/mihomo", "-t"], capture_output=True, text=True)
        if chk.returncode != 0:
            shutil.copy2(BAK, CFG)
            log(f"ОШИБКА mihomo -t, откат назад:\n{chk.stdout}\n{chk.stderr}")
            return 1

        api_req(LIVE_API, LIVE_SECRET, "/configs?force=true", method="PUT", body={"path": CFG}, timeout=8)
        time.sleep(3)
        subprocess.run(["/opt/bin/ag-watchdog.sh", "--force"], env=ENV, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        log("✓ Новый config.yaml применён, маршрут agtun и AdGuard-VPN переподняты!")
        return 0
    except Exception as e:
        shutil.copy2(BAK, CFG)
        log(f"ОШИБКА применения, выполнен откат: {e}")
        return 1


if __name__ == "__main__":
    sys.exit(main())
