/// Locale metadata supported by on-device speech recognition.
class SpeechLocaleInfo {
  const SpeechLocaleInfo({required this.localeId, required this.name});

  final String localeId;
  final String name;
}

/// Incremental speech-to-text recognition update.
class SpeechInputUpdate {
  const SpeechInputUpdate({
    required this.recognizedWords,
    required this.isFinal,
  });

  final String recognizedWords;
  final bool isFinal;
}

/// Abstraction over platform speech-to-text services for testability.
abstract interface class SpeechInputGateway {
  Future<bool> initialize({
    required void Function(String status) onStatus,
    required void Function(String errorCode) onError,
  });

  Future<List<SpeechLocaleInfo>> locales();

  Future<String?> systemLocaleId();

  Future<void> listen({
    required void Function(SpeechInputUpdate update) onResult,
    String? localeId,
  });

  Future<void> stop();

  Future<void> cancel();

  Future<void> dispose();
}

/// Selects the preferred recognition locale, prioritizing `vi_VN`, then any
/// Vietnamese locale (`vi*`), then [systemLocaleId], and finally `null`.
String? selectPreferredSpeechLocale(
  Iterable<SpeechLocaleInfo> locales, {
  String? systemLocaleId,
}) {
  String? firstVietnamese;
  for (final locale in locales) {
    final normalized = locale.localeId
        .trim()
        .replaceAll('-', '_')
        .toLowerCase();
    if (normalized.isEmpty) continue;
    if (normalized == 'vi_vn') {
      return locale.localeId;
    }
    if (firstVietnamese == null &&
        (normalized == 'vi' || normalized.startsWith('vi_'))) {
      firstVietnamese = locale.localeId;
    }
  }
  if (firstVietnamese != null) return firstVietnamese;
  final fallback = systemLocaleId?.trim();
  return fallback == null || fallback.isEmpty ? null : fallback;
}

bool _isCombiningMark(int rune) =>
    (rune >= 0x0300 && rune <= 0x036F) ||
    (rune >= 0x1AB0 && rune <= 0x1AFF) ||
    (rune >= 0x1DC0 && rune <= 0x1DFF) ||
    (rune >= 0xFE20 && rune <= 0xFE2F);

List<String> _toClusters(String value) {
  final clusters = <String>[];
  var current = <int>[];
  for (final rune in value.runes) {
    if (_isCombiningMark(rune) && current.isNotEmpty) {
      current.add(rune);
    } else {
      if (current.isNotEmpty) {
        clusters.add(String.fromCharCodes(current));
      }
      current = [rune];
    }
  }
  if (current.isNotEmpty) {
    clusters.add(String.fromCharCodes(current));
  }
  return clusters;
}

({String text, bool truncated}) _clampToMaxLength(String value, int maxLength) {
  if (maxLength <= 0) {
    return (text: '', truncated: value.isNotEmpty);
  }
  if (value.length <= maxLength) {
    return (text: value, truncated: false);
  }

  final buffer = StringBuffer();
  var truncated = false;
  for (final cluster in _toClusters(value)) {
    if (buffer.length + cluster.length > maxLength) {
      truncated = true;
      break;
    }
    buffer.write(cluster);
  }
  return (text: buffer.toString(), truncated: truncated);
}

/// Merges recognized [spokenWords] onto [baseDraft] while preserving existing
/// text and enforcing [maxLength] without splitting surrogate pairs or
/// Unicode combining marks.
({String text, bool truncated}) mergeSpeechIntoDraft(
  String baseDraft,
  String spokenWords, {
  int maxLength = 500,
}) {
  final baseClamped = _clampToMaxLength(baseDraft, maxLength);
  final spoken = spokenWords.trim();
  if (spoken.isEmpty) {
    return baseClamped;
  }
  if (baseClamped.text.length >= maxLength) {
    return (text: baseClamped.text, truncated: true);
  }
  final needsSpace =
      baseClamped.text.isNotEmpty && !RegExp(r'\s$').hasMatch(baseClamped.text);
  final spokenClusters = _toClusters(spoken);
  final separatorLength = needsSpace ? 1 : 0;
  if (baseClamped.text.length + separatorLength + spokenClusters.first.length >
      maxLength) {
    return (text: baseClamped.text, truncated: true);
  }

  final buffer = StringBuffer(baseClamped.text);
  if (needsSpace) {
    buffer.write(' ');
  }
  var truncated = baseClamped.truncated;
  for (final cluster in spokenClusters) {
    if (buffer.length + cluster.length > maxLength) {
      truncated = true;
      break;
    }
    buffer.write(cluster);
  }
  return (text: buffer.toString(), truncated: truncated);
}
