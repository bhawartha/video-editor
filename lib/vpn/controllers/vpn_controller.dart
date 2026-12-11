import 'dart:async';
import 'dart:io';
import 'package:file_picker/file_picker.dart';
import 'package:get/get.dart';
import '../data/vpn_server_repository.dart';
import '../models/vpn_server.dart';
import '../models/vpn_stats.dart';
import '../services/vpn_platform_bridge.dart';

/// Isolated controller managing WireGuard VPN state, server directory,
/// real traffic counters, latency probes, and network interruption recovery.
/// Always stays DISCONNECTED by default until user triggers [connect].
class VpnController extends GetxController {
  final RxList<VpnServer> servers = <VpnServer>[].obs;
  final Rxn<VpnServer> selectedServer = Rxn<VpnServer>();
  final Rx<VpnConnectionStatus> status = VpnConnectionStatus.disconnected.obs;
  final Rx<VpnStats> stats = const VpnStats().obs;
  final Rx<VpnDnsOption> dnsOption = VpnDnsOption.cloudflare.obs;
  final RxBool ipv6LeakProtection = true.obs;
  final RxBool excludeVideoEditor = false.obs;
  final RxBool hasPhysicalInternet = true.obs;
  final RxBool isProbingLatencies = false.obs;
  final RxnString errorMessage = RxnString();

  StreamSubscription<Map<String, dynamic>>? _eventSub;
  Timer? _statsTimer;
  DateTime? _connectedSince;
  int _prevRxBytes = 0;
  int _prevTxBytes = 0;
  DateTime? _prevSampleTime;
  String? _activeEffectiveConfig;
  bool _handshakeWarned = false;

  @override
  void onInit() {
    super.onInit();
    _initializeModule();
  }

  Future<void> _initializeModule() async {
    servers.value = await VpnServerRepository.loadServers();
    dnsOption.value = await VpnServerRepository.loadDnsOption();
    ipv6LeakProtection.value = await VpnServerRepository.loadIpv6LeakProtection();
    excludeVideoEditor.value = await VpnServerRepository.loadExcludeVideoEditor();

    final savedId = await VpnServerRepository.loadSelectedServerId();
    selectedServer.value = servers.firstWhereOrNull((s) => s.id == savedId) ??
        servers.firstWhereOrNull((s) => s.isConfigured) ??
        (servers.isNotEmpty ? servers.first : null);

    // Listen for OS VpnService and connectivity transitions
    _eventSub = VpnPlatformBridge.stateEvents.listen(_onNativeEvent);

    // Sync actual OS tunnel state without ever auto-connecting
    final nativeState = await VpnPlatformBridge.getState();
    if (nativeState == 'connected') {
      _connectedSince = DateTime.now();
      status.value = VpnConnectionStatus.connected;
      _startStatsTimer();
    } else {
      status.value = VpnConnectionStatus.disconnected;
    }
  }

  @override
  void onClose() {
    _statsTimer?.cancel();
    _eventSub?.cancel();
    super.onClose();
  }

  bool get isBusy =>
      status.value == VpnConnectionStatus.requestingPermission ||
      status.value == VpnConnectionStatus.connecting ||
      status.value == VpnConnectionStatus.disconnecting ||
      status.value == VpnConnectionStatus.reconnecting;

  bool get isConnected => status.value == VpnConnectionStatus.connected;

  void _onNativeEvent(Map<String, dynamic> event) {
    final type = event['type'] as String?;
    if (type == 'stateChanged') {
      final s = event['state'] as String?;
      if (s == 'disconnected' &&
          status.value != VpnConnectionStatus.disconnecting &&
          status.value != VpnConnectionStatus.reconnecting) {
        _stopStatsTimer(resetCounters: true);
        status.value = VpnConnectionStatus.disconnected;
      }
    } else if (type == 'networkLost') {
      hasPhysicalInternet.value = event['hasPhysicalInternet'] as bool? ?? false;
      if (status.value == VpnConnectionStatus.connected &&
          !hasPhysicalInternet.value) {
        status.value = VpnConnectionStatus.reconnecting;
        errorMessage.value = 'Network interrupted — waiting for connectivity...';
      }
    } else if (type == 'networkChanged') {
      hasPhysicalInternet.value = event['hasPhysicalInternet'] as bool? ?? true;
      if (status.value == VpnConnectionStatus.reconnecting &&
          hasPhysicalInternet.value) {
        _attemptAutoRecover();
      }
    }
  }

  Future<void> _attemptAutoRecover() async {
    final cfg = _activeEffectiveConfig;
    if (cfg == null) {
      status.value = VpnConnectionStatus.disconnected;
      return;
    }
    try {
      errorMessage.value = null;
      await VpnPlatformBridge.connect(cfg);
      status.value = VpnConnectionStatus.connected;
      _startStatsTimer();
      await probeSelectedServerLatency();
    } catch (e) {
      status.value = VpnConnectionStatus.error;
      errorMessage.value = 'Reconnect failed: $e';
      _stopStatsTimer(resetCounters: true);
    }
  }

