import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config.dart';
import 'core_service.dart';
import 'geo_service.dart';
import 'i18n.dart';
import 'link_parser.dart';
import 'models.dart';
import 'native.dart';
import 'net.dart';
import 'ping_service.dart';
import 'pool_service.dart';

final GlobalKey<ScaffoldMessengerState> messengerKey = GlobalKey<ScaffoldMessengerState>();

/// Single source of truth for the whole app.
class AppState extends ChangeNotifier {
  AppState._();
  static final AppState I = AppState._();

  // services
  final CoreService core = CoreService();
  late final PingService pinger = PingService(core);
  final GeoService geo = GeoService();
  final PoolService pool = PoolService();
  SharedPreferences? _sp;
  bool ready = false;

  // settings
  String lang = 'fa';
  ThemeMode themeMode = ThemeMode.dark;
  bool autoConnect = false;
  bool autoSwitch = true;
  Set<String> excluded = <String>{};
  List<String> customSources = <String>[];

  // servers
  List<ServerItem> servers = <ServerItem>[];
  List<ServerItem> manual = <ServerItem>[];
  ServerItem? selected;
  Probe? probe;
  final Set<String> _seen = <String>{};
  bool refreshing = false;
  bool retesting = false;
  int foundNow = 0;
  int needNow = 0;
  String? listNotice;
  String poolSource = '';
  DateTime? poolUpdated;
  int serversTab = 0;
  Future<void>? _refreshFuture;

  // connection
  ConnState conn = ConnState.disconnected;
  String duration = '00:00:00';
  int downSpeed = 0;
  int upSpeed = 0;
  int? liveMs;
  bool deadBanner = false;
  bool finding = false;
  Timer? _watchdog;
  Timer? _health;
  DateTime _startedAt = DateTime.fromMillisecondsSinceEpoch(0);
  bool _userStop = false;
  int _attempts = 0;
  int _failStreak = 0;
  final Set<String> _tried = <String>{};

  /// Set by the shell so any code can switch the visible page (0,1,2).
  void Function(int page)? navigate;

  void notify() => notifyListeners();

  // ---------------------------------------------------------------- toast
  void toast(String msg, {String? action, VoidCallback? onAction}) {
    final m = messengerKey.currentState;
    if (m == null) return;
    m.hideCurrentSnackBar();
    m.showSnackBar(SnackBar(
      content: Text(msg),
      behavior: SnackBarBehavior.floating,
      margin: const EdgeInsets.fromLTRB(16, 0, 16, 96),
      duration: const Duration(seconds: 3),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      action: action == null ? null : SnackBarAction(label: action, onPressed: onAction ?? () {}),
    ));
  }

  // ----------------------------------------------------------------- init
  /// Reads language + theme before the first frame so the splash screen
  /// already shows the right language.
  Future<void> preload() async {
    try {
      final sp = _sp ?? await SharedPreferences.getInstance();
      _sp = sp;
      lang = sp.getString('lang') ?? 'fa';
      L.lang = lang;
      themeMode = _themeFrom(sp.getString('theme'));
    } catch (_) {}
  }

  Future<void> init() async {
    if (ready) return;
    final sp = _sp ?? await SharedPreferences.getInstance();
    _sp = sp;
    lang = sp.getString('lang') ?? 'fa';
    L.lang = lang;
    themeMode = _themeFrom(sp.getString('theme'));
    autoConnect = sp.getBool('autoConnect') ?? false;
    autoSwitch = sp.getBool('autoSwitch') ?? true;
    excluded = (sp.getStringList('excluded') ?? <String>[]).toSet();
    customSources = sp.getStringList('custom') ?? <String>[];
    _seen.addAll(sp.getStringList('seen') ?? <String>[]);
    servers = _loadList(sp.getString('servers'), false);
    manual = _loadList(sp.getString('manual'), true);
    final sel = sp.getString('selected');
    if (sel != null) {
      selected = _findByLink(sel);
      if (selected == null) {
        final info = parseLink(sel);
        if (info != null) selected = ServerItem(info);
      }
    }
    core.onStatus = _onCore;
    await core.init();
    ready = true;
    notify();
    unawaited(_postInit());
  }

