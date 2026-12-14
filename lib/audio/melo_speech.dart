import 'dart:async';
import 'dart:io';
import 'dart:isolate';

import 'package:path_provider/path_provider.dart';
import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

import 'melo_model.dart';
import 'speech_model_spec.dart';
import 'speech_preferences.dart';
import 'zipvoice_reference.dart';
import 'reading_player.dart';
import 'file_audio_transport.dart';
import 'system_file_speech.dart';

/// Native inference stays on a long-lived isolate, never on the UI thread.
class MeloSpeech
    implements
        SpeechEngine,
        SpeechResources,
        NextSpeech,
        AheadSpeech,
        SpeechTiming {
  final String modelId;
  int _speaker = 0, _speakerCount = 1;
  MeloSpeech({this.modelId = 'melo'}) {
    SpeechModelSpec.forId(modelId);
    if (modelId == 'kokoro') _speaker = 3;
  }
  final FileAudioTransport _transport = FileAudioTransport();
  final Map<int, Completer<String>> _pending = {};
  final Map<String, Future<String>> _cache = {};
  ReceivePort? _receive;
  Isolate? _isolate;
  SendPort? _worker;
  Directory? _temporary;
  Future<void>? _preparing;
  void Function(int, int)? _progress;
  String? _next;
  List<String> _ahead = [];
  @override
  void ahead(List<String> texts) => _ahead = texts;
  int _sequence = 0, _generation = 0;
  bool _closed = false;

  @override
  Future<void> prepare() => _preparing ??= _prepare();
  Future<void> _prepare() async {
    await MeloModel.instance.load();
    if (!MeloModel.instance.isInstalled(modelId)) {
      throw StateError('请先在设置中下载所选离线语音');
    }
    if (_closed) throw StateError('语音已关闭');
    _temporary = await (await getTemporaryDirectory()).createTemp(
      'melo-audio-',
    );
    final ready = Completer<void>();
    _receive = ReceivePort();
    _receive!.listen((dynamic message) {
      if (message is SendPort) {
        _worker = message;
        ready.complete();
      } else if (message is List && message[0] == -2) {
        _speakerCount = message[1] as int;
        if (modelId == 'kokoro') {
          _speaker = _speakerCount == 103
              ? 3
              : (_speakerCount == 53 || _speakerCount == 54)
              ? 45
              : 0;
        }
        if (_speaker >= _speakerCount) _speaker = 0;
      } else if (message is List && message[0] == -1) {
        if (!ready.isCompleted) ready.completeError(StateError(message[2]));
      } else if (message is List) {
        final pending = _pending.remove(message[0]);
        if (message[1] == true) {
          pending?.complete(message[2] as String);
        } else {
          pending?.completeError(StateError(message[2]));
        }
      }
    });
    _isolate = await Isolate.spawn(meloWorker, [
      _receive!.sendPort,
      await MeloModel.instance.pathFor(modelId),
      null,
      modelId,
    ]);
    await ready.future.timeout(const Duration(seconds: 90));
    if (_closed) throw StateError('语音已关闭');
    await _transport.prepare();
  }

  @override
  bool get hasMediaClock => true;
  @override
  void playbackProgress(void Function(Duration, Duration) callback) =>
      _transport.progress = callback;
  @override
  void startPosition(Duration position) => _transport.start = position;

  Future<String> _generate(String text) {
    return _cache.putIfAbsent(text, () {
      final id = ++_sequence;
      final completion = Completer<String>();
      _pending[id] = completion;
      _worker!.send([id, text, '${_temporary!.path}/$id.wav', _speaker]);
      return completion.future;
    });
  }

  @override
  int get chunkLimit => 80;
  @override
  void nextText(String? text) => _next = text;

  @override
  Future<void> speak(String text) async {
    await prepare();
    final generation = _generation;
    final file = await _generate(text);
    if (_closed || generation != _generation) return;
    // Keep the current and next chunks only. Files are local, temporary audio.
    final obsolete = _cache.keys
        .where((k) => k != text && k != _next && !_ahead.contains(k))
        .toList();
    for (final key in obsolete) {
      final cached = _cache.remove(key)!;
      unawaited(
        cached
            .then((p) async {
              final f = File(p);
              if (await f.exists()) await f.delete();
            })
            .catchError((Object _) {}),
      );
    }
    _progress?.call(0, text.length);
    await _transport.play(
      file,
      prefetch: () {
        unawaited(() async {
          final generation = _generation;
          final pending = _ahead.isNotEmpty
              ? List<String>.of(_ahead)
              : [?_next];
          for (final next in pending) {
            if (generation != _generation || _closed) return;
            try {
              await _generate(next);
            } catch (_) {
              _cache.remove(next);
            }
          }
        }());
      },
    );
  }

  @override
  Future<void> stop() async {
    _generation++;
    await _transport.stop();
  }

  @override
  Future<void> rate(double rate) async =>
      _transport.speed = (rate * 2).clamp(.5, 2);
  @override
  Future<void> voice(Map<String, String> voice) async {
    await prepare();
    final speaker = int.tryParse(voice['identifier'] ?? '');
    if (speaker == null || speaker < 0 || speaker >= _speakerCount) {
      throw ArgumentError('无效的离线音色');
    }
    if (speaker == _speaker) return;
    await stop();
    // Queued files belong to the previous speaker; do not reuse them.
    _cache.clear();
    _speaker = speaker;
  }

  @override
  Future<List<Map<String, String>>> voices() async {
    await prepare();
    return List.generate(_speakerCount, (id) {
      final knownV1 = _speakerCount == 53 || _speakerCount == 54;
      final chinese = _speakerCount == 103
          ? id >= 3
          : knownV1 && id >= 45 && id <= 52;
      final english = _speakerCount == 103 ? id < 3 : knownV1 && id < 28;
      return {
        'name': modelId == 'kokoro'
            ? 'Kokoro · ${chinese
                  ? "中文"
                  : english
                  ? "English"
                  : "Voice"} · ${id + 1}'
            : modelId == 'zipvoice'
            ? 'ZipVoice · 本地参考音色'
            : 'Melo · 中文 / English',
        'locale': modelId != 'kokoro'
            ? 'zh-CN / en-US'
            : chinese
            ? 'zh-CN'
            : english
            ? 'en-US'
            : '',
        'identifier': '$id',
      };
    });
  }

  @override
  void progress(void Function(int, int) callback) => _progress = callback;

  @override
  Future<void> close() async {
    _closed = true;
    await stop();
    // Loading and queued inference must settle before releasing their files.
    try {
      await _preparing;
    } catch (_) {}
    if (_worker != null) {
      final id = ++_sequence;
      final released = Completer<String>();
      _pending[id] = released;
      _worker!.send([id, null]);
      await released.future;
    }
    _isolate?.kill(priority: Isolate.immediate);
    _receive?.close();
    for (final completer in _pending.values) {
      completer.completeError(StateError('语音已关闭'));
    }
    _pending.clear();
    await _transport.close();
    if (_temporary != null && await _temporary!.exists()) {
      await _temporary!.delete(recursive: true);
    }
  }
}

