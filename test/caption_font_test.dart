import 'dart:io';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:vidio_editor/domain/models/caption_font.dart';
import 'package:vidio_editor/domain/models/caption_sentence.dart';
import 'package:vidio_editor/domain/models/caption_style.dart';
import 'package:vidio_editor/domain/models/caption_word.dart';
import 'package:vidio_editor/engines/export/ass_subtitle_generator.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUp(() {
    tempDir = Directory.systemTemp.createTempSync('caption_font_test_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'),
          (call) async {
            if (call.method == 'getTemporaryDirectory') {
              return tempDir.path;
            }
            return null;
          },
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

  test('All bundled subtitle fonts exist on disk as valid TTF binaries', () {
    final bundled = CaptionFonts.catalog.where((f) => f.assetPath != null);
    expect(bundled.length, 14);

    for (final font in bundled) {
      final file = File(font.assetPath!);
      expect(
        file.existsSync(),
        isTrue,
        reason: 'Missing bundled font ${font.assetPath}',
      );
      final bytes = file.readAsBytesSync();
      expect(bytes.length, greaterThan(4096));
      // Valid TrueType sfnt header: 0x00 0x01 0x00 0x00
      expect(bytes.sublist(0, 4), equals([0x00, 0x01, 0x00, 0x00]));
    }
  });

  test('CaptionStyle serializes fontFamily cleanly and falls back for legacy JSON', () {
    final styled = CaptionStyle(fontFamily: 'pacifico', fontSize: 22.0);
    final decoded = CaptionStyle.fromJson(styled.toJson());
    expect(decoded.fontFamily, equals('pacifico'));
    expect(decoded.resolvedFont.assFontName, equals('Pacifico'));

    final legacy = CaptionStyle.fromJson({'fontSize': 18.0});
    expect(legacy.fontFamily, equals(CaptionFonts.defaultId));
    expect(legacy.resolvedFont.assFontName, equals('Roboto'));
  });

  test('AssSubtitleGenerator emits exact ASS Fontname for stylish fonts', () async {
    final sentence = CaptionSentence(
      id: 's1',
      words: [
        CaptionWord(id: 'w1', text: 'Hello', startMs: 0, endMs: 500),
        CaptionWord(id: 'w2', text: 'World', startMs: 500, endMs: 1000),
      ],
    );

    final assBebasPath = await AssSubtitleGenerator.generateAssFile(
      sentences: [sentence],
      style: CaptionStyle(fontFamily: 'bebas_neue'),
      videoWidth: 720,
      videoHeight: 1280,
    );
    final assBebas = await File(assBebasPath).readAsString();
    expect(assBebas, contains('Style: Default,Bebas Neue,'));

    final assAntonPath = await AssSubtitleGenerator.generateAssFile(
      sentences: [sentence],
      style: CaptionStyle(fontFamily: 'anton'),
      videoWidth: 720,
      videoHeight: 1280,
    );
    final assAnton = await File(assAntonPath).readAsString();
    expect(assAnton, contains('Style: Default,Anton,'));

    final assEditorialPath = await AssSubtitleGenerator.generateAssFile(
      sentences: [sentence],
      style: CaptionStyle.editorialSerif(),
      videoWidth: 720,
      videoHeight: 1280,
    );
    final assEditorial = await File(assEditorialPath).readAsString();
    expect(assEditorial, contains('Style: Default,Newsreader 16pt,'));
    expect(assEditorial, contains('\\b0'));

    final assInstrumentPath = await AssSubtitleGenerator.generateAssFile(
      sentences: [sentence],
      style: CaptionStyle(fontFamily: 'instrument_serif'),
      videoWidth: 720,
      videoHeight: 1280,
    );
    final assInstrument = await File(assInstrumentPath).readAsString();
    expect(assInstrument, contains('Style: Default,Instrument Serif,'));
  });
}
