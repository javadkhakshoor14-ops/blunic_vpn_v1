#!/usr/bin/env python3
"""Pre-build step (CI): download the Vazirmatn font, bake the freshest verified
server pool into the APK as the first-run seed."""
import json
import os
import sys
import urllib.request

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FONT_DIR = os.path.join(ROOT, "assets", "fonts")
WEIGHTS = [("Regular", 400), ("Medium", 500), ("SemiBold", 600), ("Bold", 700), ("ExtraBold", 800)]
BASES = [
    "https://cdn.jsdelivr.net/npm/vazirmatn@33/fonts/ttf/Vazirmatn-%s.ttf",
    "https://cdn.jsdelivr.net/gh/rastikerdar/vazirmatn@master/fonts/ttf/Vazirmatn-%s.ttf",
    "https://raw.githubusercontent.com/rastikerdar/vazirmatn/master/fonts/ttf/Vazirmatn-%s.ttf",
]


def get(url, timeout=40):
    req = urllib.request.Request(url, headers={"User-Agent": "Mozilla/5.0"})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return r.read()


def fonts():
    os.makedirs(FONT_DIR, exist_ok=True)
    got = []
    for name, weight in WEIGHTS:
        data = None
        for base in BASES:
            try:
                d = get(base % name)
                if len(d) > 50_000 and d[:4] in (b"\x00\x01\x00\x00", b"OTTO", b"true"):
                    data = d
                    break
            except Exception:
                continue
        if data:
            with open(os.path.join(FONT_DIR, "Vazirmatn-%s.ttf" % name), "wb") as f:
                f.write(data)
            got.append((name, weight))
    names = [n for n, _ in got]
    if "Regular" not in names:
        print("!! Vazirmatn font not downloaded; the app will use the system font")
        return
    lines = ["  fonts:", "    - family: Vazirmatn", "      fonts:"]
    for name, weight in got:
        lines.append("        - asset: assets/fonts/Vazirmatn-%s.ttf" % name)
        if weight != 400:
            lines.append("          weight: %d" % weight)
    p = os.path.join(ROOT, "pubspec.yaml")
    s = open(p, encoding="utf-8").read()
    if "family: Vazirmatn" not in s:
        s = s.replace("  uses-material-design: true\n", "  uses-material-design: true\n" + "\n".join(lines) + "\n", 1)
        open(p, "w", encoding="utf-8").write(s)
    print("fonts ready:", ", ".join(names))


def seed():
    src = "/tmp/pool.json"
    dst = os.path.join(ROOT, "assets", "seed_pool.json")
    try:
        j = json.load(open(src, encoding="utf-8"))
        servers = [s for s in j.get("servers", []) if isinstance(s, str)]
        if len(servers) >= 5:
            j["servers"] = servers[:300]
            j["count"] = len(j["servers"])
            with open(dst, "w", encoding="utf-8") as f:
                json.dump(j, f, ensure_ascii=False, separators=(",", ":"))
            print("seed pool baked into the APK: %d servers (updated %s)" % (len(servers[:300]), j.get("updated")))
            return
    except Exception:
        pass
    print("no verified pool available yet -> APK ships an empty seed (run the 'Collect servers' workflow first for a better first run)")


if __name__ == "__main__":
    try:
        fonts()
    except Exception as e:  # never fail the build because of a font
        print("font step skipped:", e)
    seed()
    sys.exit(0)