sherpa.OfflineTtsConfig offlineTtsConfig(String path, String modelId) {
  SpeechModelSpec.forId(modelId);
  final kokoro = modelId == 'kokoro';
  final zipvoice = modelId == 'zipvoice';
  return sherpa.OfflineTtsConfig(
    model: sherpa.OfflineTtsModelConfig(
      vits: modelId != 'melo'
          ? const sherpa.OfflineTtsVitsModelConfig()
          : sherpa.OfflineTtsVitsModelConfig(
              model: '$path/model.onnx',
              lexicon: '$path/lexicon.txt',
              tokens: '$path/tokens.txt',
              dictDir: '$path/dict',
            ),
      kokoro: !kokoro
          ? const sherpa.OfflineTtsKokoroModelConfig()
          : sherpa.OfflineTtsKokoroModelConfig(
              model: File('$path/model.int8.onnx').existsSync()
                  ? '$path/model.int8.onnx'
                  : '$path/model.onnx',
              voices: '$path/voices.bin',
              tokens: '$path/tokens.txt',
              lexicon: '$path/lexicon-us-en.txt,$path/lexicon-zh.txt',
            ),
      zipvoice: !zipvoice
          ? const sherpa.OfflineTtsZipVoiceModelConfig()
          : sherpa.OfflineTtsZipVoiceModelConfig(
              tokens: '$path/tokens.txt',
              encoder: '$path/encoder.int8.onnx',
              decoder: '$path/decoder.int8.onnx',
              vocoder: '$path/vocos_24khz.onnx',
              lexicon: '$path/lexicon.txt,$path/lexicon-en-us.txt',
            ),
      numThreads: 2,
      provider: 'cpu',
    ),
    ruleFsts: zipvoice
        ? ''
        : (kokoro
                  ? ['date-zh', 'number-zh', 'phone-zh']
                  : ['date', 'number', 'phone'])
              .map((r) => '$path/$r.fst')
              .join(','),
    maxNumSentences: 1,
  );
}

