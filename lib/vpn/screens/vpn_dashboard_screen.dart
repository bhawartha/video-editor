import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import '../../core/constants/app_colors.dart';
import '../controllers/vpn_controller.dart';
import '../models/vpn_server.dart';
import '../models/vpn_stats.dart';
import '../widgets/vpn_config_sheet.dart';
import 'vpn_servers_screen.dart';

class VpnDashboardScreen extends StatelessWidget {
  const VpnDashboardScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final VpnController controller = Get.isRegistered<VpnController>()
        ? Get.find<VpnController>()
        : Get.put(VpnController(), permanent: true);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [AppColors.secondary, AppColors.primary],
                ),
                borderRadius: BorderRadius.circular(9),
              ),
              child: const Icon(Icons.vpn_lock, size: 18, color: Colors.white),
            ),
            const SizedBox(width: 9),
            const Text(
              'WireGuard VPN',
              style: TextStyle(fontWeight: FontWeight.bold, fontSize: 17),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Import / Manage Servers',
            icon: const Icon(Icons.dns_outlined),
            onPressed: () {
              Get.to(() => VpnServersScreen(controller: controller));
            },
          ),
        ],
      ),
      body: Obx(() {
        final st = controller.status.value;
        final server = controller.selectedServer.value;
        final telemetry = controller.stats.value;
        final err = controller.errorMessage.value;

        return ListView(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 28),
          children: [
            _buildPowerDashboardCard(
              context: context,
              controller: controller,
              status: st,
              server: server,
              telemetry: telemetry,
            ),
            if (err != null && err.isNotEmpty) ...[
              const SizedBox(height: 12),
              _buildErrorBanner(err),
            ],
            if (!controller.servers.any((s) => s.isConfigured)) ...[
              const SizedBox(height: 12),
              _buildSetupRequiredBanner(context, controller),
            ],
            const SizedBox(height: 14),
            _buildSelectedServerCard(context, controller, server, telemetry),
            const SizedBox(height: 14),
            _buildTelemetryGrid(telemetry, controller, server),
            const SizedBox(height: 14),
            _buildSecurityControlsCard(controller),
          ],
        );
      }),
    );
  }

  Widget _buildPowerDashboardCard({
    required BuildContext context,
    required VpnController controller,
    required VpnConnectionStatus status,
    required VpnServer? server,
    required VpnStats telemetry,
  }) {
    final Color statusColor = _statusColor(status);
    final String statusTitle = _statusHeadline(status, telemetry);
    final String statusSub = _statusSubtitle(status, server, telemetry);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 22),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            statusColor.withAlpha(32),
            AppColors.surface,
          ],
        ),
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: statusColor.withAlpha(90), width: 1.2),
      ),
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: statusColor.withAlpha(35),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: statusColor.withAlpha(110)),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: BoxDecoration(
                    color: statusColor,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  statusTitle,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: statusColor,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),

          // Large One-Tap Connect / Disconnect Button
          GestureDetector(
            onTap: () async {
              final hasAnyReady = controller.servers.any((s) => s.isConfigured);
              if (!hasAnyReady) {
                await controller.quickImportConfAndConnect();
                return;
              }
              await controller.toggleConnection();
            },
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 260),
              width: 152,
              height: 152,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: statusColor.withAlpha(24),
                border: Border.all(color: statusColor.withAlpha(150), width: 2.5),
                boxShadow: [
                  BoxShadow(
                    color: statusColor.withAlpha(
                      status == VpnConnectionStatus.connected ? 95 : 40,
                    ),
                    blurRadius: status == VpnConnectionStatus.connected ? 28 : 14,
                    spreadRadius: status == VpnConnectionStatus.connected ? 4 : 1,
                  ),
                ],
              ),
              child: Center(
                child: Container(
                  width: 118,
                  height: 118,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        statusColor.withAlpha(220),
                        statusColor.withAlpha(155),
                      ],
                    ),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      if (controller.isBusy)
                        const SizedBox(
                          width: 30,
                          height: 30,
                          child: CircularProgressIndicator(
                            strokeWidth: 3,
                            color: Colors.white,
                          ),
                        )
                      else
                        Icon(
                          status == VpnConnectionStatus.connected
                              ? Icons.power_settings_new
                              : Icons.shield_outlined,
                          size: 38,
                          color: Colors.white,
                        ),
                      const SizedBox(height: 6),
                      Text(
                        _actionButtonLabel(status),
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                          letterSpacing: 0.4,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            statusSub,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 12.5, color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _buildErrorBanner(String message) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.accentRed.withAlpha(28),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.accentRed.withAlpha(110)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.warning_amber_rounded, color: AppColors.accentRed, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(fontSize: 12, color: AppColors.accentRed),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSetupRequiredBanner(
    BuildContext context,
    VpnController controller,
  ) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.primary.withAlpha(24),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.primaryLight.withAlpha(110)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.bolt, size: 18, color: AppColors.secondary),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'One-Tap Quick Setup',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                onPressed: () => _showHowToGetConfDialog(context),
                child: const Text(
                  'Get free .conf?',
                  style: TextStyle(fontSize: 11.5, color: AppColors.secondary),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Pick a WireGuard .conf file once — the app validates it, enables DNS + IPv6 protection, and connects immediately in one step.',
            style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary, height: 1.35),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                flex: 2,
                child: ElevatedButton.icon(
                  onPressed: controller.quickImportConfAndConnect,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 11),
                  ),
                  icon: const Icon(Icons.upload_file, size: 17),
                  label: const Text(
                    'Pick .conf & Connect',
                    style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12.5),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: () async {
                    final clip = await Clipboard.getData('text/plain');
                    final txt = clip?.text?.trim() ?? '';
                    if (txt.contains('[Interface]') && txt.contains('[Peer]')) {
                      await controller.pasteClipboardConfAndConnect(txt);
                    } else if (context.mounted) {
                      await VpnConfigSheet.show(
                        context,
                        controller: controller,
                        initialServer: controller.selectedServer.value,
                      );
                    }
                  },
                  style: OutlinedButton.styleFrom(
                    padding: const EdgeInsets.symmetric(vertical: 11),
                  ),
                  icon: const Icon(Icons.paste, size: 15),
                  label: const Text(
                    'Paste',
                    style: TextStyle(fontSize: 12),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  void _showHowToGetConfDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surface,
        title: const Text(
          'How to Get a Free WireGuard .conf',
          style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold),
        ),
        content: const Text(
          '1. Sign in at account.protonvpn.com (Free plan works).\n'
          '2. Open Downloads -> WireGuard configuration.\n'
          '3. Pick Android + a Free country and tap Create -> Download.\n'
          '4. Come back here and tap CONNECT or Pick .conf & Connect.\n\n'
          'Once imported once, connecting & disconnecting is always 1 tap!',
          style: TextStyle(fontSize: 13, color: AppColors.textSecondary, height: 1.45),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }

  Widget _buildSelectedServerCard(
    BuildContext context,
    VpnController controller,
    VpnServer? server,
    VpnStats telemetry,
  ) {
    return InkWell(
      onTap: () => Get.to(() => VpnServersScreen(controller: controller)),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: AppColors.surface,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.cardBorder),
        ),
        child: Row(
          children: [
            Text(server?.flagEmoji ?? '🌐', style: const TextStyle(fontSize: 30)),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Selected Location',
                    style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
                  ),
                  Text(
                    server != null
                        ? '${server.countryName} • ${server.city}'
                        : 'No location chosen',
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textPrimary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  Text(
                    server?.displayEndpoint ?? 'Tap to configure server',
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 11,
                      color: AppColors.textSecondary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Text(
                  telemetry.pingMs != null ? '${telemetry.pingMs} ms' : '-- ms',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12.5,
                    fontWeight: FontWeight.bold,
                    color: telemetry.pingMs != null
                        ? AppColors.accentGreen
                        : AppColors.textMuted,
                  ),
                ),
                const SizedBox(height: 2),
                const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Change',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.primaryLight,
                      ),
                    ),
                    Icon(
                      Icons.chevron_right,
                      size: 16,
                      color: AppColors.primaryLight,
                    ),
                  ],
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTelemetryGrid(
    VpnStats telemetry,
    VpnController controller,
    VpnServer? server,
  ) {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _MetricTile(
                icon: Icons.south_west,
                iconColor: AppColors.accentGreen,
                label: 'Download Speed',
                value: VpnStats.formatSpeed(telemetry.downloadBytesPerSec),
                subValue: 'Total: ${VpnStats.formatBytes(telemetry.rxBytes)}',
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _MetricTile(
                icon: Icons.north_east,
                iconColor: AppColors.secondary,
                label: 'Upload Speed',
                value: VpnStats.formatSpeed(telemetry.uploadBytesPerSec),
                subValue: 'Total: ${VpnStats.formatBytes(telemetry.txBytes)}',
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Row(
          children: [
            Expanded(
              child: _MetricTile(
                icon: Icons.timer_outlined,
                iconColor: AppColors.primaryLight,
                label: 'Duration',
                value: VpnStats.formatDuration(telemetry.connectedDuration),
                subValue: telemetry.isHandshakeVerified
                    ? 'WG Handshake Verified'
                    : (controller.isConnected ? 'Awaiting Handshake' : 'Standby'),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: InkWell(
                onTap: (server != null && server.isConfigured)
                    ? controller.probeSelectedServerLatency
                    : null,
                borderRadius: BorderRadius.circular(14),
                child: _MetricTile(
                  icon: Icons.data_usage_outlined,
                  iconColor: AppColors.accentYellow,
                  label: 'Data Usage & Ping',
                  value: VpnStats.formatBytes(telemetry.totalBytes),
                  subValue: telemetry.pingMs != null
                      ? 'Latency: ${telemetry.pingMs} ms (tap ping)'
                      : 'Latency: -- ms',
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildSecurityControlsCard(VpnController controller) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(Icons.security, size: 17, color: AppColors.secondary),
              SizedBox(width: 8),
              Text(
                'Protocol, DNS & Leak Protection',
                style: TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          const Text(
            'Secure DNS Resolver',
            style: TextStyle(fontSize: 11.5, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: VpnDnsOption.values.map((opt) {
              final active = controller.dnsOption.value == opt;
              return InkWell(
                onTap: () {
                  controller.setDnsOption(opt);
                  if (controller.isConnected) {
                    Get.snackbar(
                      'DNS Updated',
                      '${opt.label} will apply on your next reconnect.',
                      snackPosition: SnackPosition.BOTTOM,
                    );
                  }
                },
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  decoration: BoxDecoration(
                    color: active
                        ? AppColors.primary.withAlpha(45)
                        : AppColors.surfaceElevated,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: active ? AppColors.primaryLight : AppColors.cardBorder,
                    ),
                  ),
                  child: Text(
                    opt.label,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: active ? FontWeight.bold : FontWeight.w500,
                      color: active ? AppColors.primaryLight : AppColors.textSecondary,
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 10),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'IPv4 & IPv6 Leak Protection',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
            subtitle: const Text(
              'Routes 0.0.0.0/0 and ::/0 through WireGuard to block IPv6 bypass',
              style: TextStyle(fontSize: 11, color: AppColors.textMuted),
            ),
            value: controller.ipv6LeakProtection.value,
            activeThumbColor: AppColors.accentGreen,
            onChanged: (val) => controller.setIpv6LeakProtection(val),
          ),
          SwitchListTile(
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'Bypass VPN for Vidio Editor',
              style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
            ),
            subtitle: const Text(
              'Optional split-tunnel: keep off to route app downloads through VPN',
              style: TextStyle(fontSize: 11, color: AppColors.textMuted),
            ),
            value: controller.excludeVideoEditor.value,
            activeThumbColor: AppColors.primaryLight,
            onChanged: (val) => controller.setExcludeVideoEditor(val),
          ),
        ],
      ),
    );
  }

  Color _statusColor(VpnConnectionStatus s) {
    switch (s) {
      case VpnConnectionStatus.connected:
        return AppColors.accentGreen;
      case VpnConnectionStatus.requestingPermission:
      case VpnConnectionStatus.connecting:
      case VpnConnectionStatus.reconnecting:
        return AppColors.secondary;
      case VpnConnectionStatus.disconnecting:
        return AppColors.accentYellow;
      case VpnConnectionStatus.error:
        return AppColors.accentRed;
      case VpnConnectionStatus.disconnected:
        return AppColors.primaryLight;
    }
  }

  String _statusHeadline(VpnConnectionStatus s, VpnStats stats) {
    switch (s) {
      case VpnConnectionStatus.connected:
        return stats.isHandshakeVerified
            ? 'CONNECTED • WIREGUARD ACTIVE'
            : 'TUNNEL UP • HANDSHAKING';
      case VpnConnectionStatus.requestingPermission:
        return 'PERMISSION REQUIRED';
      case VpnConnectionStatus.connecting:
        return 'CONNECTING...';
      case VpnConnectionStatus.reconnecting:
        return 'RECONNECTING...';
      case VpnConnectionStatus.disconnecting:
        return 'DISCONNECTING...';
      case VpnConnectionStatus.error:
        return 'CONNECTION ERROR';
      case VpnConnectionStatus.disconnected:
        return 'DISCONNECTED';
    }
  }

  String _statusSubtitle(
    VpnConnectionStatus s,
    VpnServer? server,
    VpnStats stats,
  ) {
    switch (s) {
      case VpnConnectionStatus.connected:
        final place = server != null
            ? '${server.countryName} (${server.endpoint})'
            : 'Active WireGuard tunnel';
        return stats.isHandshakeVerified
            ? 'Traffic encrypted via $place'
            : 'Tunnel created for $place — waiting for peer handshake';
      case VpnConnectionStatus.requestingPermission:
        return 'Confirm Android VPN connection permission dialog';
      case VpnConnectionStatus.connecting:
        return 'Starting WireGuard tunnel & configuring secure DNS...';
      case VpnConnectionStatus.reconnecting:
        return 'Recovering tunnel after network change...';
      case VpnConnectionStatus.disconnecting:
        return 'Restoring standard ISP routing...';
      case VpnConnectionStatus.error:
        return 'Tunnel stopped safely — video editor remains unaffected';
      case VpnConnectionStatus.disconnected:
        if (server != null && server.isConfigured) {
          return 'Tap CONNECT to start encrypted WireGuard tunnel to ${server.countryName}';
        }
        return 'Tap CONNECT to pick a WireGuard .conf file & connect in one step.';
    }
  }

  String _actionButtonLabel(VpnConnectionStatus s) {
    switch (s) {
      case VpnConnectionStatus.connected:
        return 'DISCONNECT';
      case VpnConnectionStatus.requestingPermission:
        return 'PERMISSION';
      case VpnConnectionStatus.connecting:
        return 'CONNECTING';
      case VpnConnectionStatus.reconnecting:
        return 'RECOVERING';
      case VpnConnectionStatus.disconnecting:
        return 'STOPPING';
      case VpnConnectionStatus.error:
      case VpnConnectionStatus.disconnected:
        return 'CONNECT';
    }
  }
}

class _MetricTile extends StatelessWidget {
  final IconData icon;
  final Color iconColor;
  final String label;
  final String value;
  final String subValue;

  const _MetricTile({
    required this.icon,
    required this.iconColor,
    required this.label,
    required this.value,
    required this.subValue,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: iconColor),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            value,
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 15,
              fontWeight: FontWeight.bold,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            subValue,
            style: const TextStyle(fontSize: 10.5, color: AppColors.textSecondary),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }
}
