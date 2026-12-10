import 'dart:io';

import 'core_service.dart';
import 'link_parser.dart';

class PingService {
  PingService(this.core);

  final CoreService core;
  int _coreErrors = 0;
  bool _coreBroken = false;

  /// TCP connect time in ms, -1 when the port is unreachable.
  Future<int> tcp(String host, int port, {int timeoutMs = 3500}) async {
    final sw = Stopwatch()..start();
    try {
      final s = await Socket.connect(host, port, timeout: Duration(milliseconds: timeoutMs));
      s.destroy();
      final ms = sw.elapsedMilliseconds;
      return ms < 1 ? 1 : ms;
    } catch (_) {
      return -1;
    }
  }

  /// Quick TCP pre-check followed by a real end-to-end delay through the core.
  /// Returns ms (> 0) or -1.
  Future<int> full(LinkInfo info) async {
    final t = await tcp(info.host, info.port);
    if (t < 0) return -1;
    if (_coreBroken) return t;
    try {
      final ms = await core
          .delay(info.link)
          .timeout(const Duration(seconds: 9), onTimeout: () => -1);
      _coreErrors = 0;
      return ms;
    } catch (_) {
      _coreErrors++;
      if (_coreErrors >= 3) _coreBroken = true;
      return t;
    }
  }
}
