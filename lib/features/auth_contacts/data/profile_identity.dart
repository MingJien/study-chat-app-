const _window = Duration(days: 30);
const _timestamp = {'.sv': 'timestamp'};

Map<String, Object?> profileIdentityUpdates(
  String uid,
  Map<Object?, Object?> previous,
  Map<Object?, Object?> proposed,
) {
  final oldId = previous['publicId'] as String?;
  final newId = proposed['publicId'] as String?;
  final changes = previous['identityChanges'];
  return {
    if (previous['displayName'] != null &&
        proposed['displayName'] != previous['displayName'])
      'profiles/$uid/identityChanges/name': _record(changes, 'name', 3),
    if (newId != null && newId != oldId) ...{
      'profiles/$uid/identityChanges/id': _record(changes, 'id', 2),
      'profileIds/$newId': uid,
      if (oldId != null) 'profileIds/$oldId': null,
    },
  };
}

Map<String, Object?> _record(Object? changes, String field, int limit) {
  final history = changes is Map ? changes[field] : null;
  return {
    'latest': _timestamp,
    'previous': history is Map ? history['latest'] ?? 0 : 0,
    if (limit == 3) 'oldest': history is Map ? history['previous'] ?? 0 : 0,
  };
}

String? profileChangeLimitMessage(
  Map<Object?, Object?> previous,
  String displayName,
  String? publicId,
) {
  final changes = previous['identityChanges'];
  if (changes is! Map) return null;
  final cutoff = DateTime.now().subtract(_window).millisecondsSinceEpoch;
  for (final (field, slot, changed, message) in [
    (
      'name',
      'oldest',
      previous['displayName'] != displayName,
      'Đã đổi tên hiển thị 3 lần trong 30 ngày gần nhất.',
    ),
    (
      'id',
      'previous',
      publicId != null && previous['publicId'] != publicId,
      'Đã đổi ID 2 lần trong 30 ngày gần nhất.',
    ),
  ]) {
    final history = changes[field];
    final timestamp = history is Map ? history[slot] : null;
    if (changed && timestamp is num && timestamp > cutoff) return message;
  }
  return null;
}
