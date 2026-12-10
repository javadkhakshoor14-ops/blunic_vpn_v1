#!/usr/bin/env python3
"""Static sanity checks for the Dart project (no Dart SDK needed):
bracket balance, import resolution, missing imports for project + SDK symbols,
AppState / Pal member usage, translation keys, assets and manifest-patch inputs."""
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
LIB = os.path.join(ROOT, "lib")
errors, warns = [], []


def rd(p):
    with open(p, encoding="utf-8") as f:
        return f.read()


dart_files = []
for d, _, fs in os.walk(LIB):
    for f in fs:
        if f.endswith(".dart"):
            dart_files.append(os.path.join(d, f))
dart_files += [os.path.join(ROOT, "test", f) for f in os.listdir(os.path.join(ROOT, "test")) if f.endswith(".dart")]
src = {p: rd(p) for p in dart_files}
rel = lambda p: os.path.relpath(p, ROOT)


# ------------------------------------------------ 1. bracket balance (lexer)
def strip_code(text):
    """Return code with strings/comments blanked; raises on unbalanced brackets."""
    out, i, n = [], 0, len(text)
    stack = []  # brackets; 'I' marks a ${ interpolation frame
    pairs = {")": "(", "]": "[", "}": "{"}
    line = 1

    def string(i, quote, raw, triple):
        nonlocal line
        while i < n:
            c = text[i]
            if c == "\n":
                line += 1
                if not triple:
                    return i, "unterminated string"
            if not raw and c == "\\":
                i += 2
                continue
            if triple and text.startswith(quote * 3, i):
                return i + 3, None
            if not triple and c == quote:
                return i + 1, None
            if not raw and c == "$" and i + 1 < n and text[i + 1] == "{":
                # interpolation: scan nested code until matching }
                depth, j = 1, i + 2
                while j < n and depth:
                    if text[j] == "{":
                        depth += 1
                    elif text[j] == "}":
                        depth -= 1
                    elif text[j] in "'\"":
                        q = text[j]
                        j, err = string(j + 1, q, False, False)
                        if err:
                            return j, err
                        continue
                    j += 1
                i = j
                continue
            i += 1
        return i, "unterminated string"

    while i < n:
        c = text[i]
        if c == "\n":
            line += 1
        if text.startswith("//", i):
            while i < n and text[i] != "\n":
                i += 1
            continue
        if text.startswith("/*", i):
            j = text.find("*/", i + 2)
            line += text[i:j].count("\n")
            i = j + 2
            continue
        raw = False
        if c == "r" and i + 1 < n and text[i + 1] in "'\"":
            raw, i, c = True, i + 1, text[i + 1]
        if c in "'\"":
            triple = text.startswith(c * 3, i)
            j, err = string(i + 3 if triple else i + 1, c, raw, triple)
            if err:
                raise ValueError("line %d: %s" % (line, err))
            i = j
            continue
        if c in "([{":
            stack.append((c, line))
        elif c in ")]}":
            if not stack or stack[-1][0] != pairs[c]:
                raise ValueError("line %d: unexpected '%s'" % (line, c))
            stack.pop()
        out.append(c)
        i += 1
    if stack:
        raise ValueError("unclosed '%s' opened at line %d" % stack[-1])
    return "".join(out)


code = {}
for p, s in src.items():
    try:
        code[p] = strip_code(s)
    except Exception as e:  # noqa: BLE001
        errors.append("%s: bracket/string check: %s" % (rel(p), e))
        code[p] = s

