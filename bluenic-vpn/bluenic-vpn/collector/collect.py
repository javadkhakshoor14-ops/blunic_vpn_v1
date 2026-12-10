#!/usr/bin/env python3
"""Bluenic collector.

Gathers free V2Ray-style configs (vless / vmess / trojan / ss) from public
GitHub lists and public Telegram channels, de-duplicates them, checks TCP
reachability, then does a REAL end-to-end test through Xray-core and writes a
clean, ranked pool that the app downloads from several mirrors.

Usage (done by .github/workflows/collector.yml):
    python3 collector/collect.py --xray bin/xray --out out
"""
import argparse
import base64
import concurrent.futures as cf
import hashlib
import html
import json
import os
import queue
import random
import re
import socket
import subprocess
import sys
import tempfile
import time
import urllib.parse
import urllib.request
from pathlib import Path

UA = ("Mozilla/5.0 (Linux; Android 13; Pixel 7) AppleWebKit/537.36 "
      "(KHTML, like Gecko) Chrome/120.0 Mobile Safari/537.36")
LINK_RE = re.compile(r"(?:vless|vmess|trojan|ss)://[^\s\"'<>\\]+", re.I)
TEST_URL = "https://www.gstatic.com/generate_204"


def log(*a):
    print(*a, flush=True)


# --------------------------------------------------------------------------
# fetching / extracting
# --------------------------------------------------------------------------
def fetch(url, timeout=25, limit=25_000_000):
    req = urllib.request.Request(url, headers={"User-Agent": UA})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        data = r.read(limit)
    return data.decode("utf-8", "replace")


def b64decode_any(s):
    s = re.sub(r"\s+", "", s).replace("-", "+").replace("_", "/")
    s += "=" * (-len(s) % 4)
    return base64.b64decode(s)


def extract_links(text):
    text = html.unescape(text)
    links = LINK_RE.findall(text)
    if not links:
        try:
            dec = b64decode_any(text).decode("utf-8", "replace")
            links = LINK_RE.findall(html.unescape(dec))
        except Exception:
            links = []
    out = []
    for l in links:
        l = l.rstrip(".,;)]}'`*")
        scheme, _, rest = l.partition("://")
        out.append(scheme.lower() + "://" + rest)
    return out


def telegram_text(channel, pages=3):
    texts, before = [], None
    for _ in range(pages):
        url = "https://t.me/s/%s" % channel
        if before:
            url += "?before=%d" % before
        t = fetch(url, timeout=20)
        texts.append(t)
        ids = [int(x) for x in re.findall(r'data-post="[^"/]+/(\d+)"', t)]
        if not ids:
            break
        before = min(ids)
    return "\n".join(texts)


def gather(sources, stats):
    """Return {link: True} from every source (failures are tolerated)."""
    jobs = []
    for u in sources.get("subscriptions", []):
        jobs.append(("sub", u, lambda u=u: fetch(u)))
    for c in sources.get("telegram", []):
        jobs.append(("tg", c, lambda c=c: telegram_text(c)))
    found = {}
    with cf.ThreadPoolExecutor(max_workers=12) as ex:
        futs = {ex.submit(j[2]): j for j in jobs}
        for fut in cf.as_completed(futs):
            kind, name, _ = futs[fut]
            try:
                links = extract_links(fut.result())
                for l in links:
                    found.setdefault(l, True)
                stats["sources"][name] = len(links)
                log("  [ok ] %-3s %-70s %6d" % (kind, name[:70], len(links)))
            except Exception as e:  # noqa: BLE001
                stats["sources"][name] = -1
                log("  [err] %-3s %-70s %s" % (kind, name[:70], type(e).__name__))
    return list(found)


# --------------------------------------------------------------------------
# link -> xray outbound
# --------------------------------------------------------------------------
def split_hostport(s):
    s = s.strip().rstrip("/")
    if s.startswith("["):
        end = s.find("]")
        host = s[1:end]
        rest = s[end + 1:]
        port = int(rest[1:]) if rest.startswith(":") else 0
    else:
        host, _, p = s.rpartition(":")
        if not host:
            raise ValueError("no port")
        port = int(p)
    if not host or not (0 < port < 65536):
        raise ValueError("bad host/port")
    return host, port


def truthy(v):
    return str(v).lower() in ("1", "true", "yes")