void meloWorker(List<dynamic> args) {
  final output = args[0] as SendPort;
  final path = args[1] as String;
  try {
    sherpa.initBindings(args.length > 2 ? args[2] as String? : null);
    final modelId = args.length > 3 ? args[3] as String : 'melo';
    validateSpeechModel(path, modelId);
    sherpa.WaveData? reference;
    var referenceText = '';
    if (modelId == 'zipvoice') {
      final referenceRoot = args.length > 4
          ? args[4] as String
          : '${Directory(path).parent.path}/zipvoice-reference';
      final wav = File('$referenceRoot/reference.wav');
      final text = File('$referenceRoot/reference.txt');
      if (!wav.existsSync() || !text.existsSync()) {
        throw StateError('请先在设置中导入 ZipVoice 参考 WAV 和对应文字');
      }
      validateReferenceWave(wav.readAsBytesSync());
      referenceText = text.readAsStringSync().trim();
      if (referenceText.isEmpty || referenceText.length > 2000) {
        throw StateError('ZipVoice 参考文字无效，请重新导入');
      }
      reference = sherpa.readWave(wav.path);
      if (reference.samples.isEmpty || reference.sampleRate == 0) {
        throw StateError('ZipVoice 参考 WAV 无法解码，请重新导入');
      }
      for (final asset in SpeechModelSpec.forId(modelId).dependencies) {
        if (!File('$path/${asset.filename}').existsSync()) {
          throw StateError('ZipVoice 配套文件缺失，请重新安装模型');
        }
      }
    }
    final tts = sherpa.OfflineTts(offlineTtsConfig(path, modelId));
    final incoming = ReceivePort();
    incoming.listen((dynamic message) {
      final id = message[0] as int;
      if (message[1] == null) {
        tts.free();
        output.send([id, true, 'closed']);
        incoming.close();
        return;
      }
      try {
        final audio = reference == null
            ? tts.generate(
                text: message[1] as String,
                sid: message.length > 3 ? message[3] as int : 0,
                speed: 1,
              )
            : tts.generateWithConfig(
                text: message[1] as String,
                config: sherpa.OfflineTtsGenerationConfig(
                  speed: 1,
                  referenceAudio: reference.samples,
                  referenceSampleRate: reference.sampleRate,
                  referenceText: referenceText,
                  numSteps: 4,
                  extra: {'min_char_in_sentence': 10},
                ),
              );
        if (audio.samples.isEmpty ||
            !sherpa.writeWave(
              filename: message[2] as String,
              samples: audio.samples,
              sampleRate: audio.sampleRate,
            )) {
          throw StateError('离线模型未能生成音频');
        }
        output.send([id, true, message[2]]);
      } catch (e) {
        output.send([id, false, e.toString()]);
      }
    });
    if (args.length > 3) {
      output.send([-2, modelId == 'zipvoice' ? 1 : tts.numSpeakers]);
    }
    output.send(incoming.sendPort);
  } catch (e) {
    output.send([-1, false, e.toString()]);
  }
}

