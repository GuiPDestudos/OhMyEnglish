import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_tts/flutter_tts.dart';

abstract interface class TtsService {
  /// Fala [text] e completa quando a fala termina.
  Future<void> speak(String text);
  Future<void> stop();
}

class FlutterTtsService implements TtsService {
  FlutterTtsService([FlutterTts? tts]) : _tts = tts ?? FlutterTts();

  final FlutterTts _tts;
  Future<void>? _ready;

  Future<void> _init() => _ready ??= () async {
        await _tts.setLanguage('en-US');
        await _tts.setSpeechRate(0.45);
        await _tts.awaitSpeakCompletion(true);
      }();

  @override
  Future<void> speak(String text) async {
    await _init();
    await _tts.stop();
    await _tts.speak(text);
  }

  @override
  Future<void> stop() => _tts.stop();
}

/// Fala sem nunca derrubar a tela: aparelho sem TTS só fica mudo.
Future<void> speakSafely(TtsService tts, String text) async {
  try {
    await tts.speak(text);
  } catch (e) {
    debugPrint('TTS indisponível: $e');
  }
}

final ttsProvider = Provider<TtsService>((ref) {
  final service = FlutterTtsService();
  ref.onDispose(() => service.stop().catchError((_) {}));
  return service;
});