  Future<void> _postInit() async {
    try {
      final sp = _sp;
      if (sp != null && !(sp.getBool('notifAsked') ?? false)) {
        await Native.requestNotifications();
        await sp.setBool('notifAsked', true);
      }
    } catch (_) {}
    if (selected != null) unawaited(probeSelected());
    if (servers.isNotEmpty) {
      unawaited(retest(servers));
    } else {
      await refreshServers();
    }
    if (autoConnect && conn == ConnState.disconnected) unawaited(connect());
  }

  ThemeMode _themeFrom(String? s) {
    switch (s) {
      case 'light':
        return ThemeMode.light;
      case 'system':
        return ThemeMode.system;
      default:
        return ThemeMode.dark;
    }
  }

  List<ServerItem> _loadList(String? raw, bool isManual) {
    if (raw == null) return <ServerItem>[];
    try {
      final j = jsonDecode(raw);
      if (j is List) {
        return j
            .map((e) => ServerItem.fromJson(e, manual: isManual))
            .whereType<ServerItem>()
            .toList();
      }
    } catch (_) {}
    return <ServerItem>[];
  }

  ServerItem? _findByLink(String link) {
    for (final s in servers) {
      if (s.link == link) return s;
    }
    for (final s in manual) {
      if (s.link == link) return s;
    }
    return null;
  }

  void _saveLists() {
    final sp = _sp;
    if (sp == null) return;
    sp.setString('servers', jsonEncode(servers.map((e) => e.toJson()).toList()));
    sp.setString('manual', jsonEncode(manual.map((e) => e.toJson()).toList()));
    final seen = _seen.toList();
    sp.setStringList('seen', seen.length > 800 ? seen.sublist(seen.length - 800) : seen);
  }

  // ------------------------------------------------------------- settings
  Future<void> setLang(String l) async {
    lang = l;
    L.lang = l;
    await _sp?.setString('lang', l);
    notify();
  }

  Future<void> setTheme(ThemeMode m) async {
    themeMode = m;
    await _sp?.setString('theme', m == ThemeMode.light ? 'light' : (m == ThemeMode.system ? 'system' : 'dark'));
    notify();
  }

  Future<void> setAutoConnect(bool v) async {
    autoConnect = v;
    await _sp?.setBool('autoConnect', v);
    notify();
  }

  Future<void> setAutoSwitch(bool v) async {
    autoSwitch = v;
    await _sp?.setBool('autoSwitch', v);
    notify();
  }

  Future<void> setExcluded(Set<String> s) async {
    final changed = s.length != excluded.length || !s.containsAll(excluded);
    excluded = s;
    await _sp?.setStringList('excluded', s.toList());
    if (changed && conn != ConnState.disconnected) toast(t('apps_reconnect'));
    notify();
  }

  Future<void> setCustomSources(List<String> l) async {
    customSources = l;
    await _sp?.setStringList('custom', l);
    notify();
  }

  Future<void> clearCache() async {
    await pool.clear();
    _seen.clear();
    _saveLists();
    toast(t('cache_cleared'));
    notify();
  }

  String ago(DateTime d) {
    final diff = DateTime.now().difference(d);
    if (diff.inMinutes < 1) return t('ago_now');
    if (diff.inMinutes < 60) return t('ago_min', <String, String>{'n': '${diff.inMinutes}'});
    if (diff.inHours < 24) return t('ago_hour', <String, String>{'n': '${diff.inHours}'});
    return t('ago_day', <String, String>{'n': '${diff.inDays}'});
  }

  // ------------------------------------------------------ server list ops
  void _sortServers() {
    servers.sort((a, b) {
      final ao = a.ping == PingState.ok;
      final bo = b.ping == PingState.ok;
      if (ao && bo) return a.ms.compareTo(b.ms);
      if (ao) return -1;
      if (bo) return 1;
      return 0;
    });
  }

  void toggleLock(ServerItem s) {
    s.locked = !s.locked;
    _saveLists();
    notify();
  }

  Future<void> refreshServers() {
    return _refreshFuture ??= _refresh().whenComplete(() => _refreshFuture = null);
  }

