import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';

import '../config.dart';
import 'link_parser.dart';
import 'net.dart';

class PoolData {
  PoolData(this.links, this.source, this.updated, {this.tested = false});
  final List<String> links;
  final String source;
  final DateTime? updated;

  /// true when the list comes from the collector (already verified, best first).
  final bool tested;
}

/// Finds servers. Order of attempts:
///  1. collector mirrors (jsDelivr x4, GitHub raw, blunic.ir, custom) in parallel
///  2. public lists + Telegram channels, directly
///  3. last good list saved on the phone
///  4. the list baked into the APK at build time
class PoolService {
  PoolData? _mem;
  DateTime? _memAt;
  final Random _rnd = Random();

  Future<PoolData> load({bool force = false, List<String> custom = const <String>[]}) async {
    final mem = _mem;
    final at = _memAt;
    if (!force && mem != null && at != null &&
        DateTime.now().difference(at) < const Duration(minutes: 20)) {
      return mem;
    }
    PoolData? p = await firstNonNull<PoolData>(
        mirrorUrls(custom).map(_fetchMirror).toList());
    p ??= await _direct(custom);
    if (p != null) {
      _mem = p;
      _memAt = DateTime.now();
      unawaited(_writeCache(p));
      return p;
    }
    if (mem != null) return mem;
    final c = await _readCache();
    if (c != null) {
      _mem = c;
      return c;
    }
    final s = await _readSeed();
    if (s != null) {
      _mem = s;
      return s;
    }
    return PoolData(<String>[], 'none', null);
  }

  Future<void> clear() async {
    _mem = null;
    _memAt = null;
    try {
      final f = await _cacheFile();
      if (await f.exists()) await f.delete();
    } catch (_) {}
  }

  // ---- mirrors ------------------------------------------------------------
  Future<PoolData?> _fetchMirror(String url) async {
    final body = await httpGetText(url, totalSeconds: 14, maxBytes: 3 << 20);
    if (body == null) return null;
    final p = _parsePool(body, _label(url));
    if (p == null || p.links.length < 5) return null;
    return p;
  }

  String _label(String url) {
    try {
      return Uri.parse(url).host;
    } catch (_) {
      return url;
    }
  }

  PoolData? _parsePool(String body, String source) {
    try {
      final j = jsonDecode(body);
      if (j is Map && j['servers'] is List) {
        final links = (j['servers'] as List)
            .whereType<String>()
            .where((s) => kSchemes.any((k) => s.startsWith('$k://')))
            .toList();
        if (links.isEmpty) return null;
        DateTime? up;
        final u = j['updated'];
        if (u is String && u.isNotEmpty) up = DateTime.tryParse(u);
        return PoolData(links, source, up, tested: j['tested'] == 'xray');
      }
    } catch (_) {}
    final links = extractLinks(body);
    return links.isEmpty ? null : PoolData(links, source, null);
  }

  // ---- direct sources -----------------------------------------------------
  Future<List<String>?> _firstText(List<String> urls) async {
    final body = await firstNonNull<String>(
        urls.map((u) => httpGetText(u, totalSeconds: 12, maxBytes: 4 << 20)).toList());
    if (body == null) return null;
    final l = extractLinks(body);
    return l.isEmpty ? null : l;
  }

  Future<List<String>?> _telegram(String channel) async {
    final body = await httpGetText('https://t.me/s/$channel', totalSeconds: 12, maxBytes: 2 << 20);
    if (body == null) return null;
    final l = extractLinks(body);
    return l.isEmpty ? null : l;
  }

  Future<PoolData?> _direct(List<String> custom) async {
    final futures = <Future<List<String>?>>[];
    for (final v in directUrlVariants()) {
      futures.add(_firstText(v));
    }
    for (final u in custom) {
      futures.add(_firstText(<String>[u]));
    }
    for (final ch in kTelegramChannels) {
      futures.add(_telegram(ch));
    }
    final all = <String>{};
    final done = Completer<void>();
    var pending = futures.length;
    for (final f in futures) {
      f.then((l) {
        if (l != null) all.addAll(l);
        if (all.length >= 600 && !done.isCompleted) done.complete();
      }).catchError((Object _) {}).whenComplete(() {
        pending--;
        if (pending == 0 && !done.isCompleted) done.complete();
      });
    }
    final guard = Timer(const Duration(seconds: 24), () {
      if (!done.isCompleted) done.complete();
    });
    await done.future;
    guard.cancel();
    if (all.isEmpty) return null;
    final list = all.toList()..shuffle(_rnd);
    return PoolData(list.take(1500).toList(), 'direct', DateTime.now());
  }

  // ---- cache / seed -------------------------------------------------------
  Future<File> _cacheFile() async {
    final d = await getApplicationSupportDirectory();
    return File('${d.path}/pool_cache.json');
  }

  Future<void> _writeCache(PoolData p) async {
    try {
      final f = await _cacheFile();
      await f.writeAsString(jsonEncode(<String, dynamic>{
        'updated': (p.updated ?? DateTime.now()).toIso8601String(),
        'tested': p.tested ? 'xray' : '',
        'servers': p.links.take(400).toList(),
      }));
    } catch (_) {}
  }

  Future<PoolData?> _readCache() async {
    try {
      final f = await _cacheFile();
      if (!await f.exists()) return null;
      final p = _parsePool(await f.readAsString(), 'cache');
      return p;
    } catch (_) {
      return null;
    }
  }

  Future<PoolData?> _readSeed() async {
    try {
      final s = await rootBundle.loadString('assets/seed_pool.json');
      return _parsePool(s, 'built-in');
    } catch (_) {
      return null;
    }
  }

  // ---- candidate selection -----------------------------------------------
  /// Unseen links ordered so that good ones are tried first but each refresh
  /// still gives different servers.
  List<String> pick(PoolData data, Set<String> exclude, {int limit = 220}) {
    final fresh = <String>[];
    for (final l in data.links) {
      final info = parseLink(l);
      if (info == null || exclude.contains(info.id)) continue;
      fresh.add(l);
    }
    if (data.tested) {
      final head = fresh.take(60).toList()..shuffle(_rnd);
      final tail = fresh.skip(60).toList();
      return <String>[...head, ...tail].take(limit).toList();
    }
    fresh.shuffle(_rnd);
    return fresh.take(limit).toList();
  }
}