# ------------------------------------------------------------ 2. imports
pubspec = rd(os.path.join(ROOT, "pubspec.yaml"))
deps = set(re.findall(r"^  ([a-z_0-9]+):", pubspec.split("dev_dependencies:")[0], re.M))
imports = {}
for p, s in src.items():
    imps = re.findall(r"^import\s+'([^']+)'(?:\s+(?:as|show|hide)[^;]*)?;", s, re.M)
    imports[p] = imps
    for imp in imps:
        if imp.startswith("dart:"):
            continue
        if imp.startswith("package:"):
            pkg = imp[8:].split("/")[0]
            if pkg == "bluenic_vpn":
                tgt = os.path.join(LIB, imp[len("package:bluenic_vpn/"):])
                if not os.path.exists(tgt):
                    errors.append("%s: missing %s" % (rel(p), imp))
            elif pkg not in deps and pkg not in ("flutter_test",) and not imp.startswith("package:flutter/"):
                errors.append("%s: package '%s' not in pubspec dependencies" % (rel(p), pkg))
        else:
            tgt = os.path.normpath(os.path.join(os.path.dirname(p), imp))
            if not os.path.exists(tgt):
                errors.append("%s: import '%s' does not exist" % (rel(p), imp))


def resolved(p):
    res = set()
    for imp in imports[p]:
        if imp.startswith("package:bluenic_vpn/"):
            res.add(os.path.normpath(os.path.join(LIB, imp[len("package:bluenic_vpn/"):])))
        elif not imp.startswith(("dart:", "package:")):
            res.add(os.path.normpath(os.path.join(os.path.dirname(p), imp)))
    return res


# ------------------------------------- 3. project symbols need their import
defs = {}  # symbol -> file
for p in dart_files:
    if p.startswith(os.path.join(ROOT, "test")):
        continue
    s = code[p]
    for m in re.finditer(r"^(?:abstract\s+)?(?:class|enum|mixin|extension)\s+([A-Za-z]\w*)", s, re.M):
        defs[m.group(1)] = p
    for m in re.finditer(r"^(?:const|final)\s+(?:[\w<>?, ]+\s+)?(k[A-Z]\w*|messengerKey)\s*=", s, re.M):
        defs[m.group(1)] = p
    for m in re.finditer(r"^(?:Future<[\w<>?]+>|[A-Za-z][\w<>?, ]*)\s+([a-z]\w*)\s*\(", s, re.M):
        name = m.group(1)
        if name not in ("main", "build", "if", "for", "while", "switch", "return"):
            defs.setdefault(name, p)
for p in dart_files:
    s = code[p]
    r = resolved(p)
    for sym, f in defs.items():
        if f == p or os.path.normpath(f) in r:
            continue
        # skip private-ish single-letter / very common names
        if sym in ("t",) or len(sym) < 2:
            pat = r"(?<![\w.$])t\('" if sym == "t" else None
            if pat is None:
                continue
            if re.search(pat, src[p]):
                errors.append("%s uses t() but does not import %s" % (rel(p), rel(f)))
            continue
        if re.search(r"(?<![\w.$'])%s\b" % re.escape(sym), s):
            if sym in ("Native",) and False:
                continue
            errors.append("%s uses '%s' (defined in %s) without importing it" % (rel(p), sym, rel(f)))

# ----------------------------------------- 4. SDK symbols need their import
SDK = {
    "dart:async": [r"\bTimer\b", r"\bCompleter\b", r"\bunawaited\b", r"\bruntimeZone\b", r"\brunZonedGuarded\b"],
    "dart:convert": [r"\bjsonDecode\b", r"\bjsonEncode\b", r"\butf8\b", r"\bbase64\b", r"\bbase64Encode\b"],
    "dart:io": [r"\bSocket\b", r"\bHttpClient\b", r"\bInternetAddress\b", r"(?<![\w.])File\("],
    "dart:math": [r"\bRandom\b", r"\bmath\."],
    "flutter/services.dart": [r"\bClipboard\b", r"\bMethodChannel\b", r"\bSystemChrome\b",
                              r"\bSystemUiOverlayStyle\b", r"\brootBundle\b", r"\bMethodCall\b"],
    "flutter/material.dart": [r"\bWidget\b", r"\bBuildContext\b", r"\bColors\.", r"\bThemeMode\b"],
}
for p in dart_files:
    s = code[p]
    for imp, pats in SDK.items():
        for pat in pats:
            if re.search(pat, s):
                has = any(imp in i for i in imports[p])
                if imp == "flutter/services.dart":
                    has = has or any("flutter/material.dart" in i for i in imports[p]) and "Clipboard" not in pat and "MethodChannel" not in pat
                if imp == "dart:io" and "BytesBuilder" in pat:
                    has = has or any("dart:typed_data" in i for i in imports[p])
                if not has:
                    errors.append("%s uses %s but does not import %s" % (rel(p), pat, imp))
                break

