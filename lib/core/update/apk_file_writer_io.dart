import 'dart:async';
import 'dart:io';

Future<String> writeStreamToApkFile({
  required String directoryPath,
  required Stream<List<int>> byteStream,
  int? totalBytes,
  void Function(double? progress)? onProgress,
}) async {
  final dir = Directory(directoryPath);
  if (!await dir.exists()) {
    await dir.create(recursive: true);
  }

  final sep = Platform.pathSeparator;
  final finalPath =
      '$directoryPath${directoryPath.endsWith(sep) ? '' : sep}update.apk';
  final partFile = File('$finalPath.part');
  final finalFile = File(finalPath);

  if (await partFile.exists()) {
    await partFile.delete();
  }

  final sink = partFile.openWrite();
  var received = 0;
  try {
    await for (final chunk in byteStream) {
      sink.add(chunk);
      received += chunk.length;
      if (onProgress != null) {
        onProgress(
          totalBytes != null && totalBytes > 0 ? received / totalBytes : null,
        );
      }
    }
    await sink.flush();
    await sink.close();
  } catch (e) {
    await sink.close();
    if (await partFile.exists()) {
      await partFile.delete();
    }
    rethrow;
  }

  if (await finalFile.exists()) {
    await finalFile.delete();
  }
  await partFile.rename(finalPath);
  return finalPath;
}
