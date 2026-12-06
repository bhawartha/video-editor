import 'package:flutter/material.dart';
import 'caption_font.dart';

enum CaptionPreset {
  hormozi,
  editorialSerif,
  tiktokBold,
  minimalWhite,
  karaokeYellow,
  cyberNeon,
  boxedDark,
}

class CaptionStyle {
  // Typography
  String fontFamily;
  double fontSize;
  bool isBold;
  bool isUppercase;
  Color textColor;

  // Highlighted word styling (Karaoke)
  Color highlightTextColor;
  Color highlightBoxColor;
  bool hasHighlightBox;
  Color highlightOutlineColor;
  double highlightOutlineWidth;

  // Subtitle background box
  Color boxBackgroundColor;
  double boxBackgroundOpacity; // 0.0 (transparent) to 1.0 (solid)
  double boxBorderRadius;
  double boxPaddingH;
  double boxPaddingV;
  double boxMaxWidthPercent;

  // Outline and Shadow
  bool hasShadow;
  bool hasOutline;
  Color outlineColor;
  double outlineWidth;

  // Position on screen (normalized 0.0 to 1.0)
  double positionX; // 0.5 = center
  double positionY; // 0.8 = lower-third default

  // Display density / lines configuration (1 = 1-line punchy, 2 = 2-line standard, 3 = 3-line narrative)
  int linesMode;

  CaptionStyle({
    this.fontFamily = CaptionFonts.defaultId,
    this.fontSize = 17.0,
    this.isBold = true,
    this.isUppercase = false,
    this.textColor = Colors.white,
    this.highlightTextColor = const Color(
      0xFF00E676,
    ), // Vibrant Neon Mint Green
    this.highlightBoxColor = Colors.transparent,
    this.hasHighlightBox =
        false, // Removed highlighted word background box per user request
    this.highlightOutlineColor = Colors.black,
    this.highlightOutlineWidth = 2.5,
    this.boxBackgroundColor = Colors.black,
    this.boxBackgroundOpacity = 0.50, // Subtle translucent box by default
    this.boxBorderRadius = 10.0,
    this.boxPaddingH = 12.0,
    this.boxPaddingV = 6.0,
    this.boxMaxWidthPercent = 0.85,
    this.hasShadow = true,
    this.hasOutline = true,
    this.outlineColor = Colors.black,
    this.outlineWidth = 2.0,
    this.positionX = 0.5,
    this.positionY = 0.80,
    this.linesMode = 2,
  });

  CaptionFontOption get resolvedFont => CaptionFonts.byId(fontFamily);

  CaptionStyle copyWith({
    String? fontFamily,
    double? fontSize,
    bool? isBold,
    bool? isUppercase,
    Color? textColor,
    Color? highlightTextColor,
    Color? highlightBoxColor,
    bool? hasHighlightBox,
    Color? highlightOutlineColor,
    double? highlightOutlineWidth,
    Color? boxBackgroundColor,
    double? boxBackgroundOpacity,
    double? boxBorderRadius,
    double? boxPaddingH,
    double? boxPaddingV,
    double? boxMaxWidthPercent,
    bool? hasShadow,
    bool? hasOutline,
    Color? outlineColor,
    double? outlineWidth,
    double? positionX,
    double? positionY,
    int? linesMode,
  }) {
    return CaptionStyle(
      fontFamily: fontFamily ?? this.fontFamily,
      fontSize: fontSize ?? this.fontSize,
      isBold: isBold ?? this.isBold,
      isUppercase: isUppercase ?? this.isUppercase,
      textColor: textColor ?? this.textColor,
      highlightTextColor: highlightTextColor ?? this.highlightTextColor,
      highlightBoxColor: highlightBoxColor ?? this.highlightBoxColor,
      hasHighlightBox: hasHighlightBox ?? this.hasHighlightBox,
      highlightOutlineColor:
          highlightOutlineColor ?? this.highlightOutlineColor,
      highlightOutlineWidth:
          highlightOutlineWidth ?? this.highlightOutlineWidth,
      boxBackgroundColor: boxBackgroundColor ?? this.boxBackgroundColor,
      boxBackgroundOpacity: boxBackgroundOpacity ?? this.boxBackgroundOpacity,
      boxBorderRadius: boxBorderRadius ?? this.boxBorderRadius,
      boxPaddingH: boxPaddingH ?? this.boxPaddingH,
      boxPaddingV: boxPaddingV ?? this.boxPaddingV,
      boxMaxWidthPercent: boxMaxWidthPercent ?? this.boxMaxWidthPercent,
      hasShadow: hasShadow ?? this.hasShadow,
      hasOutline: hasOutline ?? this.hasOutline,
      outlineColor: outlineColor ?? this.outlineColor,
      outlineWidth: outlineWidth ?? this.outlineWidth,
      positionX: positionX ?? this.positionX,
      positionY: positionY ?? this.positionY,
      linesMode: linesMode ?? this.linesMode,
    );
  }

