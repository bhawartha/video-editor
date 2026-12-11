import 'package:flutter_test/flutter_test.dart';
import 'package:vidio_editor/vpn/data/vpn_server_repository.dart';
import 'package:vidio_editor/vpn/models/vpn_server.dart';
import 'package:vidio_editor/vpn/models/vpn_stats.dart';

void main() {
  const sampleConf = '''
[Interface]
PrivateKey = aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa=
Address = 10.66.66.2/32, fd42:42:42::2/128
DNS = 9.9.9.9

[Peer]
PublicKey = bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb=
Endpoint = 203.0.113.10:51820
AllowedIPs = 0.0.0.0/0, ::/0
PersistentKeepalive = 25
''';

  test('Default server directory has no fake configured credentials', () {
    final defaults = VpnServerRepository.defaultDirectoryTemplates;
    expect(defaults.length, greaterThanOrEqualTo(6));
    for (final s in defaults) {
      expect(s.isConfigured, isFalse);
      expect(s.availability, equals(VpnServerAvailability.requiresConfig));
      expect(s.latencyMs, isNull);
    }
  });

  test('VpnConfigParser parses valid config and rejects incomplete configs', () {
    final parsed = VpnConfigParser.parse(sampleConf);
    expect(parsed.endpoint, equals('203.0.113.10:51820'));
    expect(parsed.address, contains('10.66.66.2/32'));
    expect(parsed.dns, equals('9.9.9.9'));

    expect(
      () => VpnConfigParser.parse('[Interface]\nAddress = 10.0.0.2/32'),
      throwsFormatException,
    );
    expect(
      () => VpnConfigParser.parse(
        '[Interface]\nPrivateKey = x\nAddress = 10.0.0.2/32\n[Peer]\nPublicKey = y\nEndpoint = badendpoint',
      ),
      throwsFormatException,
    );
  });

  test('VpnConfigParser builds DNS, IPv6 leak protection, and split-tunneling', () {
    final strictConfig = VpnConfigParser.buildEffectiveConfig(
      rawConfig: sampleConf,
      dnsOption: VpnDnsOption.cloudflare,
      ipv6LeakProtection: true,
      excludeSelfApp: false,
      appPackageName: 'com.vidio.editor.vidio_editor',
    );
    expect(strictConfig, contains('DNS = 1.1.1.1, 1.0.0.1'));
    expect(strictConfig, contains('AllowedIPs = 0.0.0.0/0, ::/0'));
    expect(strictConfig, isNot(contains('ExcludedApplications')));

    final splitConfig = VpnConfigParser.buildEffectiveConfig(
      rawConfig: sampleConf,
      dnsOption: VpnDnsOption.configDefault,
      ipv6LeakProtection: false,
      excludeSelfApp: true,
      appPackageName: 'com.vidio.editor.vidio_editor',
    );
    expect(splitConfig, contains('DNS = 9.9.9.9'));
    expect(splitConfig, contains('AllowedIPs = 0.0.0.0/0\n'));
    expect(splitConfig, contains('ExcludedApplications = com.vidio.editor.vidio_editor'));
  });

  test('VpnServer JSON serialization and VpnStats formatters behave accurately', () {
    const server = VpnServer(
      id: 'de_1',
      countryCode: 'DE',
      countryName: 'Germany',
      flagEmoji: '🇩🇪',
      city: 'Frankfurt',
      endpoint: '198.51.100.5:51820',
      wgConfigText: sampleConf,
      latencyMs: 42,
      availability: VpnServerAvailability.ready,
    );
    final roundTrip = VpnServer.fromJson(server.toJson());
    expect(roundTrip.id, equals('de_1'));
    expect(roundTrip.isConfigured, isTrue);
    expect(roundTrip.latencyMs, equals(42));
    expect(roundTrip.availability, equals(VpnServerAvailability.ready));

    expect(VpnStats.formatSpeed(512), equals('512 B/s'));
    expect(VpnStats.formatSpeed(2048), equals('2.0 KB/s'));
    expect(VpnStats.formatBytes(1048576), equals('1.00 MB'));
    expect(
      VpnStats.formatDuration(const Duration(hours: 1, minutes: 2, seconds: 5)),
      equals('01:02:05'),
    );
  });
}
