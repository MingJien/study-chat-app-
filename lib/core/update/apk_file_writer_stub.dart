import 'dart:async';

Future<String> writeStreamToApkFile({
  required String directoryPath,
  required Stream<List<int>> byteStream,
  int? totalBytes,
  void Function(double? progress)? onProgress,
}) {
  throw UnsupportedError('APK download is only supported on Android');
}