  Future<void> _refresh() async {
    final locked = servers.where((e) => e.locked).toList();
    final need = kListSize - locked.length;
    if (need <= 0) {
      toast(t('srv_all_locked'));
      return;
    }
    refreshing = true;
    foundNow = 0;
    needNow = need;
    listNotice = null;
    notify();
    try {
      if (conn != ConnState.disconnected) {
        await disconnect();
        toast(t('disc_for_refresh'));
      }
      servers = locked;
      notify();
      final data = await pool.load(custom: customSources);
      poolSource = data.source;
      poolUpdated = data.updated ?? DateTime.now();
      if (data.links.isEmpty) {
        listNotice = t('srv_no_source');
        return;
      }
      final keep = servers.map((e) => e.id).toSet();
      var cands = pool.pick(data, <String>{..._seen, ...keep});
      if (cands.length < need * 2) {
        _seen.clear();
        cands = pool.pick(data, keep);
      }
      await _fill(cands, need);
      if (foundNow < need) {
        listNotice = t('srv_partial', <String, String>{'n': '${servers.length}'});
      }
    } catch (_) {
      listNotice = t('srv_no_source');
    } finally {
      refreshing = false;
      _saveLists();
      notify();
    }
  }

  Future<void> _fill(List<String> cands, int need) async {
    var idx = 0;
    final sw = Stopwatch()..start();
    Future<void> worker() async {
      while (foundNow < need && sw.elapsed.inSeconds < kRefreshBudgetSeconds) {
        if (idx >= cands.length) return;
        final link = cands[idx++];
        final info = parseLink(link);
        if (info == null) continue;
        _seen.add(info.id);
        final ms = await pinger.full(info);
        if (ms > 0 && ms < kMaxPingMs && foundNow < need) {
          final it = ServerItem(info);
          it.ping = PingState.ok;
          it.ms = ms;
          servers.add(it);
          foundNow++;
          _sortServers();
          notify();
        }
      }
    }

    await Future.wait(List<Future<void>>.generate(kTestConcurrency, (_) => worker()));
  }

  /// Re-measures the ping of [items] (VPN must be off for accurate numbers).
  Future<void> retest(List<ServerItem> items) async {
    if (retesting || items.isEmpty) return;
    if (conn != ConnState.disconnected) {
      toast(t('retest_connected'));
      return;
    }
    retesting = true;
    final list = List<ServerItem>.of(items);
    for (final it in list) {
      it.ping = PingState.testing;
    }
    notify();
    var idx = 0;
    Future<void> worker() async {
      while (idx < list.length) {
        final it = list[idx++];
        final ms = await pinger.full(it.info);
        final ok = ms > 0 && ms < kMaxPingMs;
        it.ping = ok ? PingState.ok : PingState.fail;
        it.ms = ok ? ms : 0;
        notify();
      }
    }

    try {
      await Future.wait(List<Future<void>>.generate(kTestConcurrency, (_) => worker()));
    } finally {
      retesting = false;
      _sortServers();
      notify();
    }
  }

  // --------------------------------------------------------------- manual
  /// Adds servers found in [text] (links, base64 list or subscription URL).
  Future<int> importText(String text) async {
    var links = extractLinks(text);
    if (links.isEmpty) {
      final urls = RegExp(r'https?://[^\s"<>]+')
          .allMatches(text)
          .map((m) => m.group(0)!)
          .take(3)
          .toList();
      for (final u in urls) {
        final body = await httpGetText(u, totalSeconds: 20, maxBytes: 6 << 20);
        if (body != null) {
          links = extractLinks(body);
          if (links.isNotEmpty) break;
        }
      }
    }
    final have = manual.map((e) => e.id).toSet();
    final added = <ServerItem>[];
    for (final l in links.take(300)) {
      final info = parseLink(l);
      if (info == null || !have.add(info.id)) continue;
      added.add(ServerItem(info, manual: true));
    }
    if (added.isEmpty) return 0;
    manual.insertAll(0, added);
    _saveLists();
    notify();
    unawaited(retest(added));
    return added.length;
  }

  Future<void> importAndReport(String text) async {
    final n = await importText(text);
    if (n > 0) {
      toast(t('man_added', <String, String>{'n': '$n'}));
    } else {
      toast(t('man_none'));
    }
  }

