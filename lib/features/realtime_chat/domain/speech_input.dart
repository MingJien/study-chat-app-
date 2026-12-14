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

/// Merges recognized [spokenWords] onto [baseDraft] at [insertStart]..[insertEnd]
/// (defaulting to the end of [baseDraft]) while preserving existing text and
/// enforcing [maxLength] without splitting surrogate pairs or Unicode combining
/// marks.
({String text, bool truncated, int cursorOffset}) mergeSpeechIntoDraft(
  String baseDraft,
  String spokenWords, {
  int maxLength = 500,
  int? insertStart,
  int? insertEnd,
}) {
  final baseClamped = _clampToMaxLength(baseDraft, maxLength);
  final spoken = spokenWords.trim();
  final rawStart = insertStart ?? baseDraft.length;
  final start = rawStart.clamp(0, baseDraft.length);
  final end = (insertEnd ?? start).clamp(start, baseDraft.length);

  if (spoken.isEmpty) {
    return (
      text: baseClamped.text,
      truncated: baseClamped.truncated,
      cursorOffset: end.clamp(0, baseClamped.text.length),
    );
  }
  if (baseClamped.text.length >= maxLength && start == end) {
    return (
      text: baseClamped.text,
      truncated: true,
      cursorOffset: start.clamp(0, baseClamped.text.length),
    );
  }

  final prefix = baseDraft.substring(0, start);
  final suffix = baseDraft.substring(end);
  final budget = maxLength - prefix.length - suffix.length;
  if (budget <= 0) {
    return (
      text: baseClamped.text,
      truncated: true,
      cursorOffset: start.clamp(0, baseClamped.text.length),
    );
  }

  final needsLeadingSpace =
      prefix.isNotEmpty && !RegExp(r'\s$').hasMatch(prefix);
  final needsTrailingSpace =
      suffix.isNotEmpty && !RegExp(r'^[\s.,!?:;)\]}]').hasMatch(suffix);
  final spokenClusters = _toClusters(spoken);
  final leadingSpace = needsLeadingSpace ? ' ' : '';
  if (leadingSpace.length + spokenClusters.first.length > budget) {
    return (
      text: baseClamped.text,
      truncated: true,
      cursorOffset: start.clamp(0, baseClamped.text.length),
    );
  }

  final inserted = StringBuffer(leadingSpace);
  var truncated = false;
  for (final cluster in spokenClusters) {
    if (inserted.length + cluster.length > budget) {
      truncated = true;
      break;
    }
    inserted.write(cluster);
  }

  final cursorOffset = prefix.length + inserted.length;
  final trailingSpace =
      !truncated && needsTrailingSpace && inserted.length + 1 <= budget
      ? ' '
      : '';

  return (
    text: '$prefix${inserted.toString()}$trailingSpace$suffix',
    truncated: truncated,
    cursorOffset: cursorOffset,
  );
}
