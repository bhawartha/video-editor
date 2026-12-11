enum VpnServerAvailability {
  ready,
  requiresConfig,
  checking,
  unreachable,
}

enum VpnDnsOption {
  cloudflare(
    label: 'Cloudflare',
    servers: '1.1.1.1, 1.0.0.1, 2606:4700:4700::1111',
    subtitle: '1.1.1.1 (Fast privacy DNS)',
  ),
  quad9(
    label: 'Quad9',
    servers: '9.9.9.9, 149.112.112.112, 2620:fe::fe',
    subtitle: '9.9.9.9 (Security filtering)',
  ),
  google(
    label: 'Google DNS',
    servers: '8.8.8.8, 8.8.4.4, 2001:4860:4860::8888',
    subtitle: '8.8.8.8 (Global anycast)',
  ),
  configDefault(
    label: 'Config DNS',
    servers: '',
    subtitle: 'Keep DNS from .conf file',
  );

  final String label;
  final String servers;
  final String subtitle;

  const VpnDnsOption({
    required this.label,
    required this.servers,
    required this.subtitle,
  });
}

class ParsedWgConfig {
  final String privateKey;
  final String address;
  final String dns;
  final String publicKey;
  final String? presharedKey;
  final String endpoint;
  final String allowedIps;
  final String? mtu;
  final String? persistentKeepalive;

  const ParsedWgConfig({
    required this.privateKey,
    required this.address,
    required this.dns,
    required this.publicKey,
    this.presharedKey,
    required this.endpoint,
    required this.allowedIps,
    this.mtu,
    this.persistentKeepalive,
  });
}

class VpnConfigParser {
  /// Parses a standard WireGuard `.conf` (`wg-quick`) configuration string and
  /// throws a [FormatException] with an actionable message if required fields are missing.
  static ParsedWgConfig parse(String rawConfig) {
    final lines = rawConfig.split(RegExp(r'\r?\n'));
    String section = '';
    final interfaceMap = <String, String>{};
    final peerMap = <String, String>{};

    for (final rawLine in lines) {
      final commentStripped = rawLine.split('#').first.split(';').first.trim();
      if (commentStripped.isEmpty) continue;

      if (commentStripped.startsWith('[') && commentStripped.endsWith(']')) {
        section = commentStripped.substring(1, commentStripped.length - 1).trim().toLowerCase();
        continue;
      }

      final eqIdx = commentStripped.indexOf('=');
      if (eqIdx <= 0) continue;

      final key = commentStripped.substring(0, eqIdx).trim().toLowerCase();
      final value = commentStripped.substring(eqIdx + 1).trim();
      if (value.isEmpty) continue;

      if (section == 'interface') {
        interfaceMap[key] = value;
      } else if (section == 'peer') {
        peerMap[key] = value;
      }
    }

    final privateKey = interfaceMap['privatekey'] ?? '';
    final address = interfaceMap['address'] ?? '';
    final publicKey = peerMap['publickey'] ?? '';
    final endpoint = peerMap['endpoint'] ?? '';

    if (privateKey.isEmpty) {
      throw const FormatException('Missing [Interface] PrivateKey in WireGuard config.');
    }
    if (address.isEmpty) {
      throw const FormatException('Missing [Interface] Address (tunnel IP) in WireGuard config.');
    }
    if (publicKey.isEmpty) {
      throw const FormatException('Missing [Peer] PublicKey in WireGuard config.');
    }
    if (endpoint.isEmpty || !endpoint.contains(':')) {
      throw const FormatException('Missing valid [Peer] Endpoint (host:port) in WireGuard config.');
    }

    return ParsedWgConfig(
      privateKey: privateKey,
      address: address,
      dns: interfaceMap['dns'] ?? '',
      publicKey: publicKey,
      presharedKey: peerMap['presharedkey'],
      endpoint: endpoint,
      allowedIps: peerMap['allowedips'] ?? '0.0.0.0/0, ::/0',
      mtu: interfaceMap['mtu'],
      persistentKeepalive: peerMap['persistentkeepalive'],
    );
  }

  /// Generates a clean `wg-quick` string with DNS, IPv4/IPv6 leak protection,
  /// and optional app split-tunneling applied cleanly.
  static String buildEffectiveConfig({
    required String rawConfig,
    required VpnDnsOption dnsOption,
    required bool ipv6LeakProtection,
    required bool excludeSelfApp,
    required String appPackageName,
  }) {
    final parsed = parse(rawConfig);
    final effectiveDns = dnsOption == VpnDnsOption.configDefault
        ? (parsed.dns.isNotEmpty ? parsed.dns : VpnDnsOption.cloudflare.servers)
        : dnsOption.servers;

    final effectiveAllowedIps = ipv6LeakProtection ? '0.0.0.0/0, ::/0' : '0.0.0.0/0';
    final buf = StringBuffer()
      ..writeln('[Interface]')
      ..writeln('PrivateKey = ${parsed.privateKey}')
      ..writeln('Address = ${parsed.address}')
      ..writeln('DNS = $effectiveDns');

    if (parsed.mtu != null && parsed.mtu!.isNotEmpty) {
      buf.writeln('MTU = ${parsed.mtu}');
    }
    if (excludeSelfApp && appPackageName.isNotEmpty) {
      buf.writeln('ExcludedApplications = $appPackageName');
    }

    buf
      ..writeln('')
      ..writeln('[Peer]')
      ..writeln('PublicKey = ${parsed.publicKey}');

    if (parsed.presharedKey != null && parsed.presharedKey!.isNotEmpty) {
      buf.writeln('PresharedKey = ${parsed.presharedKey}');
    }

    buf
      ..writeln('Endpoint = ${parsed.endpoint}')
      ..writeln('AllowedIPs = $effectiveAllowedIps')
      ..writeln('PersistentKeepalive = ${parsed.persistentKeepalive ?? '25'}');

    return buf.toString();
  }

