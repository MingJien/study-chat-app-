import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart' as stt;

import '../domain/speech_input.dart';

/// Platform adapter backed by `speech_to_text`.
///
/// `SpeechToText()` is a singleton whose `initialize(onStatus:, onError:)`
/// binds listeners once; forwarding through static active-owner slots ensures
/// new [ChatScreen] instances always receive callbacks on revisit.
class DeviceSpeechInput implements SpeechInputGateway {
  DeviceSpeechInput([stt.SpeechToText? speech])
    : _speech = speech ?? stt.SpeechToText();

  final stt.SpeechToText _speech;
  bool _disposed = false;

  static Object? _activeOwner;
  static void Function(String status)? _activeStatus;
  static void Function(String errorCode)? _activeError;

  @override
  Future<bool> initialize({
    required void Function(String status) onStatus,
    required void Function(String errorCode) onError,
  }) async {
    _activeOwner = this;
    _activeStatus = onStatus;
    _activeError = onError;
    final available = await _speech.initialize(
      onStatus: (status) => _activeStatus?.call(status),
      onError: (SpeechRecognitionError error) =>
          _activeError?.call(error.errorMsg),
    );
    if (!_disposed && identical(_activeOwner, this)) {
      _activeStatus = onStatus;
      _activeError = onError;
    }
    return available;
  }

  @override
  Future<List<SpeechLocaleInfo>> locales() async {
    final items = await _speech.locales();
    return [
      for (final locale in items)
        SpeechLocaleInfo(localeId: locale.localeId, name: locale.name),
    ];
  }

  @override
  Future<String?> systemLocaleId() async {
    final locale = await _speech.systemLocale();
    return locale?.localeId;
  }

  @override
  Future<void> listen({
    required void Function(SpeechInputUpdate update) onResult,
    String? localeId,
  }) async {
    await _speech.listen(
      onResult: (SpeechRecognitionResult result) {
        onResult(
          SpeechInputUpdate(
            recognizedWords: result.recognizedWords,
            isFinal: result.finalResult,
          ),
        );
      },
      listenOptions: stt.SpeechListenOptions(
        localeId: localeId,
        listenFor: const Duration(seconds: 60),
        pauseFor: const Duration(seconds: 4),
        listenMode: stt.ListenMode.dictation,
        partialResults: true,
        cancelOnError: false,
        onDevice: false,
      ),
    );
  }

  @override
  Future<void> stop() => _speech.stop();

  @override
  Future<void> cancel() => _speech.cancel();

  @override
  Future<void> dispose() async {
    _disposed = true;
    if (identical(_activeOwner, this)) {
      _activeOwner = null;
      _activeStatus = null;
      _activeError = null;
      try {
        await _speech.cancel();
      } catch (_) {
        // Ignore platform cleanup errors during widget disposal.
      }
    }
  }
}
