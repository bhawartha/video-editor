import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../core/constants/app_colors.dart';
import '../controllers/vpn_controller.dart';
import '../models/vpn_server.dart';
import '../widgets/vpn_config_sheet.dart';

class VpnServersScreen extends StatelessWidget {
  final VpnController controller;

  const VpnServersScreen({super.key, required this.controller});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: const Text('VPN Server Locations'),
        actions: [
          Obx(
            () => IconButton(
              tooltip: 'Measure Server Latency',
              onPressed: controller.isProbingLatencies.value
                  ? null
                  : controller.probeAllConfiguredLatencies,
              icon: controller.isProbingLatencies.value
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.secondary,
                      ),
                    )
                  : const Icon(Icons.speed),
            ),
          ),
          IconButton(
            tooltip: 'Add WireGuard Server',
            icon: const Icon(Icons.add_circle_outline),
            onPressed: () => VpnConfigSheet.show(context, controller: controller),
          ),
        ],
      ),
      body: Obx(() {
        final servers = controller.servers;
        final selectedId = controller.selectedServer.value?.id;
        final configuredCount = servers.where((s) => s.isConfigured).length;

        return Column(
          children: [
            Container(
              width: double.infinity,
              margin: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.cardBorder),
              ),
              child: Row(
                children: [
                  Icon(
                    configuredCount > 0 ? Icons.verified_user : Icons.info_outline,
                    color: configuredCount > 0
                        ? AppColors.accentGreen
                        : AppColors.accentYellow,
                    size: 20,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      configuredCount > 0
                          ? '$configuredCount server${configuredCount == 1 ? '' : 's'} configured with WireGuard credentials. Tap any country slot below to add more locations.'
                          : 'No fake servers enabled. Import a real WireGuard .conf file or tap any country slot below to configure credentials.',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: ListView.builder(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                itemCount: servers.length,
                itemBuilder: (context, idx) {
                  final server = servers[idx];
                  final isSelected = server.id == selectedId;
                  return _ServerTile(
                    server: server,
                    isSelected: isSelected,
                    onTap: () async {
                      if (!server.isConfigured) {
                        final saved = await VpnConfigSheet.show(
                          context,
                          controller: controller,
                          initialServer: server,
                        );
                        if (saved == true && context.mounted) {
                          Navigator.of(context).pop();
                        }
                      } else {
                        await controller.selectServer(server);
                        if (context.mounted) {
                          Navigator.of(context).pop();
                        }
                      }
                    },
                    onEdit: () => VpnConfigSheet.show(
                      context,
                      controller: controller,
                      initialServer: server,
                    ),
                    onClear: server.isConfigured
                        ? () => controller.removeCustomConfig(server.id)
                        : null,
                  );
                },
              ),
            ),
          ],
        );
      }),
    );
  }
}

class _ServerTile extends StatelessWidget {
  final VpnServer server;
  final bool isSelected;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback? onClear;

  const _ServerTile({
    required this.server,
    required this.isSelected,
    required this.onTap,
    required this.onEdit,
    this.onClear,
  });

  @override
  Widget build(BuildContext context) {
    final statusBadge = _buildAvailabilityBadge();

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      decoration: BoxDecoration(
        color: isSelected
            ? AppColors.primary.withAlpha(28)
            : AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isSelected ? AppColors.primaryLight : AppColors.cardBorder,
          width: isSelected ? 1.5 : 1.0,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          child: Row(
            children: [
              Text(server.flagEmoji, style: const TextStyle(fontSize: 28)),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            server.countryName,
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.bold,
                              color: AppColors.textPrimary,
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        const SizedBox(width: 8),
                        statusBadge,
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      server.city,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    if (server.isConfigured)
                      Text(
                        server.displayEndpoint,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 10.5,
                          color: AppColors.textMuted,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  _buildLatencyChip(),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      InkWell(
                        onTap: onEdit,
                        borderRadius: BorderRadius.circular(6),
                        child: const Padding(
                          padding: EdgeInsets.all(4),
                          child: Icon(
                            Icons.edit_outlined,
                            size: 16,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                      if (onClear != null)
                        InkWell(
                          onTap: onClear,
                          borderRadius: BorderRadius.circular(6),
                          child: const Padding(
                            padding: EdgeInsets.all(4),
                            child: Icon(
                              Icons.delete_outline,
                              size: 16,
                              color: AppColors.accentRed,
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAvailabilityBadge() {
    switch (server.availability) {
      case VpnServerAvailability.ready:
        return _chip('READY', AppColors.accentGreen);
      case VpnServerAvailability.checking:
        return _chip('CHECKING', AppColors.secondary);
      case VpnServerAvailability.unreachable:
        return _chip('UNREACHABLE', AppColors.accentRed);
      case VpnServerAvailability.requiresConfig:
        return _chip('NEEDS .CONF', AppColors.accentYellow);
    }
  }

  Widget _chip(String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: color.withAlpha(32),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(color: color.withAlpha(110), width: 0.7),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 9,
          fontWeight: FontWeight.bold,
          color: color,
        ),
      ),
    );
  }

  Widget _buildLatencyChip() {
    if (!server.isConfigured) {
      return const Text(
        '-- ms',
        style: TextStyle(fontSize: 11.5, color: AppColors.textMuted),
      );
    }
    if (server.availability == VpnServerAvailability.checking) {
      return const Text(
        '... ms',
        style: TextStyle(fontSize: 11.5, color: AppColors.secondary),
      );
    }
    final ms = server.latencyMs;
    if (ms == null) {
      return const Text(
        'Not probed',
        style: TextStyle(fontSize: 11, color: AppColors.textMuted),
      );
    }
    final Color c = ms < 90
        ? AppColors.accentGreen
        : (ms < 180 ? AppColors.accentYellow : AppColors.accentRed);
    return Text(
      '$ms ms',
      style: TextStyle(
        fontFamily: 'monospace',
        fontSize: 12,
        fontWeight: FontWeight.bold,
        color: c,
      ),
    );
  }
}
