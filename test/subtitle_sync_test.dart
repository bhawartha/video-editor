import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vidio_editor/domain/models/caption_sentence.dart';
import 'package:vidio_editor/domain/models/caption_style.dart';
import 'package:vidio_editor/domain/models/caption_word.dart';
import 'package:vidio_editor/engines/alignment/word_alignment_engine.dart';
import 'package:vidio_editor/engines/audio/audio_speech_sync_engine.dart';
import 'package:vidio_editor/engines/export/ass_subtitle_generator.dart';

/// Builds a valid 16kHz 16-bit mono PCM WAV buffer with active tone bursts
/// on [speechRangesMs] and silence everywhere else.
Uint8List _buildSyntheticWav({
  required int totalMs,
  required List<(int, int)> speechRangesMs,
}) {
  const sampleRate = 16000;
  final totalSamples = (sampleRate * totalMs) ~/ 1000;
  final dataBytes = totalSamples * 2;
  final bytes = Uint8List(44 + dataBytes);
  final bd = ByteData.sublistView(bytes);

  // RIFF header
  bytes.setAll(0, 'RIFF'.codeUnits);
  bd.setUint32(4, 36 + dataBytes, Endian.little);
  bytes.setAll(8, 'WAVE'.codeUnits);
  bytes.setAll(12, 'fmt '.codeUnits);
  bd.setUint32(16, 16, Endian.little); // PCM fmt chunk size
  bd.setUint16(20, 1, Endian.little); // PCM format
  bd.setUint16(22, 1, Endian.little); // Mono
  bd.setUint32(24, sampleRate, Endian.little);
  bd.setUint32(28, sampleRate * 2, Endian.little);
  bd.setUint16(32, 2, Endian.little);
  bd.setUint16(34, 16, Endian.little);
  bytes.setAll(36, 'data'.codeUnits);
  bd.setUint32(40, dataBytes, Endian.little);

  for (int i = 0; i < totalSamples; i++) {
    final tMs = (i * 1000) / sampleRate;
    final active = speechRangesMs.any((r) => tMs >= r.$1 && tMs <= r.$2);
    final int sample = active
        ? (12000 * math.sin(2 * math.pi * 300 * i / sampleRate)).round()
        : 0;
    bd.setInt16(44 + i * 2, sample, Endian.little);
  }
  return bytes;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('subtitle_sync_test_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (call) async =>
              call.method == 'getTemporaryDirectory' ? tempDir.path : null,
        );
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          null,
        );
    if (tempDir.existsSync()) {
      tempDir.deleteSync(recursive: true);
    }
  });

  test('AudioSpeechSyncEngine trims silence and splits across silent dialog gaps', () {
    final wavBytes = _buildSyntheticWav(
      totalMs: 4200,
      speechRangesMs: [(1000, 1500), (2800, 3400)],
    );
    final rms = AudioSpeechSyncEngine.extractRmsFramesFromBytes(wavBytes);
    expect(rms.length, equals(420));

    final refined = AudioSpeechSyncEngine.refineSegmentsWithRms(
      segments: [
        RawSubtitleSegment(fromMs: 0, toMs: 4200, text: 'Hello world'),
      ],
      rmsFrames: rms,
    );

    expect(refined.length, equals(2));
    expect(refined[0].text, equals('Hello'));
    expect(refined[0].fromMs, greaterThanOrEqualTo(900));
    expect(refined[0].toMs, lessThanOrEqualTo(1650));

    expect(refined[1].text, equals('world'));
    expect(refined[1].fromMs, greaterThanOrEqualTo(2700));
    expect(refined[1].toMs, lessThanOrEqualTo(3550));
  });

  test('WordAlignmentEngine breaks sentences cleanly on silent gaps >= 280ms', () {
    final grouped = WordAlignmentEngine.alignAndGroupSegments([
      RawSubtitleSegment(fromMs: 1000, toMs: 1400, text: 'First'),
      RawSubtitleSegment(fromMs: 2200, toMs: 2600, text: 'Second'),
    ]);
    expect(grouped.length, equals(2));
    expect(grouped[0].endMs, equals(1400));
    expect(grouped[1].startMs, equals(2200));
  });

  test('AssSubtitleGenerator hides box and text during internal >300ms dialog gaps', () async {
    final sentence = CaptionSentence(
      id: 's_gap',
      words: [
        CaptionWord(id: 'w1', text: 'Wait', startMs: 1000, endMs: 1300),
        CaptionWord(id: 'w2', text: 'Next', startMs: 2500, endMs: 2900),
      ],
    );

    final assPath = await AssSubtitleGenerator.generateAssFile(
      sentences: [sentence],
      style: CaptionStyle(boxBackgroundOpacity: 0.5),
      videoWidth: 720,
      videoHeight: 1280,
    );
    final ass = await File(assPath).readAsString();

    // Box layer (Layer 0) must be split into two ranges (not 0:00:01.00,0:00:02.90)
    expect(ass, contains('Dialogue: 0,0:00:01.00,0:00:01.30,Default'));
    expect(ass, contains('Dialogue: 0,0:00:02.50,0:00:02.90,Default'));
    expect(ass, isNot(contains('Dialogue: 0,0:00:01.00,0:00:02.90,Default')));

    // Word 1 (Layer 1) must end at 1.30s instead of stretching to 2.50s
    expect(ass, contains('Dialogue: 1,0:00:01.00,0:00:01.30,Default'));
  });

  test('AudioSpeechSyncEngine VAD chunks skip silence and slice valid WAVs', () async {
    final wavBytes = _buildSyntheticWav(
      totalMs: 18000,
      speechRangesMs: [(1000, 3000), (10000, 17500)],
    );
    final wavFile = File('${tempDir.path}${Platform.pathSeparator}full.wav');
    await wavFile.writeAsBytes(wavBytes);

    final chunks = await AudioSpeechSyncEngine.extractSpeechChunksFromWav(
      wavPath: wavFile.path,
      outputDir: '${tempDir.path}${Platform.pathSeparator}chunks',
      maxChunkMs: 5000,
      useVadFilter: true,
    );

    // First island (1-3s) is 1 chunk; second island (10-17.5s) splits into 2 <=5s chunks
    expect(chunks.length, equals(3));
    expect(chunks[0].startMs, greaterThanOrEqualTo(800));
    expect(chunks[0].endMs, lessThanOrEqualTo(3300));
    for (final c in chunks) {
      expect(c.durationMs, lessThanOrEqualTo(5000));
      final sliceBytes = await File(c.wavPath).readAsBytes();
      final rms = AudioSpeechSyncEngine.extractRmsFramesFromBytes(sliceBytes);
      expect(rms, isNotEmpty);
    }
  });

  test('AudioSpeechSyncEngine full-coverage chunking covers 0ms to endMs without skipping', () async {
    final fullWav = _buildSyntheticWav(
      totalMs: 11000,
      speechRangesMs: [(500, 3500), (7000, 10500)],
    );
    final wavFile = File('${tempDir.path}${Platform.pathSeparator}full_cov.wav');
    await wavFile.writeAsBytes(fullWav);

    final chunks = await AudioSpeechSyncEngine.extractSpeechChunksFromWav(
      wavPath: wavFile.path,
      outputDir: '${tempDir.path}${Platform.pathSeparator}full_cov_chunks',
      maxChunkMs: 5000,
    );

    expect(chunks.length, greaterThanOrEqualTo(2));
    expect(chunks.first.startMs, equals(0));
    expect(chunks.last.endMs, equals(11000));
    for (int i = 1; i < chunks.length; i++) {
      expect(chunks[i].startMs, equals(chunks[i - 1].endMs));
    }
  });

  test('AudioSpeechSyncEngine suppresses ambient noise and clicks inside 2s dialog gaps', () {
    // 500 frames (5.0s):
    // 0.0-1.0s: speech (6000 RMS)
    // 1.0-3.0s: 2s dialog gap with ambient hum (450 RMS) + a 20ms click at 1.8s
    // 3.0-5.0s: speech (6000 RMS)
    final rms = List<double>.generate(500, (f) {
      if (f < 100 || f >= 300) return 6000.0;
      if (f == 180 || f == 181) return 5500.0; // 20ms mic click inside 2s gap
      return 450.0; // ambient background noise
    });

    final refined = AudioSpeechSyncEngine.refineSegmentsWithRms(
      segments: [
        RawSubtitleSegment(fromMs: 0, toMs: 1200, text: 'First line'),
        // Whisper often starts the next segment right after the first (1.2s) across the 2s gap
        RawSubtitleSegment(fromMs: 1200, toMs: 5000, text: 'Second line after gap'),
      ],
      rmsFrames: rms,
    );

    expect(refined.length, equals(2));
    expect(refined[0].toMs, lessThanOrEqualTo(1150));
    expect(refined[1].fromMs, greaterThanOrEqualTo(2900));
  });
}