  static String composeRawConfig({
    required String privateKey,
    required String address,
    required String peerPublicKey,
    required String endpoint,
    String dns = '1.1.1.1, 1.0.0.1',
    String? presharedKey,
  }) {
    final buf = StringBuffer()
      ..writeln('[Interface]')
      ..writeln('PrivateKey = ${privateKey.trim()}')
      ..writeln('Address = ${address.trim()}')
      ..writeln('DNS = ${dns.trim().isEmpty ? '1.1.1.1, 1.0.0.1' : dns.trim()}')
      ..writeln('')
      ..writeln('[Peer]')
      ..writeln('PublicKey = ${peerPublicKey.trim()}');
    if (presharedKey != null && presharedKey.trim().isNotEmpty) {
      buf.writeln('PresharedKey = ${presharedKey.trim()}');
    }
    buf
      ..writeln('Endpoint = ${endpoint.trim()}')
      ..writeln('AllowedIPs = 0.0.0.0/0, ::/0')
      ..writeln('PersistentKeepalive = 25');
    return buf.toString();
  }
}

class VpnServer {
  final String id;
  final String countryCode;
  final String countryName;
  final String flagEmoji;
  final String city;
  final String endpoint;
  final String? wgConfigText;
  final int? latencyMs;
  final VpnServerAvailability availability;
  final bool isCustom;

  const VpnServer({
    required this.id,
    required this.countryCode,
    required this.countryName,
    required this.flagEmoji,
    required this.city,
    this.endpoint = '',
    this.wgConfigText,
    this.latencyMs,
    this.availability = VpnServerAvailability.requiresConfig,
    this.isCustom = false,
  });

  bool get isConfigured =>
      wgConfigText != null && wgConfigText!.trim().isNotEmpty;

  String get displayEndpoint => endpoint.isNotEmpty ? endpoint : 'No .conf configured';

  VpnServer copyWith({
    String? id,
    String? countryCode,
    String? countryName,
    String? flagEmoji,
    String? city,
    String? endpoint,
    String? wgConfigText,
    int? latencyMs,
    bool clearLatency = false,
    VpnServerAvailability? availability,
    bool? isCustom,
  }) {
    return VpnServer(
      id: id ?? this.id,
      countryCode: countryCode ?? this.countryCode,
      countryName: countryName ?? this.countryName,
      flagEmoji: flagEmoji ?? this.flagEmoji,
      city: city ?? this.city,
      endpoint: endpoint ?? this.endpoint,
      wgConfigText: wgConfigText ?? this.wgConfigText,
      latencyMs: clearLatency ? null : (latencyMs ?? this.latencyMs),
      availability: availability ?? this.availability,
      isCustom: isCustom ?? this.isCustom,
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'countryCode': countryCode,
    'countryName': countryName,
    'flagEmoji': flagEmoji,
    'city': city,
    'endpoint': endpoint,
    'wgConfigText': wgConfigText,
    'latencyMs': latencyMs,
    'availability': availability.name,
    'isCustom': isCustom,
  };

  factory VpnServer.fromJson(Map<String, dynamic> json) {
    final config = json['wgConfigText'] as String?;
    final hasConfig = config != null && config.trim().isNotEmpty;
    final parsedAvail = VpnServerAvailability.values.firstWhere(
      (v) => v.name == json['availability'],
      orElse: () => hasConfig
          ? VpnServerAvailability.ready
          : VpnServerAvailability.requiresConfig,
    );
    return VpnServer(
      id: json['id'] as String? ?? 'custom_${DateTime.now().millisecondsSinceEpoch}',
      countryCode: json['countryCode'] as String? ?? 'UN',
      countryName: json['countryName'] as String? ?? 'Custom Server',
      flagEmoji: json['flagEmoji'] as String? ?? '🌐',
      city: json['city'] as String? ?? 'WireGuard Peer',
      endpoint: json['endpoint'] as String? ?? '',
      wgConfigText: config,
      latencyMs: json['latencyMs'] as int?,
      availability: hasConfig ? parsedAvail : VpnServerAvailability.requiresConfig,
      isCustom: json['isCustom'] as bool? ?? false,
    );
  }
}
