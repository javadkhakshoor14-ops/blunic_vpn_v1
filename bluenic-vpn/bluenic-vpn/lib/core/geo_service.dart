import 'dart:convert';
import 'dart:io';

import 'net.dart';

class GeoInfo {
  GeoInfo({this.ip, this.cc, this.country, this.city});
  final String? ip;
  final String? cc;
  final String? country;
  final String? city;
}

/// Resolves host names and looks up the country of an IP using several free
/// HTTPS APIs (first one that answers wins).
class GeoService {
  final Map<String, GeoInfo> _cache = <String, GeoInfo>{};

  Future<String?> resolve(String host) async {
    if (isIpLiteral(host)) return host;
    try {
      final r = await InternetAddress.lookup(host).timeout(const Duration(seconds: 5));
      for (final a in r) {
        if (a.type == InternetAddressType.IPv4 && !isPrivateIp(a.address)) return a.address;
      }
      for (final a in r) {
        if (!isPrivateIp(a.address)) return a.address;
      }
    } catch (_) {}
    return null;
  }

  List<String> _urls(String? ip) {
    if (ip == null) {
      return <String>[
        'https://ipwho.is/',
        'https://get.geojs.io/v1/ip/geo.json',
        'https://api.country.is/',
        'https://freeipapi.com/api/json',
        'https://ipapi.co/json/',
      ];
    }
    return <String>[
      'https://ipwho.is/$ip',
      'https://get.geojs.io/v1/ip/geo/$ip.json',
      'https://api.country.is/$ip',
      'https://freeipapi.com/api/json/$ip',
      'https://ipapi.co/$ip/json/',
    ];
  }

  /// [ip] == null asks for the caller's own (exit) address.
  Future<GeoInfo?> lookup(String? ip) async {
    if (ip != null && _cache.containsKey(ip)) return _cache[ip];
    for (final url in _urls(ip)) {
      final body = await httpGetText(url, totalSeconds: 6, maxBytes: 20000);
      if (body == null) continue;
      final g = _parse(body);
      if (g != null) {
        if (ip != null) _cache[ip] = g;
        return g;
      }
    }
    return null;
  }

  GeoInfo? _parse(String body) {
    try {
      final j = jsonDecode(body);
      if (j is! Map) return null;
      if (j['success'] == false) return null;
      String? pick(List<String> keys) {
        for (final k in keys) {
          final v = j[k];
          if (v is String && v.isNotEmpty) return v;
        }
        return null;
      }

      final country = j['country'];
      String? cc = pick(<String>['country_code', 'countryCode']);
      String? name = pick(<String>['country_name', 'countryName']);
      if (country is String) {
        if (country.length == 2) {
          cc ??= country;
        } else if (country.isNotEmpty) {
          name ??= country;
        }
      }
      if (cc == null || cc.length != 2) return null;
      return GeoInfo(
        ip: pick(<String>['ip', 'ipAddress', 'query']),
        cc: cc.toUpperCase(),
        country: name,
        city: pick(<String>['city', 'cityName']),
      );
    } catch (_) {
      return null;
    }
  }
}
