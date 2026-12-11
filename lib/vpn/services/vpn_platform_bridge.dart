import 'dart:async';
import 'dart:io';
import 'package:flutter/services.dart';

class NativeVpnStatsSnapshot {
  final String state;
  final int rxBytes;
  final int txBytes;
  final int latestHandshakeMs;
  final bool hasPhysicalInternet;

  const NativeVpnStatsSnapshot({
    required this.state,
    required this.rxBytes,
    required this.txBytes,
    required this.latestHandshakeMs,
    required this.hasPhysicalInternet,
  });

  factory NativeVpnStatsSnapshot.fromMap(Map<Object?, Object?>? map) {
    if (map == null) {
      return const NativeVpnStatsSnapshot(
        state: 'disconnected',
        rxBytes: 0,
        txBytes: 0,
        latestHandshakeMs: 0,
        hasPhysicalInternet: true,
      );
    }
    return NativeVpnStatsSnapshot(
      state: map['state'] as String? ?? 'disconnected',
      rxBytes: (map['rxBytes'] as num?)?.toInt() ?? 0,
      txBytes: (map['txBytes'] as num?)?.toInt() ?? 0,
      latestHandshakeMs: (map['latestHandshakeMs'] as num?)?.toInt() ?? 0,
      hasPhysicalInternet: map['hasPhysicalInternet'] as bool? ?? true,
    );
  }
}

class GeneratedKeyPair {
  final String privateKey;
  final String publicKey;

  const GeneratedKeyPair({
    required this.privateKey,
    required this.publicKey,
  });
}

class VpnPlatformBridge {
  static const MethodChannel _method = MethodChannel('com.vidio.editor/vpn');
  static const EventChannel _events = EventChannel('com.vidio.editor/vpn_state');

  static Stream<Map<String, dynamic>>? _cachedStream;

  static Stream<Map<String, dynamic>> get stateEvents {
    _cachedStream ??= _events
        .receiveBroadcastStream()
        .where((event) => event is Map)
        .map((event) => Map<String, dynamic>.from(event as Map));
    return _cachedStream!;
  }

  static Future<bool> prepareVpn() async {
    final granted = await _method.invokeMethod<bool>('prepareVpn');
    return granted ?? false;
  }

  static Future<String> connect(String configText) async {
    final state = await _method.invokeMethod<String>('connect', {
      'configText': configText,
    });
    return state ?? 'disconnected';
  }

  static Future<String> disconnect() async {
    final state = await _method.invokeMethod<String>('disconnect');
    return state ?? 'disconnected';
  }

  static Future<String> getState() async {
    try {
      final state = await _method.invokeMethod<String>('getState');
      return state ?? 'disconnected';
    } on MissingPluginException {
      return 'disconnected';
    }
  }

  static Future<NativeVpnStatsSnapshot> getStats() async {
    try {
      final raw = await _method.invokeMapMethod<Object?, Object?>('getStats');
      return NativeVpnStatsSnapshot.fromMap(raw);
    } on MissingPluginException {
      return const NativeVpnStatsSnapshot(
        state: 'disconnected',
        rxBytes: 0,
        txBytes: 0,
        latestHandshakeMs: 0,
        hasPhysicalInternet: true,
      );
    }
  }

  static Future<GeneratedKeyPair> generateKeyPair() async {
    final raw = await _method.invokeMapMethod<Object?, Object?>('generateKeyPair');
    final map = Map<String, dynamic>.from(raw ?? const {});
    return GeneratedKeyPair(
      privateKey: map['privateKey'] as String? ?? '',
      publicKey: map['publicKey'] as String? ?? '',
    );
  }

  static Future<Map<String, dynamic>> validateConfig(String configText) async {
    final raw = await _method.invokeMapMethod<Object?, Object?>('validateConfig', {
      'configText': configText,
    });
    return Map<String, dynamic>.from(
      raw ?? const {'valid': false, 'error': 'Validation returned empty'},
    );
  }

  static Future<String> getPackageName() async {
    try {
      final pkg = await _method.invokeMethod<String>('getPackageName');
      return pkg ?? '';
    } catch (_) {
      return '';
    }
  }

  /// Measures genuine RTT latency to a WireGuard endpoint (`host:port`) without
  /// fabricating numbers.
  ///
  /// Because WireGuard listens on UDP (not TCP), an instant TCP RST (`Connection refused`)
  /// still confirms the remote host answered across the network and gives real RTT.
  static Future<int?> probeEndpointLatency(String endpoint) async {
    final hostPort = _splitEndpoint(endpoint);
    if (hostPort == null) return null;

    final host = hostPort.$1;
    final port = hostPort.$2;

    try {
      final addrs = await InternetAddress.lookup(host).timeout(const Duration(seconds: 3));
      if (addrs.isEmpty) return null;
      final target = addrs.first;

      final sw = Stopwatch()..start();
      try {
        final socket = await Socket.connect(
          target,
          port,
          timeout: const Duration(milliseconds: 2200),
        );
        sw.stop();
        socket.destroy();
        return sw.elapsedMilliseconds.clamp(1, 9999);
      } on SocketException catch (e) {
        sw.stop();
        final msg = e.message.toLowerCase();
        // TCP RST ("refused") proves round-trip reachability to a UDP WireGuard host
        if ((msg.contains('refused') || e.osError?.errorCode == 111) &&
            sw.elapsedMilliseconds < 2000) {
          return sw.elapsedMilliseconds.clamp(1, 9999);
        }
        return null;
      }
    } catch (_) {
      return null;
    }
  }

  static (String, int)? _splitEndpoint(String endpoint) {
    final trimmed = endpoint.trim();
    if (trimmed.isEmpty) return null;

    if (trimmed.startsWith('[')) {
      final closeBracket = trimmed.indexOf(']:');
      if (closeBracket <= 1) return null;
      final host = trimmed.substring(1, closeBracket);
      final port = int.tryParse(trimmed.substring(closeBracket + 2));
      if (port == null) return null;
      return (host, port);
    }

    final colonIdx = trimmed.lastIndexOf(':');
    if (colonIdx <= 0) return null;
    final host = trimmed.substring(0, colonIdx).trim();
    final port = int.tryParse(trimmed.substring(colonIdx + 1).trim());
    if (host.isEmpty || port == null) return null;
    return (host, port);
  }
}
