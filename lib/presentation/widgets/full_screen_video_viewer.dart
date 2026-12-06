import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:video_player/video_player.dart';
import '../../core/constants/app_colors.dart';
import '../../core/utils/time_utils.dart';
import '../controllers/editor_controller.dart';
import '../screens/editor_screen.dart';

class FullScreenVideoViewer extends StatefulWidget {
  final EditorController controller;

  const FullScreenVideoViewer({super.key, required this.controller});

  static Future<void> show(BuildContext context, EditorController controller) {
    return Navigator.of(context).push(
      PageRouteBuilder(
        opaque: true,
        pageBuilder: (context, animation, secondaryAnimation) {
          return FullScreenVideoViewer(controller: controller);
        },
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          return FadeTransition(opacity: animation, child: child);
        },
      ),
    );
  }

  @override
  State<FullScreenVideoViewer> createState() => _FullScreenVideoViewerState();
}

class _FullScreenVideoViewerState extends State<FullScreenVideoViewer> {
  bool _showControls = true;
  Timer? _hideTimer;

  @override
  void initState() {
    super.initState();
    // Hide system navigation bar and status bar for immersive full screen
    SystemChrome.setEnabledSystemUIMode(SystemUiMode.immersiveSticky);
    _resetHideTimer();
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    // Restore normal system overlays
    SystemChrome.setEnabledSystemUIMode(
      SystemUiMode.manual,
      overlays: SystemUiOverlay.values,
    );
    super.dispose();
  }

  void _resetHideTimer() {
    _hideTimer?.cancel();
    if (_showControls && widget.controller.isPlaying.value) {
      _hideTimer = Timer(const Duration(seconds: 4), () {
        if (mounted && widget.controller.isPlaying.value) {
          setState(() {
            _showControls = false;
          });
        }
      });
    }
  }

  void _toggleControls() {
    setState(() {
      _showControls = !_showControls;
    });
    if (_showControls) {
      _resetHideTimer();
    }
  }

  void _seekRelative(int deltaMs) {
    final current = widget.controller.currentPositionMs.value;
    final total = widget.controller.totalDurationMs.value;
    final target = (current + deltaMs).clamp(0, total);
    widget.controller.seekTo(target);
    _resetHideTimer();
  }

  @override
  Widget build(BuildContext context) {
    final controller = widget.controller;

    return Scaffold(
      backgroundColor: Colors.black,
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: _toggleControls,
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Video and Live Captions Canvas
            Center(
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
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      return Stack(
                        alignment: Alignment.center,
                        children: [
                          // Actual Video
                          FittedBox(
                            fit: BoxFit.contain,
                            child: SizedBox(
                              width: controller
                                  .videoPlayerController!.value.size.width,
                              height: controller
                                  .videoPlayerController!.value.size.height,
                              child: VideoPlayer(
                                controller.videoPlayerController!,
                              ),
                            ),
                          ),

                          // Synchronized Live Karaoke Captions
                          EditorScreen.buildLiveCaptionOverlay(
                            controller,
                            constraints,
                          ),
                        ],
                      );
                    },
                  ),
                );
              }),
            ),

            // Controls Overlay
            AnimatedOpacity(
              opacity: _showControls ? 1.0 : 0.0,
              duration: const Duration(milliseconds: 250),
              child: IgnorePointer(
                ignoring: !_showControls,
                child: Container(
                  color: Colors.black38,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      // Top Bar
                      _buildTopBar(context, controller),

                      // Center Playback Buttons
                      _buildCenterControls(controller),

                      // Bottom Scrubber Bar
                      _buildBottomBar(controller),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopBar(BuildContext context, EditorController controller) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 28, 16, 12),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Colors.black87, Colors.transparent],
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              IconButton(
                icon: const Icon(
                  Icons.arrow_back,
                  color: Colors.white,
                  size: 24,
                ),
                tooltip: 'Exit Fullscreen',
                onPressed: () => Navigator.pop(context),
              ),
              const SizedBox(width: 8),
              Obx(
                () => Text(
                  controller.project.value.name,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Obx(
                  () => Text(
                    controller.project.value.aspectRatioLabel,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                icon: const Icon(
                  Icons.fullscreen_exit,
                  color: Colors.white,
                  size: 26,
                ),
                tooltip: 'Exit Fullscreen',
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCenterControls(EditorController controller) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        IconButton(
          icon: const Icon(
            Icons.replay_10,
            color: Colors.white,
            size: 38,
          ),
          onPressed: () => _seekRelative(-10000),
        ),
        const SizedBox(width: 28),
        Obx(
          () => Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: const LinearGradient(
                colors: [AppColors.primary, AppColors.secondary],
              ),
              boxShadow: [
                BoxShadow(
                  color: AppColors.primary.withAlpha(140),
                  blurRadius: 18,
                  spreadRadius: 2,
                ),
              ],
            ),
            child: IconButton(
              iconSize: 44,
              icon: Icon(
                controller.isPlaying.value
                    ? Icons.pause
                    : Icons.play_arrow,
                color: Colors.white,
              ),
              onPressed: () {
                controller.togglePlayPause();
                _resetHideTimer();
              },
            ),
          ),
        ),
        const SizedBox(width: 28),
        IconButton(
          icon: const Icon(
            Icons.forward_10,
            color: Colors.white,
            size: 38,
          ),
          onPressed: () => _seekRelative(10000),
        ),
      ],
    );
  }

  Widget _buildBottomBar(EditorController controller) {
    return Container(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [Colors.black87, Colors.transparent],
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Timecodes & Duration
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Obx(
                () => Text(
                  TimeUtils.formatPreciseTimecode(
                    controller.currentPositionMs.value,
                  ),
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primaryLight,
                  ),
                ),
              ),
              Obx(
                () => Text(
                  TimeUtils.formatPreciseTimecode(
                    controller.totalDurationMs.value,
                  ),
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 13,
                    color: Colors.white70,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),

          // Scrubber Slider
          Obx(() {
            final maxMs = controller.totalDurationMs.value.toDouble();
            final currMs = controller.currentPositionMs.value
                .toDouble()
                .clamp(0.0, maxMs > 0 ? maxMs : 1.0);

            return SliderTheme(
              data: SliderThemeData(
                trackHeight: 4,
                thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 7),
                overlayShape: const RoundSliderOverlayShape(overlayRadius: 16),
                activeTrackColor: AppColors.primaryLight,
                inactiveTrackColor: Colors.white24,
                thumbColor: Colors.white,
                overlayColor: AppColors.primary.withAlpha(60),
              ),
              child: Slider(
                value: currMs,
                min: 0.0,
                max: maxMs > 0 ? maxMs : 1.0,
                onChanged: (val) {
                  controller.seekTo(val.toInt());
                  _resetHideTimer();
                },
              ),
            );
          }),
        ],
      ),
    );
  }
}
