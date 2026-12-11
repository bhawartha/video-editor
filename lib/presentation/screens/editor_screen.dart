import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import 'package:video_player/video_player.dart';
import '../../core/constants/app_colors.dart';
import '../../core/utils/popup_menu_helper.dart';
import '../../core/utils/time_utils.dart';
import '../../core/utils/file_utils.dart';
import '../../domain/models/project_model.dart';
import '../../domain/models/caption_sentence.dart';
import '../../domain/models/editor_effects.dart';
import '../../engines/alignment/word_alignment_engine.dart';
import '../../engines/export/video_export_engine.dart';
import '../../services/gallery_bridge.dart';
import '../controllers/editor_controller.dart';
import '../widgets/caption_dialogs.dart';
import '../widgets/caption_style_sheet.dart';
import '../widgets/full_screen_video_viewer.dart';
import '../widgets/watermark_overlay.dart';
import '../widgets/watermark_panel.dart';
import '../widgets/timeline_panel.dart';
import '../widgets/youtube_mp3_sheet.dart';

class EditorScreen extends StatelessWidget {
  final ProjectModel project;

  const EditorScreen({super.key, required this.project});

  @override
  Widget build(BuildContext context) {
    final controller = Get.put(
      EditorController(initialProject: project),
      tag: project.id,
    );

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        title: GestureDetector(
          onTap: () => _showRenameProjectDialog(context, controller),
          child: Obx(
            () => Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    controller.project.value.name,
                    style: const TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 6),
                const Icon(
                  Icons.edit_outlined,
                  size: 15,
                  color: AppColors.textSecondary,
                ),
              ],
            ),
          ),
        ),
        actions: [
          // Aspect Ratio Switcher
          Obx(() {
            final aspectLabel = controller.project.value.aspectRatioLabel;
            return Builder(
              builder: (btnContext) => IconButton(
                tooltip: 'Aspect Ratio',
                icon: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceElevated,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: AppColors.cardBorder),
                  ),
                  child: Text(
                    aspectLabel,
                    style: const TextStyle(
                      fontWeight: FontWeight.bold,
                      fontSize: 12,
                      color: AppColors.primaryLight,
                    ),
                  ),
                ),
                onPressed: () async {
                  final selected =
                      await showAnchoredPopupMenu<ProjectAspectRatio>(
                        anchorContext: btnContext,
                        initialValue: controller.project.value.aspectRatio,
                        color: AppColors.surfaceElevated,
                        items: const [
                          PopupMenuItem(
                            value: ProjectAspectRatio.vertical9x16,
                            child: Text('9:16 (TikTok / Reels / Shorts)'),
                          ),
                          PopupMenuItem(
                            value: ProjectAspectRatio.square1x1,
                            child: Text('1:1 (Square Post)'),
                          ),
                          PopupMenuItem(
                            value: ProjectAspectRatio.landscape16x9,
                            child: Text('16:9 (Landscape YouTube)'),
                          ),
                        ],
                      );
                  if (selected != null) {
                    controller.setAspectRatio(selected);
                  }
                },
              ),
            );
          }),
          const SizedBox(width: 8),
          Obx(
            () => IconButton(
              icon: controller.isSaving.value
                  ? const SizedBox(
                      width: 18,
                      height: 18,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: AppColors.primaryLight,
                      ),
                    )
                  : const Icon(Icons.save_outlined),
              tooltip: 'Save Project',
              onPressed: controller.isSaving.value
                  ? null
                  : () => controller.saveProject(showFeedback: true),
            ),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: SafeArea(
        child: Column(
          children: [
            // Metadata strip
            _buildMetadataStrip(controller),

            // Video Preview Canvas (Pinned at top, NEVER overlapped)
            ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: (MediaQuery.of(context).size.height * 0.40).clamp(
                  250.0,
                  360.0,
                ),
              ),
              child: _buildVideoPreviewCanvas(controller),
            ),

            // Pinned Scrubber & Playback Controls (always visible while editing captions)
            _buildScrubberAndControls(controller),

            // Bottom Section: active editor module tab
            Expanded(
              child: Obx(() => _buildModuleTabContent(context, controller)),
            ),
          ],
        ),
      ),
      bottomNavigationBar: Obx(
        () => BottomNavigationBar(
          type: BottomNavigationBarType.fixed,
          currentIndex: controller.activeTabIndex.value.clamp(0, 4),
          onTap: (index) => controller.activeTabIndex.value = index,
          items: const [
            BottomNavigationBarItem(
              icon: Icon(Icons.subtitles_outlined),
              activeIcon: Icon(Icons.subtitles),
              label: 'Captions',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.timeline_outlined),
              activeIcon: Icon(Icons.timeline),
              label: 'Timeline',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.branding_watermark_outlined),
              activeIcon: Icon(Icons.branding_watermark),
              label: 'Watermark',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.music_video_outlined),
              activeIcon: Icon(Icons.music_video),
              label: 'YT MP3',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.file_upload_outlined),
              activeIcon: Icon(Icons.file_upload),
              label: 'Export',
            ),
          ],
        ),
      ),
    );
  }

  void _showRenameProjectDialog(
    BuildContext context,
    EditorController controller,
  ) {
    final textCtrl = TextEditingController(text: controller.project.value.name);
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceElevated,
        title: const Text(
          'Rename Project',
          style: TextStyle(color: AppColors.textPrimary, fontSize: 17),
        ),
        content: TextField(
          controller: textCtrl,
          autofocus: true,
          style: const TextStyle(color: Colors.white),
          decoration: const InputDecoration(
            hintText: 'Enter project name',
            hintStyle: TextStyle(color: AppColors.textMuted),
          ),
          onSubmitted: (v) {
            controller.renameProject(v);
            Navigator.of(ctx).pop();
          },
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () {
              controller.renameProject(textCtrl.text);
              Navigator.of(ctx).pop();
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
            ),
            child: const Text('Save'),
          ),
        ],
      ),
    );
  }

  void _showAddWordAtStartDialog(
    BuildContext context,
    EditorController controller,
    CaptionSentence sentence,
  ) {
    final textCtrl = TextEditingController();
    final firstWord = sentence.words.isNotEmpty ? sentence.words.first : null;
    final int endMs = firstWord != null ? firstWord.startMs : sentence.endMs;
    final int startMs = math.max(0, endMs - 300);
    final int safeEndMs = endMs > startMs ? endMs : startMs + 300;

    void submit(BuildContext ctx) {
      final word = textCtrl.text.trim();
      if (word.isEmpty) return;
      controller.addWord(sentence.id, -1, word, startMs, safeEndMs);
      Navigator.of(ctx).pop();
    }

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: AppColors.surfaceElevated,
        title: const Text(
          'Add Word at Start',
          style: TextStyle(color: AppColors.textPrimary, fontSize: 17),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: textCtrl,
              autofocus: true,
              style: const TextStyle(color: Colors.white),
              decoration: const InputDecoration(
                hintText: 'Enter word to add before sentence...',
                hintStyle: TextStyle(color: AppColors.textMuted),
              ),
              onSubmitted: (_) => submit(ctx),
            ),
            const SizedBox(height: 8),
            Text(
              'Timing: ${TimeUtils.formatPreciseTimecode(startMs)} → ${TimeUtils.formatPreciseTimecode(safeEndMs)}',
              style: const TextStyle(
                fontFamily: 'monospace',
                fontSize: 11,
                color: AppColors.textSecondary,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => submit(ctx),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: Colors.white,
            ),
            child: const Text('Add'),
          ),
        ],
      ),
    );
  }

  Widget _buildMetadataStrip(EditorController controller) {
    final clip = controller.primaryClip;
    if (clip == null) return const SizedBox.shrink();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      color: AppColors.surface,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              const Icon(
                Icons.videocam_outlined,
                size: 14,
                color: AppColors.secondary,
              ),
              const SizedBox(width: 4),
              Text(
                '${clip.width} x ${clip.height}',
                style: const TextStyle(
                  fontSize: 11,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
          Row(
            children: [
              const Icon(Icons.speed, size: 14, color: AppColors.accentYellow),
              const SizedBox(width: 4),
              Text(
                '${clip.fps.toStringAsFixed(0)} FPS',
                style: const TextStyle(
                  fontSize: 11,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
          Row(
            children: [
              const Icon(
                Icons.data_usage_outlined,
                size: 14,
                color: AppColors.accentGreen,
              ),
              const SizedBox(width: 4),
              Text(
                FileUtils.formatBytes(clip.fileSize),
                style: const TextStyle(
                  fontSize: 11,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
          Obx(
            () => Text(
              controller.isSaving.value ? 'Saving...' : 'Saved',
              style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildVideoPreviewCanvas(EditorController controller) {
    return Center(
      child: Obx(() {
        if (!controller.isVideoInitialized.value ||
            controller.videoPlayerController == null) {
          return const Center(
            child: CircularProgressIndicator(color: AppColors.primary),
          );
        }

        final targetRatio = controller.project.value.aspectRatioValue;

        return AspectRatio(
          aspectRatio: targetRatio,
          child: Container(
            color: Colors.black,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final videoSize = controller.videoPlayerController!.value.size;
                return _ZoomableVideoCanvas(
                  controller: controller,
                  constraints: constraints,
                  videoSize: videoSize,
                );
              },
            ),
          ),
        );
      }),
    );
  }

  /// Real-time live caption overlay with word-level karaoke highlight & drag repositioning
  static Widget buildLiveCaptionOverlay(
    EditorController controller,
    BoxConstraints constraints, {
    bool ignoreTouches = false,
  }) {
    return Obx(() {
      final pos = controller.currentPositionMs.value;
      final currentSentence = controller.getCurrentSentence(pos);

      if (currentSentence == null || currentSentence.words.isEmpty) {
        return const SizedBox.shrink();
      }

      final style = controller.captionStyle.value;
      final resolvedFont = style.resolvedFont;
      final String? activeFontFamily = resolvedFont.flutterFontFamily;
      final bool isTightFont =
          resolvedFont.id == 'pacifico' ||
          resolvedFont.id == 'lobster' ||
          resolvedFont.isItalic;
      final double letterSpacing = resolvedFont.isItalic
          ? -0.2
          : (isTightFont ? 0.0 : (style.isUppercase ? 0.8 : 0.3));
      final FontWeight effectiveWeight = resolvedFont.preserveNativeWeight
          ? FontWeight.w400
          : (activeFontFamily != null
                ? (style.isBold ? FontWeight.w700 : FontWeight.w400)
                : (style.isBold ? FontWeight.w800 : FontWeight.w600));
      final lineRows = WordAlignmentEngine.splitWordsIntoLines(
        currentSentence.words,
        style.linesMode,
      );

      // Stable fixed box size (constant width and height across all subtitles)
      final double fixedBoxWidth =
          constraints.maxWidth * style.boxMaxWidthPercent.clamp(0.28, 0.96);
      final double lineHeight = style.fontSize * 1.35;
      final double fixedBoxHeight =
          (style.linesMode * lineHeight) + (style.boxPaddingV * 2.0) + 8.0;

      final double halfWFrac = (fixedBoxWidth / 2.0) / constraints.maxWidth;
      final double halfHFrac = (fixedBoxHeight / 2.0) / constraints.maxHeight;
      final double clampedPosX = style.positionX
          .clamp(halfWFrac, math.max(halfWFrac, 1.0 - halfWFrac))
          .toDouble();
      final double clampedPosY = style.positionY
          .clamp(halfHFrac, math.max(halfHFrac, 1.0 - halfHFrac))
          .toDouble();

      final double boxLeft =
          (clampedPosX * constraints.maxWidth - fixedBoxWidth / 2.0).clamp(
            0.0,
            math.max(0.0, constraints.maxWidth - fixedBoxWidth),
          );
      final double boxTop =
          (clampedPosY * constraints.maxHeight - fixedBoxHeight / 2.0).clamp(
            0.0,
            math.max(0.0, constraints.maxHeight - fixedBoxHeight),
          );

      final bool showResizeHandle =
          controller.activeTabIndex.value == 0 && !controller.isPlaying.value;
      final double padHandle = showResizeHandle ? 10.0 : 0.0;

      return Positioned(
        left: boxLeft,
        top: boxTop,
        width: fixedBoxWidth + padHandle,
        height: fixedBoxHeight + padHandle,
        child: IgnorePointer(
          ignoring: ignoreTouches,
          child: Stack(
            children: [
              Positioned(
                left: 0,
                top: 0,
                width: fixedBoxWidth,
                height: fixedBoxHeight,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onPanStart: (_) {},
                  onPanUpdate: (details) {
                    final dx = details.delta.dx / constraints.maxWidth;
                    final dy = details.delta.dy / constraints.maxHeight;
                    final double newX = (clampedPosX + dx)
                        .clamp(halfWFrac, math.max(halfWFrac, 1.0 - halfWFrac))
                        .toDouble();
                    final double newY = (clampedPosY + dy)
                        .clamp(halfHFrac, math.max(halfHFrac, 1.0 - halfHFrac))
                        .toDouble();
                    controller.updateCaptionPosition(
                      newX,
                      newY,
                      saveImmediately: false,
                    );
                  },
                  onPanEnd: (_) => controller.saveProject(showFeedback: false),
                  child: Container(
                    width: fixedBoxWidth,
                    height: fixedBoxHeight,
                    alignment: Alignment.center,
                    padding: EdgeInsets.symmetric(
                      horizontal: style.boxPaddingH,
                      vertical: style.boxPaddingV,
                    ),
                    decoration: BoxDecoration(
                      color: style.boxBackgroundOpacity > 0
                          ? style.boxBackgroundColor.withAlpha(
                              (style.boxBackgroundOpacity * 255).toInt(),
                            )
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(
                        style.boxBorderRadius,
                      ),
                      border: Border.all(
                        color: Colors.white.withAlpha(
                          style.boxBackgroundOpacity > 0 ? 45 : 0,
                        ),
                        width: 0.5,
                      ),
                      boxShadow:
                          style.hasShadow && style.boxBackgroundOpacity > 0.1
                          ? [
                              BoxShadow(
                                color: Colors.black.withAlpha(140),
                                blurRadius: 8,
                                offset: const Offset(0, 3),
                              ),
                            ]
                          : null,
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: lineRows.map((rowWords) {
                          return Padding(
                            padding: EdgeInsets.symmetric(
                              vertical: style.linesMode == 1 ? 0.0 : 2.0,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: rowWords.map((w) {
                                final isCurrentWord =
                                    pos >= w.startMs && pos <= w.endMs;
                                final wordText = style.isUppercase
                                    ? w.text.toUpperCase()
                                    : w.text;

                                return Padding(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 3.0,
                                  ),
                                  child: Stack(
                                    alignment: Alignment.center,
                                    children: [
                                      // Text Border (Outline stroke around letters)
                                      if (isCurrentWord
                                          ? style.highlightOutlineWidth > 0
                                          : (style.hasOutline &&
                                                style.outlineWidth > 0))
                                        Text(
                                          wordText,
                                          style: TextStyle(
                                            fontFamily: activeFontFamily,
                                            fontSize: style.fontSize,
                                            fontWeight: effectiveWeight,
                                            letterSpacing: letterSpacing,
                                            foreground: Paint()
                                              ..style = PaintingStyle.stroke
                                              ..strokeWidth =
                                                  (isCurrentWord
                                                      ? style
                                                            .highlightOutlineWidth
                                                      : style.outlineWidth) *
                                                  2.2
                                              ..strokeCap = StrokeCap.round
                                              ..strokeJoin = StrokeJoin.round
                                              ..color = isCurrentWord
                                                  ? style.highlightOutlineColor
                                                  : style.outlineColor,
                                          ),
                                        ),

                                      // Text Fill Color (Normal text or highlighted active word)
                                      Text(
                                        wordText,
                                        style: TextStyle(
                                          fontFamily: activeFontFamily,
                                          color: isCurrentWord
                                              ? style.highlightTextColor
                                              : style.textColor,
                                          fontSize: style.fontSize,
                                          fontWeight: effectiveWeight,
                                          letterSpacing: letterSpacing,
                                          shadows:
                                              style.hasShadow &&
                                                  !style.hasOutline
                                              ? [
                                                  Shadow(
                                                    blurRadius: 4,
                                                    color: Colors.black
                                                        .withAlpha(220),
                                                    offset: const Offset(
                                                      1.5,
                                                      1.5,
                                                    ),
                                                  ),
                                                ]
                                              : null,
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }).toList(),
                            ),
                          );
                        }).toList(),
                      ),
                    ),
                  ),
                ),
              ),
              if (showResizeHandle)
                Positioned(
                  right: 0,
                  bottom: 0,
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onPanStart: (_) {},
                    onPanUpdate: (details) {
                      final cur = controller.captionStyle.value;
                      final double nextWidthPct =
                          (cur.boxMaxWidthPercent +
                                  (details.delta.dx * 2.0) /
                                      constraints.maxWidth)
                              .clamp(0.28, 0.96);
                      final double nextFontSize =
                          (cur.fontSize + details.delta.dy * 0.22).clamp(
                            10.0,
                            38.0,
                          );
                      final double nextW = constraints.maxWidth * nextWidthPct;
                      final double nextH =
                          (cur.linesMode * nextFontSize * 1.35) +
                          (cur.boxPaddingV * 2.0) +
                          8.0;
                      final double hw = (nextW / 2.0) / constraints.maxWidth;
                      final double hh = (nextH / 2.0) / constraints.maxHeight;
                      controller.updateCaptionStyle(
                        cur.copyWith(
                          boxMaxWidthPercent: nextWidthPct,
                          fontSize: nextFontSize,
                          positionX: cur.positionX.clamp(
                            hw,
                            math.max(hw, 1.0 - hw),
                          ),
                          positionY: cur.positionY.clamp(
                            hh,
                            math.max(hh, 1.0 - hh),
                          ),
                        ),
                      );
                    },
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        color: AppColors.accentYellow,
                        shape: BoxShape.circle,
                        border: Border.all(color: Colors.black, width: 1.5),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withAlpha(140),
                            blurRadius: 4,
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.open_in_full,
                        size: 13,
                        color: Colors.black,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    });
  }

  Widget _buildScrubberAndControls(EditorController controller) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 4),
      decoration: const BoxDecoration(
        color: AppColors.surface,
        border: Border(
          bottom: BorderSide(color: AppColors.cardBorder, width: 0.6),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Timecode + Scrubber Slider + Duration on one compact row
          Row(
            children: [
              Obx(
                () => Text(
                  TimeUtils.formatPreciseTimecode(
                    controller.currentPositionMs.value,
                  ),
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: AppColors.primaryLight,
                  ),
                ),
              ),
              Expanded(
                child: Obx(() {
                  final max = controller.totalDurationMs.value.toDouble();
                  final current = controller.currentPositionMs.value
                      .toDouble()
                      .clamp(0.0, max > 0 ? max : 1.0);

                  return SliderTheme(
                    data: SliderThemeData(
                      thumbColor: AppColors.primary,
                      activeTrackColor: AppColors.primary,
                      inactiveTrackColor: AppColors.cardBorder,
                      trackHeight: 3,
                      thumbShape: const RoundSliderThumbShape(
                        enabledThumbRadius: 5,
                      ),
                      overlayShape: const RoundSliderOverlayShape(
                        overlayRadius: 11,
                      ),
                    ),
                    child: Slider(
                      value: current,
                      min: 0.0,
                      max: max > 0 ? max : 1.0,
                      onChanged: (val) {
                        controller.seekTo(val.round());
                      },
                    ),
                  );
                }),
              ),
              Obx(
                () => Text(
                  TimeUtils.formatPreciseTimecode(
                    controller.totalDurationMs.value,
                  ),
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 11,
                    color: AppColors.textMuted,
                  ),
                ),
              ),
            ],
          ),

          // Playback Buttons
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton(
                icon: const Icon(Icons.replay_10, size: 22),
                color: AppColors.textSecondary,
                tooltip: '-10s',
                onPressed: () {
                  controller.seekTo(controller.currentPositionMs.value - 10000);
                },
              ),
              const SizedBox(width: 16),
              Obx(
                () => Container(
                  decoration: const BoxDecoration(
                    gradient: LinearGradient(
                      colors: [AppColors.primary, AppColors.secondary],
                    ),
                    shape: BoxShape.circle,
                  ),
                  child: IconButton(
                    icon: Icon(
                      controller.isPlaying.value
                          ? Icons.pause
                          : Icons.play_arrow,
                      color: Colors.white,
                      size: 28,
                    ),
                    onPressed: controller.togglePlayPause,
                  ),
                ),
              ),
              const SizedBox(width: 16),
              IconButton(
                icon: const Icon(Icons.forward_10, size: 22),
                color: AppColors.textSecondary,
                tooltip: '+10s',
                onPressed: () {
                  controller.seekTo(controller.currentPositionMs.value + 10000);
                },
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildModuleTabContent(
    BuildContext context,
    EditorController controller,
  ) {
    switch (controller.activeTabIndex.value) {
      case 0:
        return _buildCaptionsTab(context, controller);
      case 1:
        return _buildTimelineTab(controller);
      case 2:
        return _buildWatermarkTab(controller);
      case 3:
        return _buildYoutubeMp3Tab(controller);
      case 4:
        return _buildExportTab(controller);
      default:
        return const SizedBox.shrink();
    }
  }

  /// Module B & C: Advanced Caption Editor & AI Generator
  Widget _buildCaptionsTab(BuildContext context, EditorController controller) {
    return Obx(() {
      if (controller.isEditingCaptionStyle.value) {
        return CaptionStylePanel(
          controller: controller,
          onClose: controller.closeCaptionStyle,
        );
      }

      return Container(
        padding: const EdgeInsets.all(16),
        color: AppColors.surfaceElevated,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header Bar
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'AI Automatic Captions',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        fontSize: 16,
                      ),
                    ),
                    Obx(
                      () => Text(
                        '${controller.project.value.captions.length} sentence segments',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.textMuted,
                        ),
                      ),
                    ),
                  ],
                ),
                Row(
                  children: [
                    OutlinedButton.icon(
                      onPressed: () =>
                          CaptionStyleSheet.show(context, controller),
                      icon: const Icon(Icons.palette_outlined, size: 16),
                      label: const Text('Style'),
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppColors.primaryLight,
                        side: const BorderSide(color: AppColors.cardBorder),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ElevatedButton.icon(
                      onPressed: controller.isTranscribing.value
                          ? null
                          : () => CaptionDialogs.showGenerateCaptionsDialog(
                              context,
                              controller,
                            ),
                      icon: const Icon(Icons.auto_awesome, size: 16),
                      label: Text(
                        controller.isTranscribing.value
                            ? 'Transcribing...'
                            : 'Generate',
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),

            // Transcription Progress Card
            Obx(() {
              if (!controller.isTranscribing.value) {
                return const SizedBox.shrink();
              }

              return Container(
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.surface,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.primary.withAlpha(120)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: AppColors.primaryLight,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              controller.transcriptionStatus.value,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppColors.textPrimary,
                              ),
                            ),
                          ],
                        ),
                        Text(
                          '${(controller.transcriptionProgress.value * 100).toInt()}%',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primaryLight,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(4),
                      child: LinearProgressIndicator(
                        value: controller.transcriptionProgress.value,
                        backgroundColor: AppColors.cardBorder,
                        valueColor: const AlwaysStoppedAnimation<Color>(
                          AppColors.primary,
                        ),
                        minHeight: 6,
                      ),
                    ),
                  ],
                ),
              );
            }),

            // Captions List or Empty State
            Expanded(
              child: Obx(() {
                final captions = controller.project.value.captions;

                if (captions.isEmpty && !controller.isTranscribing.value) {
                  return Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: const [
                        Icon(
                          Icons.subtitles_outlined,
                          size: 40,
                          color: AppColors.textMuted,
                        ),
                        SizedBox(height: 8),
                        Text(
                          'No captions generated yet.',
                          style: TextStyle(
                            color: AppColors.textSecondary,
                            fontSize: 13,
                          ),
                        ),
                        SizedBox(height: 4),
                        Text(
                          'Tap "Generate Captions" above to extract audio and transcribe with Whisper.',
                          style: TextStyle(
                            color: AppColors.textMuted,
                            fontSize: 11,
                          ),
                        ),
                      ],
                    ),
                  );
                }

                return ListView.builder(
                  itemCount: captions.length,
                  itemBuilder: (context, idx) {
                    final sentence = captions[idx];
                    return _buildSentenceCard(
                      context,
                      controller,
                      sentence,
                      idx,
                    );
                  },
                );
              }),
            ),
          ],
        ),
      );
    });
  }

  /// Sentence Card displaying interactive word chips
  Widget _buildSentenceCard(
    BuildContext context,
    EditorController controller,
    CaptionSentence sentence,
    int index,
  ) {
    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header with Timecode Range & Actions
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              InkWell(
                borderRadius: BorderRadius.circular(6),
                onTap: () => CaptionDialogs.showSentenceTimingDialog(
                  context,
                  controller,
                  sentence,
                ),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.surfaceElevated,
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(color: AppColors.primary.withAlpha(70)),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.schedule,
                        size: 12,
                        color: AppColors.primaryLight,
                      ),
                      const SizedBox(width: 5),
                      Text(
                        '${TimeUtils.formatPreciseTimecode(sentence.startMs)} → ${TimeUtils.formatPreciseTimecode(sentence.endMs)}',
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppColors.primaryLight,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  IconButton(
                    icon: const Icon(
                      Icons.play_circle_outline,
                      size: 20,
                      color: AppColors.secondary,
                    ),
                    tooltip: 'Replay Sentence',
                    visualDensity: VisualDensity.compact,
                    onPressed: () => controller.replaySentence(sentence),
                  ),
                  Builder(
                    builder: (btnContext) => IconButton(
                      icon: const Icon(
                        Icons.more_horiz,
                        size: 18,
                        color: AppColors.textMuted,
                      ),
                      visualDensity: VisualDensity.compact,
                      onPressed: () async {
                        final val = await showAnchoredPopupMenu<String>(
                          anchorContext: btnContext,
                          color: AppColors.surfaceElevated,
                          items: const [
                            PopupMenuItem(
                              value: 'timing',
                              child: Text('Adjust Start & Stop Timing'),
                            ),
                            PopupMenuItem(
                              value: 'merge',
                              child: Text('Merge with next sentence'),
                            ),
                            PopupMenuItem(
                              value: 'delete',
                              child: Text(
                                'Delete sentence',
                                style: TextStyle(color: AppColors.accentRed),
                              ),
                            ),
                          ],
                        );
                        if (!context.mounted) return;
                        if (val == 'timing') {
                          CaptionDialogs.showSentenceTimingDialog(
                            context,
                            controller,
                            sentence,
                          );
                        } else if (val == 'merge') {
                          controller.mergeWithNextSentence(sentence.id);
                        } else if (val == 'delete') {
                          controller.deleteSentence(sentence.id);
                        }
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 8),

          // Interactive Word Chips
          Obx(() {
            final pos = controller.currentPositionMs.value;

            return Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                // Add Word at Start Button
                Tooltip(
                  message: 'Add word at start',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(8),
                    onTap: () => _showAddWordAtStartDialog(
                      context,
                      controller,
                      sentence,
                    ),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: AppColors.primary.withAlpha(120),
                        ),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: const Icon(
                        Icons.add,
                        size: 14,
                        color: AppColors.primaryLight,
                      ),
                    ),
                  ),
                ),

                ...sentence.words.map((word) {
                  final isCurrentWord =
                      pos >= word.startMs && pos <= word.endMs;

                  return GestureDetector(
                    onTap: () => CaptionDialogs.showWordEditDialog(
                      context,
                      controller,
                      sentence,
                      word,
                    ),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: isCurrentWord
                            ? AppColors.accentYellow
                            : (word.isEdited
                                  ? AppColors.primary.withAlpha(50)
                                  : AppColors.surfaceElevated),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: isCurrentWord
                              ? AppColors.accentYellow
                              : (word.isEdited
                                    ? AppColors.primaryLight
                                    : AppColors.cardBorder),
                        ),
                      ),
                      child: Text(
                        word.text,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: isCurrentWord
                              ? FontWeight.bold
                              : FontWeight.w500,
                          color: isCurrentWord
                              ? Colors.black
                              : AppColors.textPrimary,
                        ),
                      ),
                    ),
                  );
                }),

                // Add Word Button
                InkWell(
                  borderRadius: BorderRadius.circular(8),
                  onTap: () {
                    final lastWord = sentence.words.isNotEmpty
                        ? sentence.words.last
                        : null;
                    final start = lastWord != null
                        ? lastWord.endMs
                        : sentence.startMs;
                    controller.addWord(
                      sentence.id,
                      sentence.words.length - 1,
                      'word',
                      start,
                      start + 300,
                    );
                  },
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      border: Border.all(
                        color: AppColors.cardBorder,
                        style: BorderStyle.solid,
                      ),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Icon(
                      Icons.add,
                      size: 14,
                      color: AppColors.textMuted,
                    ),
                  ),
                ),
              ],
            );
          }),
        ],
      ),
    );
  }

  Widget _buildTimelineTab(EditorController controller) {
    return TimelinePanel(controller: controller);
  }

  Widget _buildWatermarkTab(EditorController controller) {
    return WatermarkPanel(controller: controller);
  }

  Widget _buildYoutubeMp3Tab(EditorController controller) {
    return YoutubeMp3Sheet(
      isEmbedded: true,
      onUseInVideo: (path, name) {
        controller.applyBackgroundMusic(path, name);
        controller.activeTabIndex.value = 1;
      },
    );
  }

  Widget _buildExportTab(EditorController controller) {
    return Obx(() {
      final isExporting = controller.isExporting.value;
      final exportedPath = controller.exportedVideoPath.value;
      final project = controller.project.value;

      return ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Header
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [AppColors.accentGreen, AppColors.primary],
                  ),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(
                  Icons.file_upload,
                  color: Colors.white,
                  size: 20,
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Export Video (MP4)',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  Text(
                    '${project.captions.length} captions • ${project.captionStyle.linesMode} lines mode',
                    style: const TextStyle(
                      fontSize: 11,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Active Rendering Progress Card
          if (isExporting) ...[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.accentGreen.withAlpha(140)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.accentGreen,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            controller.exportStatus.value,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                      Text(
                        '${(controller.exportProgress.value * 100).toInt()}%',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: AppColors.accentGreen,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: LinearProgressIndicator(
                      value: controller.exportProgress.value,
                      backgroundColor: AppColors.cardBorder,
                      valueColor: const AlwaysStoppedAnimation<Color>(
                        AppColors.accentGreen,
                      ),
                      minHeight: 8,
                    ),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    height: 36,
                    child: OutlinedButton.icon(
                      onPressed: controller.cancelExport,
                      icon: const Icon(
                        Icons.cancel,
                        size: 16,
                        color: Colors.redAccent,
                      ),
                      label: const Text(
                        'Cancel Export',
                        style: TextStyle(color: Colors.redAccent, fontSize: 12),
                      ),
                      style: OutlinedButton.styleFrom(
                        side: const BorderSide(color: Colors.redAccent),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],

          // Exported Video Success Card
          if (exportedPath != null && !isExporting) ...[
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.accentGreen, width: 1.5),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: const [
                      Icon(
                        Icons.check_circle,
                        color: AppColors.accentGreen,
                        size: 22,
                      ),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Export Complete! Video Saved to Gallery',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 14,
                            color: AppColors.accentGreen,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    exportedPath,
                    style: const TextStyle(
                      fontSize: 11,
                      fontFamily: 'monospace',
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Indexed in device MediaStore (Movies/VidioEditor). Visible in Google Photos & device Gallery.',
                    style: TextStyle(fontSize: 10, color: AppColors.textMuted),
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    height: 40,
                    child: ElevatedButton.icon(
                      onPressed: () => GalleryBridge.openVideo(exportedPath),
                      icon: const Icon(Icons.play_circle_fill, size: 18),
                      label: const Text('View Video in Gallery / Player'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.accentGreen,
                        foregroundColor: Colors.black,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
          ],

          // 1. Resolution Selection
          const Text(
            'Export Resolution',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: ExportResolution.values.map((res) {
              final isSelected = (controller.selectedResolution.value == res);
              return ChoiceChip(
                label: Text(res.label),
                selected: isSelected,
                onSelected: isExporting
                    ? null
                    : (_) => controller.selectedResolution.value = res,
              );
            }).toList(),
          ),
          const SizedBox(height: 16),

          // 2. Encoding Quality Selection
          const Text(
            'Encoding Quality',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: ExportQuality.values.map((q) {
              final isSelected = (controller.selectedQuality.value == q);
              return ChoiceChip(
                label: Text(q.label),
                selected: isSelected,
                onSelected: isExporting
                    ? null
                    : (_) => controller.selectedQuality.value = q,
              );
            }).toList(),
          ),
          const SizedBox(height: 16),

          // 3. Frame Rate (FPS)
          const Text(
            'Frame Rate',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              ChoiceChip(
                label: const Text('24 FPS (Cinematic)'),
                selected: controller.selectedFps.value == 24,
                onSelected: isExporting
                    ? null
                    : (_) => controller.selectedFps.value = 24,
              ),
              ChoiceChip(
                label: const Text('30 FPS (Standard)'),
                selected: controller.selectedFps.value == 30,
                onSelected: isExporting
                    ? null
                    : (_) => controller.selectedFps.value = 30,
              ),
              ChoiceChip(
                label: const Text('60 FPS (Smooth)'),
                selected: controller.selectedFps.value == 60,
                onSelected: isExporting
                    ? null
                    : (_) => controller.selectedFps.value = 60,
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Active Rendering Progress Card right above export button
          if (isExporting) ...[
            Container(
              margin: const EdgeInsets.only(bottom: 16),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.accentGreen, width: 1.5),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.accentGreen.withAlpha(35),
                    blurRadius: 10,
                    spreadRadius: 1,
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Row(
                          children: [
                            const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.5,
                                valueColor: AlwaysStoppedAnimation<Color>(
                                  AppColors.accentGreen,
                                ),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                controller.exportStatus.value.isNotEmpty
                                    ? controller.exportStatus.value
                                    : 'Rendering video frames...',
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.textPrimary,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.accentGreen.withAlpha(30),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: AppColors.accentGreen),
                        ),
                        child: Text(
                          '${(controller.exportProgress.value * 100).toInt()}%',
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: AppColors.accentGreen,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      value: controller.exportProgress.value,
                      backgroundColor: AppColors.cardBorder,
                      valueColor: const AlwaysStoppedAnimation<Color>(
                        AppColors.accentGreen,
                      ),
                      minHeight: 10,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${(controller.exportProgress.value * 100).toInt()}% of 100%',
                        style: const TextStyle(
                          fontSize: 11,
                          color: AppColors.textMuted,
                        ),
                      ),
                      GestureDetector(
                        onTap: controller.cancelExport,
                        child: const Text(
                          'Cancel Export',
                          style: TextStyle(
                            color: Colors.redAccent,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],

          // Export Action Button (Only displayed when not actively exporting)
          if (!isExporting) ...[
            SizedBox(
              width: double.infinity,
              height: 50,
              child: ElevatedButton.icon(
                onPressed: controller.startExport,
                icon: const Icon(Icons.bolt, size: 20),
                label: const Text(
                  'Export Video with Captions',
                  style: TextStyle(fontWeight: FontWeight.bold, fontSize: 15),
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.accentGreen,
                  foregroundColor: Colors.black,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
              ),
            ),
            const SizedBox(height: 12),
          ],
        ],
      );
    });
  }
}

class _ZoomableVideoCanvas extends StatefulWidget {
  final EditorController controller;
  final BoxConstraints constraints;
  final Size videoSize;

  const _ZoomableVideoCanvas({
    required this.controller,
    required this.constraints,
    required this.videoSize,
  });

  @override
  State<_ZoomableVideoCanvas> createState() => _ZoomableVideoCanvasState();
}

class _ZoomableVideoCanvasState extends State<_ZoomableVideoCanvas> {
  int _pointerCount = 0;

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;
    final constraints = widget.constraints;
    final videoSize = widget.videoSize;

    return Obx(() {
      final isWatermarkTab = controller.activeTabIndex.value == 2;
      final isBrushMode = controller.isWatermarkBrushMode.value;
      final isZoomEnabled = isWatermarkTab && isBrushMode;
      final isPanZoomMode = controller.isBrushPanZoomMode.value;

      return Listener(
        onPointerDown: (_) => setState(() => _pointerCount++),
        onPointerUp: (_) =>
            setState(() => _pointerCount = (_pointerCount - 1).clamp(0, 10)),
        onPointerCancel: (_) =>
            setState(() => _pointerCount = (_pointerCount - 1).clamp(0, 10)),
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Zoomable / Pannable Video + Watermark Overlay
            InteractiveViewer(
              transformationController: controller.watermarkZoomController,
              minScale: 1.0,
              maxScale: 6.0,
              panEnabled:
                  isZoomEnabled && (isPanZoomMode || _pointerCount >= 2),
              scaleEnabled: isZoomEnabled,
              clipBehavior: Clip.hardEdge,
              child: SizedBox(
                width: constraints.maxWidth,
                height: constraints.maxHeight,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    // Actual Video (with live VN Effects & Clip Transitions preview)
                    _buildLiveFxAndTransitionVideo(
                      controller,
                      videoSize,
                      constraints,
                    ),

                    // Touch to play/pause overlay (disabled while brushing/zooming)
                    if (!isZoomEnabled)
                      GestureDetector(
                        behavior: HitTestBehavior.translucent,
                        onTap: controller.togglePlayPause,
                        child: const SizedBox.expand(),
                      ),

                    // Watermark Interactive Overlay & Live Blur/Patch Preview
                    WatermarkOverlay(
                      controller: controller,
                      constraints: constraints,
                      videoSize: videoSize,
                      canPaintBrush: _pointerCount <= 1 && !isPanZoomMode,
                    ),
                  ],
                ),
              ),
            ),

            // Live Synchronized Karaoke Caption Overlay (direct child of Stack so Positioned works!)
            EditorScreen.buildLiveCaptionOverlay(
              controller,
              constraints,
              ignoreTouches: isZoomEnabled,
            ),

            // Fullscreen Video Button (Top Right)
            Positioned(
              top: 10,
              right: 10,
              child: Material(
                color: Colors.black.withAlpha(160),
                borderRadius: BorderRadius.circular(20),
                child: InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => FullScreenVideoViewer.show(context, controller),
                  child: const Padding(
                    padding: EdgeInsets.all(7.0),
                    child: Icon(
                      Icons.fullscreen,
                      color: Colors.white,
                      size: 22,
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    });
  }

  Widget _buildLiveFxAndTransitionVideo(
    EditorController controller,
    Size videoSize,
    BoxConstraints constraints,
  ) {
    final posMs = controller.currentPositionMs.value;
    final clips = controller.project.value.clips;
    final effects = controller.videoEffects;

    Widget video = FittedBox(
      fit: BoxFit.contain,
      child: SizedBox(
        width: videoSize.width,
        height: videoSize.height,
        child: VideoPlayer(controller.videoPlayerController!),
      ),
    );

    // 1. Live VN Beats Slide 01 Effect & Slide-Left Clip Transition Preview
    double slideLeftProgress = 0.0;

    for (final fx in effects) {
      if (posMs >= fx.startMs && posMs <= fx.endMs) {
        final dur = math.max(1, fx.endMs - fx.startMs);
        slideLeftProgress = ((posMs - fx.startMs) / dur).clamp(0.0, 1.0);
        break;
      }
    }

    // 2. Live Clip-Boundary Transition Preview
    double transFadeAlpha = 0.0;
    Color transFadeColor = Colors.black;
    double transScale = 1.0;

    int accumMs = 0;
    for (int i = 0; i < clips.length - 1; i++) {
      accumMs += clips[i].effectiveDurationMs;
      final tType = clips[i].transitionOut;
      if (tType == VideoTransitionType.none) continue;
      final fullDurMs = (clips[i].transitionDurationSec * 1000).round();
      final halfDurMs = (fullDurMs / 2).round();
      final dist = (posMs - accumMs).abs();
      if (dist <= halfDurMs && halfDurMs > 0) {
        final progress = 1.0 - (dist / halfDurMs);
        if (tType == VideoTransitionType.wipeLeft) {
          slideLeftProgress = ((posMs - (accumMs - halfDurMs)) / fullDurMs)
              .clamp(0.0, 1.0);
        } else if (tType == VideoTransitionType.zoomIn) {
          transScale = 1.0 + progress * 0.35;
        } else if (tType == VideoTransitionType.fadeWhite) {
          transFadeAlpha = progress;
          transFadeColor = Colors.white;
        } else {
          transFadeAlpha = progress * 0.85;
          transFadeColor = Colors.black;
        }
        break;
      }
    }

    if (slideLeftProgress > 0.001 && slideLeftProgress < 0.999) {
      final eased = Curves.easeInOutCubic.transform(slideLeftProgress);
      final fitted = applyBoxFit(
        BoxFit.contain,
        videoSize,
        constraints.biggest,
      );
      final destW = fitted.destination.width;
      final destH = fitted.destination.height;
      final offX = (constraints.maxWidth - destW) / 2.0;
      final offY = (constraints.maxHeight - destH) / 2.0;

      // 2-width mirrored cycle: Normal -> Mirrored -> Normal (matches VN Slide 01)
      final shift = eased * 2.0 * destW;
      // Tile 0 (Normal): [0..W], Tile 1 (Mirrored): [W..2W], Tile 2 (Normal): [2W..3W]
      final double tile0X = -shift;
      final double tile1X = destW - shift;
      final double tile2X = 2.0 * destW - shift;

      Widget makeTile() => SizedBox(
        width: destW,
        height: destH,
        child: FittedBox(
          fit: BoxFit.contain,
          child: SizedBox(
            width: videoSize.width,
            height: videoSize.height,
            child: VideoPlayer(controller.videoPlayerController!),
          ),
        ),
      );

      video = SizedBox(
        width: constraints.maxWidth,
        height: constraints.maxHeight,
        child: Stack(
          children: [
            Positioned(
              left: offX,
              top: offY,
              width: destW,
              height: destH,
              child: ClipRect(
                child: Stack(
                  children: [
                    if (tile0X > -destW && tile0X < destW)
                      Positioned(
                        left: tile0X,
                        top: 0,
                        width: destW,
                        height: destH,
                        child: makeTile(),
                      ),
                    if (tile1X > -destW && tile1X < destW)
                      Positioned(
                        left: tile1X,
                        top: 0,
                        width: destW,
                        height: destH,
                        child: Transform(
                          alignment: Alignment.center,
                          transform: Matrix4.diagonal3Values(-1.0, 1.0, 1.0),
                          child: makeTile(),
                        ),
                      ),
                    if (tile2X > -destW && tile2X < destW)
                      Positioned(
                        left: tile2X,
                        top: 0,
                        width: destW,
                        height: destH,
                        child: makeTile(),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (transScale != 1.0) {
      video = Transform.scale(scale: transScale, child: video);
    }

    if (transFadeAlpha > 0.01) {
      video = SizedBox(
        width: constraints.maxWidth,
        height: constraints.maxHeight,
        child: Stack(
          alignment: Alignment.center,
          children: [
            video,
            Positioned.fill(
              child: IgnorePointer(
                child: Container(
                  color: transFadeColor.withAlpha(
                    (transFadeAlpha * 255).round().clamp(0, 255),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }

    return video;
  }
}