  /// Preset 1: Iconic Alex Hormozi (Bold uppercase, electric gold highlight, heavy text outline, no background box)
  factory CaptionStyle.hormozi() => CaptionStyle(
    fontFamily: 'montserrat',
    fontSize: 20.0,
    isBold: true,
    isUppercase: true,
    textColor: Colors.white,
    highlightTextColor: const Color(0xFFFFD700),
    highlightBoxColor: Colors.transparent,
    hasHighlightBox: false,
    boxBackgroundOpacity: 0.0, // Floating text without bulky box
    boxBorderRadius: 8.0,
    boxPaddingH: 10.0,
    boxPaddingV: 6.0,
    hasShadow: true,
    hasOutline: true,
    outlineColor: Colors.black,
    outlineWidth: 2.5,
    positionX: 0.5,
    positionY: 0.78,
    linesMode: 1, // 1-line punchy Hormozi
  );

  /// Preset 2: TikTok Bold (Vibrant pink highlight, subtle black card)
  factory CaptionStyle.tiktokBold() => CaptionStyle(
    fontFamily: 'poppins',
    fontSize: 18.0,
    isBold: true,
    isUppercase: false,
    textColor: Colors.white,
    highlightTextColor: const Color(0xFFFE2C55), // TikTok red/pink
    highlightBoxColor: Colors.transparent,
    hasHighlightBox: false,
    boxBackgroundColor: Colors.black,
    boxBackgroundOpacity: 0.65,
    boxBorderRadius: 12.0,
    boxPaddingH: 14.0,
    boxPaddingV: 8.0,
    hasShadow: true,
    hasOutline: true,
    outlineColor: Colors.black,
    outlineWidth: 2.0,
    positionX: 0.5,
    positionY: 0.80,
    linesMode: 2,
  );

  /// Preset 3: Minimal White (Floating clean text, soft shadow, zero bulk)
  factory CaptionStyle.minimalWhite() => CaptionStyle(
    fontFamily: 'roboto',
    fontSize: 16.0,
    isBold: true,
    isUppercase: false,
    textColor: Colors.white,
    highlightTextColor: const Color(0xFF00E676),
    highlightBoxColor: Colors.transparent,
    hasHighlightBox: false,
    boxBackgroundOpacity: 0.25,
    boxBorderRadius: 6.0,
    boxPaddingH: 10.0,
    boxPaddingV: 4.0,
    hasShadow: true,
    hasOutline: false,
    positionX: 0.5,
    positionY: 0.82,
    linesMode: 1,
  );

  /// Preset 4: Karaoke Yellow (Classic bright yellow karaoke text)
  factory CaptionStyle.karaokeYellow() => CaptionStyle(
    fontFamily: 'bebas_neue',
    fontSize: 18.0,
    isBold: true,
    isUppercase: false,
    textColor: Colors.white,
    highlightTextColor: const Color(0xFFFFEB3B),
    highlightBoxColor: Colors.transparent,
    hasHighlightBox: false,
    boxBackgroundColor: Colors.black,
    boxBackgroundOpacity: 0.55,
    boxBorderRadius: 10.0,
    boxPaddingH: 12.0,
    boxPaddingV: 6.0,
    hasShadow: true,
    hasOutline: true,
    outlineColor: Colors.black,
    outlineWidth: 2.0,
    positionX: 0.5,
    positionY: 0.80,
    linesMode: 2,
  );

  /// Preset 5: Cyber Neon (Cyan highlight on dark navy card)
  factory CaptionStyle.cyberNeon() => CaptionStyle(
    fontFamily: 'orbitron',
    fontSize: 18.0,
    isBold: true,
    isUppercase: true,
    textColor: const Color(0xFFE0E0E0),
    highlightTextColor: const Color(0xFF00E5FF), // Electric cyan
    highlightBoxColor: Colors.transparent,
    hasHighlightBox: false,
    boxBackgroundColor: const Color(0xFF101426),
    boxBackgroundOpacity: 0.85,
    boxBorderRadius: 14.0,
    boxPaddingH: 14.0,
    boxPaddingV: 8.0,
    hasShadow: true,
    hasOutline: true,
    outlineColor: Colors.black,
    outlineWidth: 2.0,
    positionX: 0.5,
    positionY: 0.78,
    linesMode: 2,
  );

