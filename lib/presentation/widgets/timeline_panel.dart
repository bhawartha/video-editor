import 'dart:io';
import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../core/constants/app_colors.dart';
import '../../domain/models/editor_effects.dart';
import '../controllers/editor_controller.dart';

class TimelinePanel extends StatefulWidget {
  final EditorController controller;

  const TimelinePanel({super.key, required this.controller});

  @override
  State<TimelinePanel> createState() => _TimelinePanelState();
}

enum _TimelineSelectionType { none, video, audio, effect, transition }

class _TimelinePanelState extends State<TimelinePanel> {
  static const double _pixelsPerSecond = 52.0;
  static const double _leftIconColWidth = 38.0;

  // Exact matching row heights so left icons stay locked to their actual rows
  static const double _musicRowH = 28.0;
  static const double _musicGap = 5.0;
  static const double _fxRowH = 28.0;
  static const double _fxGap = 6.0;
  static const double _videoRowH = 50.0;
  static const double _waveGap = 3.0;
  static const double _waveRowH = 20.0;
  static const double _rulerRowH = 18.0;

  final ScrollController _scrollController = ScrollController();
  bool _isUserScrolling = false;
  bool _programmaticScroll = false;
  Worker? _posWorker;

  // Single-item mutually exclusive selection state
  _TimelineSelectionType _activeSelection = _TimelineSelectionType.none;

  // Audio editing & drag state
  bool _showAudioOptions = false;
  bool _isDraggingAudio = false;
  int _dragAudioStartMs = 0;

  // VN Effects Picker state (Beats -> Slide 01 only)
  bool _showEffectsPicker = false;

  // VN Transition Picker state (between split/multiple clips)
  int? _editingTransitionClipIdx;

  // Effect drag state
  String? _draggingEffectId;
  int _dragEffectStartMs = 0;

  void _selectOnly(_TimelineSelectionType type, {int? transitionClipIdx}) {
    final controller = widget.controller;
    setState(() {
      _activeSelection = type;
      _showAudioOptions = type == _TimelineSelectionType.audio;
      _showEffectsPicker = type == _TimelineSelectionType.effect;
      _editingTransitionClipIdx = type == _TimelineSelectionType.transition
          ? transitionClipIdx
          : null;
      if (type != _TimelineSelectionType.effect) {
        controller.selectedEffectId.value = null;
      }
    });
  }

  @override
  void initState() {
    super.initState();
    _posWorker = ever<int>(widget.controller.currentPositionMs, (posMs) {
      if (_isUserScrolling || !_scrollController.hasClients) return;
      final targetOffset = (posMs / 1000.0) * _pixelsPerSecond;
      final maxExtent = _scrollController.position.maxScrollExtent;
      final clamped = targetOffset.clamp(0.0, maxExtent);
      if ((_scrollController.offset - clamped).abs() > 1.5) {
        _programmaticScroll = true;
        _scrollController.jumpTo(clamped);
        _programmaticScroll = false;
      }
    });
  }

