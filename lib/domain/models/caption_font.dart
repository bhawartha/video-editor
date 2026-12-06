/// Curated subtitle font definitions shared identically across Flutter live
/// previews (`flutterFontFamily`) and FFmpeg libass exports (`assFontName`).
class CaptionFontOption {
  final String id;
  final String displayName;
  final String category;
  final String previewSample;
  final String? flutterFontFamily;
  final String assFontName;
  final String? assetPath;
  final bool isItalic;
  final bool preserveNativeWeight;

  const CaptionFontOption({
    required this.id,
    required this.displayName,
    required this.category,
    required this.previewSample,
    required this.flutterFontFamily,
    required this.assFontName,
    this.assetPath,
    this.isItalic = false,
    this.preserveNativeWeight = false,
  });
}

class CaptionFonts {
  static const String defaultId = 'roboto';

  static const List<CaptionFontOption> catalog = [
    CaptionFontOption(
      id: 'roboto',
      displayName: 'Classic Clean',
      category: 'DEFAULT',
      previewSample: 'Clean Text',
      flutterFontFamily: null,
      assFontName: 'Roboto',
    ),
    CaptionFontOption(
      id: 'editorial_italic',
      displayName: 'Editorial Italic',
      category: 'REELS VIRAL',
      previewSample: 'agents',
      flutterFontFamily: 'CaptionEditorialItalic',
      assFontName: 'Newsreader 16pt',
      assetPath: 'assets/fonts/Newsreader-MediumItalic.ttf',
      isItalic: true,
      preserveNativeWeight: true,
    ),
    CaptionFontOption(
      id: 'instrument_serif',
      displayName: 'Instrument Serif',
      category: 'EDITORIAL',
      previewSample: 'agents',
      flutterFontFamily: 'CaptionInstrumentSerif',
      assFontName: 'Instrument Serif',
      assetPath: 'assets/fonts/InstrumentSerif-Italic.ttf',
      isItalic: true,
      preserveNativeWeight: true,
    ),
    CaptionFontOption(
      id: 'lora_italic',
      displayName: 'Lora Italic',
      category: 'LUXURY',
      previewSample: 'agents',
      flutterFontFamily: 'CaptionLoraItalic',
      assFontName: 'Lora',
      assetPath: 'assets/fonts/Lora-MediumItalic.ttf',
      isItalic: true,
      preserveNativeWeight: true,
    ),
    CaptionFontOption(
      id: 'montserrat',
      displayName: 'Montserrat',
      category: 'REELS PRO',
      previewSample: 'VIRAL REEL',
      flutterFontFamily: 'CaptionMontserrat',
      assFontName: 'Montserrat',
      assetPath: 'assets/fonts/Montserrat-Bold.ttf',
    ),
    CaptionFontOption(
      id: 'anton',
      displayName: 'Anton Impact',
      category: 'HORMOZI',
      previewSample: 'BIG IMPACT',
      flutterFontFamily: 'CaptionAnton',
      assFontName: 'Anton',
      assetPath: 'assets/fonts/Anton-Regular.ttf',
    ),
    CaptionFontOption(
      id: 'bebas_neue',
      displayName: 'Bebas Neue',
      category: 'SHORTS',
      previewSample: 'SHORTS HIT',
      flutterFontFamily: 'CaptionBebasNeue',
      assFontName: 'Bebas Neue',
      assetPath: 'assets/fonts/BebasNeue-Regular.ttf',
    ),
    CaptionFontOption(
      id: 'bangers',
      displayName: 'Bangers Pop',
      category: 'COMIC',
      previewSample: 'BOOM POP!',
      flutterFontFamily: 'CaptionBangers',
      assFontName: 'Bangers',
      assetPath: 'assets/fonts/Bangers-Regular.ttf',
    ),
    CaptionFontOption(
      id: 'poppins',
      displayName: 'Poppins',
      category: 'MODERN',
      previewSample: 'Smooth Talk',
      flutterFontFamily: 'CaptionPoppins',
      assFontName: 'Poppins',
      assetPath: 'assets/fonts/Poppins-Bold.ttf',
    ),
    CaptionFontOption(
      id: 'oswald',
      displayName: 'Oswald',
      category: 'DOCU',
      previewSample: 'STORYLINE',
      flutterFontFamily: 'CaptionOswald',
      assFontName: 'Oswald',
      assetPath: 'assets/fonts/Oswald-Bold.ttf',
    ),
    CaptionFontOption(
      id: 'permanent_marker',
      displayName: 'Marker',
      category: 'BRUSH',
      previewSample: 'Street Vibe',
      flutterFontFamily: 'CaptionPermanentMarker',
      assFontName: 'Permanent Marker',
      assetPath: 'assets/fonts/PermanentMarker-Regular.ttf',
    ),
    CaptionFontOption(
      id: 'pacifico',
      displayName: 'Pacifico',
      category: 'SCRIPT',
      previewSample: 'Aesthetic',
      flutterFontFamily: 'CaptionPacifico',
      assFontName: 'Pacifico',
      assetPath: 'assets/fonts/Pacifico-Regular.ttf',
    ),
    CaptionFontOption(
      id: 'lobster',
      displayName: 'Lobster',
      category: 'RETRO',
      previewSample: 'Retro Vibe',
      flutterFontFamily: 'CaptionLobster',
      assFontName: 'Lobster',
      assetPath: 'assets/fonts/Lobster-Regular.ttf',
    ),
    CaptionFontOption(
      id: 'cinzel',
      displayName: 'Cinzel',
      category: 'CINEMA',
      previewSample: 'CINEMATIC',
      flutterFontFamily: 'CaptionCinzel',
      assFontName: 'Cinzel',
      assetPath: 'assets/fonts/Cinzel-Bold.ttf',
    ),
    CaptionFontOption(
      id: 'orbitron',
      displayName: 'Orbitron',
      category: 'FUTURE',
      previewSample: 'CYBER AI',
      flutterFontFamily: 'CaptionOrbitron',
      assFontName: 'Orbitron',
      assetPath: 'assets/fonts/Orbitron-Bold.ttf',
    ),
  ];

  static CaptionFontOption byId(String? id) {
    if (id != null && id.isNotEmpty) {
      for (final font in catalog) {
        if (font.id == id) return font;
      }
    }
    return catalog.first;
  }
}
