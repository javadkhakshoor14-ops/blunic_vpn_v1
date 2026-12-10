import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

/// GET a URL as text. Returns null on any failure. [totalSeconds] is a hard cap
/// for the whole request (connect + headers + body).
Future<String?> httpGetText(
  String url, {
  int totalSeconds = 15,
  int maxBytes = 4 << 20,
}) async {
  final client = HttpClient()
    ..connectionTimeout = const Duration(seconds: 8)
    ..autoUncompress = true
    ..userAgent = 'Mozilla/5.0 (Linux; Android 13) AppleWebKit/537.36 Chrome/120 Mobile Safari/537.36';
  Timer? guard;
  try {
    guard = Timer(Duration(seconds: totalSeconds), () => client.close(force: true));
    final req = await client.getUrl(Uri.parse(url));
    final resp = await req.close();
    if (resp.statusCode != 200) {
      await resp.drain<void>();
      return null;
    }
    final b = BytesBuilder(copy: false);
    await for (final chunk in resp) {
      b.add(chunk);
      if (b.length > maxBytes) break;
    }
    return utf8.decode(b.takeBytes(), allowMalformed: true);
  } catch (_) {
    return null;
  } finally {
    guard?.cancel();
    client.close(force: true);
  }
}

/// Completes with the first non-null result, or null when all futures finish
/// without one. The remaining futures keep running in the background.
Future<T?> firstNonNull<T>(List<Future<T?>> futures) {
  final c = Completer<T?>();
  var pending = futures.length;
  if (pending == 0) c.complete(null);
  for (final f in futures) {
    () async {
      try {
        final v = await f;
        if (v != null && !c.isCompleted) c.complete(v);
      } catch (_) {
        // ignore individual failures
      } finally {
        pending--;
        if (pending == 0 && !c.isCompleted) c.complete(null);
      }
    }();
  }
  return c.future;
}

bool isIpv4(String s) {
  final p = s.split('.');
  if (p.length != 4) return false;
  for (final x in p) {
    final n = int.tryParse(x);
    if (n == null || n < 0 || n > 255) return false;
  }
  return true;
}

bool isIpLiteral(String s) => isIpv4(s) || s.contains(':');

bool isPrivateIp(String ip) {
  if (!isIpv4(ip)) return ip == '::1' || ip.toLowerCase().startsWith('fe80');
  final p = ip.split('.').map(int.parse).toList();
  if (p[0] == 10 || p[0] == 127 || p[0] == 0) return true;
  if (p[0] == 192 && p[1] == 168) return true;
  if (p[0] == 169 && p[1] == 254) return true;
  if (p[0] == 172 && p[1] >= 16 && p[1] <= 31) return true;
  return false;
}