  Future<void> toggleConnection() async {
    if (isBusy) return;
    if (isConnected) {
      await disconnect();
      return;
    }

    // If current selection isn't configured, automatically switch to fastest ready server
    final current = selectedServer.value;
    if (current == null || !current.isConfigured) {
      final readyList = servers.where((s) => s.isConfigured).toList();
      if (readyList.isNotEmpty) {
        readyList.sort((a, b) => (a.latencyMs ?? 9999).compareTo(b.latencyMs ?? 9999));
        await selectServer(readyList.first);
      }
    }
    await connect();
  }

  /// Auto-detects valid WireGuard config pasted into system clipboard, saves it,
  /// and connects immediately.
  Future<bool> pasteClipboardConfAndConnect(String rawText) async {
    try {
      final parsed = VpnConfigParser.parse(rawText);
      final validation = await VpnPlatformBridge.validateConfig(rawText);
      if (validation['valid'] != true) {
        errorMessage.value =
            validation['error'] as String? ?? 'Invalid WireGuard config text.';
        return false;
      }
      final inferred = _inferLocationFromText(parsed.endpoint);
      final saved = await configureServerFromRaw(
        targetServerId: 'paste_${DateTime.now().millisecondsSinceEpoch}',
        countryCode: inferred.$1,
        countryName: inferred.$2,
        flagEmoji: inferred.$3,
        city: parsed.endpoint,
        rawConfig: rawText,
      );
      if (saved == null) return false;
      return await connect();
    } catch (e) {
      errorMessage.value = e.toString().replaceFirst('FormatException: ', '');
      return false;
    }
  }

  /// One-tap workflow: pick a `.conf` file from storage, validate, save, and
  /// immediately start the WireGuard tunnel in a single user action.
  Future<bool> quickImportConfAndConnect() async {
    try {
      final picked = await FilePicker.pickFile(type: FileType.any);
      if (picked == null || picked.path == null) return false;

      final rawText = await File(picked.path!).readAsString();
      final parsed = VpnConfigParser.parse(rawText);
      final validation = await VpnPlatformBridge.validateConfig(rawText);
      if (validation['valid'] != true) {
        errorMessage.value =
            validation['error'] as String? ?? 'Invalid WireGuard .conf file.';
        return false;
      }

      final fileName = picked.name.replaceAll(RegExp(r'\.(conf|txt)$', caseSensitive: false), '');
      final inferred = _inferLocationFromText('$fileName ${parsed.endpoint}');

      final saved = await configureServerFromRaw(
        targetServerId: 'quick_${DateTime.now().millisecondsSinceEpoch}',
        countryCode: inferred.$1,
        countryName: inferred.$2,
        flagEmoji: inferred.$3,
        city: fileName.isNotEmpty ? fileName : parsed.endpoint,
        rawConfig: rawText,
      );

      if (saved == null) return false;
      return await connect();
    } catch (e) {
      errorMessage.value = e.toString().replaceFirst('FormatException: ', '');
      return false;
    }
  }

  (String, String, String) _inferLocationFromText(String hint) {
    final lower = hint.toLowerCase();
    if (lower.contains('us-') || lower.contains('usa') || lower.contains('united')) {
      return ('US', 'United States', '🇺🇸');
    }
    if (lower.contains('uk') || lower.contains('gb') || lower.contains('london')) {
      return ('GB', 'United Kingdom', '🇬🇧');
    }
    if (lower.contains('de-') || lower.contains('germany') || lower.contains('frankfurt')) {
      return ('DE', 'Germany', '🇩🇪');
    }
    if (lower.contains('nl-') || lower.contains('netherlands') || lower.contains('amsterdam')) {
      return ('NL', 'Netherlands', '🇳🇱');
    }
    if (lower.contains('jp-') || lower.contains('japan') || lower.contains('tokyo')) {
      return ('JP', 'Japan', '🇯🇵');
    }
    if (lower.contains('sg-') || lower.contains('singapore')) {
      return ('SG', 'Singapore', '🇸🇬');
    }
    if (lower.contains('in-') || lower.contains('india') || lower.contains('mumbai')) {
      return ('IN', 'India', '🇮🇳');
    }
    if (lower.contains('ca-') || lower.contains('canada') || lower.contains('toronto')) {
      return ('CA', 'Canada', '🇨🇦');
    }
    return ('WG', 'WireGuard VPN', '🛡️');
  }

