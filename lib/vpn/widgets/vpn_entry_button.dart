import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../core/constants/app_colors.dart';
import '../controllers/vpn_controller.dart';
import '../screens/vpn_dashboard_screen.dart';

/// Compact AppBar action button for opening the independent WireGuard VPN module
/// without altering existing HomeScreen layout or initializing VPN services at boot.
class VpnEntryButton extends StatefulWidget {
  const VpnEntryButton({super.key});

  @override
  State<VpnEntryButton> createState() => _VpnEntryButtonState();
}

class _VpnEntryButtonState extends State<VpnEntryButton> {
  Future<void> _openVpn() async {
    await Get.to(() => const VpnDashboardScreen());
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final bool hasController = Get.isRegistered<VpnController>();

    if (hasController) {
      final vpnCtrl = Get.find<VpnController>();
      return Obx(() => _buildPill(isConnected: vpnCtrl.isConnected));
    }
    return _buildPill(isConnected: false);
  }

  Widget _buildPill({required bool isConnected}) {
    final Color accent = isConnected ? AppColors.accentGreen : AppColors.secondary;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 4),
      child: InkWell(
        onTap: _openVpn,
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: isConnected
                ? AppColors.accentGreen.withAlpha(32)
                : AppColors.surfaceElevated,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: isConnected
                  ? AppColors.accentGreen.withAlpha(150)
                  : AppColors.cardBorder,
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                isConnected ? Icons.vpn_lock : Icons.shield_outlined,
                size: 15,
                color: accent,
              ),
              const SizedBox(width: 5),
              Text(
                isConnected ? 'VPN ON' : 'VPN',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.bold,
                  color: isConnected ? AppColors.accentGreen : AppColors.textPrimary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
