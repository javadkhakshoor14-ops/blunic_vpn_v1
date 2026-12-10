import 'dart:convert';

import 'package:bluenic_vpn/core/link_parser.dart';
import 'package:flutter_test/flutter_test.dart';

String b64(String s) => base64Encode(utf8.encode(s));

void main() {
  const uuid = '11111111-2222-3333-4444-555555555555';

  test('vless reality', () {
    final i = parseLink('vless://$uuid@1.2.3.4:443?security=reality&type=tcp&sni=x.com#Reality%20DE');
    expect(i, isNotNull);
    expect(i!.host, '1.2.3.4');
    expect(i.port, 443);
    expect(i.name, 'Reality DE');
    expect(i.security, 'reality');
    expect(i.net, 'tcp');
    expect(i.protoLabel, 'VLESS');
  });

  test('vmess json', () {
    final js = jsonEncode(<String, String>{
      'v': '2', 'ps': 'VM', 'add': 'vm.example.com', 'port': '443', 'id': uuid,
      'net': 'ws', 'tls': 'tls',
    });
    final i = parseLink('vmess://${b64(js)}');
    expect(i, isNotNull);
    expect(i!.host, 'vm.example.com');
    expect(i.port, 443);
    expect(i.name, 'VM');
    expect(i.net, 'ws');
    expect(i.security, 'tls');
  });

  test('shadowsocks both forms', () {
    final a = parseLink('ss://${b64('aes-256-gcm:pass')}@5.6.7.8:8388#SS1');
    expect(a, isNotNull);
    expect(a!.host, '5.6.7.8');
    expect(a.port, 8388);
    expect(a.name, 'SS1');
    final b = parseLink('ss://${b64('chacha20-ietf-poly1305:pw@9.9.9.9:1234')}#SS2');
    expect(b, isNotNull);
    expect(b!.host, '9.9.9.9');
    expect(b.port, 1234);
  });

  test('trojan defaults to tls, ipv6 hosts work', () {
    final t = parseLink('trojan://secret@t.example.com:443#T');
    expect(t!.security, 'tls');
    final v6 = parseLink('vless://$uuid@[2001:db8::1]:8443?security=tls#v6');
    expect(v6!.host, '2001:db8::1');
    expect(v6.port, 8443);
  });

  test('rejects invalid or unsupported links', () {
    expect(parseLink('vless://nonsense'), isNull);
    expect(parseLink('http://example.com'), isNull);
    expect(parseLink('ss://${b64('aes-256-gcm:pass')}@1.1.1.1:1?plugin=obfs#x'), isNull);
    expect(parseLink('vmess://@@@'), isNull);
  });

  test('extractLinks handles html entities and base64 subscriptions', () {
    final got = extractLinks('<code>vless://$uuid@h.com:443?a=1&amp;b=2</code><br>ss://xx@1.1.1.1:1');
    expect(got.length, 2);
    expect(got.first.contains('&b=2'), isTrue);
    expect(got.first.contains('&amp;'), isFalse);
    final sub = b64('vless://$uuid@h.com:443#a\nss://xx@1.1.1.1:1#b');
    expect(extractLinks(sub).length, 2);
  });

  test('id ignores the display name', () {
    final a = parseLink('vless://$uuid@h.com:443?security=tls#One');
    final b = parseLink('vless://$uuid@h.com:443?security=tls#Two');
    expect(a!.id, b!.id);
  });

  test('flags', () {
    expect(flagCodeFromText('🇩🇪 Germany'), 'DE');
    expect(flagEmoji('de'), '🇩🇪');
    expect(flagEmoji(null), '🌐');
  });
}
