# TECHNICAL DECISIONS & ARCHITECTURAL BLUEPRINT

## 1. Clean Architecture & Engine Separation

The application enforces strict decoupling between the Presentation layer (Flutter widgets), Business Domain (GetX controllers & use cases), and Processing Engines.

```
lib/
├── core/
│   ├── constants/             # App themes, colors, typography, transition constants
│   ├── utils/                 # Time formatters, file helpers, math calculations
│   └── errors/                # Unified exception hierarchy
├── domain/
│   ├── models/                # Project, VideoClip, CaptionWord, CaptionSentence, Transition, AudioTrack
│   └── enums/                 # CaptionTemplate, TransitionType, ExportResolution, WatermarkMethod
├── data/
│   ├── repositories/          # ProjectRepository (local SQLite / JSON metadata)
│   └── services/              # DeviceCapabilityService (RAM, GPU, ABI detection)
├── engines/
│   ├── video/                 # VideoTimelineEngine (split, trim, multi-clip composition)
│   ├── audio/                 # AudioProcessingEngine (mixing, volume, fade, wav extraction)
│   ├── transcription/         # TranscriptionEngine (Whisper.cpp / Sherpa-ONNX FFI bindings)
│   ├── alignment/             # WordAlignmentEngine (token-level DTW timestamp alignment)
│   ├── transitions/           # TransitionEngine (FFmpeg xfade filtergraph generator)
│   ├── watermark/             # WatermarkEngine (crop, delogo, blur, cover & AI inpaint)
│   ├── enhancement/           # EnhancementEngine (Lanczos4, unsharp, denoise, AI super-res)
│   └── export/                # VideoExportEngine (FFmpeg hardware-accelerated rendering pipeline)
└── presentation/
    ├── controllers/           # GetX Controllers (HomeController, EditorController, CaptionController, ExportController)
    ├── screens/               # 15 distinct functional screens
    └── widgets/               # TimelineScrubber, CaptionOverlay, WordEditorDialog, RoiSelector
```

## 2. Key Technology Choices

### A. State Management: GetX (`get: ^4.7.2`)
- **Rationale**: Minimal boilerplate, reactive state updates (`Obx`), decoupled dependency injection (`Get.put` / `Get.find`), smooth routing without context.
- **Suitability**: Excellent performance during 60fps timeline scrubbing and live caption synchronization.

### B. Video Playback: `video_player` (`^2.14.1`)
- **Rationale**: Official Flutter package with native ExoPlayer on Android. Zero C++ build friction, low memory overhead.
- **Timeline Strategy**: Custom synchronizer controller that coordinates video playback position with timeline clip offsets and audio background tracks.

### C. Media & Video Processing: FFmpeg Kit (`ffmpeg_kit_flutter_new: ^4.6.8`)
- **Validation Finding**: The legacy `ffmpeg_kit_flutter_min_gpl: 6.0.3` was sunsetted by Arthenica and its Maven Central artifacts (`com.arthenica:ffmpeg-kit-min-gpl:6.0-2`) were archived, causing Gradle resolution failures.
- **Resolution**: Successfully upgraded to `ffmpeg_kit_flutter_new: ^4.6.8`, the actively maintained community continuation bundling modern precompiled native FFmpeg binaries supporting Android V2 embedding and NDK C++20.
- **Filtergraphs**: Delivers exhaustive support for `xfade`, `delogo`, `boxblur`, `scale`, `unsharp`, `amix`, `subtitles`, and `drawtext`.
- **Subtitles**: ASS/SSA subtitle script generator + libass burn-in during export guarantees pixel-perfect parity between Flutter live preview and rendered MP4.

### D. Offline Speech-To-Text (Whisper): Sherpa-ONNX / whisper.cpp
- **Evaluation**:
  - `whisper.cpp` via FFI (`whisper_flutter_new` / native JNI): Highly optimized for ARM NEON and Vulkan on Snapdragon 7 Gen 3. Whisper tiny/base int8 runs in near real-time (RTF ~0.2x).
  - Built-in token-level DTW timestamps enable true word-level precision without requiring external forced-alignment models.
  - Multilingual support: English, Hindi, and Indian English accents are natively handled by Whisper models (`tiny`, `base`, `small`).

### E. Watermark Removal Pipeline
1. **Crop**: Non-destructive ROI removal with aspect ratio preservation (`crop=w:h:x:y`).
2. **Blur**: High-speed localized `delogo` or `boxblur` applied strictly over the selected bounding box.
3. **Cover**: Localized patch cloning or solid background mask with corner radius and opacity.
4. **AI Inpainting**: Background reconstruction using lightweight ONNX neural inpainting (LaMa-cleaner / Fast-MRA) for static or low-motion watermarks.

### F. Video Quality Enhancement & 4K Export
- **Lanczos-3 Scaling**: High-quality polyphase sinc interpolation filter (`scale=w:h:flags=lanczos`).
- **Unsharp Masking**: Edge and texture enhancement (`unsharp=5:5:0.8:5:5:0.0`).
- **Hardware Acceleration**: Encoding with Android MediaCodec (`-c:v h264_mediacodec` / `hevc_mediacodec`) for rapid 1080p, 2K, and 4K MP4 exports.
