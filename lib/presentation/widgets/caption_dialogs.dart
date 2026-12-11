import 'package:flutter/material.dart';
import 'package:whisper_flutter_new/whisper_flutter_new.dart';
import '../../core/constants/app_colors.dart';
import '../../core/utils/time_utils.dart';
import '../../domain/models/caption_sentence.dart';
import '../../domain/models/caption_word.dart';
import '../controllers/editor_controller.dart';

class CaptionDialogs {
  /// Show configuration dialog before generating AI captions
  static void showGenerateCaptionsDialog(BuildContext context, EditorController controller) {
    WhisperModel selectedModel = WhisperModel.base;
    String selectedLanguage = 'auto';
    bool splitOnWord = true;
    int selectedLinesMode = controller.captionStyle.value.linesMode;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: AppColors.surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return Padding(
              padding: EdgeInsets.fromLTRB(20, 20, 20, MediaQuery.of(context).viewInsets.bottom + 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(
                    child: Container(
                      width: 40,
                      height: 4,
                      decoration: BoxDecoration(
                        color: AppColors.cardBorder,
                        borderRadius: BorderRadius.circular(2),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [AppColors.primary, AppColors.secondary],
                          ),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(Icons.auto_awesome, color: Colors.white, size: 20),
                      ),
                      const SizedBox(width: 12),
                      const Text(
                        'Generate AI Captions',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'On-device Whisper neural speech recognition. Works offline after download.',
                    style: TextStyle(fontSize: 12, color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: 20),

                  // Model Selection
                  const Text(
                    'Whisper Model',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('Tiny (39 MB - Fast)'),
                        selected: selectedModel == WhisperModel.tiny,
                        onSelected: (val) => setState(() => selectedModel = WhisperModel.tiny),
                      ),
                      ChoiceChip(
                        label: const Text('Base (74 MB - Balanced)'),
                        selected: selectedModel == WhisperModel.base,
                        onSelected: (val) => setState(() => selectedModel = WhisperModel.base),
                      ),
                      ChoiceChip(
                        label: const Text('Small (244 MB - High Acc)'),
                        selected: selectedModel == WhisperModel.small,
                        onSelected: (val) => setState(() => selectedModel = WhisperModel.small),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Language Selection
                  const Text(
                    'Spoken Language',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('Auto-Detect'),
                        selected: selectedLanguage == 'auto',
                        onSelected: (val) => setState(() => selectedLanguage = 'auto'),
                      ),
                      ChoiceChip(
                        label: const Text('English (en)'),
                        selected: selectedLanguage == 'en',
                        onSelected: (val) => setState(() => selectedLanguage = 'en'),
                      ),
                      ChoiceChip(
                        label: const Text('Hindi (hi)'),
                        selected: selectedLanguage == 'hi',
                        onSelected: (val) => setState(() => selectedLanguage = 'hi'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),

                  // Alignment Granularity
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Word-by-Word Alignment (Hormozi / Reels)',
                      style: TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                    ),
                    subtitle: const Text(
                      'Extracts exact millisecond timestamps for every individual spoken word',
                      style: TextStyle(fontSize: 12, color: AppColors.textMuted),
                    ),
                    value: splitOnWord,
                    activeThumbColor: AppColors.primary,
                    onChanged: (val) => setState(() => splitOnWord = val),
                  ),
                  const SizedBox(height: 14),

                  // Subtitle Lines Density
                  const Text(
                    'Subtitle Lines on Screen',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: AppColors.textPrimary),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    children: [
                      ChoiceChip(
                        label: const Text('1 Line (Punchy)'),
                        selected: selectedLinesMode == 1,
                        onSelected: (val) => setState(() => selectedLinesMode = 1),
                      ),
                      ChoiceChip(
                        label: const Text('2 Lines (Standard)'),
                        selected: selectedLinesMode == 2,
                        onSelected: (val) => setState(() => selectedLinesMode = 2),
                      ),
                      ChoiceChip(
                        label: const Text('3 Lines (Full)'),
                        selected: selectedLinesMode == 3,
                        onSelected: (val) => setState(() => selectedLinesMode = 3),
                      ),
                    ],
                  ),
                  const SizedBox(height: 20),

                  // Action Button
                  SizedBox(
                    width: double.infinity,
                    height: 50,
                    child: ElevatedButton.icon(
                      onPressed: () {
                        Navigator.pop(context);
                        controller.generateCaptions(
                          model: selectedModel,
                          language: selectedLanguage,
                          splitOnWord: splitOnWord,
                          linesMode: selectedLinesMode,
                        );
                      },
                      icon: const Icon(Icons.bolt, size: 20),
                      label: const Text('Start AI Transcription'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  /// Word Edit Dialog (text edit, millisecond timing adjustments, replay, delete)
  static void showWordEditDialog(
    BuildContext context,
    EditorController controller,
    CaptionSentence sentence,
    CaptionWord word,
  ) {
    final textController = TextEditingController(text: word.text);
    int startMs = word.startMs;
    int endMs = word.endMs;

    showDialog(
      context: context,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setState) {
            return AlertDialog(
              backgroundColor: AppColors.surface,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              title: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Edit Word', style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold)),
                  IconButton(
                    icon: const Icon(Icons.play_circle_fill, color: AppColors.primaryLight, size: 28),
                    tooltip: 'Replay Word Audio',
                    onPressed: () => controller.replayWord(word),
                  ),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TextField(
                      controller: textController,
                      style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: Colors.white),
                      decoration: InputDecoration(
                        labelText: 'Word Text',
                        labelStyle: const TextStyle(color: AppColors.textSecondary),
                        filled: true,
                        fillColor: AppColors.surfaceElevated,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: AppColors.cardBorder),
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                    const Text('Timings (Milliseconds):', style: TextStyle(fontSize: 12, color: AppColors.textMuted)),
                    const SizedBox(height: 8),

                    // Start Timing Scrubber
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Start: ${TimeUtils.formatPreciseTimecode(startMs)}', style: const TextStyle(fontSize: 13)),
                        Row(
                          children: [
                            TextButton(
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(horizontal: 6),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              onPressed: () {
                                final p = controller.currentPositionMs.value;
                                if (p < endMs) setState(() => startMs = p);
                              },
                              child: const Text('Playhead', style: TextStyle(fontSize: 11)),
                            ),
                            IconButton(
                              icon: const Icon(Icons.remove_circle_outline, size: 20),
                              onPressed: () {
                                if (startMs >= 50) setState(() => startMs -= 50);
                              },
                            ),
                            IconButton(
                              icon: const Icon(Icons.add_circle_outline, size: 20),
                              onPressed: () {
                                if (startMs + 50 < endMs) setState(() => startMs += 50);
                              },
                            ),
                          ],
                        ),
                      ],
                    ),

                    // End Timing Scrubber
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text('Stop: ${TimeUtils.formatPreciseTimecode(endMs)}', style: const TextStyle(fontSize: 13)),
                        Row(
                          children: [
                            TextButton(
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(horizontal: 6),
                                minimumSize: Size.zero,
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                              ),
                              onPressed: () {
                                final p = controller.currentPositionMs.value;
                                if (p > startMs) setState(() => endMs = p);
                              },
                              child: const Text('Playhead', style: TextStyle(fontSize: 11)),
                            ),
                            IconButton(
                              icon: const Icon(Icons.remove_circle_outline, size: 20),
                              onPressed: () {
                                if (endMs - 50 > startMs) setState(() => endMs -= 50);
                              },
                            ),
                            IconButton(
                              icon: const Icon(Icons.add_circle_outline, size: 20),
                              onPressed: () {
                                setState(() => endMs += 50);
                              },
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton.icon(
                  icon: const Icon(Icons.delete_outline, color: AppColors.accentRed, size: 18),
                  label: const Text('Delete', style: TextStyle(color: AppColors.accentRed)),
                  onPressed: () {
                    controller.deleteWord(sentence.id, word.id);
                    Navigator.pop(context);
                  },
                ),
                ElevatedButton(
                  onPressed: () {
                    controller.updateWordText(sentence.id, word.id, textController.text.trim());
                    controller.updateWordTimings(sentence.id, word.id, startMs, endMs);
                    Navigator.pop(context);
                  },
                  child: const Text('Save'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  /// Manual Sentence Start & Stop Timing Editor Dialog
  static void showSentenceTimingDialog(
    BuildContext context,
    EditorController controller,
    CaptionSentence sentence,
  ) {
    int startMs = sentence.startMs;
    int endMs = sentence.endMs;

    final startSecCtrl = TextEditingController(
      text: (startMs / 1000.0).toStringAsFixed(3),
    );
    final endSecCtrl = TextEditingController(
      text: (endMs / 1000.0).toStringAsFixed(3),
    );

    void syncFields() {
      startSecCtrl.text = (startMs / 1000.0).toStringAsFixed(3);
      endSecCtrl.text = (endMs / 1000.0).toStringAsFixed(3);
    }

    showDialog<void>(
      context: context,
      builder: (dialogCtx) {
        return StatefulBuilder(
          builder: (ctx, setState) {
            void setStart(int ms) {
              final clamped = ms < 0 ? 0 : ms;
              setState(() {
                startMs = clamped >= endMs - 100 ? (endMs - 100).clamp(0, endMs) : clamped;
                if (endMs <= startMs + 100) endMs = startMs + 100;
                syncFields();
              });
            }

            void setEnd(int ms) {
              setState(() {
                endMs = ms <= startMs + 100 ? startMs + 100 : ms;
                syncFields();
              });
            }

            void shiftBoth(int deltaMs) {
              setState(() {
                final actualDelta = (startMs + deltaMs < 0) ? -startMs : deltaMs;
                startMs += actualDelta;
                endMs += actualDelta;
                syncFields();
              });
            }

            return AlertDialog(
              backgroundColor: AppColors.surface,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
              title: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Expanded(
                    child: Text(
                      'Subtitle Start & Stop',
                      style: TextStyle(fontSize: 17, fontWeight: FontWeight.bold),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(
                      Icons.play_circle_fill,
                      color: AppColors.primaryLight,
                      size: 28,
                    ),
                    tooltip: 'Play Segment Audio',
                    onPressed: () {
                      controller.seekTo(startMs);
                      controller.videoPlayerController?.play();
                    },
                  ),
                ],
              ),
              content: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: AppColors.surfaceElevated,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: AppColors.cardBorder),
                      ),
                      child: Text(
                        sentence.fullText,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),

                    // Start Timing Section
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Start: ${TimeUtils.formatPreciseTimecode(startMs)}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.bold,
                            color: AppColors.accentGreen,
                          ),
                        ),
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: () => setStart(controller.currentPositionMs.value),
                          icon: const Icon(Icons.my_location, size: 14),
                          label: const Text('Use Playhead', style: TextStyle(fontSize: 11)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: startSecCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 13,
                        color: Colors.white,
                      ),
                      decoration: InputDecoration(
                        labelText: 'Start time (seconds)',
                        labelStyle: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                        suffixText: 'sec',
                        isDense: true,
                        filled: true,
                        fillColor: AppColors.surfaceElevated,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onChanged: (val) {
                        final parsed = double.tryParse(val.trim());
                        if (parsed != null && parsed >= 0) {
                          final ms = (parsed * 1000).round();
                          setState(() {
                            startMs = ms;
                            if (endMs <= startMs + 100) endMs = startMs + 100;
                          });
                        }
                      },
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _nudgeChip('-250ms', () => setStart(startMs - 250)),
                        _nudgeChip('-50ms', () => setStart(startMs - 50)),
                        _nudgeChip('+50ms', () => setStart(startMs + 50)),
                        _nudgeChip('+250ms', () => setStart(startMs + 250)),
                      ],
                    ),

                    const SizedBox(height: 16),

                    // Stop Timing Section
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'Stop: ${TimeUtils.formatPreciseTimecode(endMs)}',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.bold,
                            color: AppColors.accentYellow,
                          ),
                        ),
                        TextButton.icon(
                          style: TextButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                          ),
                          onPressed: () => setEnd(controller.currentPositionMs.value),
                          icon: const Icon(Icons.my_location, size: 14),
                          label: const Text('Use Playhead', style: TextStyle(fontSize: 11)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    TextField(
                      controller: endSecCtrl,
                      keyboardType: const TextInputType.numberWithOptions(decimal: true),
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 13,
                        color: Colors.white,
                      ),
                      decoration: InputDecoration(
                        labelText: 'Stop time (seconds)',
                        labelStyle: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                        suffixText: 'sec',
                        isDense: true,
                        filled: true,
                        fillColor: AppColors.surfaceElevated,
                        border: OutlineInputBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                      onChanged: (val) {
                        final parsed = double.tryParse(val.trim());
                        if (parsed != null && parsed >= 0) {
                          final ms = (parsed * 1000).round();
                          setState(() {
                            endMs = ms <= startMs + 100 ? startMs + 100 : ms;
                          });
                        }
                      },
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _nudgeChip('-250ms', () => setEnd(endMs - 250)),
                        _nudgeChip('-50ms', () => setEnd(endMs - 50)),
                        _nudgeChip('+50ms', () => setEnd(endMs + 50)),
                        _nudgeChip('+250ms', () => setEnd(endMs + 250)),
                      ],
                    ),

                    const SizedBox(height: 14),
                    const Text(
                      'Shift Whole Subtitle (Start & Stop together):',
                      style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                    ),
                    const SizedBox(height: 6),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        _nudgeChip('← 250ms', () => shiftBoth(-250)),
                        _nudgeChip('← 100ms', () => shiftBoth(-100)),
                        _nudgeChip('100ms →', () => shiftBoth(100)),
                        _nudgeChip('250ms →', () => shiftBoth(250)),
                      ],
                    ),
                  ],
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogCtx),
                  child: const Text('Cancel'),
                ),
                ElevatedButton.icon(
                  onPressed: () {
                    controller.updateSentenceTimings(sentence.id, startMs, endMs);
                    Navigator.pop(dialogCtx);
                  },
                  icon: const Icon(Icons.check, size: 17),
                  label: const Text('Apply Timing'),
                ),
              ],
            );
          },
        );
      },
    );
  }

  static Widget _nudgeChip(String label, VoidCallback onTap) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
        decoration: BoxDecoration(
          color: AppColors.surfaceElevated,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppColors.cardBorder),
        ),
        child: Text(
          label,
          style: const TextStyle(
            fontFamily: 'monospace',
            fontSize: 11,
            color: AppColors.textPrimary,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
