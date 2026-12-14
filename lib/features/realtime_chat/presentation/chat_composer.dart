part of 'chat_screen.dart';

class _LocalChatDrafts {
  SharedPreferencesAsync? _preferences;
  bool _unavailable = false;
  final pending = <String, Future<void>>{};

  SharedPreferencesAsync? get preferences {
    if (_unavailable) return null;
    final existing = _preferences;
    if (existing != null) return existing;
    try {
      return _preferences = SharedPreferencesAsync();
    } catch (_) {
      _unavailable = true;
      return null;
    }
  }

  Future<String> read(String key) async {
    final prefs = preferences;
    if (prefs == null) return '';
    await pending[key];
    return await prefs.getString(key) ?? '';
  }

  Future<void> write(String key, String value, {String? matching}) {
    final prefs = preferences;
    if (prefs == null) return Future<void>.value();
    final previous = pending[key] ?? Future<void>.value();
    final next = previous.then((_) async {
      if (matching != null && await prefs.getString(key) != matching) {
        return;
      }
      if (value.trim().isEmpty) {
        await prefs.remove(key);
      } else {
        await prefs.setString(key, value);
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
    final theme = Theme.of(context);
    final platform = theme.platform;
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final outline = OutlineInputBorder(
      borderRadius: BorderRadius.circular(22),
      borderSide: BorderSide(
        color: colors.outlineVariant.withValues(alpha: isDark ? 0.9 : 0.7),
      ),
    );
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
        maxLines: 4,
        maxLength: 500,
        style: theme.textTheme.bodyMedium?.copyWith(fontSize: 15),
        decoration: InputDecoration(
          hintText: cached ? 'Soạn nháp khi ngoại tuyến…' : 'Nhắn tin…',
          counterText: '',
          isDense: true,
          filled: true,
          fillColor: colors.surfaceContainer,
          border: outline,
          enabledBorder: outline,
          focusedBorder: outline.copyWith(
            borderSide: BorderSide(
              color: colors.primary.withValues(alpha: 0.7),
              width: 1.3,
            ),
          ),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 15,
            vertical: 10,
          ),
        ),
      ),
    );
  }

  String readableSpeechError(String code) {
    final normalized = code.toLowerCase();
    if (normalized.contains('permission')) {
      return 'Chưa cấp quyền micro để nhập bằng giọng nói.';
    }
    if (normalized.contains('no_match') ||
        normalized.contains('speech_timeout')) {
      return 'Chưa nghe rõ giọng nói. Hãy thử nói lại gần micro hơn.';
    }
    if (normalized.contains('network')) {
      return 'Không kết nối được dịch vụ nhận diện giọng nói.';
    }
    return 'Không thể nhận diện giọng nói lúc này. Hãy thử lại.';
  }

  /// A stopped microphone may still deliver its final transcript later.
  void finishSpeechSession({String? message, bool notify = true}) {
    speechSession++;
    speechFinalTimer?.cancel();
    speechFinalTimer = null;
    speechSelectionStart = null;
    speechSelectionEnd = null;
    final completion = speechSessionDone;
    speechSessionDone = null;
    if (mounted && notify) {
      refresh(() {
        speechListening = false;
        speechProcessing = false;
        speechInitializing = false;
        speechTruncated = false;
        if (message != null) error = message;
      });
    } else {
      speechListening = false;
      speechProcessing = false;
      speechInitializing = false;
      speechTruncated = false;
    }
    if (completion != null && !completion.isCompleted) completion.complete();
  }

  void waitForFinalSpeech(int session) {
    speechFinalTimer?.cancel();
    speechFinalTimer = Timer(const Duration(seconds: 3), () {
      if (!mounted || session != speechSession) return;
      finishSpeechSession(
        message: speechHadResult
            ? null
            : 'Chưa nhận được văn bản. Hãy thử nói lại gần micro hơn.',
      );
    });
  }

  void onSpeechStatus(int session, String status) {
    if (!mounted || session != speechSession) return;
    if (status == 'notListening' && !speechProcessing) {
      refresh(() {
        speechListening = false;
        speechProcessing = true;
      });
      waitForFinalSpeech(session);
    } else if (status == 'done') {
      finishSpeechSession(
        message: speechHadResult
            ? null
            : 'Chưa nhận được văn bản. Hãy thử nói lại gần micro hơn.',
      );
    }
  }

  void onSpeechError(int session, String code) {
    if (!mounted || session != speechSession) return;
    finishSpeechSession(message: readableSpeechError(code));
  }

  void onSpeechResult(int session, SpeechInputUpdate update) {
    if (!mounted ||
        session != speechSession ||
        (!speechListening && !speechProcessing)) {
      return;
    }
    if (update.recognizedWords.trim().isNotEmpty) speechHadResult = true;
    if (input.text != lastAppliedSpeechText) {
      speechUtteranceBase = input.text;
      final sel = input.selection;
      speechSelectionStart = sel.isValid ? sel.start : input.text.length;
      speechSelectionEnd = sel.isValid ? sel.end : input.text.length;
    }
    final merged = mergeSpeechIntoDraft(
      speechUtteranceBase,
      update.recognizedWords,
      insertStart: speechSelectionStart,
      insertEnd: speechSelectionEnd,
    );
    lastAppliedSpeechText = merged.text;
    input.value = TextEditingValue(
      text: merged.text,
      selection: TextSelection.collapsed(offset: merged.cursorOffset),
    );
    if (speechTruncated != merged.truncated) {
      refresh(() => speechTruncated = merged.truncated);
    }
    if (update.isFinal && speechProcessing) finishSpeechSession();
  }