def build_stream(net, security, p, address):
    net = (net or "tcp").lower()
    net = {"raw": "tcp", "h2": "http", "splithttp": "xhttp"}.get(net, net)
    if net in ("kcp", "mkcp", "quic", "ds", "domainsocket"):
        raise ValueError("unsupported transport " + net)
    ss = {"network": net}
    sni = p.get("sni") or ""
    host_hdr = p.get("host") or ""
    security = (security or "none").lower()
    if security == "tls":
        t = {"fingerprint": p.get("fp") or "chrome"}
        name = sni or host_hdr
        if name:
            t["serverName"] = name
        if truthy(p.get("allowInsecure", p.get("insecure", "0"))):
            t["allowInsecure"] = True
        if p.get("alpn"):
            t["alpn"] = [x for x in p["alpn"].split(",") if x]
        ss["security"] = "tls"
        ss["tlsSettings"] = t
    elif security == "reality":
        if not p.get("pbk"):
            raise ValueError("reality without public key")
        ss["security"] = "reality"
        ss["realitySettings"] = {
            "serverName": sni or host_hdr,
            "fingerprint": p.get("fp") or "chrome",
            "publicKey": p["pbk"],
            "shortId": p.get("sid", ""),
            "spiderX": p.get("spx", ""),
        }
    elif security not in ("none", ""):
        raise ValueError("unsupported security " + security)
    path = p.get("path") or "/"
    if net == "tcp":
        if (p.get("headerType") or p.get("type_header") or "") == "http":
            ss["tcpSettings"] = {"header": {"type": "http", "request": {
                "path": [x for x in path.split(",") if x] or ["/"],
                "headers": {"Host": [x for x in host_hdr.split(",") if x]}}}}
    elif net == "ws":
        ws = {"path": path}
        if host_hdr:
            ws["headers"] = {"Host": host_hdr}
        ss["wsSettings"] = ws
    elif net == "grpc":
        svc = p.get("serviceName") or ""
        if not svc:
            pp = p.get("path", "")
            svc = "" if pp == "/" else pp
        ss["grpcSettings"] = {"serviceName": svc, "multiMode": p.get("mode") == "multi"}
        if p.get("authority"):
            ss["grpcSettings"]["authority"] = p["authority"]
    elif net == "httpupgrade":
        hu = {"path": path}
        if host_hdr:
            hu["host"] = host_hdr
        ss["httpupgradeSettings"] = hu
    elif net == "xhttp":
        xh = {"path": path}
        if host_hdr:
            xh["host"] = host_hdr
        if p.get("mode"):
            xh["mode"] = p["mode"]
        ss["xhttpSettings"] = xh
    elif net == "http":
        ss["httpSettings"] = {"path": path, "host": [x for x in host_hdr.split(",") if x]}
    else:
        raise ValueError("unsupported transport " + net)
    return ss


def parse_vmess(link):
    body = link[len("vmess://"):]
    frag = ""
    if "#" in body:
        body, frag = body.split("#", 1)
    try:
        js = json.loads(b64decode_any(body.split("?")[0]).decode("utf-8", "replace"))
        if not isinstance(js, dict):
            raise ValueError
    except Exception:
        return parse_urlstyle("vmess", link)
    host = str(js.get("add", "")).strip()
    port = int(js.get("port"))
    uid = str(js.get("id", "")).strip()
    if not host or not uid or not (0 < port < 65536):
        raise ValueError("bad vmess")
    net = str(js.get("net") or "tcp")
    sec = "tls" if str(js.get("tls", "")).lower() in ("tls", "1", "true") else "none"
    p = {"sni": js.get("sni") or "", "host": js.get("host") or "", "path": js.get("path") or "",
         "fp": js.get("fp") or "", "alpn": js.get("alpn") or "",
         "headerType": js.get("type") or "", "allowInsecure": js.get("allowInsecure", "0")}
    if net == "grpc":
        p["serviceName"] = js.get("path") or ""
        p["mode"] = "multi" if js.get("type") == "multi" else "gun"
    ss = build_stream(net, sec, {k: str(v) for k, v in p.items()}, host)
    out = {"protocol": "vmess",
           "settings": {"vnext": [{"address": host, "port": port, "users": [
               {"id": uid, "alterId": int(js.get("aid") or 0),
                "security": str(js.get("scy") or "auto")}]}]},
           "streamSettings": ss}
    return {"scheme": "vmess", "host": host, "port": port, "outbound": out}


