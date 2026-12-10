#!/usr/bin/env python3
"""Offline tests for collector/collect.py (no network, no Xray needed)."""
import base64, json, os, sys, tempfile
from pathlib import Path
sys.path.insert(0, str(Path(__file__).resolve().parent.parent / "collector"))
import collect  # noqa: E402

def b64(s): return base64.b64encode(s.encode()).decode()
fails = 0
def check(name, cond):
    global fails
    print(("PASS " if cond else "FAIL ") + name)
    if not cond: fails += 1

UUID = "11111111-2222-3333-4444-555555555555"
reality = f"vless://{UUID}@1.2.3.4:443?encryption=none&flow=xtls-rprx-vision&security=reality&sni=www.google.com&fp=chrome&pbk=PUBKEY&sid=12ab&type=tcp#Reality%20DE"
ws_tls = f"vless://{UUID}@host.example.com:443?type=ws&security=tls&sni=host.example.com&host=host.example.com&path=%2Fws%3Fed%3D2048&alpn=h2,http/1.1#WS"
vm = {"v":"2","ps":"VM","add":"vm.example.com","port":"443","id":UUID,"aid":"0","scy":"auto","net":"ws","type":"none","host":"vm.example.com","path":"/p","tls":"tls","sni":"vm.example.com"}
vmess = "vmess://" + b64(json.dumps(vm))
trojan = "trojan://secret@t.example.com:443?security=tls&sni=t.example.com&type=grpc&serviceName=svc#T"
ss1 = "ss://" + b64("aes-256-gcm:pass") + "@5.6.7.8:8388#SS1"
ss2 = "ss://" + b64("chacha20-ietf-poly1305:pw@9.9.9.9:1234") + "#SS2"
v6 = f"vless://{UUID}@[2001:db8::1]:8443?security=tls&sni=a.b&type=tcp#v6"

n = collect.parse_link(reality)
check("reality parsed", n and n["host"] == "1.2.3.4" and n["outbound"]["streamSettings"]["realitySettings"]["publicKey"] == "PUBKEY")
check("reality flow kept", n["outbound"]["settings"]["vnext"][0]["users"][0]["flow"] == "xtls-rprx-vision")
n = collect.parse_link(ws_tls)
ss = n["outbound"]["streamSettings"]
check("ws path decoded", ss["wsSettings"]["path"] == "/ws?ed=2048" and ss["tlsSettings"]["alpn"] == ["h2", "http/1.1"])
n = collect.parse_link(vmess)
check("vmess json", n and n["host"] == "vm.example.com" and n["outbound"]["settings"]["vnext"][0]["users"][0]["id"] == UUID)
n = collect.parse_link(trojan)
check("trojan grpc", n and n["outbound"]["streamSettings"]["grpcSettings"]["serviceName"] == "svc")
n1, n2 = collect.parse_link(ss1), collect.parse_link(ss2)
check("ss new form", n1 and n1["outbound"]["settings"]["servers"][0]["method"] == "aes-256-gcm" and n1["port"] == 8388)
check("ss legacy form", n2 and n2["host"] == "9.9.9.9" and n2["outbound"]["settings"]["servers"][0]["password"] == "pw")
n = collect.parse_link(v6)
check("ipv6 host", n and n["host"] == "2001:db8::1" and n["port"] == 8443)
check("reality without pbk rejected", collect.parse_link(reality.replace("pbk=PUBKEY&", "")) is None)
check("kcp rejected", collect.parse_link(f"vless://{UUID}@1.1.1.1:80?type=kcp#k") is None)
check("ss plugin rejected", collect.parse_link(ss1.replace("#SS1", "?plugin=obfs-local#SS1")) is None)
check("garbage rejected", collect.parse_link("vless://nonsense") is None and collect.parse_link("vmess://@@@") is None)
check("dedupe key stable", collect.parse_link(reality)["key"] == collect.parse_link(reality.replace("Reality%20DE", "Other"))["key"])

text = f"hello <code>{reality.replace('&','&amp;')}</code><br/>{ss1}<br>junk"
got = collect.extract_links(text)
check("html + entities", len(got) == 2 and got[0].startswith("vless://") and "&amp;" not in got[0])
sub = b64("\n".join([reality, ws_tls, ss1]))
check("base64 subscription", len(collect.extract_links(sub)) == 3)
check("scheme lowercased", collect.extract_links("VLESS://abc@h:1")[0].startswith("vless://"))

# end-to-end with local fixture and no network
with tempfile.TemporaryDirectory() as d:
    links = [f"vless://{UUID}@10.0.{i//250}.{i%250+1}:443?security=tls&sni=x{i}.example.com&type=ws&path=%2F#n{i}" for i in range(60)]
    Path(d, "list.txt").write_text(b64("\n".join(links)))
    src = Path(d, "sources.json")
    src.write_text(json.dumps({"subscriptions": ["file://" + str(Path(d, "list.txt"))], "telegram": []}))
    rc = collect.main(["--sources", str(src), "--out", d + "/out", "--skip-tcp", "--per-host", "5"])
    pool = json.load(open(d + "/out/pool.json"))
    check("e2e exit 0", rc == 0)
    check("e2e pool content", pool["v"] == 1 and pool["count"] == len(pool["servers"]) == 60)
    check("e2e sub.txt decodes", len(collect.extract_links(open(d + "/out/sub.txt").read())) == 60)
    rc2 = collect.main(["--sources", str(src), "--out", d + "/out2", "--skip-tcp", "--min-alive", "999"])
    check("refuses tiny pool", rc2 == 3 and not os.path.exists(d + "/out2/pool.json"))
print("\nFAILED: %d" % fails if fails else "\nALL PASSED")
sys.exit(1 if fails else 0)
