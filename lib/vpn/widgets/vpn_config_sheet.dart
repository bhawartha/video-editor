import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import '../../core/constants/app_colors.dart';
import '../controllers/vpn_controller.dart';
import '../models/vpn_server.dart';
import '../services/vpn_platform_bridge.dart';

class VpnConfigSheet extends StatefulWidget {
  final VpnController controller;
  final VpnServer? initialServer;
  final bool connectOnSave;

  const VpnConfigSheet({
    super.key,
    required this.controller,
    this.initialServer,
    this.connectOnSave = true,
  });

  static Future<bool?> show(
    BuildContext context, {
    required VpnController controller,
    VpnServer? initialServer,
    bool connectOnSave = true,
  }) {
    return showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => VpnConfigSheet(
        controller: controller,
        initialServer: initialServer,
        connectOnSave: connectOnSave,
      ),
    );
  }

  @override
  State<VpnConfigSheet> createState() => _VpnConfigSheetState();
}

class _VpnConfigSheetState extends State<VpnConfigSheet> {
  final _flagCtrl = TextEditingController();
  final _countryCtrl = TextEditingController();
  final _cityCtrl = TextEditingController();
  final _rawConfigCtrl = TextEditingController();

  // Manual WireGuard fields
  final _privKeyCtrl = TextEditingController();
  final _addressCtrl = TextEditingController(text: '10.66.66.2/32');
  final _dnsCtrl = TextEditingController(text: '1.1.1.1, 1.0.0.1');
  final _peerPubKeyCtrl = TextEditingController();
  final _endpointCtrl = TextEditingController();

  bool _manualMode = false;
  bool _isSaving = false;
  String? _generatedPublicKey;
  String? _validationError;

  @override
  void initState() {
    super.initState();
    final s = widget.initialServer;
    _flagCtrl.text = s?.flagEmoji ?? '🌐';
    _countryCtrl.text = s?.countryName ?? 'Custom Server';
    _cityCtrl.text = s?.city ?? 'WireGuard Peer';
    _rawConfigCtrl.text = s?.wgConfigText ?? '';
  }

  @override
  void dispose() {
    _flagCtrl.dispose();
    _countryCtrl.dispose();
    _cityCtrl.dispose();
    _rawConfigCtrl.dispose();
    _privKeyCtrl.dispose();
    _addressCtrl.dispose();
    _dnsCtrl.dispose();
    _peerPubKeyCtrl.dispose();
    _endpointCtrl.dispose();
    super.dispose();
  }

  Future<void> _importFromFile() async {
    try {
      final text = await widget.controller.pickConfFileText();
      if (text == null || !mounted) return;
      setState(() {
        _manualMode = false;
        _rawConfigCtrl.text = text;
        _validationError = null;
      });
    } catch (e) {
      setState(() => _validationError = 'Could not read .conf file: $e');
    }
  }

  Future<void> _generateKeys() async {
    try {
      final pair = await VpnPlatformBridge.generateKeyPair();
      if (!mounted) return;
      setState(() {
        _privKeyCtrl.text = pair.privateKey;
        _generatedPublicKey = pair.publicKey;
      });
    } catch (e) {
      setState(() => _validationError = 'Key generation failed: $e');
    }
  }