  void removeManual(ServerItem s) {
    manual.removeWhere((e) => e.id == s.id);
    _saveLists();
    notify();
  }

  /// Text shared into the app from another app (share sheet / opened file).
  Future<void> handleShared(String text) async {
    serversTab = 1;
    navigate?.call(2);
    notify();
    await importAndReport(text);
  }

  // ------------------------------------------------------------ selection
  Future<void> selectServer(ServerItem s, {bool quiet = false}) async {
    final wasOn = conn != ConnState.disconnected;
    selected = s;
    _sp?.setString('selected', s.link);
    deadBanner = false;
    _tried.clear();
    _attempts = 0;
    notify();
    unawaited(probeSelected());
    if (wasOn) {
      await disconnect();
      await connect();
    } else if (!quiet) {
      toast(t('toast_selected'), action: t('toast_go'), onAction: () => navigate?.call(1));
    }
  }

  /// Resolves the IP, looks up the country and measures the ping of the
  /// selected server, publishing every piece as soon as it is known.
  Future<void> probeSelected() async {
    final s = selected;
    if (s == null) return;
    final pr = Probe(s.id);
    probe = pr;
    notify();

    Future<void> geoPart() async {
      String? ip;
      try {
        ip = await geo.resolve(s.info.host);
        if (probe != pr) return;
        pr.ip = ip;
        notify();
        final g = ip == null ? null : await geo.lookup(ip);
        if (probe != pr) return;
        pr.cc = g?.cc ?? flagCodeFromText(s.info.name);
        pr.country = g?.country;
        pr.city = g?.city;
      } catch (_) {
        pr.cc ??= flagCodeFromText(s.info.name);
      } finally {
        pr.geoDone = true;
        if (probe == pr) notify();
      }
    }

    Future<void> pingPart() async {
      int ms = -1;
      try {
        if (conn == ConnState.connected && selected == s) {
          ms = await core.connectedDelay();
        } else {
          ms = await pinger.full(s.info);
        }
      } catch (_) {}
      if (probe != pr) return;
      pr.ms = ms;
      pr.pingDone = true;
      final ok = ms > 0 && ms < kMaxPingMs;
      s.ping = ok ? PingState.ok : PingState.fail;
      s.ms = ok ? ms : 0;
      notify();
    }

    await Future.wait(<Future<void>>[geoPart(), pingPart()]);
  }

  // ----------------------------------------------------------- connection
  Future<void> toggle() async {
    if (finding) return;
    if (conn == ConnState.disconnected) {
      _attempts = 0;
      _tried.clear();
      await connect();
    } else {
      await disconnect();
    }
  }

  ServerItem? _bestOk() {
    final l = <ServerItem>[...servers, ...manual]
        .where((e) => e.ping == PingState.ok && !_tried.contains(e.id))
        .toList();
    if (l.isEmpty) return null;
    l.sort((a, b) => a.ms.compareTo(b.ms));
    return l.first;
  }

  Future<ServerItem?> _autoPick() async {
    var best = _bestOk();
    if (best == null) {
      await refreshServers();
      best = _bestOk();
    }
    if (best != null) {
      selected = best;
      _sp?.setString('selected', best.link);
      unawaited(probeSelected());
    }
    return best;
  }

  Future<void> connect() async {
    if (conn != ConnState.disconnected || finding) return;
    finding = true;
    notify();
    ServerItem? s;
    try {
      final rf = _refreshFuture;
      if (rf != null) await rf;
      s = selected ?? await _autoPick();
    } finally {
      finding = false;
      notify();
    }
    if (s == null) {
      toast(t('no_server'));
      return;
    }
    await _start(s);
  }

  Future<void> _start(ServerItem s) async {
    _userStop = false;
    deadBanner = false;
    final ok = await core.requestPermission();
    if (!ok) {
      toast(t('perm_denied'));
      return;
    }
    conn = ConnState.connecting;
    duration = '00:00:00';
    _startedAt = DateTime.now();
    notify();
    _watchdog?.cancel();
    _watchdog = Timer(const Duration(seconds: 30), _onConnectTimeout);
    try {
      await core.start(s.link, s.info.title.length > 40 ? s.info.title.substring(0, 40) : s.info.title,
          excluded.toList());
    } catch (_) {
      _watchdog?.cancel();
      conn = ConnState.disconnected;
      toast(t('conn_fail'));
      notify();
    }
  }