  Future<void> toggleSpeechInput() async {
    if (speechInitializing ||
        speechProcessing ||
        speechStopping ||
        speechCanceling) {
      return;
    }
    if (speechListening) {
      await stopSpeechInput();
      return;
    }
    final initialSelection = input.selection;
    final session = ++speechSession;
    speechSessionDone = Completer<void>();
    speechHadResult = false;
    refresh(() {
      speechInitializing = true;
      error = null;
    });
    try {
      final ready = await speech.initialize(
        onStatus: (status) => onSpeechStatus(session, status),
        onError: (code) => onSpeechError(session, code),
      );
      if (!mounted || session != speechSession) return;
      if (!ready) {
        finishSpeechSession(
          message:
              'Thiết bị không hỗ trợ nhập giọng nói hoặc chưa cấp quyền micro.',
        );
        return;
      }
      if (!speechLocaleResolved) {
        final availableLocales = await speech.locales();
        if (!mounted || session != speechSession) return;
        final sysLocale = await speech.systemLocaleId();
        if (!mounted || session != speechSession) return;
        speechLocaleId = selectPreferredSpeechLocale(
          availableLocales,
          systemLocaleId: sysLocale,
        );
        speechLocaleResolved = true;
      }
      speechPreSessionDraft = input.text;
      speechUtteranceBase = input.text;
      lastAppliedSpeechText = input.text;
      speechSelectionStart = initialSelection.isValid
          ? initialSelection.start
          : input.text.length;
      speechSelectionEnd = initialSelection.isValid
          ? initialSelection.end
          : input.text.length;
      refresh(() {
        speechInitializing = false;
        speechListening = true;
        speechTruncated = false;
      });
      await speech.listen(
        localeId: speechLocaleId,
        onResult: (update) => onSpeechResult(session, update),
      );
    } catch (_) {
      if (!mounted || session != speechSession) return;
      finishSpeechSession(
        message: 'Không thể khởi động nhập giọng nói. Hãy thử lại.',
      );
    }
  }

  Future<void> stopSpeechInput() async {
    if (speechStopping || speechProcessing) {
      await speechSessionDone?.future;
      return;
    }
    if (!speechListening) return;
    final session = speechSession;
    final completion = speechSessionDone;
    speechStopping = true;
    refresh(() {
      speechListening = false;
      speechProcessing = true;
    });
    waitForFinalSpeech(session);
    try {
      await speech.stop();
      await completion?.future;
    } catch (_) {
      if (mounted && session == speechSession) {
        finishSpeechSession(
          message: 'Không thể kết thúc nhập giọng nói. Hãy thử lại.',
        );
      }
    } finally {
      if (mounted) {
        refresh(() => speechStopping = false);
      } else {
        speechStopping = false;
      }
    }
  }

  Future<void> cancelSpeechInput({bool restoreDraft = true}) async {
    if (speechCanceling) return;
    speechCanceling = true;
    speechCancelEpoch++;
    final restore = speechPreSessionDraft;
    finishSpeechSession();
    if (restoreDraft && mounted) {
      input.value = TextEditingValue(
        text: restore,
        selection: TextSelection.collapsed(offset: restore.length),
      );
    }
    try {
      await speech.cancel();
    } catch (_) {
      // Preserve draft even if platform cleanup fails.
    } finally {
      if (mounted) {
        refresh(() => speechCanceling = false);
      } else {
        speechCanceling = false;
      }
    }
  }

  Widget speechMicButton(bool canDictate, ColorScheme colors) => IconButton(
    key: const ValueKey('chat_composer_mic_button'),
    tooltip: speechListening ? 'Dừng nhập giọng nói' : 'Nhập bằng giọng nói',
    onPressed:
        canDictate &&
            !speechInitializing &&
            !speechProcessing &&
            !speechStopping &&
            !speechCanceling
        ? () => unawaited(toggleSpeechInput())
        : null,
    icon: speechInitializing
        ? const SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : Icon(
            speechListening
                ? PhosphorIconsFill.microphone
                : PhosphorIconsRegular.microphone,
            color: speechListening ? colors.error : null,
          ),
  );

  Widget speechStatusBar(ColorScheme colors) {
    final vietnamese = (speechLocaleId ?? '').toLowerCase().startsWith('vi');
    final label = speechProcessing
        ? 'Đang xử lý giọng nói…'
        : speechTruncated
        ? 'Đang nghe · Đã đạt giới hạn 500 ký tự'
        : vietnamese
        ? 'Đang nghe tiếng Việt…'
        : 'Đang nghe giọng nói…';
    return Material(
      key: const ValueKey('chat_speech_status_bar'),
      color: colors.primaryContainer,
      shape: Border(
        top: BorderSide(color: colors.primary.withValues(alpha: 0.2)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 6, 10, 6),
        child: Row(
          children: [
            Icon(
              PhosphorIconsRegular.waveform,
              size: 18,
              color: colors.primary,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelMedium?.copyWith(
                  color: colors.onPrimaryContainer,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            TextButton(
              key: const ValueKey('chat_speech_cancel_button'),
              style: TextButton.styleFrom(
                minimumSize: const Size(48, 36),
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
              onPressed: () => unawaited(cancelSpeechInput()),
              child: const Text('Hủy'),
            ),
            const SizedBox(width: 4),
            FilledButton.tonal(
              key: const ValueKey('chat_speech_stop_button'),
              style: FilledButton.styleFrom(
                minimumSize: const Size(52, 36),
                padding: const EdgeInsets.symmetric(horizontal: 12),
                backgroundColor: colors.primary,
                foregroundColor: colors.onPrimary,
              ),
              onPressed: speechProcessing
                  ? null
                  : () => unawaited(stopSpeechInput()),
              child: const Text('Dừng'),
            ),
          ],
        ),
      ),
    );
  }
}
