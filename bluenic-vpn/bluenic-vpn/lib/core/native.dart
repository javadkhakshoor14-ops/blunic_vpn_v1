import 'dart:typed_data';

import 'package:flutter/services.dart';

class AppEntry {
  AppEntry(this.name, this.pkg, this.system);
  final String name;
  final String pkg;
  final bool system;
}

/// Bridge to MainActivity.kt (installed apps, shared text, intents).
class Native {
  static const MethodChannel _c = MethodChannel('ir.blunic.bluenic/native');
  static final Map<String, Future<Uint8List?>> _icons = <String, Future<Uint8List?>>{};

  static Future<List<AppEntry>> listApps() async {
    try {
      final r = await _c.invokeMethod<List<dynamic>>('listApps');
      final out = <AppEntry>[];
      for (final e in r ?? <dynamic>[]) {
        if (e is Map) {
          out.add(AppEntry('${e['name']}', '${e['pkg']}', e['system'] == true));
        }
      }
      return out;
    } catch (_) {
      return <AppEntry>[];
    }
  }

  static Future<Uint8List?> appIcon(String pkg) {
    return _icons.putIfAbsent(pkg, () async {
      try {
        return await _c.invokeMethod<Uint8List>('appIcon', <String, dynamic>{'pkg': pkg});
      } catch (_) {
        return null;
      }
    });
  }

  static Future<String?> takeShared() async {
    try {
      return await _c.invokeMethod<String>('takeShared');
    } catch (_) {
      return null;
    }
  }

  static void listenShared(void Function() onShared) {
    _c.setMethodCallHandler((MethodCall call) async {
      if (call.method == 'sharedAvailable') onShared();
      return null;
    });
  }

  static Future<void> openUrl(String url) async {
    try {
      await _c.invokeMethod<void>('openUrl', <String, dynamic>{'url': url});
    } catch (_) {}
  }

  static Future<void> openVpnSettings() async {
    try {
      await _c.invokeMethod<void>('openVpnSettings');
    } catch (_) {}
  }

  static Future<void> requestNotifications() async {
    try {
      await _c.invokeMethod<void>('requestNotifications');
    } catch (_) {}
  }
}
