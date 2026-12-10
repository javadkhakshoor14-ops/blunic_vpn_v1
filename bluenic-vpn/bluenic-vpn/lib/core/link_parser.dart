import 'dart:convert';

/// Protocols the Xray core can run.
const List<String> kSchemes = <String>['vless', 'vmess', 'trojan', 'ss'];

final RegExp _linkRe = RegExp(
    r'''(?:vless|vmess|trojan|ss)://[^\s"'<>\\]+''',
    caseSensitive: false);

String fnv1a(String s) {
  var h = 0x811c9dc5;
  for (final c in s.codeUnits) {
    h ^= c;
    h = (h * 0x01000193) & 0xFFFFFFFF;
  }
  return h.toRadixString(16).padLeft(8, '0');
}

String unescapeHtml(String s) => s
    .replaceAll('&amp;', '&')
    .replaceAll('&quot;', '"')
    .replaceAll('&#39;', "'")
    .replaceAll('&lt;', '<')
    .replaceAll('&gt;', '>');

String _normLink(String l) {
  var s = l.trim();
  const tail = '.,;)]}\'`*';
  while (s.isNotEmpty && tail.contains(s[s.length - 1])) {
    s = s.substring(0, s.length - 1);
  }
  final i = s.indexOf('://');
  if (i <= 0) return s;
  return s.substring(0, i).toLowerCase() + s.substring(i);
}

List<int>? _b64(String s) {
  try {
    var t = s.replaceAll(RegExp(r'\s+'), '').replaceAll('-', '+').replaceAll('_', '/');
    while (t.length % 4 != 0) {
      t += '=';
    }
    return base64.decode(t);
  } catch (_) {
    return null;
  }
}

String? decodeB64Text(String s) {
  final b = _b64(s);
  if (b == null) return null;
  return utf8.decode(b, allowMalformed: true);
}

/// Finds every supported proxy link inside [text] (plain, HTML or a base64
/// subscription body).
List<String> extractLinks(String text) {
  final t = unescapeHtml(text);
  var matches = _linkRe.allMatches(t).map((m) => m.group(0)!).toList();
  if (matches.isEmpty) {
    final cut = t.length > 8 * 1024 * 1024 ? t.substring(0, 8 * 1024 * 1024) : t;
    final dec = decodeB64Text(cut);
    if (dec != null) {
      matches = _linkRe.allMatches(unescapeHtml(dec)).map((m) => m.group(0)!).toList();
    }
  }
  final seen = <String>{};
  final out = <String>[];
  for (final m in matches) {
    final n = _normLink(m);
    if (seen.add(n)) out.add(n);
  }
  return out;
}

class LinkInfo {
  LinkInfo({
    required this.link,
    required this.scheme,
    required this.name,
    required this.host,
    required this.port,
    required this.net,
    required this.security,
  });

  final String link;
  final String scheme;
  final String name;
  final String host;
  final int port;
  final String net;
  final String security;

  /// Stable short id (ignores the display name).
  String get id => fnv1a(scheme == 'vmess' ? link : link.split('#').first);
  String get title => name.isNotEmpty ? name : '$host:$port';
  String get protoLabel => scheme == 'ss' ? 'SS' : scheme.toUpperCase();
}

class _HP {
  _HP(this.host, this.port);
  final String host;
  final int port;
}

String _decode(String s) {
  try {
    return Uri.decodeComponent(s.replaceAll('+', ' ')).trim();
  } catch (_) {
    return s.trim();
  }
}

Map<String, String> _query(String q) {
  final m = <String, String>{};
  for (final part in q.split('&')) {
    if (part.isEmpty) continue;
    final i = part.indexOf('=');
    final k = i < 0 ? part : part.substring(0, i);
    final v = i < 0 ? '' : part.substring(i + 1);
    m[_decode(k)] = _decode(v);
  }
  return m;
}

_HP? _hostPort(String input) {
  var s = input.trim();
  while (s.endsWith('/')) {
    s = s.substring(0, s.length - 1);
  }
  String host;
  String ps;
  if (s.startsWith('[')) {
    final e = s.indexOf(']');
    if (e < 0) return null;
    host = s.substring(1, e);
    final rest = s.substring(e + 1);
    if (!rest.startsWith(':')) return null;
    ps = rest.substring(1);
  } else {
    final c = s.lastIndexOf(':');
    if (c <= 0) return null;
    host = s.substring(0, c);
    ps = s.substring(c + 1);
  }
  final port = int.tryParse(ps);
  if (port == null || port < 1 || port > 65535 || host.isEmpty) return null;
  return _HP(host, port);
}

