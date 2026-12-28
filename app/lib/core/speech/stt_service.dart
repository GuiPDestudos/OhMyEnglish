import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:speech_to_text/speech_to_text.dart';

abstract interface class SttService {
  /// `true` se há reconhecimento de voz e o usuário deu permissão.
  Future<bool> available();

  /// Escuta uma frase e devolve o texto final, ou `null` se não ouviu nada.
  Future<String?> listenOnce({Duration timeout});

  /// Desiste da escuta em andamento: [listenOnce] devolve `null`.
  Future<void> cancel();
}

class SpeechToTextService implements SttService {
  SpeechToTextService([SpeechToText? stt]) : _stt = stt ?? SpeechToText();

  final SpeechToText _stt;
  Future<bool>? _init;
  Completer<String?>? _pending;

  Future<bool> _ensureInit() => _init ??= () async {
        try {
          return await _stt.initialize(debugLogging: false);
        } catch (e) {
          debugPrint('STT indisponível: $e');
          return false;
        }
      }();

  @override
  Future<bool> available() => _ensureInit();

  @override
  Future<String?> listenOnce({
    Duration timeout = const Duration(seconds: 8),
  }) async {
    if (!await _ensureInit()) return null;
    final done = _pending = Completer<String?>();
    var last = '';
    try {
      await _stt.listen(
        onResult: (r) {
          last = r.recognizedWords;
          if (r.finalResult && !done.isCompleted) done.complete(last);
        },
        listenOptions: SpeechListenOptions(
          listenFor: timeout,
          pauseFor: const Duration(seconds: 3),
          localeId: 'en_US',
          partialResults: true,
        ),
      );
      return await done.future.timeout(
        timeout + const Duration(seconds: 2),
        onTimeout: () => last.isEmpty ? null : last,
      );
    } catch (e) {
      debugPrint('Falha ao ouvir: $e');
      return last.isEmpty ? null : last;
    } finally {
      if (identical(_pending, done)) _pending = null;
      try {
        await _stt.stop();
      } catch (_) {}
    }
  }

  @override
  Future<void> cancel() async {
    final pending = _pending;
    if (pending == null) return;
    if (!pending.isCompleted) pending.complete(null);
    try {
      await _stt.cancel();
    } catch (e) {
      debugPrint('Falha ao cancelar a escuta: $e');
    }
  }
}

final sttProvider = Provider<SttService>((ref) => SpeechToTextService());