def parse_urlstyle(scheme, link):
    rest = link[len(scheme) + 3:]
    if "#" in rest:
        rest = rest.split("#", 1)[0]
    query = ""
    if "?" in rest:
        rest, query = rest.split("?", 1)
    p = {k: v for k, v in urllib.parse.parse_qsl(query, keep_blank_values=True)}
    if "@" not in rest:
        raise ValueError("no userinfo")
    userinfo, hostport = rest.rsplit("@", 1)
    userinfo = urllib.parse.unquote(userinfo)
    host, port = split_hostport(hostport)
    if not userinfo:
        raise ValueError("empty credential")
    net = p.get("type") or "tcp"
    if scheme == "trojan":
        sec = p.get("security") or "tls"
    else:
        sec = p.get("security") or "none"
    ss = build_stream(net, sec, p, host)
    if scheme == "vless":
        user = {"id": userinfo, "encryption": p.get("encryption") or "none"}
        if p.get("flow"):
            user["flow"] = p["flow"]
        out = {"protocol": "vless",
               "settings": {"vnext": [{"address": host, "port": port, "users": [user]}]},
               "streamSettings": ss}
    elif scheme == "vmess":
        out = {"protocol": "vmess",
               "settings": {"vnext": [{"address": host, "port": port, "users": [
                   {"id": userinfo, "alterId": 0, "security": p.get("encryption") or "auto"}]}]},
               "streamSettings": ss}
    elif scheme == "trojan":
        out = {"protocol": "trojan",
               "settings": {"servers": [{"address": host, "port": port, "password": userinfo}]},
               "streamSettings": ss}
    else:
        raise ValueError("scheme")
    return {"scheme": scheme, "host": host, "port": port, "outbound": out}


def parse_ss(link):
    rest = link[len("ss://"):]
    if "#" in rest:
        rest = rest.split("#", 1)[0]
    query = ""
    if "?" in rest:
        rest, query = rest.split("?", 1)
    if "plugin" in query.lower():
        raise ValueError("ss plugin not supported")
    rest = rest.rstrip("/")
    if "@" in rest:
        userinfo, hostport = rest.rsplit("@", 1)
        userinfo = urllib.parse.unquote(userinfo)
        if ":" not in userinfo:
            userinfo = b64decode_any(userinfo).decode("utf-8", "replace")
    else:
        dec = b64decode_any(rest).decode("utf-8", "replace")
        if "@" not in dec:
            raise ValueError("bad ss")
        userinfo, hostport = dec.rsplit("@", 1)
    method, _, password = userinfo.partition(":")
    if not method or not password:
        raise ValueError("bad ss creds")
    host, port = split_hostport(hostport)
    out = {"protocol": "shadowsocks",
           "settings": {"servers": [{"address": host, "port": port,
                                     "method": method.lower(), "password": password}]}}
    return {"scheme": "ss", "host": host, "port": port, "outbound": out}


def parse_link(link):
    """Return node dict or None when the link can't be handled."""
    try:
        scheme = link.split("://", 1)[0].lower()
        if scheme == "vmess":
            node = parse_vmess(link)
        elif scheme in ("vless", "trojan"):
            node = parse_urlstyle(scheme, link)
        elif scheme == "ss":
            node = parse_ss(link)
        else:
            return None
        node["link"] = link
        node["key"] = hashlib.sha1(json.dumps(node["outbound"], sort_keys=True).encode()).hexdigest()
        return node
    except Exception:
        return None


# --------------------------------------------------------------------------
# testing
# --------------------------------------------------------------------------
def tcp_alive(node, timeout=4.0):
    t0 = time.time()
    try:
        s = socket.create_connection((node["host"], node["port"]), timeout=timeout)
        s.close()
        return int((time.time() - t0) * 1000)
    except Exception:
        return -1


def wait_port(port, timeout=4.0):
    end = time.time() + timeout
    while time.time() < end:
        try:
            socket.create_connection(("127.0.0.1", port), timeout=0.3).close()
            return True
        except Exception:
            time.sleep(0.08)
    return False


