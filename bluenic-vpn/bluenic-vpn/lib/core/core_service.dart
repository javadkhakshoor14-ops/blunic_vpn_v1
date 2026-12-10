import 'package:flutter_v2ray/flutter_v2ray.dart';

class CoreStatus {
  CoreStatus({
    required this.state,
    this.duration = '00:00:00',
    this.upSpeed = 0,
    this.downSpeed = 0,
  });

  final String state;
  final String duration;
  final int upSpeed;
  final int downSpeed;
}

int _int(dynamic v) {
  if (v is int) return v;
  if (v is double) return v.toInt();
  return int.tryParse('$v') ?? 0;
}

/// The ONLY file that talks to the flutter_v2ray plugin. Calls go through
/// `dynamic` so a small API difference between plugin versions cannot break
/// compilation; it degrades gracefully at runtime instead.
class CoreService {
  CoreService() {
    _v2 = FlutterV2ray(onStatusChanged: _handle);
  }

  late final FlutterV2ray _v2;
  void Function(CoreStatus status)? onStatus;
  bool _inited = false;
  final Map<String, String> _cfg = <String, String>{};

  void _handle(dynamic s) {
    try {
      final dynamic d = s;
      onStatus?.call(CoreStatus(
        state: '${d.state}',
        duration: '${d.duration}',
        upSpeed: _int(d.uploadSpeed),
        downSpeed: _int(d.downloadSpeed),
      ));
    } catch (_) {}
  }

  Future<void> init() async {
    if (_inited) return;
    try {
      final dynamic v = _v2;
      await v.initializeV2Ray();
      _inited = true;
    } catch (_) {}
  }

  Future<bool> requestPermission() async {
    try {
      final dynamic v = _v2;
      final dynamic r = await v.requestPermission();
      return r == true;
    } catch (_) {
      return false;
    }
  }

  /// Full Xray JSON for a share link, or null when the plugin cannot parse it.
  String? _config(String link) {
    final cached = _cfg[link];
    if (cached != null) return cached;
    try {
      final dynamic p = FlutterV2ray.parseFromURL(link);
      final dynamic full = p.getFullConfiguration();
      if (full is String && full.isNotEmpty) {
        if (_cfg.length > 400) _cfg.clear();
        _cfg[link] = full;
        return full;
      }
    } catch (_) {}
    return null;
  }

  Future<void> start(String link, String remark, List<String> bypassApps) async {
    final cfg = _config(link);
    if (cfg == null) throw StateError('unsupported link');
    final dynamic v = _v2;
    final List<String>? blocked = bypassApps.isEmpty ? null : bypassApps;
    try {
      await v.startV2Ray(
        remark: remark,
        config: cfg,
        proxyOnly: false,
        bypassSubnets: null,
        notificationDisconnectButtonName: 'DISCONNECT',
        blockedApps: blocked,
      );
    } on NoSuchMethodError {
      await v.startV2Ray(
        remark: remark,
        config: cfg,
        proxyOnly: false,
        bypassSubnets: null,
        notificationDisconnectButtonName: 'DISCONNECT',
      );
    }
  }

  Future<void> stop() async {
    try {
      final dynamic v = _v2;
      await v.stopV2Ray();
    } catch (_) {}
  }

  /// Real delay through the proxy in ms, -1 when it fails.
  Future<int> delay(String link) async {
    final cfg = _config(link);
    if (cfg == null) return -1;
    final dynamic v = _v2;
    final dynamic r = await v.getServerDelay(config: cfg);
    return r is int ? r : -1;
  }

  /// Delay of the server that is currently connected, -1 on failure.
  Future<int> connectedDelay() async {
    try {
      final dynamic v = _v2;
      final dynamic r = await v.getConnectedServerDelay();
      return r is int ? r : -1;
    } catch (_) {
      return -1;
    }
  }
}