  @override
  void dispose() {
    _posWorker?.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  String _formatRulerSec(int sec) {
    final m = (sec ~/ 60).toString().padLeft(2, '0');
    final s = (sec % 60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;

    return Container(
      color: const Color(0xFF121318),
      child: Obx(() {
        final clips = controller.project.value.clips;
        final effects = controller.videoEffects;
        final thumbs = controller.timelineThumbnails;
        final selectedIdx = controller.selectedClipIndex.value.clamp(
          0,
          clips.isEmpty ? 0 : clips.length - 1,
        );
        final selected = clips.isNotEmpty ? clips[selectedIdx] : null;
        final totalMs = controller.project.value.totalDurationMs > 0
            ? controller.project.value.totalDurationMs
            : (selected?.effectiveDurationMs ?? 15000);
        final totalSec = math.max(1.0, totalMs / 1000.0);
        final trackWidth = totalSec * _pixelsPerSecond;
        final posMs = controller.currentPositionMs.value;
        final audio = controller.audioSettings.value;
        final bgMusicName = audio.bgMusicName;
        final hasMusic =
            audio.bgMusicPath != null && audio.bgMusicPath!.isNotEmpty;
        final isMuted = controller.isOriginalAudioMuted.value;

        return Column(
          children: [
            // 1. Compact Header Bar (Timestamp + Split / Duplicate / Delete)
            Container(
              height: 40,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                color: const Color(0xFF181920),
                border: Border(
                  bottom: BorderSide(color: Colors.white.withAlpha(15)),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${(posMs / 1000).toStringAsFixed(2)}s / ${totalSec.toStringAsFixed(2)}s',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  Row(
                    children: [
                      _topPillBtn(
                        icon: Icons.content_cut,
                        label: 'Split',
                        onTap: controller.splitClipAtPlayhead,
                      ),
                      const SizedBox(width: 6),
                      _topPillBtn(
                        icon: Icons.copy,
                        label: 'Duplicate',
                        onTap: controller.duplicateSelectedClip,
                      ),
                      if (clips.length > 1) ...[
                        const SizedBox(width: 6),
                        _topPillBtn(
                          icon: Icons.delete_outline,
                          label: 'Delete',
                          color: AppColors.accentRed,
                          onTap: () => controller.removeClip(selectedIdx),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),

            // 2. Audio Editing Bar (when user clicks added audio track)
            if (_showAudioOptions && hasMusic)
              _buildAudioEditDrawer(controller),

            // 3. VN Effects Picker Drawer (when user clicks Effects row)
            if (_showEffectsPicker) _buildVnEffectsPicker(controller),

            // 4. VN Transition Picker Drawer (when user taps + between clips)
            if (_editingTransitionClipIdx != null &&
                _editingTransitionClipIdx! < clips.length - 1)
              _buildTransitionPicker(controller, _editingTransitionClipIdx!),

            // 4. Multi-Track Timeline with Pinned Row-Aligned Left Icons + Center White Playhead
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  // Center playhead inside the scrollable track viewport (right of pinned icon column)
                  final scrollAreaWidth =
                      constraints.maxWidth - _leftIconColWidth;
                  final halfScrollW = math.max(40.0, scrollAreaWidth / 2.0);
                  final double contentHeight = math.max(
                    constraints.maxHeight,
                    165.0,
                  );

                  return SingleChildScrollView(
                    scrollDirection: Axis.vertical,
                    physics: const ClampingScrollPhysics(),
                    child: SizedBox(
                      height: contentHeight,
                      child: Stack(
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              // Left Pinned Track Icons Column — exact row heights!
                              Container(
                                width: _leftIconColWidth,
                                color: const Color(0xFF14151B),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    // Music Icon aligned to Music Row
                                    _pinnedRowIcon(
                                      height: _musicRowH,
                                      bottomMargin: _musicGap,
                                      icon: Icons.music_note,
                                      color: hasMusic
                                          ? const Color(0xFF8B7CFF)
                                          : AppColors.textSecondary,
                                      onTap: () {
                                        if (hasMusic) {
                                          if (_showAudioOptions) {
                                            _selectOnly(
                                              _TimelineSelectionType.none,
                                            );
                                          } else {
                                            _selectOnly(
                                              _TimelineSelectionType.audio,
                                            );
                                          }
                                        } else {
                                          _showAddMusicOptionsSheet(
                                            context,
                                            controller,
                                          );
                                        }
                                      },
                                    ),
                                    // Effects Icon aligned to VN Effects Row
                                    _pinnedRowIcon(
                                      height: _fxRowH,
                                      bottomMargin: _fxGap,
                                      icon: Icons.auto_awesome,
                                      color:
                                          _showEffectsPicker ||
                                              effects.isNotEmpty
                                          ? AppColors.accentYellow
                                          : AppColors.textSecondary,
                                      onTap: () {
                                        setState(() {
                                          _showEffectsPicker =
                                              !_showEffectsPicker;
                                          _showAudioOptions = false;
                                        });
                                      },
                                    ),
                                    // Video Track Icon aligned to Video Thumbnails Row
                                    _pinnedRowIcon(
                                      height: _videoRowH,
                                      bottomMargin: 0,
                                      icon: Icons.movie_outlined,
                                      color: Colors.white,
                                      onTap: controller.addClipFromGallery,
                                    ),
                                    // Video's Audio Icon aligned to Waveform Row
                                    Padding(
                                      padding: const EdgeInsets.only(
                                        top: _waveGap,
                                      ),
                                      child: _pinnedRowIcon(
                                        height: _waveRowH,
                                        bottomMargin: 0,
                                        icon: isMuted
                                            ? Icons.volume_off
                                            : Icons.volume_up,
                                        color: isMuted
                                            ? AppColors.accentRed
                                            : AppColors.textSecondary,
                                        onTap: () => controller
                                            .toggleOriginalMute(!isMuted),
                                      ),
                                    ),
                                    // Spacer aligned with Time Ruler
                                    const SizedBox(height: _rulerRowH),
                                  ],
                                ),
                              ),

                              // Scrollable Timeline Tracks
                              Expanded(
                                child: NotificationListener<ScrollNotification>(
                                  onNotification: (notification) {
                                    if (_programmaticScroll ||
                                        _isDraggingAudio ||
                                        _draggingEffectId != null) {
                                      return false;
                                    }
                                    if (notification
                                            is ScrollStartNotification &&
                                        notification.dragDetails != null) {
                                      _isUserScrolling = true;
                                    } else if (notification
                                            is ScrollUpdateNotification &&
                                        _isUserScrolling) {
                                      final ms =
                                          ((_scrollController.offset /
                                                      _pixelsPerSecond) *
                                                  1000)
                                              .round()
                                              .clamp(0, totalMs);
                                      controller.seekTo(ms);
                                    } else if (notification
                                        is ScrollEndNotification) {
                                      _isUserScrolling = false;
                                    }
                                    return false;
                                  },
                                  child: SingleChildScrollView(
                                    controller: _scrollController,
                                    scrollDirection: Axis.horizontal,
                                    physics:
                                        (_isDraggingAudio ||
                                            _draggingEffectId != null)
                                        ? const NeverScrollableScrollPhysics()
                                        : const ClampingScrollPhysics(),
                                    child: Padding(
                                      padding: EdgeInsets.symmetric(
                                        horizontal: halfScrollW,
                                      ),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          // ROW 1: Audio / Music Track (Tap to Edit, Long-Press to Move)
                                          _buildAudioTrackRow(
                                            controller: controller,
                                            trackWidth: trackWidth,
                                            totalMs: totalMs,
                                            hasMusic: hasMusic,
                                            bgMusicName: bgMusicName,
                                            musicStartMs: audio.bgMusicStartMs,
                                          ),

                                          // ROW 2: VN Effects Track
                                          _buildEffectsTrackRow(
                                            controller: controller,
                                            trackWidth: trackWidth,
                                            effects: effects,
                                          ),

                                          // ROW 3: Video Frames Strip + "+" Add Clip Button
                                          SizedBox(
                                            height: _videoRowH,
                                            child: Row(
                                              children: [
                                                ...List.generate(clips.length, (
                                                  idx,
                                                ) {
                                                  final clip = clips[idx];
                                                  final isSel =
                                                      _activeSelection ==
                                                          _TimelineSelectionType
                                                              .video &&
                                                      idx == selectedIdx;
                                                  final clipW = math.max(
                                                    40.0,
                                                    (clip.effectiveDurationMs /
                                                            1000.0) *
                                                        _pixelsPerSecond,
                                                  );
                                                  final hasTransOut =
                                                      clip.transitionOut !=
                                                      VideoTransitionType.none;
                                                  return Row(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      GestureDetector(
                                                        onTap: () {
                                                          controller.selectClip(
                                                            idx,
                                                          );
                                                          _selectOnly(
                                                            _TimelineSelectionType
                                                                .video,
                                                          );
                                                        },
                                                        child: Container(
                                                          width: clipW,
                                                          height: _videoRowH,
                                                          decoration: BoxDecoration(
                                                            color: const Color(
                                                              0xFF252834,
                                                            ),
                                                            borderRadius:
                                                                BorderRadius.circular(
                                                                  5,
                                                                ),
                                                            border: Border.all(
                                                              color: isSel
                                                                  ? Colors.white
                                                                  : Colors.white
                                                                        .withAlpha(
                                                                          35,
                                                                        ),
                                                              width: isSel
                                                                  ? 2.0
                                                                  : 1.0,
                                                            ),
                                                          ),
                                                          clipBehavior:
                                                              Clip.antiAlias,
                                                          child: Stack(
                                                            fit:
                                                                StackFit.expand,
                                                            children: [
                                                              _buildThumbnailStrip(
                                                                thumbs,
                                                                clipW,
                                                              ),
                                                              Positioned(
                                                                right: 4,
                                                                bottom: 3,
                                                                child: Container(
                                                                  padding:
                                                                      const EdgeInsets.symmetric(
                                                                        horizontal:
                                                                            4,
                                                                        vertical:
                                                                            1,
                                                                      ),
                                                                  decoration: BoxDecoration(
                                                                    color: Colors
                                                                        .black
                                                                        .withAlpha(
                                                                          170,
                                                                        ),
                                                                    borderRadius:
                                                                        BorderRadius.circular(
                                                                          3,
                                                                        ),
                                                                  ),
                                                                  child: Text(
                                                                    (clip.effectiveDurationMs /
                                                                            1000)
                                                                        .toStringAsFixed(
                                                                          2,
                                                                        ),
                                                                    style: const TextStyle(
                                                                      fontSize:
                                                                          9,
                                                                      color: Colors
                                                                          .white,
                                                                      fontWeight:
                                                                          FontWeight
                                                                              .bold,
                                                                    ),
                                                                  ),
                                                                ),
                                                              ),
                                                            ],
                                                          ),
                                                        ),
                                                      ),
                                                      // VN Transition "+" Button between clips
                                                      if (idx <
                                                          clips.length - 1)
                                                        GestureDetector(
                                                          onTap: () {
                                                            if (_editingTransitionClipIdx ==
                                                                idx) {
                                                              _selectOnly(
                                                                _TimelineSelectionType
                                                                    .none,
                                                              );
                                                            } else {
                                                              _selectOnly(
                                                                _TimelineSelectionType
                                                                    .transition,
                                                                transitionClipIdx:
                                                                    idx,
                                                              );
                                                            }
                                                          },
                                                          child: Container(
                                                            width: 24,
                                                            height: 24,
                                                            margin:
                                                                const EdgeInsets.symmetric(
                                                                  horizontal: 3,
                                                                ),
                                                            decoration: BoxDecoration(
                                                              color: hasTransOut
                                                                  ? AppColors
                                                                        .primary
                                                                  : Colors
                                                                        .white,
                                                              borderRadius:
                                                                  BorderRadius.circular(
                                                                    6,
                                                                  ),
                                                              border:
                                                                  _editingTransitionClipIdx ==
                                                                      idx
                                                                  ? Border.all(
                                                                      color: AppColors
                                                                          .accentYellow,
                                                                      width: 2,
                                                                    )
                                                                  : null,
                                                            ),
                                                            child: Icon(
                                                              hasTransOut
                                                                  ? Icons
                                                                        .compare_arrows
                                                                  : Icons.add,
                                                              size: 15,
                                                              color: hasTransOut
                                                                  ? Colors.white
                                                                  : Colors
                                                                        .black,
                                                            ),
                                                          ),
                                                        )
                                                      else
                                                        const SizedBox(
                                                          width: 2,
                                                        ),
                                                    ],
                                                  );
                                                }),
                                                const SizedBox(width: 6),
                                                GestureDetector(
                                                  onTap: controller
                                                      .addClipFromGallery,
                                                  child: Container(
                                                    width: 30,
                                                    height: 30,
                                                    decoration: BoxDecoration(
                                                      color: Colors.white,
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            6,
                                                          ),
                                                    ),
                                                    child: const Icon(
                                                      Icons.add,
                                                      color: Colors.black,
                                                      size: 19,
                                                    ),
                                                  ),
                                                ),
                                              ],
                                            ),
                                          ),

                                          // ROW 4: Video's Audio Waveform Bar
                                          Container(
                                            width: trackWidth,
                                            height: _waveRowH,
                                            margin: const EdgeInsets.only(
                                              top: _waveGap,
                                            ),
                                            child: CustomPaint(
                                              painter: _WaveformPainter(
                                                isMuted: isMuted,
                                              ),
                                            ),
                                          ),

                                          // ROW 5: Time Ruler
                                          SizedBox(
                                            width: trackWidth + 40,
                                            height: _rulerRowH,
                                            child: Stack(
                                              children: List.generate(
                                                totalSec.ceil() + 1,
                                                (sec) {
                                                  return Positioned(
                                                    left:
                                                        sec * _pixelsPerSecond,
                                                    top: 2,
                                                    child: Text(
                                                      _formatRulerSec(sec),
                                                      style: const TextStyle(
                                                        fontSize: 9,
                                                        color:
                                                            AppColors.textMuted,
                                                        fontFeatures: [
                                                          FontFeature.tabularFigures(),
                                                        ],
                                                      ),
                                                    ),
                                                  );
                                                },
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),

                          // Center Fixed White Vertical Playhead Line
                          Positioned(
                            left: _leftIconColWidth + halfScrollW - 1,
                            top: 4,
                            bottom: 4,
                            child: IgnorePointer(
                              child: Container(
                                width: 2,
                                decoration: BoxDecoration(
                                  color: Colors.white,
                                  borderRadius: BorderRadius.circular(1),
                                  boxShadow: [
                                    BoxShadow(
                                      color: Colors.black.withAlpha(140),
                                      blurRadius: 3,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        );
      }),
    );
  }

  Widget _buildAudioTrackRow({
    required EditorController controller,
    required double trackWidth,
    required int totalMs,
    required bool hasMusic,
    required String? bgMusicName,
    required int musicStartMs,
  }) {
    if (!hasMusic) {
      return GestureDetector(
        onTap: () => _showAddMusicOptionsSheet(context, controller),
        child: Container(
          width: trackWidth,
          height: _musicRowH,
          margin: const EdgeInsets.only(bottom: _musicGap),
          padding: const EdgeInsets.symmetric(horizontal: 8),
          decoration: BoxDecoration(
            color: const Color(0xFF1F212A),
            borderRadius: BorderRadius.circular(5),
          ),
          alignment: Alignment.centerLeft,
          child: const Text(
            'Tap to add music / YouTube MP3',
            style: TextStyle(fontSize: 10.5, color: AppColors.textMuted),
          ),
        ),
      );
    }

    final int musicEndMs =
        (controller.audioSettings.value.bgMusicEndMs ?? totalMs)
            .clamp(musicStartMs + 500, math.max(musicStartMs + 500, totalMs))
            .toInt();
    final double offsetLeft = (musicStartMs / 1000.0) * _pixelsPerSecond;
    final double barWidth = math.max(
      48.0,
      ((musicEndMs - musicStartMs) / 1000.0) * _pixelsPerSecond,
    );

    return Container(
      width: trackWidth,
      height: _musicRowH,
      margin: const EdgeInsets.only(bottom: _musicGap),
      child: Stack(
        children: [
          Positioned(
            left: offsetLeft,
            width: barWidth,
            top: 0,
            bottom: 0,
            child: Row(
              children: [
                // Left "<" Start Trim Handle
                if (_showAudioOptions)
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onHorizontalDragStart: (_) =>
                        setState(() => _isDraggingAudio = true),
                    onHorizontalDragUpdate: (details) {
                      final deltaMs =
                          ((details.delta.dx / _pixelsPerSecond) * 1000)
                              .round();
                      final cur = controller.audioSettings.value;
                      final curEnd = cur.bgMusicEndMs ?? totalMs;
                      final int nextStart = (cur.bgMusicStartMs + deltaMs)
                          .clamp(0, math.max(0, curEnd - 500))
                          .toInt();
                      controller.updateAudioSettings(
                        cur.copyWith(bgMusicStartMs: nextStart),
                        saveImmediately: false,
                      );
                    },
                    onHorizontalDragEnd: (_) {
                      setState(() => _isDraggingAudio = false);
                      controller.saveProject(showFeedback: false);
                    },
                    child: Container(
                      width: 18,
                      height: _musicRowH,
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.horizontal(
                          left: Radius.circular(5),
                        ),
                      ),
                      child: const Icon(
                        Icons.chevron_left,
                        size: 15,
                        color: Colors.black,
                      ),
                    ),
                  ),

                // Main Purple Audio Bar (Tap = show options/arrows, LongPress = move)
                Expanded(
                  child: GestureDetector(
                    onTap: () {
                      if (_showAudioOptions) {
                        _selectOnly(_TimelineSelectionType.none);
                      } else {
                        _selectOnly(_TimelineSelectionType.audio);
                      }
                    },
                    onLongPressStart: (_) {
                      setState(() {
                        _isDraggingAudio = true;
                        _dragAudioStartMs =
                            controller.audioSettings.value.bgMusicStartMs;
                      });
                    },
                    onLongPressMoveUpdate: (details) {
                      final deltaMs =
                          ((details.offsetFromOrigin.dx / _pixelsPerSecond) *
                                  1000)
                              .round();
                      final cur = controller.audioSettings.value;
                      final dur =
                          (cur.bgMusicEndMs ?? totalMs) - cur.bgMusicStartMs;
                      final int nextMs = (_dragAudioStartMs + deltaMs)
                          .clamp(0, math.max(0, totalMs - 500))
                          .toInt();
                      controller.updateAudioSettings(
                        cur.copyWith(
                          bgMusicStartMs: nextMs,
                          bgMusicEndMs: cur.bgMusicEndMs != null
                              ? (nextMs + dur)
                                    .clamp(nextMs + 500, totalMs)
                                    .toInt()
                              : null,
                        ),
                        saveImmediately: false,
                      );
                    },
                    onLongPressEnd: (_) {
                      setState(() => _isDraggingAudio = false);
                      controller.saveProject(showFeedback: false);
                    },
                    child: Container(
                      height: _musicRowH,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      decoration: BoxDecoration(
                        color: const Color(0xFF5B4BDB),
                        borderRadius: _showAudioOptions
                            ? BorderRadius.zero
                            : BorderRadius.circular(5),
                        border: Border.symmetric(
                          horizontal: BorderSide(
                            color: _isDraggingAudio
                                ? AppColors.accentYellow
                                : (_showAudioOptions
                                      ? Colors.white
                                      : Colors.transparent),
                            width: _isDraggingAudio || _showAudioOptions
                                ? 1.5
                                : 0,
                          ),
                        ),
                      ),
                      alignment: Alignment.centerLeft,
                      child: Row(
                        children: [
                          const Icon(
                            Icons.music_note,
                            size: 12,
                            color: Colors.white,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              _isDraggingAudio
                                  ? 'Moving (${(musicStartMs / 1000).toStringAsFixed(1)}s)...'
                                  : (bgMusicName ?? 'Background Music'),
                              style: const TextStyle(
                                fontSize: 10.5,
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                // Right ">" End Trim Handle
                if (_showAudioOptions)
                  GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onHorizontalDragStart: (_) =>
                        setState(() => _isDraggingAudio = true),
                    onHorizontalDragUpdate: (details) {
                      final deltaMs =
                          ((details.delta.dx / _pixelsPerSecond) * 1000)
                              .round();
                      final cur = controller.audioSettings.value;
                      final curEnd = cur.bgMusicEndMs ?? totalMs;
                      final int nextEnd = (curEnd + deltaMs)
                          .clamp(
                            cur.bgMusicStartMs + 500,
                            math.max(cur.bgMusicStartMs + 500, totalMs),
                          )
                          .toInt();
                      controller.updateAudioSettings(
                        cur.copyWith(bgMusicEndMs: nextEnd),
                        saveImmediately: false,
                      );
                    },
                    onHorizontalDragEnd: (_) {
                      setState(() => _isDraggingAudio = false);
                      controller.saveProject(showFeedback: false);
                    },
                    child: Container(
                      width: 18,
                      height: _musicRowH,
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.horizontal(
                          right: Radius.circular(5),
                        ),
                      ),
                      child: const Icon(
                        Icons.chevron_right,
                        size: 15,
                        color: Colors.black,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEffectsTrackRow({
    required EditorController controller,
    required double trackWidth,
    required List<VideoEffectItem> effects,
  }) {
    return GestureDetector(
      onTap: () {
        controller.selectedEffectId.value = null;
        if (_showEffectsPicker) {
          _selectOnly(_TimelineSelectionType.none);
        } else {
          _selectOnly(_TimelineSelectionType.effect);
        }
      },
      child: Container(
        width: trackWidth,
        height: _fxRowH,
        margin: const EdgeInsets.only(bottom: _fxGap),
        decoration: BoxDecoration(
          color: const Color(0xFF1F212A),
          borderRadius: BorderRadius.circular(5),
        ),
        child: effects.isEmpty
            ? const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Tap to add VN effect',
                    style: TextStyle(
                      fontSize: 10.5,
                      color: AppColors.textMuted,
                    ),
                  ),
                ),
              )
            : Stack(
                children: effects.map((fx) {
                  final left = (fx.startMs / 1000.0) * _pixelsPerSecond;
                  final w = math.max(
                    36.0,
                    ((fx.endMs - fx.startMs) / 1000.0) * _pixelsPerSecond,
                  );
                  final isSel = controller.selectedEffectId.value == fx.id;
                  return Positioned(
                    left: left,
                    top: 2,
                    bottom: 2,
                    width: w,
                    child: GestureDetector(
                      onTap: () {
                        controller.selectedEffectId.value = fx.id;
                        _selectOnly(_TimelineSelectionType.effect);
                      },
                      onLongPressStart: (_) {
                        setState(() {
                          _draggingEffectId = fx.id;
                          _dragEffectStartMs = fx.startMs;
                        });
                      },
                      onLongPressMoveUpdate: (details) {
                        final deltaMs =
                            ((details.offsetFromOrigin.dx / _pixelsPerSecond) *
                                    1000)
                                .round();
                        final dur = fx.endMs - fx.startMs;
                        final int newStart = (_dragEffectStartMs + deltaMs)
                            .clamp(0, 600000)
                            .toInt();
                        controller.updateVideoEffect(
                          fx.copyWith(startMs: newStart, endMs: newStart + dur),
                          saveImmediately: false,
                        );
                      },
                      onLongPressEnd: (_) {
                        setState(() => _draggingEffectId = null);
                        controller.saveProject(showFeedback: false);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        decoration: BoxDecoration(
                          color: const Color(0xFFD4A017),
                          borderRadius: BorderRadius.circular(4),
                          border: Border.all(
                            color: _draggingEffectId == fx.id || isSel
                                ? Colors.white
                                : Colors.transparent,
                            width: 1.5,
                          ),
                        ),
                        alignment: Alignment.centerLeft,
                        child: Text(
                          '${fx.name} ${((fx.endMs - fx.startMs) / 1000).toStringAsFixed(2)}s',
                          style: const TextStyle(
                            fontSize: 9.5,
                            color: Colors.black,
                            fontWeight: FontWeight.bold,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  );
                }).toList(),
              ),
      ),
    );
  }

  Widget _buildTransitionPicker(EditorController controller, int clipIdx) {
    final clips = controller.project.value.clips;
    if (clipIdx < 0 || clipIdx >= clips.length - 1) {
      return const SizedBox.shrink();
    }
    final clip = clips[clipIdx];
    final currentType = clip.transitionOut;
    final currentDur = clip.transitionDurationSec.clamp(0.3, 1.5);

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      decoration: BoxDecoration(
        color: const Color(0xFF191B23),
        border: Border(bottom: BorderSide(color: Colors.white.withAlpha(15))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Transition (Clip ${clipIdx + 1} → ${clipIdx + 2})',
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
              const Spacer(),
              Text(
                '${currentDur.toStringAsFixed(1)}s',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: AppColors.primary,
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: () => controller.applyTransitionToAllClips(
                  currentType,
                  durationSec: currentDur,
                ),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white.withAlpha(20),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Text(
                    'Apply All',
                    style: TextStyle(fontSize: 10, color: Colors.white),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: () => setState(() => _editingTransitionClipIdx = null),
                child: const Icon(Icons.check, size: 19, color: Colors.white),
              ),
            ],
          ),
          SizedBox(
            height: 28,
            child: Slider(
              value: currentDur,
              min: 0.3,
              max: 1.5,
              divisions: 12,
              activeColor: AppColors.primary,
              onChanged: (v) => controller.updateClipTransition(
                clipIdx,
                currentType,
                durationSec: v,
                saveImmediately: false,
              ),
              onChangeEnd: (v) => controller.updateClipTransition(
                clipIdx,
                currentType,
                durationSec: v,
              ),
            ),
          ),
          SizedBox(
            height: 58,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              itemCount: VideoTransitionType.values.length,
              separatorBuilder: (_, _) => const SizedBox(width: 8),
              itemBuilder: (context, idx) {
                final type = VideoTransitionType.values[idx];
                final isSel = type == currentType;
                return GestureDetector(
                  onTap: () => controller.updateClipTransition(
                    clipIdx,
                    type,
                    durationSec: currentDur,
                  ),
                  child: Container(
                    width: 66,
                    decoration: BoxDecoration(
                      color: isSel
                          ? AppColors.primary.withAlpha(55)
                          : const Color(0xFF252836),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: isSel
                            ? AppColors.primary
                            : Colors.white.withAlpha(28),
                        width: isSel ? 1.6 : 1.0,
                      ),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(
                          _transitionIcon(type),
                          size: 19,
                          color: isSel ? Colors.white : Colors.white70,
                        ),
                        const SizedBox(height: 3),
                        Text(
                          type.label,
                          style: TextStyle(
                            fontSize: 9.5,
                            fontWeight: isSel
                                ? FontWeight.bold
                                : FontWeight.normal,
                            color: isSel ? Colors.white : Colors.white70,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  IconData _transitionIcon(VideoTransitionType type) {
    switch (type) {
      case VideoTransitionType.none:
        return Icons.block;
      case VideoTransitionType.fadeBlack:
        return Icons.brightness_2;
      case VideoTransitionType.fadeWhite:
        return Icons.flash_on;
      case VideoTransitionType.dissolve:
        return Icons.blur_linear;
      case VideoTransitionType.wipeLeft:
        return Icons.arrow_back;
      case VideoTransitionType.wipeRight:
        return Icons.arrow_forward;
      case VideoTransitionType.zoomIn:
        return Icons.zoom_in;
    }
  }

  Widget _buildAudioEditDrawer(EditorController controller) {
    final audio = controller.audioSettings.value;
    final isPlayingMusic = controller.isBgMusicPlaying.value;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: const Color(0xFF1C1E29),
        border: Border(bottom: BorderSide(color: Colors.white.withAlpha(15))),
      ),
      child: Row(
        children: [
          GestureDetector(
            onTap: controller.togglePreviewBgMusic,
            child: Icon(
              isPlayingMusic
                  ? Icons.pause_circle_filled
                  : Icons.play_circle_filled,
              color: AppColors.accentGreen,
              size: 24,
            ),
          ),
          const SizedBox(width: 8),
          const Icon(Icons.volume_up, size: 16, color: Colors.white70),
          Expanded(
            child: Slider(
              value: audio.bgMusicVolume.clamp(0.0, 1.5),
              min: 0.0,
              max: 1.5,
              activeColor: const Color(0xFF7C6BFF),
              onChanged: (v) => controller.updateAudioSettings(
                audio.copyWith(bgMusicVolume: v),
                saveImmediately: false,
              ),
              onChangeEnd: (v) => controller.updateAudioSettings(
                audio.copyWith(bgMusicVolume: v),
              ),
            ),
          ),
          Text(
            '${(audio.bgMusicVolume * 100).round()}%',
            style: const TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: () => _showAddMusicOptionsSheet(context, controller),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 5),
              decoration: BoxDecoration(
                color: Colors.white.withAlpha(20),
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Icon(
                Icons.swap_horiz,
                size: 14,
                color: Colors.white,
              ),
            ),
          ),
          const SizedBox(width: 6),
          GestureDetector(
            onTap: () {
              controller.removeBackgroundMusic();
              _selectOnly(_TimelineSelectionType.none);
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: BoxDecoration(
                color: AppColors.accentRed.withAlpha(35),
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Row(
                children: [
                  Icon(
                    Icons.delete_outline,
                    size: 14,
                    color: AppColors.accentRed,
                  ),
                  SizedBox(width: 3),
                  Text(
                    'Delete',
                    style: TextStyle(
                      fontSize: 11,
                      color: AppColors.accentRed,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          GestureDetector(
            onTap: () => _selectOnly(_TimelineSelectionType.none),
            child: const Icon(Icons.close, size: 18, color: Colors.white54),
          ),
        ],
      ),
    );
  }

  void _showAddMusicOptionsSheet(
    BuildContext context,
    EditorController controller,
  ) {
    controller.refreshPermanentAudioFolder();
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: AppColors.surfaceElevated,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (sheetCtx) => Obx(() {
        final folderName = controller.permanentAudioFolderName.value;
        return Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 38,
                  height: 4,
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const Text(
                'Add Background Music',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 12),

              // 1. Select Audio from Permanent Folder (opens Device File Manager inside that folder)
              ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                tileColor: AppColors.surface,
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.accentYellow.withAlpha(30),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.folder_open,
                    color: AppColors.accentYellow,
                  ),
                ),
                title: const Text(
                  'Select Audio from Folder',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                ),
                subtitle: Text(
                  folderName != null
                      ? 'Opens: $folderName'
                      : 'Set permanent folder & pick MP3 in File Manager',
                  style: TextStyle(
                    fontSize: 11,
                    color: folderName != null
                        ? AppColors.accentGreen
                        : AppColors.textMuted,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                trailing: IconButton(
                  tooltip: 'Change Permanent Folder',
                  icon: const Icon(
                    Icons.settings_outlined,
                    size: 19,
                    color: AppColors.textSecondary,
                  ),
                  onPressed: controller.setPermanentAudioFolder,
                ),
                onTap: () {
                  Navigator.of(sheetCtx).pop();
                  controller.pickAudioFromPermanentFolder();
                },
              ),

              const SizedBox(height: 10),

              // 2. YouTube Video Link -> MP3 Converter
              ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                tileColor: AppColors.surface,
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.accentRed.withAlpha(30),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.music_video,
                    color: AppColors.accentRed,
                  ),
                ),
                title: const Text(
                  'YouTube Link → MP3',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                ),
                subtitle: const Text(
                  'Convert YouTube video to MP3, rename & save or use directly',
                  style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                ),
                trailing: const Icon(
                  Icons.chevron_right,
                  color: AppColors.textSecondary,
                ),
                onTap: () {
                  Navigator.of(sheetCtx).pop();
                  controller.activeTabIndex.value = 3;
                },
              ),

              const SizedBox(height: 10),

              // 3. Browse All Device Audio Files
              ListTile(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                tileColor: AppColors.surface,
                leading: Container(
                  padding: const EdgeInsets.all(8),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withAlpha(30),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: const Icon(
                    Icons.audiotrack,
                    color: AppColors.primary,
                  ),
                ),
                title: const Text(
                  'Browse All Device Audio',
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.bold),
                ),
                subtitle: const Text(
                  'Pick MP3 / WAV / AAC from anywhere on device',
                  style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                ),
                trailing: const Icon(
                  Icons.chevron_right,
                  color: AppColors.textSecondary,
                ),
                onTap: () {
                  Navigator.of(sheetCtx).pop();
                  controller.pickBackgroundMusic();
                },
              ),
            ],
          ),
        );
      }),
    );
  }

  Widget _buildVnEffectsPicker(EditorController controller) {
    final selId = controller.selectedEffectId.value;
    VideoEffectItem? selectedFx;
    if (selId != null) {
      for (final e in controller.videoEffects) {
        if (e.id == selId) {
          selectedFx = e;
          break;
        }
      }
    }
    final double fxDurSec = selectedFx != null
        ? ((selectedFx.endMs - selectedFx.startMs) / 1000.0).clamp(0.2, 1.5)
        : 0.50;

    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 10),
      decoration: BoxDecoration(
        color: const Color(0xFF191B23),
        border: Border(bottom: BorderSide(color: Colors.white.withAlpha(15))),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: Colors.white.withAlpha(25),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Text(
                  'Beats • Slide 01',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
              ),
              const Spacer(),
              GestureDetector(
                onTap: () => controller.addOrReplaceVideoEffect(
                  'Slide 01',
                  'Beats',
                  durationMs: (fxDurSec * 1000).round(),
                  forceNew: true,
                ),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.accentYellow.withAlpha(35),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: AppColors.accentYellow.withAlpha(140),
                    ),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.add, size: 13, color: AppColors.accentYellow),
                      SizedBox(width: 2),
                      Text(
                        'Add',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                          color: AppColors.accentYellow,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              if (selectedFx != null) ...[
                const SizedBox(width: 6),
                Text(
                  '${fxDurSec.toStringAsFixed(2)}s',
                  style: const TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.bold,
                    color: AppColors.accentYellow,
                  ),
                ),
                const SizedBox(width: 6),
                GestureDetector(
                  onTap: () => controller.duplicateVideoEffect(selectedFx!.id),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 4),
                    child: Icon(Icons.copy, size: 16, color: Colors.white),
                  ),
                ),
                GestureDetector(
                  onTap: () => controller.removeVideoEffect(selectedFx!.id),
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 4),
                    child: Icon(
                      Icons.delete_outline,
                      size: 17,
                      color: AppColors.accentRed,
                    ),
                  ),
                ),
              ],
              const SizedBox(width: 4),
              GestureDetector(
                onTap: () => setState(() => _showEffectsPicker = false),
                child: const Icon(Icons.check, size: 19, color: Colors.white),
              ),
            ],
          ),
          if (selectedFx != null)
            SizedBox(
              height: 26,
              child: Slider(
                value: fxDurSec,
                min: 0.2,
                max: 1.5,
                divisions: 13,
                activeColor: AppColors.accentYellow,
                onChanged: (v) {
                  final newEnd = selectedFx!.startMs + (v * 1000).round();
                  controller.updateVideoEffect(
                    selectedFx.copyWith(endMs: newEnd),
                    saveImmediately: false,
                  );
                },
                onChangeEnd: (v) {
                  final newEnd = selectedFx!.startMs + (v * 1000).round();
                  controller.updateVideoEffect(
                    selectedFx.copyWith(endMs: newEnd),
                  );
                },
              ),
            )
          else
            const SizedBox(height: 8),
          Row(
            children: [
              GestureDetector(
                onTap: () {
                  if (selId != null) controller.removeVideoEffect(selId);
                },
                child: Container(
                  width: 66,
                  height: 58,
                  decoration: BoxDecoration(
                    color: const Color(0xFF252836),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: Colors.white.withAlpha(28)),
                  ),
                  child: const Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.block, size: 19, color: Colors.white54),
                      SizedBox(height: 4),
                      Text(
                        'None',
                        style: TextStyle(fontSize: 10, color: Colors.white70),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 10),
              GestureDetector(
                onTap: () => controller.addOrReplaceVideoEffect(
                  'Slide 01',
                  'Beats',
                  durationMs: 500,
                ),
                child: Container(
                  width: 78,
                  height: 58,
                  decoration: BoxDecoration(
                    color: selectedFx != null
                        ? AppColors.accentYellow.withAlpha(45)
                        : const Color(0xFF252836),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: selectedFx != null
                          ? AppColors.accentYellow
                          : Colors.white.withAlpha(35),
                      width: selectedFx != null ? 1.8 : 1.0,
                    ),
                  ),
                  child: const Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.swipe_left,
                        size: 20,
                        color: AppColors.accentYellow,
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Slide 01',
                        style: TextStyle(
                          fontSize: 10.5,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _pinnedRowIcon({
    required double height,
    required double bottomMargin,
    required IconData icon,
    required Color color,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        height: height,
        margin: EdgeInsets.only(bottom: bottomMargin),
        alignment: Alignment.center,
        child: Icon(icon, size: 17, color: color),
      ),
    );
  }

  Widget _buildThumbnailStrip(List<String> thumbs, double clipWidth) {
    if (thumbs.isEmpty) {
      return Container(
        color: const Color(0xFF252834),
        child: const Center(
          child: Icon(Icons.movie, color: Colors.white24, size: 20),
        ),
      );
    }
    const double thumbW = 46.0;
    final int count = math.max(1, (clipWidth / thumbW).ceil());
    return Row(
      children: List.generate(count, (i) {
        final thumbIdx = ((i / count) * thumbs.length).floor().clamp(
          0,
          thumbs.length - 1,
        );
        return Expanded(
          child: Image.file(
            File(thumbs[thumbIdx]),
            fit: BoxFit.cover,
            height: _videoRowH,
            errorBuilder: (_, _, _) =>
                Container(color: const Color(0xFF252834)),
          ),
        );
      }),
    );
  }

  Widget _topPillBtn({
    required IconData icon,
    required String label,
    Color color = Colors.white,
    VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: Colors.white.withAlpha(14),
          borderRadius: BorderRadius.circular(6),
        ),
        child: Row(
          children: [
            Icon(icon, size: 13, color: color),
            const SizedBox(width: 4),
            Text(label, style: TextStyle(fontSize: 11, color: color)),
          ],
        ),
      ),
    );
  }
}

class _WaveformPainter extends CustomPainter {
  final bool isMuted;

  _WaveformPainter({required this.isMuted});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = isMuted
          ? Colors.white.withAlpha(25)
          : Colors.white.withAlpha(95)
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;

    const double step = 4.5;
    final int count = (size.width / step).floor();
    for (int i = 0; i < count; i++) {
      final double x = i * step;
      final double norm =
          0.25 +
          0.70 * ((math.sin(i * 0.7) * 0.5 + 0.5) * (math.cos(i * 0.23).abs()));
      final double h = size.height * norm;
      final double yTop = size.height - h;
      canvas.drawLine(Offset(x, yTop), Offset(x, size.height), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _WaveformPainter oldDelegate) =>
      oldDelegate.isMuted != isMuted;
}