# ------------------------------------------ 5. AppState / Pal member usage
state_src = code[os.path.join(LIB, "core/app_state.dart")]
pal_src = code[os.path.join(LIB, "ui/theme.dart")]
pal_members = set(re.findall(r"final\s+\w+\s+(\w+);", pal_src.split("class Pal")[1].split("static const")[0]))
pal_members |= {"dark"}
for p in dart_files:
    if "/ui/" not in p.replace("\\", "/"):
        continue
    s = code[p]
    for m in set(re.findall(r"(?<![\w.])s\.(\w+)", s)):
        if not re.search(r"\b%s\b" % m, state_src):
            errors.append("%s: AppState has no member '%s'" % (rel(p), m))
    for m in set(re.findall(r"AppState\.I\.(\w+)", s)):
        if not re.search(r"\b%s\b" % m, state_src):
            errors.append("%s: AppState.I.%s does not exist" % (rel(p), m))
    for m in set(re.findall(r"(?<![\w.])p\.(\w+)", s)):
        if m not in pal_members and m not in ("a",):
            errors.append("%s: Pal has no member '%s'" % (rel(p), m))

# enum members
enums = {}
for m in re.finditer(r"enum\s+(\w+)\s*\{([^}]*)\}", code[os.path.join(LIB, "core/models.dart")]):
    enums[m.group(1)] = {x.strip() for x in m.group(2).split(",") if x.strip()}
for p in dart_files:
    for name, members in enums.items():
        for m in set(re.findall(r"\b%s\.(\w+)" % name, code[p])):
            if m not in members:
                errors.append("%s: %s.%s is not an enum value" % (rel(p), name, m))

# ----------------------------------------------------- 6. translation keys
i18n = rd(os.path.join(LIB, "core/i18n.dart"))
fa = i18n[i18n.index("const Map<String, String> _fa"):i18n.index("const Map<String, String> _en")]
en = i18n[i18n.index("const Map<String, String> _en"):]
kf = re.findall(r"^\s+'(\w+)':", fa, re.M)
ke = re.findall(r"^\s+'(\w+)':", en, re.M)
if sorted(kf) != sorted(ke):
    errors.append("translation key mismatch: only fa=%s only en=%s" % (sorted(set(kf) - set(ke)), sorted(set(ke) - set(kf))))
if len(kf) != len(set(kf)) or len(ke) != len(set(ke)):
    errors.append("duplicate translation keys")
used = set()
for p in dart_files:
    used |= set(re.findall(r"(?<![\w.])t\('(\w+)'", src[p]))
for k in sorted(used - set(kf)):
    errors.append("t('%s') used but not defined" % k)
for k in sorted(set(kf) - used):
    warns.append("translation key '%s' is never used" % k)

# ---------------------------------------------------------------- 7. assets
for a in re.findall(r"^\s+- (assets/\S+)", pubspec, re.M):
    if not os.path.exists(os.path.join(ROOT, a)):
        errors.append("pubspec asset missing: " + a)
for a in re.findall(r"Image\.asset\('([^']+)'", "".join(src.values())):
    if not os.path.exists(os.path.join(ROOT, a)):
        errors.append("Image.asset file missing: " + a)

# ---------------------------------------------------------- 8. misc checks
for p in dart_files:
    if re.search(r"\.withOpacity\(", src[p]):
        warns.append("%s uses withOpacity (deprecated)" % rel(p))
    if "print(" in src[p] and "debugPrint" not in src[p]:
        warns.append("%s uses print()" % rel(p))

print("Dart files checked: %d" % len(dart_files))
for w in warns:
    print("  warn:", w)
for e in errors:
    print("  ERROR:", e)
print("RESULT:", "FAILED (%d)" % len(errors) if errors else "OK")
sys.exit(1 if errors else 0)
