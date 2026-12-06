class TimeUtils {
  /// Format milliseconds into MM:SS
  static String formatShortDuration(int milliseconds) {
    final totalSeconds = (milliseconds / 1000).floor();
    final minutes = (totalSeconds / 60).floor();
    final seconds = totalSeconds % 60;
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}';
  }

  /// Format milliseconds into MM:SS.mmm
  static String formatPreciseTimecode(int milliseconds) {
    final totalSeconds = (milliseconds / 1000).floor();
    final minutes = (totalSeconds / 60).floor();
    final seconds = totalSeconds % 60;
    final millis = milliseconds % 1000;
    return '${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}.${millis.toString().padLeft(3, '0')}';
  }

  /// Format milliseconds into ASS subtitle timestamp: H:MM:SS.cs (centiseconds)
  static String toAssTimestamp(int milliseconds) {
    final hours = (milliseconds / 3600000).floor();
    final minutes = ((milliseconds % 3600000) / 60000).floor();
    final seconds = ((milliseconds % 60000) / 1000).floor();
    final centiseconds = ((milliseconds % 1000) / 10).floor();

    return '$hours:${minutes.toString().padLeft(2, '0')}:${seconds.toString().padLeft(2, '0')}.${centiseconds.toString().padLeft(2, '0')}';
  }
}