  Future<void> _saveConfig() async {
    setState(() {
      _validationError = null;
      _isSaving = true;
    });

    try {
      final String rawConfig;
      if (_manualMode) {
        rawConfig = VpnConfigParser.composeRawConfig(
          privateKey: _privKeyCtrl.text,
          address: _addressCtrl.text,
          peerPublicKey: _peerPubKeyCtrl.text,
          endpoint: _endpointCtrl.text,
          dns: _dnsCtrl.text,
        );
      } else {
        rawConfig = _rawConfigCtrl.text.trim();
      }

      // 1. Validate format in Dart + native WireGuard Config.parse
      VpnConfigParser.parse(rawConfig);
      final nativeCheck = await VpnPlatformBridge.validateConfig(rawConfig);
      if (nativeCheck['valid'] != true) {
        throw FormatException(
          nativeCheck['error'] as String? ?? 'Invalid WireGuard config.',
        );
      }

      final targetId =
          widget.initialServer?.id ??
          'custom_${DateTime.now().millisecondsSinceEpoch}';
      final flag = _flagCtrl.text.trim().isEmpty ? '🌐' : _flagCtrl.text.trim();
      final country = _countryCtrl.text.trim().isEmpty
          ? 'Custom Server'
          : _countryCtrl.text.trim();
      final city = _cityCtrl.text.trim().isEmpty
          ? 'WireGuard Peer'
          : _cityCtrl.text.trim();
      final countryCode =
          widget.initialServer?.countryCode ??
          country.substring(0, country.length >= 2 ? 2 : 1).toUpperCase();

      final saved = await widget.controller.configureServerFromRaw(
        targetServerId: targetId,
        countryCode: countryCode,
        countryName: country,
        flagEmoji: flag,
        city: city,
        rawConfig: rawConfig,
      );

      if (mounted) {
        Navigator.of(context).pop(true);
      }
      if (widget.connectOnSave && saved != null && !widget.controller.isConnected) {
        await widget.controller.connect();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _validationError = e.toString().replaceFirst('FormatException: ', '');
        });
      }
    } finally {
      if (mounted) {
        setState(() => _isSaving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return Padding(
      padding: EdgeInsets.fromLTRB(16, 12, 16, 20 + bottomInset),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 12),
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
            ),
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withAlpha(40),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.vpn_key_outlined,
                    color: AppColors.primaryLight,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Configure WireGuard Server',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      Text(
                        'Import a real .conf file or enter WireGuard peer credentials',
                        style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(false),
                  icon: const Icon(Icons.close, color: AppColors.textSecondary),
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Location Metadata Row
            Row(
              children: [
                SizedBox(
                  width: 58,
                  child: _buildTextField(_flagCtrl, 'Flag'),
                ),
                const SizedBox(width: 8),
                Expanded(child: _buildTextField(_countryCtrl, 'Country')),
                const SizedBox(width: 8),
                Expanded(child: _buildTextField(_cityCtrl, 'City / Node')),
              ],
            ),
            const SizedBox(height: 12),

            // Input Mode Switch: .conf Paste/File vs Structured Form
            Row(
              children: [
                Expanded(
                  child: _buildModeChip(
                    label: '.conf File / Paste',
                    selected: !_manualMode,
                    onTap: () => setState(() => _manualMode = false),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _buildModeChip(
                    label: 'Manual Credentials',
                    selected: _manualMode,
                    onTap: () => setState(() => _manualMode = true),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),

            if (!_manualMode) ...[
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      onPressed: _importFromFile,
                      icon: const Icon(Icons.upload_file, size: 17),
                      label: const Text('Import .conf File'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  OutlinedButton.icon(
                    onPressed: () async {
                      final data = await Clipboard.getData('text/plain');
                      final txt = data?.text?.trim() ?? '';
                      if (txt.isNotEmpty && mounted) {
                        setState(() {
                          _rawConfigCtrl.text = txt;
                          _validationError = null;
                        });
                      }
                    },
                    icon: const Icon(Icons.paste, size: 16),
                    label: const Text('Paste'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                controller: _rawConfigCtrl,
                maxLines: 7,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 11.5,
                  color: AppColors.textPrimary,
                ),
                decoration: InputDecoration(
                  hintText:
                      '[Interface]\nPrivateKey = ...\nAddress = 10.66.66.2/32\nDNS = 1.1.1.1\n\n[Peer]\nPublicKey = ...\nEndpoint = server.example.com:51820\nAllowedIPs = 0.0.0.0/0, ::/0',
                  hintStyle: const TextStyle(color: AppColors.textMuted, fontSize: 11),
                  filled: true,
                  fillColor: AppColors.background,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: AppColors.cardBorder),
                  ),
                  enabledBorder: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                    borderSide: const BorderSide(color: AppColors.cardBorder),
                  ),
                ),
              ),
            ] else ...[
              Row(
                children: [
                  Expanded(
                    child: _buildTextField(
                      _privKeyCtrl,
                      'Interface PrivateKey',
                      monospace: true,
                    ),
                  ),
                  const SizedBox(width: 8),
                  ElevatedButton(
                    onPressed: _generateKeys,
                    style: ElevatedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
                      backgroundColor: AppColors.surfaceElevated,
                    ),
                    child: const Text('Gen Keys', style: TextStyle(fontSize: 12)),
                  ),
                ],
              ),
              if (_generatedPublicKey != null) ...[
                const SizedBox(height: 6),
                InkWell(
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: _generatedPublicKey!));
                    Get.snackbar(
                      'Copied Client PublicKey',
                      'Add this public key to your WireGuard server peer list.',
                      snackPosition: SnackPosition.BOTTOM,
                    );
                  },
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.accentGreen.withAlpha(25),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: AppColors.accentGreen.withAlpha(90)),
                    ),
                    child: Text(
                      'Client PublicKey (tap to copy): $_generatedPublicKey',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 10.5,
                        color: AppColors.accentGreen,
                      ),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: _buildTextField(
                      _addressCtrl,
                      'Address (e.g. 10.0.0.2/32)',
                      monospace: true,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _buildTextField(_dnsCtrl, 'DNS', monospace: true),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              _buildTextField(
                _peerPubKeyCtrl,
                'Server Peer PublicKey',
                monospace: true,
              ),
              const SizedBox(height: 8),
              _buildTextField(
                _endpointCtrl,
                'Server Endpoint (e.g. 203.0.113.10:51820)',
                monospace: true,
              ),
            ],

            if (_validationError != null) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: AppColors.accentRed.withAlpha(30),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: AppColors.accentRed.withAlpha(110)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.error_outline, size: 16, color: AppColors.accentRed),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _validationError!,
                        style: const TextStyle(fontSize: 11.5, color: AppColors.accentRed),
                      ),
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: ElevatedButton.icon(
                onPressed: _isSaving ? null : _saveConfig,
                icon: _isSaving
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : Icon(
                        widget.connectOnSave ? Icons.bolt : Icons.check_circle_outline,
                        size: 18,
                      ),
                label: Text(
                  widget.connectOnSave ? 'Save & Connect Now' : 'Validate & Save Server',
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildModeChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: selected ? AppColors.primary.withAlpha(50) : AppColors.surfaceElevated,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: selected ? AppColors.primaryLight : AppColors.cardBorder,
          ),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12,
            fontWeight: selected ? FontWeight.bold : FontWeight.w500,
            color: selected ? AppColors.primaryLight : AppColors.textSecondary,
          ),
        ),
      ),
    );
  }

  Widget _buildTextField(
    TextEditingController ctrl,
    String label, {
    bool monospace = false,
  }) {
    return TextField(
      controller: ctrl,
      style: TextStyle(
        color: AppColors.textPrimary,
        fontSize: monospace ? 11.5 : 13,
        fontFamily: monospace ? 'monospace' : null,
      ),
      decoration: InputDecoration(
        labelText: label,
        labelStyle: const TextStyle(fontSize: 11, color: AppColors.textMuted),
        filled: true,
        fillColor: AppColors.background,
        isDense: true,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppColors.cardBorder),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(10),
          borderSide: const BorderSide(color: AppColors.cardBorder),
        ),
      ),
    );
  }
}
