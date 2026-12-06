import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../core/constants/app_colors.dart';
import '../../domain/models/watermark_region.dart';
import '../controllers/editor_controller.dart';

class WatermarkPanel extends StatelessWidget {
  final EditorController controller;

  const WatermarkPanel({super.key, required this.controller});

  static const List<Color> _patchColors = [
    Color(0xFF000000),
    Color(0xFFFFFFFF),
    Color(0xFF1E293B),
    Color(0xFF334155),
    Color(0xFFDC2626),
    Color(0xFF2563EB),
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.surfaceElevated,
      child: Obx(() {
        final regions = controller.watermarkRegions;
        final strokes = controller.watermarkBrushStrokes;
        final selected = controller.selectedWatermark;
        final isBrushMode = controller.isWatermarkBrushMode.value;
        final isProcessing = controller.isProcessingWatermark.value;
        final isCleaned = controller.isUsingCleanedPreview.value;
        final hasAnySelection =
            regions.any((r) => r.isEnabled) || strokes.isNotEmpty;

        return SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header Row
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: AppColors.accentYellow.withAlpha(30),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.branding_watermark,
                      color: AppColors.accentYellow,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'Watermark Logo Remover',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        Text(
                          isBrushMode
                              ? 'Paint directly on the video over any logo'
                              : 'Drag & resize box on the video over the logo',
                          style: const TextStyle(
                            fontSize: 11,
                            color: AppColors.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 12),

              // Tool Mode Switcher: Box vs Brush Mark
              Row(
                children: [
                  Expanded(
                    child: _toolModeButton(
                      icon: Icons.crop_free,
                      label: 'Box Select (${regions.length})',
                      isActive: !isBrushMode,
                      onTap: () =>
                          controller.isWatermarkBrushMode.value = false,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _toolModeButton(
                      icon: Icons.brush,
                      label: 'Brush Paint (${strokes.length})',
                      isActive: isBrushMode,
                      onTap: () => controller.isWatermarkBrushMode.value = true,
                    ),
                  ),
                ],
              ),

              if (isCleaned) ...[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.accentGreen.withAlpha(25),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: AppColors.accentGreen.withAlpha(100),
                    ),
                  ),
                  child: Row(
                    children: [
                      const Icon(
                        Icons.check_circle,
                        color: AppColors.accentGreen,
                        size: 18,
                      ),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text(
                          'Cleaned video preview active',
                          style: TextStyle(
                            color: AppColors.accentGreen,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      TextButton(
                        onPressed: isProcessing
                            ? null
                            : controller.revertToOriginalVideo,
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        child: const Text(
                          'Revert',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],

              const SizedBox(height: 14),

              // Tool-specific controls
              if (isBrushMode)
                _buildBrushControls(isProcessing)
              else
                _buildBoxControls(regions, selected, isProcessing),

              // Common Action Button (Remove Watermark & Preview)
              if (hasAnySelection) ...[
                const SizedBox(height: 18),
                if (isProcessing)
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColors.primary.withAlpha(90),
                      ),
                    ),
                    child: Column(
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                controller.watermarkStatus.value,
                                style: const TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Text(
                              '${(controller.watermarkProgress.value * 100).toInt()}%',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.bold,
                                color: AppColors.primary,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        LinearProgressIndicator(
                          value: controller.watermarkProgress.value,
                          backgroundColor: Colors.white.withAlpha(20),
                          color: AppColors.primary,
                          minHeight: 6,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        const SizedBox(height: 10),
                        SizedBox(
                          width: double.infinity,
                          child: OutlinedButton.icon(
                            onPressed: controller.cancelWatermarkProcessing,
                            icon: const Icon(
                              Icons.cancel_outlined,
                              size: 16,
                              color: AppColors.accentRed,
                            ),
                            label: const Text(
                              'Cancel',
                              style: TextStyle(color: AppColors.accentRed),
                            ),
                            style: OutlinedButton.styleFrom(
                              side: BorderSide(
                                color: AppColors.accentRed.withAlpha(120),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: ElevatedButton.icon(
                      onPressed: controller.processWatermarkRemoval,
                      icon: const Icon(Icons.auto_fix_high, size: 18),
                      label: const Text(
                        'Remove Watermark & Preview',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.accentGreen,
                        foregroundColor: Colors.black,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                const SizedBox(height: 8),
                const Center(
                  child: Text(
                    'Boxes & brush marks are also applied automatically during Export.',
                    style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                    textAlign: TextAlign.center,
                  ),
                ),
              ],
            ],
          ),
        );
      }),
    );
  }

  Widget _buildBrushControls(bool isProcessing) {
    final strokes = controller.watermarkBrushStrokes;
    final brushRadius = controller.watermarkBrushRadius.value;
    final brushMode = controller.brushRemovalMode.value;
    final strength = controller.brushStrength.value;
    final patchColorVal = controller.brushPatchColorValue.value;
    final isPanZoomMode = controller.isBrushPanZoomMode.value;
    final zoomScale = controller.watermarkZoomScale.value;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Paint vs Move/Zoom Touch Mode Toggle (inside bottom Brush section)
        Row(
          children: [
            Expanded(
              child: GestureDetector(
                onTap: () => controller.isBrushPanZoomMode.value = false,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    vertical: 8,
                    horizontal: 10,
                  ),
                  decoration: BoxDecoration(
                    color: !isPanZoomMode
                        ? AppColors.accentRed.withAlpha(45)
                        : AppColors.surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: !isPanZoomMode
                          ? AppColors.accentRed
                          : Colors.white.withAlpha(20),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.brush,
                        size: 15,
                        color: !isPanZoomMode
                            ? AppColors.accentRed
                            : AppColors.textSecondary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Paint',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: !isPanZoomMode
                              ? FontWeight.bold
                              : FontWeight.w500,
                          color: !isPanZoomMode
                              ? Colors.white
                              : AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: GestureDetector(
                onTap: () => controller.isBrushPanZoomMode.value = true,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    vertical: 8,
                    horizontal: 10,
                  ),
                  decoration: BoxDecoration(
                    color: isPanZoomMode
                        ? AppColors.primary.withAlpha(45)
                        : AppColors.surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: isPanZoomMode
                          ? AppColors.primary
                          : Colors.white.withAlpha(20),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.open_with,
                        size: 15,
                        color: isPanZoomMode
                            ? AppColors.primary
                            : AppColors.textSecondary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        'Move / Zoom',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: isPanZoomMode
                              ? FontWeight.bold
                              : FontWeight.w500,
                          color: isPanZoomMode
                              ? Colors.white
                              : AppColors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (zoomScale > 1.05) ...[
              const SizedBox(width: 8),
              GestureDetector(
                onTap: controller.resetWatermarkZoom,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    vertical: 8,
                    horizontal: 10,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: Colors.white.withAlpha(30)),
                  ),
                  child: Text(
                    '${zoomScale.toStringAsFixed(1)}x ↺',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 10),

        // Brush Actions: Undo & Clear
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: Colors.white.withAlpha(20)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    strokes.isEmpty
                        ? 'Draw with finger on video'
                        : '${strokes.length} brush ${strokes.length == 1 ? 'stroke' : 'strokes'} painted',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  Row(
                    children: [
                      OutlinedButton.icon(
                        onPressed: isProcessing || strokes.isEmpty
                            ? null
                            : controller.undoBrushStroke,
                        icon: const Icon(Icons.undo, size: 15),
                        label: const Text(
                          'Undo',
                          style: TextStyle(fontSize: 11),
                        ),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                      ),
                      const SizedBox(width: 6),
                      OutlinedButton.icon(
                        onPressed: isProcessing || strokes.isEmpty
                            ? null
                            : controller.clearBrushStrokes,
                        icon: const Icon(
                          Icons.delete_outline,
                          size: 15,
                          color: AppColors.accentRed,
                        ),
                        label: const Text(
                          'Clear',
                          style: TextStyle(
                            fontSize: 11,
                            color: AppColors.accentRed,
                          ),
                        ),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          side: BorderSide(
                            color: AppColors.accentRed.withAlpha(100),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Brush Size',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  Text(
                    '${(brushRadius * 1000).round()} px',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: AppColors.accentRed,
                    ),
                  ),
                ],
              ),
              Slider(
                value: brushRadius.clamp(0.015, 0.08),
                min: 0.015,
                max: 0.08,
                activeColor: AppColors.accentRed,
                onChanged: (val) => controller.watermarkBrushRadius.value = val,
              ),
              const Text(
                'Tip: Pinch with 2 fingers to zoom, or select Move / Zoom to slide with 1 finger.',
                style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
              ),
            ],
          ),
        ),

        const SizedBox(height: 14),

        const Text(
          'Brush Removal Method',
          style: TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: 8),
        _buildRemovalModeGrid(
          currentMode: brushMode,
          onSelect: controller.setBrushRemovalMode,
        ),

        if (brushMode == WatermarkRemovalMode.blur ||
            brushMode == WatermarkRemovalMode.pixelate) ...[
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                brushMode == WatermarkRemovalMode.blur
                    ? 'Blur Strength'
                    : 'Pixel Size',
                style: const TextStyle(
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
              Text(
                '${strength.toInt()}',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: AppColors.primary,
                ),
              ),
            ],
          ),
          Slider(
            value: strength.clamp(4.0, 30.0),
            min: 4.0,
            max: 30.0,
            divisions: 26,
            activeColor: AppColors.primary,
            onChanged: (val) =>
                controller.setBrushStrength(val, saveImmediately: false),
            onChangeEnd: (val) => controller.setBrushStrength(val),
          ),
        ],

        if (brushMode == WatermarkRemovalMode.patch) ...[
          const SizedBox(height: 12),
          const Text(
            'Patch Color',
            style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
          ),
          const SizedBox(height: 8),
          _buildPatchColorRow(
            selectedColorValue: patchColorVal,
            onSelect: controller.setBrushPatchColor,
          ),
        ],
      ],
    );
  }

  Widget _buildBoxControls(
    List<WatermarkRegion> regions,
    WatermarkRegion? selected,
    bool isProcessing,
  ) {
    if (regions.isEmpty) {
      return _buildEmptyBoxState(isProcessing);
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: SizedBox(
                height: 36,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: regions.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 8),
                  itemBuilder: (context, index) {
                    final r = regions[index];
                    final isSel = selected?.id == r.id;
                    return GestureDetector(
                      onTap: () => controller.selectWatermark(r.id),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        decoration: BoxDecoration(
                          color: isSel
                              ? AppColors.primary.withAlpha(45)
                              : AppColors.surface,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: isSel
                                ? AppColors.primary
                                : Colors.white.withAlpha(25),
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            GestureDetector(
                              onTap: () => controller.updateWatermarkRegion(
                                r.copyWith(isEnabled: !r.isEnabled),
                              ),
                              child: Icon(
                                r.isEnabled
                                    ? Icons.visibility
                                    : Icons.visibility_off,
                                size: 16,
                                color: r.isEnabled
                                    ? AppColors.accentGreen
                                    : AppColors.textMuted,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              'Logo ${index + 1}',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: isSel
                                    ? FontWeight.bold
                                    : FontWeight.normal,
                                color: r.isEnabled
                                    ? Colors.white
                                    : AppColors.textMuted,
                              ),
                            ),
                            const SizedBox(width: 6),
                            GestureDetector(
                              onTap: () =>
                                  controller.removeWatermarkRegion(r.id),
                              child: const Icon(
                                Icons.close,
                                size: 15,
                                color: AppColors.accentRed,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ),
            ),
            const SizedBox(width: 8),
            ElevatedButton.icon(
              onPressed: isProcessing
                  ? null
                  : () => controller.addWatermarkRegion(),
              icon: const Icon(Icons.add, size: 16),
              label: const Text('Add Box'),
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 8,
                ),
                minimumSize: Size.zero,
                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                textStyle: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),

        if (selected != null) ...[
          const SizedBox(height: 14),
          const Text(
            'Quick Position Snap',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              _cornerButton('Top Left', 'top_left', selected.id),
              const SizedBox(width: 6),
              _cornerButton('Top Right', 'top_right', selected.id),
              const SizedBox(width: 6),
              _cornerButton('Bot Left', 'bottom_left', selected.id),
              const SizedBox(width: 6),
              _cornerButton('Bot Right', 'bottom_right', selected.id),
            ],
          ),

          const SizedBox(height: 14),
          const Text(
            'Removal Method',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 8),
          _buildRemovalModeGrid(
            currentMode: selected.mode,
            onSelect: (mode) =>
                controller.updateWatermarkRegion(selected.copyWith(mode: mode)),
          ),

          if (selected.mode == WatermarkRemovalMode.blur ||
              selected.mode == WatermarkRemovalMode.pixelate) ...[
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  selected.mode == WatermarkRemovalMode.blur
                      ? 'Blur Strength'
                      : 'Pixel Size',
                  style: const TextStyle(
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
                Text(
                  '${selected.blurStrength.toInt()}',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primary,
                  ),
                ),
              ],
            ),
            Slider(
              value: selected.blurStrength.clamp(4.0, 30.0),
              min: 4.0,
              max: 30.0,
              divisions: 26,
              activeColor: AppColors.primary,
              onChanged: (val) => controller.updateWatermarkRegion(
                selected.copyWith(blurStrength: val),
                saveImmediately: false,
              ),
              onChangeEnd: (val) => controller.updateWatermarkRegion(
                selected.copyWith(blurStrength: val),
              ),
            ),
          ],

          if (selected.mode == WatermarkRemovalMode.patch) ...[
            const SizedBox(height: 12),
            const Text(
              'Patch Color',
              style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
            ),
            const SizedBox(height: 8),
            _buildPatchColorRow(
              selectedColorValue: selected.patchColorValue,
              onSelect: (colorVal) => controller.updateWatermarkRegion(
                selected.copyWith(patchColorValue: colorVal),
              ),
            ),
          ],
        ],
      ],
    );
  }

  Widget _buildRemovalModeGrid({
    required WatermarkRemovalMode currentMode,
    required ValueChanged<WatermarkRemovalMode> onSelect,
  }) {
    return GridView.count(
      crossAxisCount: 2,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 8,
      crossAxisSpacing: 8,
      childAspectRatio: 2.7,
      children: WatermarkRemovalMode.values.map((mode) {
        final isModeSelected = currentMode == mode;
        return GestureDetector(
          onTap: () => onSelect(mode),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: isModeSelected
                  ? AppColors.primary.withAlpha(45)
                  : AppColors.surface,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: isModeSelected
                    ? AppColors.primary
                    : Colors.white.withAlpha(20),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  _modeIcon(mode),
                  size: 18,
                  color: isModeSelected
                      ? AppColors.primary
                      : AppColors.textSecondary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        mode.label,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: isModeSelected
                              ? Colors.white
                              : AppColors.textPrimary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      Text(
                        mode == WatermarkRemovalMode.delogo
                            ? 'AI / Delogo'
                            : mode == WatermarkRemovalMode.blur
                            ? 'Smooth blur'
                            : mode == WatermarkRemovalMode.pixelate
                            ? 'Mosaic'
                            : 'Color fill',
                        style: const TextStyle(
                          fontSize: 10,
                          color: AppColors.textMuted,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildPatchColorRow({
    required int selectedColorValue,
    required ValueChanged<int> onSelect,
  }) {
    return Row(
      children: _patchColors.map((color) {
        final isColSel = selectedColorValue == color.toARGB32();
        return GestureDetector(
          onTap: () => onSelect(color.toARGB32()),
          child: Container(
            width: 30,
            height: 30,
            margin: const EdgeInsets.only(right: 10),
            decoration: BoxDecoration(
              color: color,
              shape: BoxShape.circle,
              border: Border.all(
                color: isColSel
                    ? AppColors.primary
                    : Colors.white.withAlpha(60),
                width: isColSel ? 2.5 : 1,
              ),
            ),
            child: isColSel
                ? Icon(
                    Icons.check,
                    size: 16,
                    color: color.computeLuminance() > 0.5
                        ? Colors.black
                        : Colors.white,
                  )
                : null,
          ),
        );
      }).toList(),
    );
  }

  Widget _buildEmptyBoxState(bool isProcessing) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 16),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: Colors.white.withAlpha(18)),
      ),
      child: Column(
        children: [
          const Icon(
            Icons.auto_fix_high,
            size: 32,
            color: AppColors.accentYellow,
          ),
          const SizedBox(height: 8),
          const Text(
            'No Watermark Box Added',
            style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
          ),
          const SizedBox(height: 4),
          const Text(
            'Add a resizable box or switch to "Brush Paint" to draw over any logo.',
            textAlign: TextAlign.center,
            style: TextStyle(fontSize: 11, color: AppColors.textMuted),
          ),
          const SizedBox(height: 12),
          ElevatedButton.icon(
            onPressed: isProcessing
                ? null
                : () => controller.addWatermarkRegion(),
            icon: const Icon(Icons.add_box_outlined, size: 17),
            label: const Text('Add Watermark Box'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
            ),
          ),
        ],
      ),
    );
  }

  Widget _toolModeButton({
    required IconData icon,
    required String label,
    required bool isActive,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 10),
        decoration: BoxDecoration(
          color: isActive ? AppColors.primary.withAlpha(50) : AppColors.surface,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(
            color: isActive ? AppColors.primary : Colors.white.withAlpha(25),
            width: isActive ? 1.5 : 1,
          ),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 16,
              color: isActive ? Colors.white : AppColors.textSecondary,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: isActive ? FontWeight.bold : FontWeight.w500,
                  color: isActive ? Colors.white : AppColors.textSecondary,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _cornerButton(String label, String corner, String id) {
    return Expanded(
      child: OutlinedButton(
        onPressed: () => controller.applyWatermarkCornerPreset(id, corner),
        style: OutlinedButton.styleFrom(
          padding: const EdgeInsets.symmetric(vertical: 8),
          side: BorderSide(color: Colors.white.withAlpha(30)),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
        child: Text(
          label,
          style: const TextStyle(fontSize: 11, color: AppColors.textPrimary),
        ),
      ),
    );
  }

  IconData _modeIcon(WatermarkRemovalMode mode) {
    switch (mode) {
      case WatermarkRemovalMode.delogo:
        return Icons.auto_fix_high;
      case WatermarkRemovalMode.blur:
        return Icons.blur_on;
      case WatermarkRemovalMode.pixelate:
        return Icons.grid_on;
      case WatermarkRemovalMode.patch:
        return Icons.square;
    }
  }
}
