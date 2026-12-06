import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../core/constants/app_colors.dart';
import '../../domain/models/caption_font.dart';
import '../../domain/models/caption_style.dart';
import '../controllers/editor_controller.dart';

/// Legacy bridge for opening the caption style panel
class CaptionStyleSheet {
  static void show(BuildContext context, EditorController controller) {
    controller.openCaptionStyle();
  }
}

/// In-place Caption Style & Typography Panel that sits cleanly in the bottom
/// half of the screen with zero video overlap.
class CaptionStylePanel extends StatelessWidget {
  final EditorController controller;
  final VoidCallback? onClose;

  const CaptionStylePanel({super.key, required this.controller, this.onClose});

  static const List<Color> _paletteColors = [
    Colors.white,
    Color(0xFFFFD700), // Electric Gold
    Color(0xFFFFEB3B), // Bright Yellow
    Color(0xFFFE2C55), // TikTok Pink
    Color(0xFF00E5FF), // Cyber Cyan
    Color(0xFF00E676), // Neon Green
    Color(0xFFFF9100), // Vibrant Orange
    Color(0xFFE040FB), // Neon Purple
    Color(0xFFEEEEEE), // Light Gray
    Color(0xFF212121), // Charcoal
    Colors.black,
  ];

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.surfaceElevated,
      child: Column(
        children: [
          // Header Bar with Back & Done buttons
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: const BoxDecoration(
              color: AppColors.surface,
              border: Border(
                bottom: BorderSide(color: AppColors.cardBorder, width: 0.8),
              ),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    IconButton(
                      icon: const Icon(Icons.arrow_back, size: 20),
                      color: AppColors.textPrimary,
                      tooltip: 'Back to Captions',
                      onPressed: onClose ?? controller.closeCaptionStyle,
                    ),
                    const SizedBox(width: 4),
                    const Text(
                      'Caption Style & Typography',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ],
                ),
                ElevatedButton.icon(
                  onPressed: onClose ?? controller.closeCaptionStyle,
                  icon: const Icon(Icons.check, size: 16),
                  label: const Text('Done'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppColors.primary,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    textStyle: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Scrollable Settings List
          Expanded(
            child: Obx(() {
              final style = controller.captionStyle.value;

              return ListView(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                children: [
                  // Section 1: Presets
                  _buildSectionHeader(
                    Icons.auto_awesome,
                    'Professional Templates',
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 80,
                    child: ListView(
                      scrollDirection: Axis.horizontal,
                      children: [
                        _buildPresetCard(
                          'Hormozi Gold',
                          'ELECTRIC',
                          const Color(0xFFFFD700),
                          () {
                            controller.applyCaptionPreset(
                              CaptionPreset.hormozi,
                            );
                          },
                        ),
                        _buildPresetCard(
                          'Editorial Serif',
                          'agents',
                          const Color(0xFFF5F3EC),
                          () {
                            controller.applyCaptionPreset(
                              CaptionPreset.editorialSerif,
                            );
                          },
                          badgeFontFamily: 'CaptionEditorialItalic',
                        ),
                        _buildPresetCard(
                          'TikTok Bold',
                          'VIBRANT',
                          const Color(0xFFFE2C55),
                          () {
                            controller.applyCaptionPreset(
                              CaptionPreset.tiktokBold,
                            );
                          },
                        ),
                        _buildPresetCard(
                          'Minimal White',
                          'CLEAN',
                          Colors.white,
                          () {
                            controller.applyCaptionPreset(
                              CaptionPreset.minimalWhite,
                            );
                          },
                        ),
                        _buildPresetCard(
                          'Karaoke Yellow',
                          'CLASSIC',
                          const Color(0xFFFFEB3B),
                          () {
                            controller.applyCaptionPreset(
                              CaptionPreset.karaokeYellow,
                            );
                          },
                        ),
                        _buildPresetCard(
                          'Cyber Neon',
                          'CYAN',
                          const Color(0xFF00E5FF),
                          () {
                            controller.applyCaptionPreset(
                              CaptionPreset.cyberNeon,
                            );
                          },
                        ),
                        _buildPresetCard(
                          'Boxed Dark',
                          'CARD',
                          const Color(0xFFFFB300),
                          () {
                            controller.applyCaptionPreset(
                              CaptionPreset.boxedDark,
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Section 2: Subtitle Font Style Picker
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _buildSectionHeader(
                        Icons.font_download_outlined,
                        'Subtitle Font Style',
                      ),
                      Text(
                        style.resolvedFont.displayName,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primaryLight,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  SizedBox(
                    height: 96,
                    child: ListView.builder(
                      scrollDirection: Axis.horizontal,
                      itemCount: CaptionFonts.catalog.length,
                      itemBuilder: (context, idx) {
                        final font = CaptionFonts.catalog[idx];
                        final isSelected = style.fontFamily == font.id;
                        return _buildFontCard(
                          font: font,
                          isSelected: isSelected,
                          onTap: () {
                            controller.updateCaptionStyle(
                              style.copyWith(fontFamily: font.id),
                            );
                          },
                        );
                      },
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Section 3: Subtitle Lines on Screen (1, 2, or 3 Lines)
                  _buildSectionHeader(
                    Icons.format_line_spacing,
                    'Subtitle Lines Display',
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Choose how many lines appear on screen at once:',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      _buildLinesButton(
                        '1 Line',
                        '1-3 words (Punchy)',
                        () => controller.setLinesMode(1),
                        style.linesMode == 1,
                      ),
                      const SizedBox(width: 8),
                      _buildLinesButton(
                        '2 Lines',
                        'Reels / Standard',
                        () => controller.setLinesMode(2),
                        style.linesMode == 2,
                      ),
                      const SizedBox(width: 8),
                      _buildLinesButton(
                        '3 Lines',
                        'Full Sentence',
                        () => controller.setLinesMode(3),
                        style.linesMode == 3,
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Section 3: Position On Screen
                  _buildSectionHeader(Icons.open_with, 'Screen Placement'),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      _buildPositionButton('Top (18%)', () {
                        controller.updateCaptionPosition(0.5, 0.18);
                      }, style.positionY < 0.35),
                      const SizedBox(width: 8),
                      _buildPositionButton(
                        'Center (50%)',
                        () {
                          controller.updateCaptionPosition(0.5, 0.50);
                        },
                        style.positionY >= 0.35 && style.positionY <= 0.65,
                      ),
                      const SizedBox(width: 8),
                      _buildPositionButton(
                        'Reels (78%)',
                        () {
                          controller.updateCaptionPosition(0.5, 0.78);
                        },
                        style.positionY > 0.65 && style.positionY <= 0.85,
                      ),
                      const SizedBox(width: 8),
                      _buildPositionButton('Bottom (90%)', () {
                        controller.updateCaptionPosition(0.5, 0.90);
                      }, style.positionY > 0.85),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Section 4: Font Size & Typography
                  _buildSectionHeader(
                    Icons.text_fields,
                    'Text Size & Typography',
                  ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Font Size',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      Text(
                        '${style.fontSize.toInt()} sp',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: AppColors.primaryLight,
                        ),
                      ),
                    ],
                  ),
                  Slider(
                    value: style.fontSize.clamp(10.0, 38.0),
                    min: 10.0,
                    max: 38.0,
                    divisions: 28,
                    activeColor: AppColors.primary,
                    inactiveColor: AppColors.cardBorder,
                    onChanged: (val) {
                      controller.updateCaptionStyle(
                        style.copyWith(fontSize: val),
                      );
                    },
                  ),
                  const SizedBox(height: 6),

                  // Style Toggles
                  Row(
                    children: [
                      Expanded(
                        child: SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text(
                            'ALL CAPS',
                            style: TextStyle(fontSize: 12),
                          ),
                          value: style.isUppercase,
                          activeThumbColor: AppColors.primary,
                          onChanged: (val) {
                            controller.updateCaptionStyle(
                              style.copyWith(isUppercase: val),
                            );
                          },
                        ),
                      ),
                      Expanded(
                        child: SwitchListTile(
                          contentPadding: EdgeInsets.zero,
                          title: const Text(
                            'Drop Shadow',
                            style: TextStyle(fontSize: 12),
                          ),
                          value: style.hasShadow,
                          activeThumbColor: AppColors.primary,
                          onChanged: (val) {
                            controller.updateCaptionStyle(
                              style.copyWith(hasShadow: val),
                            );
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Section 5: Text Color
                  _buildSectionHeader(Icons.palette_outlined, 'Text Color'),
                  const SizedBox(height: 8),
                  _buildColorPalette(
                    selectedColor: style.textColor,
                    onSelect: (c) => controller.updateCaptionStyle(
                      style.copyWith(textColor: c),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Section 6: Active Word Highlight
                  _buildSectionHeader(Icons.bolt, 'Active Word Highlight'),
                  const SizedBox(height: 6),
                  const Text(
                    'Spoken word text color:',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _buildColorPalette(
                    selectedColor: style.highlightTextColor,
                    onSelect: (c) => controller.updateCaptionStyle(
                      style.copyWith(
                        highlightTextColor: c,
                        hasHighlightBox: false,
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Highlight Border Thickness',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      Text(
                        '${style.highlightOutlineWidth.toStringAsFixed(1)} px',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: AppColors.primaryLight,
                        ),
                      ),
                    ],
                  ),
                  Slider(
                    value: style.highlightOutlineWidth.clamp(0.0, 8.0),
                    min: 0.0,
                    max: 8.0,
                    divisions: 16,
                    activeColor: AppColors.primary,
                    inactiveColor: AppColors.cardBorder,
                    onChanged: (val) {
                      controller.updateCaptionStyle(
                        style.copyWith(highlightOutlineWidth: val),
                      );
                    },
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Highlight Border Color',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  _buildColorPalette(
                    selectedColor: style.highlightOutlineColor,
                    onSelect: (c) => controller.updateCaptionStyle(
                      style.copyWith(highlightOutlineColor: c),
                    ),
                  ),
                  const SizedBox(height: 20),

                  // Section 7: Text Border (Outline) & Color Controls
                  _buildSectionHeader(
                    Icons.border_color,
                    'Text Border (Outline) & Color',
                  ),
                  const SizedBox(height: 6),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Enable Text Border (Outline)',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    subtitle: const Text(
                      'Crisp outline around letters for maximum readability',
                      style: TextStyle(
                        fontSize: 11,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    value: style.hasOutline,
                    activeThumbColor: AppColors.primary,
                    onChanged: (val) {
                      controller.updateCaptionStyle(
                        style.copyWith(hasOutline: val),
                      );
                    },
                  ),
                  if (style.hasOutline) ...[
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Border Width (Thickness)',
                          style: TextStyle(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        Text(
                          '${style.outlineWidth.toStringAsFixed(1)} px',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: AppColors.primaryLight,
                          ),
                        ),
                      ],
                    ),
                    Slider(
                      value: style.outlineWidth.clamp(1.0, 6.0),
                      min: 1.0,
                      max: 6.0,
                      divisions: 10,
                      activeColor: AppColors.primary,
                      inactiveColor: AppColors.cardBorder,
                      onChanged: (val) {
                        controller.updateCaptionStyle(
                          style.copyWith(outlineWidth: val, hasOutline: true),
                        );
                      },
                    ),
                    const SizedBox(height: 6),
                    const Text(
                      'Text Border Color',
                      style: TextStyle(
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 6),
                    _buildColorPalette(
                      selectedColor: style.outlineColor,
                      onSelect: (c) => controller.updateCaptionStyle(
                        style.copyWith(outlineColor: c, hasOutline: true),
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),

                  // Section 8: Subtitle Background Card
                  _buildSectionHeader(
                    Icons.crop_landscape,
                    'Subtitle Box & Background',
                  ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Box Opacity',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      Text(
                        '${(style.boxBackgroundOpacity * 100).toInt()}%',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: AppColors.primaryLight,
                        ),
                      ),
                    ],
                  ),
                  Slider(
                    value: style.boxBackgroundOpacity,
                    min: 0.0,
                    max: 1.0,
                    divisions: 20,
                    activeColor: AppColors.primary,
                    inactiveColor: AppColors.cardBorder,
                    onChanged: (val) {
                      controller.updateCaptionStyle(
                        style.copyWith(boxBackgroundOpacity: val),
                      );
                    },
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Box Background Color',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  _buildColorPalette(
                    selectedColor: style.boxBackgroundColor,
                    onSelect: (c) => controller.updateCaptionStyle(
                      style.copyWith(boxBackgroundColor: c),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Box Corner Radius',
                        style: TextStyle(
                          fontSize: 12,
                          color: AppColors.textSecondary,
                        ),
                      ),
                      Text(
                        '${style.boxBorderRadius.toInt()} px',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: AppColors.primaryLight,
                        ),
                      ),
                    ],
                  ),
                  Slider(
                    value: style.boxBorderRadius,
                    min: 0.0,
                    max: 24.0,
                    divisions: 12,
                    activeColor: AppColors.primary,
                    inactiveColor: AppColors.cardBorder,
                    onChanged: (val) {
                      controller.updateCaptionStyle(
                        style.copyWith(boxBorderRadius: val),
                      );
                    },
                  ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Box Width (Fixed & Stable)',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          Text(
                            'Stays fixed across all subtitles',
                            style: TextStyle(
                              fontSize: 10,
                              color: AppColors.textMuted,
                            ),
                          ),
                        ],
                      ),
                      Text(
                        '${(style.boxMaxWidthPercent * 100).toInt()}%',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: AppColors.primaryLight,
                        ),
                      ),
                    ],
                  ),
                  Slider(
                    value: style.boxMaxWidthPercent.clamp(0.28, 0.96),
                    min: 0.28,
                    max: 0.96,
                    activeColor: AppColors.primary,
                    inactiveColor: AppColors.cardBorder,
                    onChanged: (val) {
                      controller.updateCaptionStyle(
                        style.copyWith(boxMaxWidthPercent: val),
                      );
                    },
                  ),
                  const SizedBox(height: 20),

                  // Done Button at the bottom
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      onPressed: onClose ?? controller.closeCaptionStyle,
                      child: const Text(
                        'Done Styling',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ],
              );
            }),
          ),
        ],
      ),
    );
  }

  static Widget _buildSectionHeader(IconData icon, String title) {
    return Row(
      children: [
        Icon(icon, size: 16, color: AppColors.primaryLight),
        const SizedBox(width: 8),
        Text(
          title,
          style: const TextStyle(
            fontSize: 14,
            fontWeight: FontWeight.bold,
            color: AppColors.textPrimary,
          ),
        ),
      ],
    );
  }

  static Widget _buildFontCard({
    required CaptionFontOption font,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: 128,
        margin: const EdgeInsets.only(right: 10),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? AppColors.primary.withAlpha(55)
              : AppColors.surfaceElevated,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isSelected ? AppColors.primaryLight : AppColors.cardBorder,
            width: isSelected ? 1.8 : 1.0,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: (isSelected ? AppColors.primaryLight : Colors.white)
                        .withAlpha(30),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    font.category,
                    style: TextStyle(
                      fontSize: 8.5,
                      fontWeight: FontWeight.bold,
                      color: isSelected
                          ? AppColors.primaryLight
                          : AppColors.textMuted,
                    ),
                  ),
                ),
                if (isSelected)
                  const Icon(
                    Icons.check_circle,
                    size: 15,
                    color: AppColors.primaryLight,
                  ),
              ],
            ),
            Text(
              font.previewSample,
              style: TextStyle(
                fontFamily: font.flutterFontFamily,
                fontSize: font.isItalic ? 17 : 15,
                fontWeight: font.preserveNativeWeight
                    ? FontWeight.w400
                    : (font.flutterFontFamily != null
                        ? FontWeight.w700
                        : FontWeight.w800),
                letterSpacing: font.isItalic ? -0.2 : null,
                color: Colors.white,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            Text(
              font.displayName,
              style: TextStyle(
                fontSize: 10.5,
                fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
                color: isSelected
                    ? AppColors.primaryLight
                    : AppColors.textSecondary,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  static Widget _buildPresetCard(
    String name,
    String badge,
    Color accentColor,
    VoidCallback onTap, {
    String? badgeFontFamily,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: 110,
        margin: const EdgeInsets.only(right: 10),
        padding: const EdgeInsets.all(10),
        decoration: BoxDecoration(
          color: AppColors.surfaceElevated,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: accentColor.withAlpha(120), width: 1.2),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: accentColor.withAlpha(40),
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                badge,
                style: TextStyle(
                  fontFamily: badgeFontFamily,
                  fontSize: badgeFontFamily != null ? 11 : 9,
                  fontWeight: badgeFontFamily != null
                      ? FontWeight.w400
                      : FontWeight.bold,
                  color: accentColor,
                ),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              name,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  static Widget _buildLinesButton(
    String title,
    String subtitle,
    VoidCallback onTap,
    bool isSelected,
  ) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
          decoration: BoxDecoration(
            color: isSelected ? AppColors.primary : AppColors.surfaceElevated,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isSelected ? AppColors.primaryLight : AppColors.cardBorder,
              width: isSelected ? 1.5 : 1.0,
            ),
          ),
          child: Column(
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  if (isSelected)
                    const Padding(
                      padding: EdgeInsets.only(right: 4.0),
                      child: Icon(Icons.check, size: 14, color: Colors.white),
                    ),
                  Text(
                    title,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: isSelected
                          ? FontWeight.bold
                          : FontWeight.w600,
                      color: isSelected ? Colors.white : AppColors.textPrimary,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                style: TextStyle(
                  fontSize: 9,
                  color: isSelected ? Colors.white70 : AppColors.textSecondary,
                ),
                textAlign: TextAlign.center,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }

  static Widget _buildPositionButton(
    String label,
    VoidCallback onTap,
    bool isSelected,
  ) {
    return Expanded(
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: isSelected ? AppColors.primary : AppColors.surfaceElevated,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: isSelected ? AppColors.primaryLight : AppColors.cardBorder,
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
              color: isSelected ? Colors.white : AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }

  static Widget _buildColorPalette({
    required Color selectedColor,
    required ValueChanged<Color> onSelect,
  }) {
    return SizedBox(
      height: 38,
      child: ListView.builder(
        scrollDirection: Axis.horizontal,
        itemCount: _paletteColors.length,
        itemBuilder: (context, idx) {
          final c = _paletteColors[idx];
          final isSelected = selectedColor.toARGB32() == c.toARGB32();

          return GestureDetector(
            onTap: () => onSelect(c),
            child: Container(
              width: 32,
              height: 32,
              margin: const EdgeInsets.only(right: 8),
              decoration: BoxDecoration(
                color: c,
                shape: BoxShape.circle,
                border: Border.all(
                  color: isSelected ? AppColors.primaryLight : Colors.white24,
                  width: isSelected ? 3.0 : 1.0,
                ),
                boxShadow: isSelected
                    ? [
                        BoxShadow(
                          color: AppColors.primaryLight.withAlpha(160),
                          blurRadius: 6,
                          spreadRadius: 1,
                        ),
                      ]
                    : null,
              ),
              child: isSelected
                  ? Icon(
                      Icons.check,
                      size: 16,
                      color:
                          c == Colors.white ||
                              c == const Color(0xFFFFD700) ||
                              c == const Color(0xFFFFEB3B)
                          ? Colors.black
                          : Colors.white,
                    )
                  : null,
            ),
          );
        },
      ),
    );
  }
}
