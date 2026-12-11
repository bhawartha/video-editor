import 'package:get_storage/get_storage.dart';
import '../models/vpn_server.dart';

/// Isolated storage repository for VPN server locations, custom WireGuard configs,
/// and DNS/leak-protection settings. Never touches Vidio Editor project storage.
class VpnServerRepository {
  static const String _boxName = 'vidio_vpn_storage';
  static const String _serversKey = 'vpn_servers_v1';
  static const String _selectedServerKey = 'vpn_selected_server_id';
  static const String _dnsKey = 'vpn_dns_option';
  static const String _ipv6LeakKey = 'vpn_ipv6_leak_protection';
  static const String _excludeEditorKey = 'vpn_exclude_editor';

  static bool _initialized = false;

  static Future<GetStorage> _box() async {
    if (!_initialized) {
      await GetStorage.init(_boxName);
      _initialized = true;
    }
    return GetStorage(_boxName);
  }

  /// Multi-country server directory structure ready to accept real WireGuard `.conf`
  /// credentials or custom servers. Unconfigured entries strictly indicate `requiresConfig`.
  static List<VpnServer> get defaultDirectoryTemplates => const [
    VpnServer(
      id: 'slot_us',
      countryCode: 'US',
      countryName: 'United States',
      flagEmoji: '🇺🇸',
      city: 'New York / Ashburn',
    ),
    VpnServer(
      id: 'slot_gb',
      countryCode: 'GB',
      countryName: 'United Kingdom',
      flagEmoji: '🇬🇧',
      city: 'London',
    ),
    VpnServer(
      id: 'slot_de',
      countryCode: 'DE',
      countryName: 'Germany',
      flagEmoji: '🇩🇪',
      city: 'Frankfurt',
    ),
    VpnServer(
      id: 'slot_sg',
      countryCode: 'SG',
      countryName: 'Singapore',
      flagEmoji: '🇸🇬',
      city: 'Singapore',
    ),
    VpnServer(
      id: 'slot_in',
      countryCode: 'IN',
      countryName: 'India',
      flagEmoji: '🇮🇳',
      city: 'Mumbai',
    ),
    VpnServer(
      id: 'slot_jp',
      countryCode: 'JP',
      countryName: 'Japan',
      flagEmoji: '🇯🇵',
      city: 'Tokyo',
    ),
    VpnServer(
      id: 'slot_ca',
      countryCode: 'CA',
      countryName: 'Canada',
      flagEmoji: '🇨🇦',
      city: 'Toronto',
    ),
    VpnServer(
      id: 'slot_nl',
      countryCode: 'NL',
      countryName: 'Netherlands',
      flagEmoji: '🇳🇱',
      city: 'Amsterdam',
    ),
  ];

  static Future<List<VpnServer>> loadServers() async {
    final box = await _box();
    final rawList = box.read<List<dynamic>>(_serversKey);
    if (rawList == null || rawList.isEmpty) {
      return List<VpnServer>.from(defaultDirectoryTemplates);
    }
    return rawList
        .whereType<Map>()
        .map((m) => VpnServer.fromJson(Map<String, dynamic>.from(m)))
        .toList();
  }

  static Future<void> saveServers(List<VpnServer> servers) async {
    final box = await _box();
    await box.write(_serversKey, servers.map((s) => s.toJson()).toList());
  }

  static Future<String?> loadSelectedServerId() async {
    final box = await _box();
    return box.read<String>(_selectedServerKey);
  }

  static Future<void> saveSelectedServerId(String id) async {
    final box = await _box();
    await box.write(_selectedServerKey, id);
  }

  static Future<VpnDnsOption> loadDnsOption() async {
    final box = await _box();
    final name = box.read<String>(_dnsKey);
    return VpnDnsOption.values.firstWhere(
      (d) => d.name == name,
      orElse: () => VpnDnsOption.cloudflare,
    );
  }

  static Future<void> saveDnsOption(VpnDnsOption opt) async {
    final box = await _box();
    await box.write(_dnsKey, opt.name);
  }

  static Future<bool> loadIpv6LeakProtection() async {
    final box = await _box();
    return box.read<bool>(_ipv6LeakKey) ?? true;
  }

  static Future<void> saveIpv6LeakProtection(bool enabled) async {
    final box = await _box();
    await box.write(_ipv6LeakKey, enabled);
  }

  static Future<bool> loadExcludeVideoEditor() async {
    final box = await _box();
    return box.read<bool>(_excludeEditorKey) ?? false;
  }

  static Future<void> saveExcludeVideoEditor(bool enabled) async {
    final box = await _box();
    await box.write(_excludeEditorKey, enabled);
  }
}
