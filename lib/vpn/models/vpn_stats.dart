enum VpnConnectionStatus {
  disconnected,
  requestingPermission,
  connecting,
  connected,
  reconnecting,
  disconnecting,
  error,
}

class VpnStats {
  final int rxBytes;
  final int txBytes;
  final double downloadBytesPerSec;
  final double uploadBytesPerSec;
  final int? pingMs;
  final int latestHandshakeMs;
  final Duration connectedDuration;

  const VpnStats({
    this.rxBytes = 0,
    this.txBytes = 0,
    this.downloadBytesPerSec = 0,
    this.uploadBytesPerSec = 0,
    this.pingMs,
    this.latestHandshakeMs = 0,
    this.connectedDuration = Duration.zero,
  });

  int get totalBytes => rxBytes + txBytes;

  bool get isHandshakeVerified => latestHandshakeMs > 0;

  VpnStats copyWith({
    int? rxBytes,
    int? txBytes,
    double? downloadBytesPerSec,
    double? uploadBytesPerSec,
    int? pingMs,
    int? latestHandshakeMs,
    Duration? connectedDuration,
  }) {
    return VpnStats(
      rxBytes: rxBytes ?? this.rxBytes,
      txBytes: txBytes ?? this.txBytes,
      downloadBytesPerSec: downloadBytesPerSec ?? this.downloadBytesPerSec,
      uploadBytesPerSec: uploadBytesPerSec ?? this.uploadBytesPerSec,
      pingMs: pingMs ?? this.pingMs,
      latestHandshakeMs: latestHandshakeMs ?? this.latestHandshakeMs,
      connectedDuration: connectedDuration ?? this.connectedDuration,
    );
  }

  static String formatSpeed(double bytesPerSec) {
    if (bytesPerSec <= 0) return '0 KB/s';
    if (bytesPerSec < 1024) return '${bytesPerSec.toStringAsFixed(0)} B/s';
    final kb = bytesPerSec / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(1)} KB/s';
    final mb = kb / 1024;
    return '${mb.toStringAsFixed(2)} MB/s';
  }

  static String formatBytes(int bytes) {
    if (bytes <= 0) return '0 MB';
    if (bytes < 1024) return '$bytes B';
    final kb = bytes / 1024;
    if (kb < 1024) return '${kb.toStringAsFixed(1)} KB';
    final mb = kb / 1024;
    if (mb < 1024) return '${mb.toStringAsFixed(2)} MB';
    final gb = mb / 1024;
    return '${gb.toStringAsFixed(2)} GB';
  }

  static String formatDuration(Duration d) {
    final hours = d.inHours.toString().padLeft(2, '0');
    final mins = (d.inMinutes % 60).toString().padLeft(2, '0');
    final secs = (d.inSeconds % 60).toString().padLeft(2, '0');
    return '$hours:$mins:$secs';
  }
}