class SelectedSpeech
    implements
        SpeechLanguage,
        SpeechEngine,
        SpeechResources,
        NextSpeech,
        AheadSpeech,
        SpeechTiming {
  SpeechEngine? _engine;
  String _modelId = 'system';
  String? _voiceKey;
  Future<void>? _preparing;
  bool _closed = false;
  void Function(int, int)? _callback;
  void Function(Duration, Duration)? _timing;
  @override
  Future<void> prepare() => _preparing ??= _prepare();
  Future<void> _prepare() async {
    await MeloModel.instance.load();
    if (_closed) throw StateError('语音已关闭');
    if (MeloModel.instance.selected != 'system' && MeloModel.instance.busy) {
      throw StateError('语音模型安装中，请完成后再开始听书');
    }
    final modelId = MeloModel.instance.selected;
    final engine = modelId != 'system'
        ? MeloSpeech(modelId: modelId)
        : (Platform.isIOS || Platform.isAndroid
              ? SystemFileSpeech()
              : DeviceSpeech());
    _engine = engine;
    if (_callback != null) engine.progress(_callback!);
    if (_timing != null && engine is SpeechTiming) {
      (engine as SpeechTiming).playbackProgress(_timing!);
    }
    await engine.prepare();
    _modelId = modelId;
    await SpeechPreferences.instance.load();
    await _applyVoice();
  }

  Future<void> _applyVoice([String? language]) async {
    final preferred =
        SpeechPreferences.instance.selected(_modelId, language) ??
        (_modelId == 'system'
            ? null
            : SpeechPreferences.instance.selected(_modelId));
    if (preferred == null || _engine == null) return;
    final key = preferred.toString();
    if (_voiceKey == key) return;
    final voices = await _engine!.voices();
    final match = voices
        .where(
          (v) => preferred['identifier'] != null
              ? v['identifier'] == preferred['identifier']
              : v['name'] == preferred['name'] &&
                    v['locale'] == preferred['locale'],
        )
        .firstOrNull;
    if (match == null) return; // Removed OS voice: retain the engine's default.
    await _engine!.voice(match);
    _voiceKey = key;
  }

  @override
  bool get hasMediaClock =>
      _engine is SpeechTiming && (_engine as SpeechTiming).hasMediaClock;
  @override
  void playbackProgress(void Function(Duration, Duration) callback) {
    _timing = callback;
    final engine = _engine;
    if (engine is SpeechTiming) {
      (engine as SpeechTiming).playbackProgress(callback);
    }
  }

  @override
  void startPosition(Duration position) {
    final engine = _engine;
    if (engine is SpeechTiming) {
      (engine as SpeechTiming).startPosition(position);
    }
  }

  @override
  Future<void> language(String code) async {
    await prepare();
    final engine = _engine;
    if (engine is SpeechLanguage) {
      await (engine as SpeechLanguage).language(code);
      _voiceKey = null;
    } else if (!['zh', 'en'].contains(code.split('-').first)) {
      throw StateError('当前离线模型仅支持中文与英文；请在设置中选择系统语音以播放其他语言');
    }
    await _applyVoice(code);
  }

  @override
  Future<void> speak(String text) async {
    await prepare();
    await _engine!.speak(text);
  }

  @override
  Future<void> stop() async => _engine?.stop();
  @override
  Future<void> rate(double value) async {
    await prepare();
    await _engine!.rate(value);
  }

  @override
  Future<void> voice(Map<String, String> value) async {
    await prepare();
    await _engine!.voice(value);
  }

  @override
  Future<List<Map<String, String>>> voices() async {
    await prepare();
    return _engine!.voices();
  }

  @override
  void progress(void Function(int, int) callback) {
    _callback = callback;
    _engine?.progress(callback);
  }

  @override
  int get chunkLimit => _engine is MeloSpeech ? 80 : 180;
  @override
  void nextText(String? text) {
    final engine = _engine;
    if (engine is NextSpeech) (engine as NextSpeech).nextText(text);
  }

  @override
  void ahead(List<String> texts) {
    final engine = _engine;
    if (engine is AheadSpeech) (engine as AheadSpeech).ahead(texts);
  }

  @override
  Future<void> close() async {
    _closed = true;
    try {
      await _preparing;
    } catch (_) {}
    final engine = _engine;
    if (engine is SpeechResources) {
      await (engine as SpeechResources).close();
    } else {
      await engine?.stop();
    }
  }
}