def xray_test(node, xray, port, tmpdir, test_url=TEST_URL):
    cfg = {
        "log": {"loglevel": "none"},
        "inbounds": [{"listen": "127.0.0.1", "port": port, "protocol": "socks",
                      "settings": {"udp": False, "auth": "noauth"}}],
        "outbounds": [dict(node["outbound"], tag="proxy")],
    }
    path = os.path.join(tmpdir, "%d.json" % port)
    with open(path, "w") as f:
        json.dump(cfg, f)
    proc = subprocess.Popen([xray, "run", "-c", path],
                            stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    try:
        if not wait_port(port):
            return -1
        r = subprocess.run(
            ["curl", "-sS", "-o", "/dev/null", "-m", "9", "--proxy",
             "socks5h://127.0.0.1:%d" % port, "-w", "%{http_code} %{time_total}", test_url],
            capture_output=True, text=True, timeout=14)
        parts = r.stdout.strip().split()
        if len(parts) == 2 and parts[0] == "204":
            return max(1, int(float(parts[1]) * 1000))
        return -1
    except Exception:
        return -1
    finally:
        try:
            proc.kill()
            proc.wait(timeout=3)
        except Exception:
            pass


def run_pool(nodes, fn, workers):
    results = {}
    with cf.ThreadPoolExecutor(max_workers=workers) as ex:
        futs = {ex.submit(fn, n): n for n in nodes}
        for fut in cf.as_completed(futs):
            try:
                results[futs[fut]["key"]] = fut.result()
            except Exception:
                results[futs[fut]["key"]] = -1
    return results


# --------------------------------------------------------------------------
def write_json(path, obj):
    tmp = path + ".tmp"
    with open(tmp, "w", encoding="utf-8") as f:
        json.dump(obj, f, ensure_ascii=False, separators=(",", ":"))
    os.replace(tmp, path)


def main(argv=None):
    ap = argparse.ArgumentParser()
    ap.add_argument("--sources", default=str(Path(__file__).with_name("sources.json")))
    ap.add_argument("--out", default="out")
    ap.add_argument("--xray", default="")
    ap.add_argument("--max-candidates", type=int, default=3000)
    ap.add_argument("--max-xray", type=int, default=1200)
    ap.add_argument("--keep", type=int, default=400)
    ap.add_argument("--per-host", type=int, default=3)
    ap.add_argument("--min-alive", type=int, default=5)
    ap.add_argument("--workers", type=int, default=32)
    ap.add_argument("--skip-tcp", action="store_true", help="dry-run / tests")
    args = ap.parse_args(argv)

    t_start = time.time()
    stats = {"sources": {}}
    sources = json.load(open(args.sources, encoding="utf-8"))
    log("== gathering ==")
    raw = gather(sources, stats)
    log("raw links:", len(raw))

    nodes, seen = [], set()
    for l in raw:
        n = parse_link(l)
        if n and n["key"] not in seen:
            seen.add(n["key"])
            nodes.append(n)
    log("valid unique:", len(nodes))
    stats["raw"], stats["unique"] = len(raw), len(nodes)
    random.shuffle(nodes)
    nodes = nodes[:args.max_candidates]

    if args.skip_tcp:
        tcp_ok = nodes
        tcp_ms = {n["key"]: 50 for n in nodes}
    else:
        log("== tcp check (%d) ==" % len(nodes))
        tcp_ms = run_pool(nodes, tcp_alive, 120)
        tcp_ok = [n for n in nodes if tcp_ms.get(n["key"], -1) > 0]
    log("tcp alive:", len(tcp_ok))
    stats["tcp_alive"] = len(tcp_ok)

    alive = []  # (delay, node)
    mode = "xray"
    xray = args.xray
    if xray and os.path.exists(xray):
        todo = tcp_ok[:args.max_xray]
        log("== xray test (%d) ==" % len(todo))
        ports = queue.Queue()
        for i in range(args.workers):
            ports.put(21000 + i)
        tmpdir = tempfile.mkdtemp(prefix="bluenic_")

        def job(n):
            port = ports.get()
            try:
                return xray_test(n, xray, port, tmpdir)
            finally:
                ports.put(port)

        res = run_pool(todo, job, args.workers)
        alive = sorted(((res[n["key"]], n) for n in todo if res.get(n["key"], -1) > 0),
                       key=lambda x: x[0])
    else:
        mode = "tcp"

    if len(alive) < args.min_alive and len(tcp_ok) >= 20:
        log("!! few xray-verified servers; falling back to TCP-only ranking")
        mode = "tcp"
        alive = sorted(((tcp_ms[n["key"]], n) for n in tcp_ok), key=lambda x: x[0])

    stats["mode"], stats["alive"] = mode, len(alive)
    log("alive (%s): %d" % (mode, len(alive)))
    if len(alive) < args.min_alive:
        log("not enough servers, refusing to publish an empty pool")
        return 3

    per_host, kept = {}, []
    for d, n in alive:
        c = per_host.get(n["host"], 0)
        if c >= args.per_host:
            continue
        per_host[n["host"]] = c + 1
        kept.append((d, n))
        if len(kept) >= args.keep:
            break

    out = Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    links = [n["link"] for _, n in kept]
    now = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime())
    write_json(str(out / "pool.json"), {"v": 1, "updated": now, "tested": mode,
                                        "count": len(links), "servers": links})
    (out / "sub.txt").write_text(base64.b64encode("\n".join(links).encode()).decode())
    stats.update({"updated": now, "published": len(links),
                  "seconds": int(time.time() - t_start)})
    write_json(str(out / "status.json"), stats)
    log("published %d servers in %ds" % (len(links), stats["seconds"]))
    return 0


if __name__ == "__main__":
    sys.exit(main())
