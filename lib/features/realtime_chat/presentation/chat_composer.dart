part of 'chat_screen.dart';

class _LocalChatDrafts {
  final preferences = SharedPreferencesAsync();
  final pending = <String, Future<void>>{};

  Future<String> read(String key) async {
    await pending[key];
    return await preferences.getString(key) ?? '';
  }

  Future<void> write(String key, String value, {String? matching}) {
    final previous = pending[key] ?? Future<void>.value();
    final next = previous.then((_) async {
      if (matching != null && await preferences.getString(key) != matching) {
        return;
      }
      if (value.trim().isEmpty) {
        await preferences.remove(key);
      } else {
        await preferences.setString(key, value);
      }
    });
    final tracked = next.then<void>((_) {}, onError: (Object _) {});
    pending[key] = tracked;
    unawaited(
      tracked.then((_) {
        if (identical(pending[key], tracked)) pending.remove(key);
      }),
    );
    return next;
  }
}

extension _ChatComposer on _ChatScreenState {
  Future<void> restoreDraft() async {
    try {
      final text = await _ChatScreenState.drafts.read(draftKey);
      if (!mounted || draftEdited || text.isEmpty) return;
      savedInput = text;
      input.value = TextEditingValue(
        text: text,
        selection: TextSelection.collapsed(offset: text.length),
      );
    } catch (_) {
      // Local storage can be unavailable in restricted browser sessions.
    }
  }

  void saveDraft() {
    final text = input.text;
    if (text == savedInput) return;
    savedInput = text;
    draftEdited = true;
    unawaited(
      _ChatScreenState.drafts.write(draftKey, text).catchError((Object _) {}),
    );
  }

  Widget composerField(bool mayType, bool maySend, bool cached) {
    final platform = Theme.of(context).platform;
    final desktop =
        platform == TargetPlatform.windows ||
        platform == TargetPlatform.macOS ||
        platform == TargetPlatform.linux;
    return Focus(
      canRequestFocus: false,
      onKeyEvent: (_, event) {
        if (!desktop ||
            !maySend ||
            event is! KeyDownEvent ||
            (event.logicalKey != LogicalKeyboardKey.enter &&
                event.logicalKey != LogicalKeyboardKey.numpadEnter) ||
            HardwareKeyboard.instance.isShiftPressed ||
            HardwareKeyboard.instance.isControlPressed ||
            HardwareKeyboard.instance.isAltPressed ||
            HardwareKeyboard.instance.isMetaPressed) {
          return KeyEventResult.ignored;
        }
        final composing = input.value.composing;
        if (composing.isValid && !composing.isCollapsed) {
          return KeyEventResult.ignored;
        }
        if (input.text.trim().isNotEmpty) unawaited(send());
        return KeyEventResult.handled;
      },
      child: TextField(
        controller: input,
        focusNode: inputFocus,
        readOnly: !mayType,
        minLines: 1,
        maxLines: 3,
        maxLength: 500,
        decoration: InputDecoration(
          labelText: cached ? 'Soạn nháp khi ngoại tuyến…' : 'Nhập tin nhắn…',
          counterText: '',
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 12,
          ),
        ),
      ),
    );
  }
}
