import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:get/get.dart';
import '../../core/constants/app_colors.dart';
import '../../domain/models/watermark_region.dart';
import '../controllers/editor_controller.dart';

class WatermarkOverlay extends StatelessWidget {
  final EditorController controller;
  final BoxConstraints constraints;
  final Size videoSize;
  final bool canPaintBrush;

  const WatermarkOverlay({
    super.key,
    required this.controller,
    required this.constraints,
    required this.videoSize,
    this.canPaintBrush = true,
  });

  @override
  Widget build(BuildContext context) {
    if (videoSize.width <= 0 || videoSize.height <= 0) {
      return const SizedBox.shrink();
    }

    final fitted = applyBoxFit(BoxFit.contain, videoSize, constraints.biggest);
    final destSize = fitted.destination;
    final offsetX = (constraints.maxWidth - destSize.width) / 2.0;
    final offsetY = (constraints.maxHeight - destSize.height) / 2.0;

    return Obx(() {
      final isWatermarkTab = controller.activeTabIndex.value == 2;
      final isCleaned = controller.isUsingCleanedPreview.value;
      final isBrushMode = controller.isWatermarkBrushMode.value;
      final isPanZoomMode = controller.isBrushPanZoomMode.value;
      final regions = controller.watermarkRegions;
      final strokes = controller.watermarkBrushStrokes.toList();
      final selectedId = controller.selectedWatermarkId.value;

      if (regions.isEmpty &&
          strokes.isEmpty &&
          !(isWatermarkTab && isBrushMode)) {
        return const SizedBox.shrink();
      }

      return Stack(
        children: [
          // 1. Box regions (interactive when in Box mode on Watermark tab)
          ...regions.map((reg) {
            if (!reg.isEnabled && !isWatermarkTab) {
              return const SizedBox.shrink();
            }

            final left = offsetX + (reg.x * destSize.width);
            final top = offsetY + (reg.y * destSize.height);
            final boxW = (reg.width * destSize.width).clamp(
              24.0,
              destSize.width,
            );
            final boxH = (reg.height * destSize.height).clamp(
              24.0,
              destSize.height,
            );

            // When NOT on Watermark tab and not yet pre-cleaned, show live preview effect
            if (!isWatermarkTab) {
              if (isCleaned || !reg.isEnabled) {
                return const SizedBox.shrink();
              }
              return Positioned(
                left: left,
                top: top,
                width: boxW,
                height: boxH,
                child: IgnorePointer(child: _buildLiveEffectPreview(reg)),
              );
            }

            // Interactive selection box on Watermark tab (hidden when cleaned preview is active)
            if (isCleaned) {
              return const SizedBox.shrink();
            }
            final isSelected = selectedId == reg.id;
            return Positioned(
              left: left,
              top: top,
              width: boxW,
              height: boxH,
              child: IgnorePointer(
                ignoring: isBrushMode,
                child: Opacity(
                  opacity: isBrushMode ? 0.45 : 1.0,
                  child: _buildInteractiveBox(
                    reg: reg,
                    isSelected: isSelected && !isBrushMode,
                    destSize: destSize,
                  ),
                ),
              ),
            );
          }),

          // 2. Painted Brush Strokes (visible on Watermark tab when not yet cleaned)
          if (isWatermarkTab && !isCleaned && strokes.isNotEmpty)
            Positioned(
              left: offsetX,
              top: offsetY,
              width: destSize.width,
              height: destSize.height,
              child: IgnorePointer(
                child: CustomPaint(
                  size: destSize,
                  painter: _BrushMaskPainter(
                    strokes: strokes,
                    videoWidth: destSize.width,
                  ),
                ),
              ),
            ),

          // 3. Brush Drawing Gesture Layer (active when in Brush Paint mode, not Pan/Zoom mode)
          if (isWatermarkTab && isBrushMode && !isPanZoomMode && canPaintBrush)
            Positioned(
              left: offsetX,
              top: offsetY,
              width: destSize.width,
              height: destSize.height,
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: (details) {
                  final nx = (details.localPosition.dx / destSize.width).clamp(
                    0.0,
                    1.0,
                  );
                  final ny = (details.localPosition.dy / destSize.height).clamp(
                    0.0,
                    1.0,
                  );
                  controller.startBrushStroke(nx, ny);
                  controller.endBrushStroke();
                },
                onPanStart: (details) {
                  final nx = (details.localPosition.dx / destSize.width).clamp(
                    0.0,
                    1.0,
                  );
                  final ny = (details.localPosition.dy / destSize.height).clamp(
                    0.0,
                    1.0,
                  );
                  controller.startBrushStroke(nx, ny);
                },
                onPanUpdate: (details) {
                  final nx = (details.localPosition.dx / destSize.width).clamp(
                    0.0,
                    1.0,
                  );
                  final ny = (details.localPosition.dy / destSize.height).clamp(
                    0.0,
                    1.0,
                  );
                  controller.appendBrushPoint(nx, ny);
                },
                onPanEnd: (_) => controller.endBrushStroke(),
                child: const SizedBox.expand(),
              ),
            ),
        ],
      );
    });
  }

  Widget _buildLiveEffectPreview(WatermarkRegion reg) {
    switch (reg.mode) {
      case WatermarkRemovalMode.blur:
        final sigma = (reg.blurStrength * 0.45).clamp(2.0, 12.0);
        return ClipRect(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: sigma, sigmaY: sigma),
            child: Container(color: Colors.transparent),
          ),
        );
      case WatermarkRemovalMode.pixelate:
        return ClipRect(
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 5.0, sigmaY: 5.0),
            child: Container(color: Colors.black.withAlpha(25)),
          ),
        );
      case WatermarkRemovalMode.patch:
        return Container(color: Color(reg.patchColorValue));
      case WatermarkRemovalMode.delogo:
        return const SizedBox.shrink();
    }
  }

  Widget _buildInteractiveBox({
    required WatermarkRegion reg,
    required bool isSelected,
    required Size destSize,
  }) {
    final borderColor = !reg.isEnabled
        ? Colors.white.withAlpha(90)
        : (isSelected ? AppColors.accentYellow : AppColors.primary);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => controller.selectWatermark(reg.id),
      onPanUpdate: (details) {
        controller.selectWatermark(reg.id);
        final dx = details.delta.dx / destSize.width;
        final dy = details.delta.dy / destSize.height;
        final newX = (reg.x + dx).clamp(0.0, 1.0 - reg.width);
        final newY = (reg.y + dy).clamp(0.0, 1.0 - reg.height);
        controller.updateWatermarkRegion(
          reg.copyWith(x: newX, y: newY),
          saveImmediately: false,
        );
      },
      onPanEnd: (_) {
        controller.updateWatermarkRegion(reg, saveImmediately: true);
      },
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          // Effect preview inside box when not yet cleaned
          if (reg.isEnabled && !controller.isUsingCleanedPreview.value)
            Positioned.fill(child: _buildLiveEffectPreview(reg)),

          // Selection outline & label
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                color: borderColor.withAlpha(isSelected ? 28 : 14),
                border: Border.all(
                  color: borderColor,
                  width: isSelected ? 2.0 : 1.2,
                ),
              ),
              child: Center(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 5,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withAlpha(170),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    reg.mode.label,
                    style: TextStyle(
                      fontSize: 9,
                      fontWeight: FontWeight.bold,
                      color: borderColor,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ),
          ),

          // 4 Corner Resize Handles (shown on selected box)
          if (isSelected) ...[
            _cornerHandle(
              reg: reg,
              destSize: destSize,
              isLeft: true,
              isTop: true,
            ),
            _cornerHandle(
              reg: reg,
              destSize: destSize,
              isLeft: false,
              isTop: true,
            ),
            _cornerHandle(
              reg: reg,
              destSize: destSize,
              isLeft: true,
              isTop: false,
            ),
            _cornerHandle(
              reg: reg,
              destSize: destSize,
              isLeft: false,
              isTop: false,
            ),
          ],
        ],
      ),
    );
  }

  Widget _cornerHandle({
    required WatermarkRegion reg,
    required Size destSize,
    required bool isLeft,
    required bool isTop,
  }) {
    const double handleSize = 18.0;
    return Positioned(
      left: isLeft ? -handleSize / 2 : null,
      right: !isLeft ? -handleSize / 2 : null,
      top: isTop ? -handleSize / 2 : null,
      bottom: !isTop ? -handleSize / 2 : null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onPanUpdate: (details) {
          final dx = details.delta.dx / destSize.width;
          final dy = details.delta.dy / destSize.height;
          const minSize = 0.05;

          double newX = reg.x;
          double newY = reg.y;
          double newW = reg.width;
          double newH = reg.height;

          if (isLeft) {
            final maxLeft = reg.x + reg.width - minSize;
            newX = (reg.x + dx).clamp(0.0, maxLeft);
            newW = (reg.x + reg.width) - newX;
          } else {
            newW = (reg.width + dx).clamp(minSize, 1.0 - reg.x);
          }

          if (isTop) {
            final maxTop = reg.y + reg.height - minSize;
            newY = (reg.y + dy).clamp(0.0, maxTop);
            newH = (reg.y + reg.height) - newY;
          } else {
            newH = (reg.height + dy).clamp(minSize, 1.0 - reg.y);
          }

          controller.updateWatermarkRegion(
            reg.copyWith(x: newX, y: newY, width: newW, height: newH),
            saveImmediately: false,
          );
        },
        onPanEnd: (_) {
          controller.updateWatermarkRegion(reg, saveImmediately: true);
        },
        child: Container(
          width: handleSize,
          height: handleSize,
          alignment: Alignment.center,
          child: Container(
            width: 11,
            height: 11,
            decoration: BoxDecoration(
              color: AppColors.accentYellow,
              shape: BoxShape.circle,
              border: Border.all(color: Colors.black, width: 1.5),
            ),
          ),
        ),
      ),
    );
  }
}

