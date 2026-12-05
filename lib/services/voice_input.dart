import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';

/// Speech-to-text for the chat composer.
///
/// Kept behind an interface so the chat screen can be tested without a
/// microphone, and so a different engine can be swapped in later.
abstract class VoiceInput {
  /// Asks for microphone permission and prepares the recogniser.
  /// Returns false when speech recognition is not available on this device
  /// or the user refused the permission.
  Future<bool> initialize();

  /// Starts listening. [onWords] receives the full transcript so far each
  /// time it changes. [onDone] fires once when listening ends for any
  /// reason (silence, [stop], or an error).
  Future<void> start({
    required void Function(String words) onWords,
    required void Function() onDone,
  });

  Future<void> stop();
}

/// [VoiceInput] backed by the platform recogniser through `speech_to_text`
/// (Android SpeechRecognizer, iOS SFSpeechRecognizer, browser Web Speech).
class SpeechToTextVoiceInput implements VoiceInput {
  SpeechToTextVoiceInput({SpeechToText? speech})
      : _speech = speech ?? SpeechToText();

  final SpeechToText _speech;
  bool _initialized = false;
  void Function()? _onDone;

  @override
  Future<bool> initialize() async {
    if (_initialized) {
      return _speech.isAvailable;
    }
    try {
      _initialized = await _speech.initialize(
        onStatus: _handleStatus,
        onError: _handleError,
      );
    } catch (_) {
      _initialized = false;
    }
    return _initialized;
  }

  @override
  Future<void> start({
    required void Function(String words) onWords,
    required void Function() onDone,
  }) async {
    _onDone = onDone;
    await _speech.listen(
      onResult: (SpeechRecognitionResult result) =>
          onWords(result.recognizedWords),
      listenOptions: SpeechListenOptions(
        partialResults: true,
        cancelOnError: true,
        listenMode: ListenMode.dictation,
        pauseFor: const Duration(seconds: 3),
        listenFor: const Duration(seconds: 60),
      ),
    );
  }

  @override
  Future<void> stop() => _speech.stop();

  void _handleStatus(String status) {
    if (status == SpeechToText.doneStatus ||
        status == SpeechToText.notListeningStatus) {
      _finish();
    }
  }

  void _handleError(SpeechRecognitionError error) => _finish();

  void _finish() {
    final done = _onDone;
    _onDone = null;
    done?.call();
  }
}