/// Parses display data (name, host, port...) from a share link. Returns null
/// for anything invalid or unsupported.
LinkInfo? parseLink(String raw) {
  try {
    final link = _normLink(raw);
    final i = link.indexOf('://');
    if (i <= 0) return null;
    final scheme = link.substring(0, i);
    if (!kSchemes.contains(scheme)) return null;
    if (scheme == 'vmess') return _parseVmess(link);
    if (scheme == 'ss') return _parseSs(link);
    return _parseUrlStyle(scheme, link);
  } catch (_) {
    return null;
  }
}

LinkInfo? _parseUrlStyle(String scheme, String link) {
  var rest = link.substring(scheme.length + 3);
  var frag = '';
  final h = rest.indexOf('#');
  if (h >= 0) {
    frag = rest.substring(h + 1);
    rest = rest.substring(0, h);
  }
  var query = '';
  final q = rest.indexOf('?');
  if (q >= 0) {
    query = rest.substring(q + 1);
    rest = rest.substring(0, q);
  }
  final at = rest.lastIndexOf('@');
  if (at <= 0) return null;
  final hp = _hostPort(rest.substring(at + 1));
  if (hp == null) return null;
  final params = _query(query);
  return LinkInfo(
    link: link,
    scheme: scheme,
    name: _decode(frag),
    host: hp.host,
    port: hp.port,
    net: params['type'] ?? 'tcp',
    security: params['security'] ?? (scheme == 'trojan' ? 'tls' : 'none'),
  );
}

LinkInfo? _parseVmess(String link) {
  var body = link.substring(8);
  final h = body.indexOf('#');
  if (h >= 0) body = body.substring(0, h);
  final q = body.indexOf('?');
  if (q >= 0) body = body.substring(0, q);
  final txt = decodeB64Text(body);
  if (txt != null && txt.trimLeft().startsWith('{')) {
    final js = jsonDecode(txt);
    if (js is Map) {
      final host = '${js['add'] ?? ''}'.trim();
      final port = int.tryParse('${js['port'] ?? ''}');
      final id = '${js['id'] ?? ''}'.trim();
      if (host.isEmpty || id.isEmpty || port == null || port < 1 || port > 65535) {
        return null;
      }
      final tls = '${js['tls'] ?? ''}'.toLowerCase();
      return LinkInfo(
        link: link,
        scheme: 'vmess',
        name: '${js['ps'] ?? ''}'.trim(),
        host: host,
        port: port,
        net: '${js['net'] ?? 'tcp'}',
        security: (tls == 'tls' || tls == '1' || tls == 'true') ? 'tls' : 'none',
      );
    }
    return null;
  }
  if (link.contains('@')) return _parseUrlStyle('vmess', link);
  return null;
}

LinkInfo? _parseSs(String link) {
  var rest = link.substring(5);
  var frag = '';
  final h = rest.indexOf('#');
  if (h >= 0) {
    frag = rest.substring(h + 1);
    rest = rest.substring(0, h);
  }
  final q = rest.indexOf('?');
  if (q >= 0) {
    if (rest.substring(q + 1).toLowerCase().contains('plugin')) return null;
    rest = rest.substring(0, q);
  }
  while (rest.endsWith('/')) {
    rest = rest.substring(0, rest.length - 1);
  }
  String hostport;
  final at = rest.lastIndexOf('@');
  if (at >= 0) {
    hostport = rest.substring(at + 1);
  } else {
    final dec = decodeB64Text(rest);
    if (dec == null) return null;
    final a = dec.lastIndexOf('@');
    if (a < 0) return null;
    hostport = dec.substring(a + 1);
  }
  final hp = _hostPort(hostport);
  if (hp == null) return null;
  return LinkInfo(
    link: link,
    scheme: 'ss',
    name: _decode(frag),
    host: hp.host,
    port: hp.port,
    net: 'tcp',
    security: 'none',
  );
}

/// "🇩🇪" in a server name -> "DE".
String? flagCodeFromText(String s) {
  final r = s.runes.toList();
  for (var i = 0; i + 1 < r.length; i++) {
    if (r[i] >= 0x1F1E6 && r[i] <= 0x1F1FF && r[i + 1] >= 0x1F1E6 && r[i + 1] <= 0x1F1FF) {
      return String.fromCharCodes(<int>[r[i] - 0x1F1E6 + 65, r[i + 1] - 0x1F1E6 + 65]);
    }
  }
  return null;
}

String flagEmoji(String? cc) {
  if (cc == null || cc.length != 2) return '🌐';
  final u = cc.toUpperCase();
  final a = u.codeUnitAt(0);
  final b = u.codeUnitAt(1);
  if (a < 65 || a > 90 || b < 65 || b > 90) return '🌐';
  return String.fromCharCodes(<int>[0x1F1E6 + a - 65, 0x1F1E6 + b - 65]);
}