class _BrushMaskPainter extends CustomPainter {
  final List<WatermarkBrushStroke> strokes;
  final double videoWidth;

  _BrushMaskPainter({required this.strokes, required this.videoWidth});

  @override
  void paint(Canvas canvas, Size size) {
    for (final stroke in strokes) {
      if (stroke.points.isEmpty) continue;
      final radiusPx = (stroke.radius * videoWidth).clamp(3.0, 80.0);
      final paint = Paint()
        ..color = AppColors.accentRed.withAlpha(140)
        ..style = PaintingStyle.stroke
        ..strokeWidth = radiusPx * 2.0
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..isAntiAlias = true;

      if (stroke.points.length == 1) {
        final pt = stroke.points.first;
        canvas.drawCircle(
          Offset(pt.x * size.width, pt.y * size.height),
          radiusPx,
          Paint()
            ..color = AppColors.accentRed.withAlpha(140)
            ..style = PaintingStyle.fill
            ..isAntiAlias = true,
        );
      } else {
        final path = Path();
        path.moveTo(
          stroke.points.first.x * size.width,
          stroke.points.first.y * size.height,
        );
        for (int i = 1; i < stroke.points.length; i++) {
          path.lineTo(
            stroke.points[i].x * size.width,
            stroke.points[i].y * size.height,
          );
        }
        canvas.drawPath(path, paint);
      }
    }
  }

  @override
  bool shouldRepaint(covariant _BrushMaskPainter oldDelegate) => true;
}