  /// Preset 6: Boxed Dark (Sleek dark card with amber accent)
  factory CaptionStyle.boxedDark() => CaptionStyle(
    fontFamily: 'oswald',
    fontSize: 16.0,
    isBold: true,
    isUppercase: false,
    textColor: Colors.white,
    highlightTextColor: const Color(0xFFFFB300),
    highlightBoxColor: Colors.transparent,
    hasHighlightBox: false,
    boxBackgroundColor: Colors.black,
    boxBackgroundOpacity: 0.75,
    boxBorderRadius: 10.0,
    boxPaddingH: 12.0,
    boxPaddingV: 6.0,
    hasShadow: true,
    hasOutline: true,
    outlineColor: Colors.black,
    outlineWidth: 2.0,
    positionX: 0.5,
    positionY: 0.80,
    linesMode: 2,
  );

  /// Preset 7: Editorial Serif (Viral Reels cream/white italic serif, shadow only)
  factory CaptionStyle.editorialSerif() => CaptionStyle(
    fontFamily: 'editorial_italic',
    fontSize: 22.0,
    isBold: false,
    isUppercase: false,
    textColor: const Color(0xFFF5F3EC),
    highlightTextColor: Colors.white,
    highlightBoxColor: Colors.transparent,
    hasHighlightBox: false,
    highlightOutlineWidth: 0.0,
    boxBackgroundColor: Colors.black,
    boxBackgroundOpacity: 0.0,
    boxBorderRadius: 8.0,
    boxPaddingH: 10.0,
    boxPaddingV: 6.0,
    hasShadow: true,
    hasOutline: false,
    outlineWidth: 0.0,
    positionX: 0.5,
    positionY: 0.78,
    linesMode: 1,
  );

  Map<String, dynamic> toJson() => {
    'fontFamily': fontFamily,
    'fontSize': fontSize,
    'isBold': isBold,
    'isUppercase': isUppercase,
    'textColor': textColor.toARGB32(),
    'highlightTextColor': highlightTextColor.toARGB32(),
    'highlightBoxColor': highlightBoxColor.toARGB32(),
    'hasHighlightBox': hasHighlightBox,
    'highlightOutlineColor': highlightOutlineColor.toARGB32(),
    'highlightOutlineWidth': highlightOutlineWidth,
    'boxBackgroundColor': boxBackgroundColor.toARGB32(),
    'boxBackgroundOpacity': boxBackgroundOpacity,
    'boxBorderRadius': boxBorderRadius,
    'boxPaddingH': boxPaddingH,
    'boxPaddingV': boxPaddingV,
    'boxMaxWidthPercent': boxMaxWidthPercent,
    'hasShadow': hasShadow,
    'hasOutline': hasOutline,
    'outlineColor': outlineColor.toARGB32(),
    'outlineWidth': outlineWidth,
    'positionX': positionX,
    'positionY': positionY,
    'linesMode': linesMode,
  };

  factory CaptionStyle.fromJson(Map<String, dynamic> json) => CaptionStyle(
    fontFamily: CaptionFonts.byId(json['fontFamily'] as String?).id,
    fontSize: (json['fontSize'] as num?)?.toDouble() ?? 17.0,
    isBold: json['isBold'] as bool? ?? true,
    isUppercase: json['isUppercase'] as bool? ?? false,
    textColor: Color(json['textColor'] as int? ?? 0xFFFFFFFF),
    highlightTextColor: Color(json['highlightTextColor'] as int? ?? 0xFF111111),
    highlightBoxColor: Color(json['highlightBoxColor'] as int? ?? 0xFFFFD700),
    hasHighlightBox: json['hasHighlightBox'] as bool? ?? true,
    highlightOutlineColor: Color(
      json['highlightOutlineColor'] as int? ?? 0xFF000000,
    ),
    highlightOutlineWidth:
        (json['highlightOutlineWidth'] as num?)?.toDouble() ?? 2.5,
    boxBackgroundColor: Color(json['boxBackgroundColor'] as int? ?? 0xFF000000),
    boxBackgroundOpacity:
        (json['boxBackgroundOpacity'] as num?)?.toDouble() ?? 0.50,
    boxBorderRadius: (json['boxBorderRadius'] as num?)?.toDouble() ?? 10.0,
    boxPaddingH: (json['boxPaddingH'] as num?)?.toDouble() ?? 12.0,
    boxPaddingV: (json['boxPaddingV'] as num?)?.toDouble() ?? 6.0,
    boxMaxWidthPercent:
        (json['boxMaxWidthPercent'] as num?)?.toDouble() ?? 0.85,
    hasShadow: json['hasShadow'] as bool? ?? true,
    hasOutline: json['hasOutline'] as bool? ?? false,
    outlineColor: Color(json['outlineColor'] as int? ?? 0xFF000000),
    outlineWidth: (json['outlineWidth'] as num?)?.toDouble() ?? 2.0,
    positionX: (json['positionX'] as num?)?.toDouble() ?? 0.5,
    positionY: (json['positionY'] as num?)?.toDouble() ?? 0.80,
    linesMode: json['linesMode'] as int? ?? 2,
  );
}