  Future<bool> connect() async {
    final server = selectedServer.value;
    if (server == null) {
      errorMessage.value = 'No VPN server selected.';
      return false;
    }
    if (!server.isConfigured) {
      errorMessage.value =
          '${server.countryName} has no WireGuard credentials yet. Import or paste a valid .conf file first.';
      return false;
    }

    errorMessage.value = null;
    _handshakeWarned = false;

    try {
      final pkg = await VpnPlatformBridge.getPackageName();
      final effectiveConfig = VpnConfigParser.buildEffectiveConfig(
        rawConfig: server.wgConfigText!,
        dnsOption: dnsOption.value,
        ipv6LeakProtection: ipv6LeakProtection.value,
        excludeSelfApp: excludeVideoEditor.value,
        appPackageName: pkg,
      );

      final validation = await VpnPlatformBridge.validateConfig(effectiveConfig);
      if (validation['valid'] != true) {
        status.value = VpnConnectionStatus.error;
        errorMessage.value =
            validation['error'] as String? ?? 'Invalid WireGuard config.';
        return false;
      }

      status.value = VpnConnectionStatus.requestingPermission;
      final granted = await VpnPlatformBridge.prepareVpn();
      if (!granted) {
        status.value = VpnConnectionStatus.disconnected;
        errorMessage.value = 'Android VPN permission was declined.';
        return false;
      }

      status.value = VpnConnectionStatus.connecting;
      _activeEffectiveConfig = effectiveConfig;

      final nativeState = await VpnPlatformBridge.connect(effectiveConfig);
      if (nativeState == 'connected') {
        _connectedSince = DateTime.now();
        _prevRxBytes = 0;
        _prevTxBytes = 0;
        _prevSampleTime = DateTime.now();
        stats.value = VpnStats(pingMs: server.latencyMs);
        status.value = VpnConnectionStatus.connected;
        _startStatsTimer();
        unawaited(probeSelectedServerLatency());
        return true;
      } else {
        status.value = VpnConnectionStatus.disconnected;
        errorMessage.value = 'WireGuard tunnel did not reach UP state.';
        return false;
      }
    } catch (e) {
      status.value = VpnConnectionStatus.error;
      errorMessage.value = e.toString().replaceAll('PlatformException(', '').replaceAll(')', '');
      _activeEffectiveConfig = null;
      _stopStatsTimer(resetCounters: true);
      return false;
    }
  }

  Future<void> disconnect() async {
    errorMessage.value = null;
    status.value = VpnConnectionStatus.disconnecting;
    _activeEffectiveConfig = null;
    _handshakeWarned = false;

    try {
      await VpnPlatformBridge.disconnect();
    } catch (e) {
      errorMessage.value = 'Disconnect error: $e';
    } finally {
      _stopStatsTimer(resetCounters: true);
      status.value = VpnConnectionStatus.disconnected;
    }
  }

  Future<void> selectServer(VpnServer server) async {
    final wasConnected = isConnected;
    selectedServer.value = server;
    await VpnServerRepository.saveSelectedServerId(server.id);
    errorMessage.value = null;

    if (server.isConfigured) {
      unawaited(probeServerLatency(server.id));
    }
    if (wasConnected && server.isConfigured) {
      await disconnect();
      await connect();
    }
  }

  Future<void> setDnsOption(VpnDnsOption option) async {
    dnsOption.value = option;
    await VpnServerRepository.saveDnsOption(option);
  }

  Future<void> setIpv6LeakProtection(bool enabled) async {
    ipv6LeakProtection.value = enabled;
    await VpnServerRepository.saveIpv6LeakProtection(enabled);
  }

  Future<void> setExcludeVideoEditor(bool enabled) async {
    excludeVideoEditor.value = enabled;
    await VpnServerRepository.saveExcludeVideoEditor(enabled);
  }

  Future<VpnServer?> configureServerFromRaw({
    required String targetServerId,
    required String countryCode,
    required String countryName,
    required String flagEmoji,
    required String city,
    required String rawConfig,
  }) async {
    final parsed = VpnConfigParser.parse(rawConfig);
    final idx = servers.indexWhere((s) => s.id == targetServerId);

    final updated = VpnServer(
      id: targetServerId,
      countryCode: countryCode,
      countryName: countryName,
      flagEmoji: flagEmoji,
      city: city,
      endpoint: parsed.endpoint,
      wgConfigText: rawConfig.trim(),
      availability: VpnServerAvailability.checking,
      isCustom: idx < 0 || servers[idx].isCustom,
    );

    if (idx >= 0) {
      servers[idx] = updated;
    } else {
      servers.insert(0, updated);
    }
    servers.refresh();
    await VpnServerRepository.saveServers(servers);
    await selectServer(updated);
    return servers.firstWhereOrNull((s) => s.id == updated.id);
  }

  Future<String?> pickConfFileText() async {
    final file = await FilePicker.pickFile(type: FileType.any);
    if (file == null || file.path == null) return null;
    return File(file.path!).readAsString();
  }

