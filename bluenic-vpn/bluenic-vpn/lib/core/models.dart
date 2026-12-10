import 'link_parser.dart';

enum ConnState { disconnected, connecting, connected }

enum PingState { idle, testing, ok, fail }

class ServerItem {
  ServerItem(this.info, {this.locked = false, this.manual = false});

  final LinkInfo info;
  bool locked;
  bool manual;
  PingState ping = PingState.idle;
  int ms = 0;

  String get link => info.link;
  String get id => info.id;

  Map<String, dynamic> toJson() => <String, dynamic>{'l': info.link, 'k': locked, 'm': manual};

  static ServerItem? fromJson(dynamic j, {bool manual = false}) {
    if (j is! Map) return null;
    final l = j['l'];
    if (l is! String) return null;
    final info = parseLink(l);
    if (info == null) return null;
    return ServerItem(info, locked: j['k'] == true, manual: manual);
  }
}

/// Live information about the currently selected server.
class Probe {
  Probe(this.id);

  final String id;
  String? ip;
  String? cc;
  String? country;
  String? city;
  int? ms;
  bool geoDone = false;
  bool pingDone = false;
  String? exitIp;
  String? exitCc;
  String? exitCountry;

  bool get loading => !(geoDone && pingDone);
}