  Future<void> disconnect() async {
    _userStop = true;
    _watchdog?.cancel();
    _health?.cancel();
    await core.stop();
    conn = ConnState.disconnected;
    duration = '00:00:00';
    downSpeed = 0;
    upSpeed = 0;
    liveMs = null;
    deadBanner = false;
    final pr = probe;
    if (pr != null) {
      pr.exitIp = null;
      pr.exitCc = null;
      pr.exitCountry = null;
    }
    notify();
  }

  Future<void> _onConnectTimeout() async {
    if (conn == ConnState.connected) return;
    await disconnect();
    toast(t('conn_fail'));
    if (autoSwitch) await _failover();
  }

  /// Moves to the next best working server (max 3 tries per user action).
  Future<void> _failover() async {
    if (_attempts >= 3) {
      _attempts = 0;
      toast(t('no_more'));
      return;
    }
    _attempts++;
    final cur = selected;
    if (cur != null) _tried.add(cur.id);
    final next = _bestOk();
    if (next == null) {
      toast(t('no_more'));
      return;
    }
    selected = next;
    _sp?.setString('selected', next.link);
    unawaited(probeSelected());
    toast(t('switching', <String, String>{'n': next.info.title}));
    await disconnect();
    await _start(next);
  }

  Future<void> switchNow() async {
    deadBanner = false;
    notify();
    await _failover();
  }

  void _onCore(CoreStatus st) {
    duration = st.duration;
    downSpeed = st.downSpeed;
    upSpeed = st.upSpeed;
    final s = st.state.toUpperCase();
    ConnState? next;
    if (s.startsWith('DISCONNECT')) {
      next = ConnState.disconnected;
    } else if (s == 'CONNECTED') {
      next = ConnState.connected;
    } else if (s.startsWith('CONNECTING')) {
      next = ConnState.connecting;
    }
    if (next != null && next != conn) {
      // A "disconnected" echo right after we started is not a failure.
      final fresh = DateTime.now().difference(_startedAt) < const Duration(seconds: 3);
      if (!(next == ConnState.disconnected && conn == ConnState.connecting && fresh)) {
        final prev = conn;
        conn = next;
        if (next == ConnState.connected) {
          _onConnected();
        } else if (next == ConnState.disconnected) {
          _onDisconnected(prev);
        }
      }
    }
    notify();
  }

  void _onConnected() {
    _watchdog?.cancel();
    _failStreak = 0;
    _health?.cancel();
    _health = Timer.periodic(const Duration(seconds: 10), (_) => _verify());
    Timer(const Duration(seconds: 3), _verify);
    Timer(const Duration(seconds: 2), _loadExit);
  }

  void _onDisconnected(ConnState prev) {
    _watchdog?.cancel();
    _health?.cancel();
    liveMs = null;
    duration = '00:00:00';
    downSpeed = 0;
    upSpeed = 0;
    if (prev == ConnState.connecting && !_userStop) {
      toast(t('conn_fail'));
      if (autoSwitch) unawaited(_failover());
    }
  }

  Future<void> _verify() async {
    if (conn != ConnState.connected) return;
    final ms = await core.connectedDelay();
    if (conn != ConnState.connected) return;
    if (ms > 0) {
      _failStreak = 0;
      _attempts = 0;
      liveMs = ms;
      deadBanner = false;
    } else {
      _failStreak++;
      if (_failStreak >= 2) {
        liveMs = null;
        if (autoSwitch) {
          _failStreak = 0;
          unawaited(_failover());
        } else {
          deadBanner = true;
        }
      }
    }
    notify();
  }

  Future<void> _loadExit() async {
    if (conn != ConnState.connected) return;
    final pr = probe;
    if (pr == null) return;
    final g = await geo.lookup(null);
    if (g == null || conn != ConnState.connected || probe != pr) return;
    pr.exitIp = g.ip;
    pr.exitCc = g.cc;
    pr.exitCountry = g.country;
    notify();
  }
}