  Future<void> removeCustomConfig(String serverId) async {
    if (selectedServer.value?.id == serverId && isConnected) {
      await disconnect();
    }
    final isTemplate = VpnServerRepository.defaultDirectoryTemplates
        .any((t) => t.id == serverId);

    if (isTemplate) {
      final template = VpnServerRepository.defaultDirectoryTemplates
          .firstWhere((t) => t.id == serverId);
      final idx = servers.indexWhere((s) => s.id == serverId);
      if (idx >= 0) {
        servers[idx] = template;
      }
    } else {
      servers.removeWhere((s) => s.id == serverId);
    }
    servers.refresh();
    await VpnServerRepository.saveServers(servers);

    if (selectedServer.value?.id == serverId) {
      selectedServer.value = servers.firstOrNull;
    }
  }

  Future<void> probeSelectedServerLatency() async {
    final s = selectedServer.value;
    if (s == null || !s.isConfigured) return;
    await probeServerLatency(s.id);
  }

  Future<void> probeAllConfiguredLatencies() async {
    if (isProbingLatencies.value) return;
    isProbingLatencies.value = true;
    try {
      final configuredIds =
          servers.where((s) => s.isConfigured).map((s) => s.id).toList();
      await Future.wait(configuredIds.map(probeServerLatency));
    } finally {
      isProbingLatencies.value = false;
    }
  }

  Future<void> probeServerLatency(String serverId) async {
    final idx = servers.indexWhere((s) => s.id == serverId);
    if (idx < 0) return;
    final s = servers[idx];
    if (!s.isConfigured) return;

    servers[idx] = s.copyWith(availability: VpnServerAvailability.checking);
    final ping = await VpnPlatformBridge.probeEndpointLatency(s.endpoint);

    final latestIdx = servers.indexWhere((item) => item.id == serverId);
    if (latestIdx < 0) return;

    final updated = servers[latestIdx].copyWith(
      latencyMs: ping,
      clearLatency: ping == null,
      availability: ping != null
          ? VpnServerAvailability.ready
          : VpnServerAvailability.unreachable,
    );
    servers[latestIdx] = updated;
    if (selectedServer.value?.id == serverId) {
      selectedServer.value = updated;
      stats.value = stats.value.copyWith(pingMs: ping);
    }
    await VpnServerRepository.saveServers(servers);
  }

  void _startStatsTimer() {
    _statsTimer?.cancel();
    _statsTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      _pollStats();
    });
  }

  void _stopStatsTimer({bool resetCounters = false}) {
    _statsTimer?.cancel();
    _statsTimer = null;
    if (resetCounters) {
      _connectedSince = null;
      _prevRxBytes = 0;
      _prevTxBytes = 0;
      _prevSampleTime = null;
      stats.value = VpnStats(pingMs: selectedServer.value?.latencyMs);
    }
  }

  Future<void> _pollStats() async {
    final snap = await VpnPlatformBridge.getStats();
    hasPhysicalInternet.value = snap.hasPhysicalInternet;

    if (snap.state == 'disconnected' &&
        status.value == VpnConnectionStatus.connected) {
      _stopStatsTimer(resetCounters: true);
      status.value = VpnConnectionStatus.disconnected;
      return;
    }

    final now = DateTime.now();
    final elapsedSec = _prevSampleTime != null
        ? (now.difference(_prevSampleTime!).inMilliseconds / 1000.0)
            .clamp(0.2, 10.0)
        : 1.0;

    final rxDelta = (snap.rxBytes - _prevRxBytes).clamp(0, 1 << 50);
    final txDelta = (snap.txBytes - _prevTxBytes).clamp(0, 1 << 50);

    _prevRxBytes = snap.rxBytes;
    _prevTxBytes = snap.txBytes;
    _prevSampleTime = now;

    final duration = _connectedSince != null
        ? now.difference(_connectedSince!)
        : Duration.zero;

    if (!_handshakeWarned &&
        status.value == VpnConnectionStatus.connected &&
        snap.latestHandshakeMs == 0 &&
        duration.inSeconds >= 10) {
      _handshakeWarned = true;
      errorMessage.value =
          'Tunnel active, but server handshake has not completed yet. Verify Endpoint IP/port and keys.';
    } else if (snap.latestHandshakeMs > 0 && _handshakeWarned) {
      _handshakeWarned = false;
      errorMessage.value = null;
    }

    stats.value = stats.value.copyWith(
      rxBytes: snap.rxBytes,
      txBytes: snap.txBytes,
      downloadBytesPerSec: rxDelta / elapsedSec,
      uploadBytesPerSec: txDelta / elapsedSec,
      latestHandshakeMs: snap.latestHandshakeMs,
      connectedDuration: duration,
      pingMs: selectedServer.value?.latencyMs,
    );
  }
}
