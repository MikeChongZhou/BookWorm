import 'dart:async';

import '../history/reading_history.dart';
import '../diagnostics/app_log.dart';

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

import '../models/local_book.dart';
import 'chapter_timeline.dart';
import '../translation/translation_settings.dart';
import '../translation/paragraph_lesson.dart';
import '../translation/paragraph_translator.dart';
import '../translation/translation_file.dart';
import '../translation/offline_reading_buffer.dart';
import '../translation/translation_trace.dart';
import '../translation/preparation_screen.dart';
import 'file_audio_transport.dart';

abstract class SpeechEngine {
  Future<void> prepare();
  Future<void> speak(String text);
  Future<void> stop();
  Future<void> rate(double rate);
  Future<void> voice(Map<String, String> voice);
  Future<List<Map<String, String>>> voices();
  void progress(void Function(int start, int end) callback);
}

abstract interface class SpeechLanguage {
  Future<void> language(String code);
}

abstract interface class SpeechResources {
  Future<void> close();
}

abstract interface class NextSpeech {
  int get chunkLimit;
  void nextText(String? text);
}

abstract interface class AheadSpeech {
  void ahead(List<String> texts);
}

class DeviceSpeech implements SpeechEngine, SpeechLanguage {
  Map<String, String>? preferredVoice;
  @override
  Future<void> language(String code) async {
    final locale = TranslationSettings.locales[code.split('-').first] ?? code;
    final installed = await tts.getLanguages;
    final normalized = locale.replaceAll('_', '-').toLowerCase();
    if (installed is! List ||
        !installed.any(
          (value) =>
              value is String &&
              value.replaceAll('_', '-').toLowerCase() == normalized,
        )) {
      throw StateError('系统未安装 $locale 语音，请在系统设置中下载');
    }
    final changed = await tts.setLanguage(locale);
    if (changed == 0 || changed == false) {
      throw StateError('系统无法切换到 $locale 语音，请检查语音资源');
    }
    if (preferredVoice?['locale']?.split('-').first == code.split('-').first) {
      await tts.setVoice(preferredVoice!);
    }
  }

  final FlutterTts tts = FlutterTts();
  Completer<void>? _failure;
  @override
  Future<void> prepare() async {
    await tts.awaitSpeakCompletion(true);
    await tts.setLanguage('zh-CN');
    if (Platform.isIOS) {
      await tts.setSharedInstance(true);
      await tts.autoStopSharedSession(false);
      await tts.setIosAudioCategory(IosTextToSpeechAudioCategory.playback, [
        IosTextToSpeechAudioCategoryOptions.allowBluetooth,
      ], IosTextToSpeechAudioMode.spokenAudio);
    }
    tts.setErrorHandler((message) {
      if (_failure != null && !_failure!.isCompleted) {
        _failure!.completeError(StateError(message));
      }
    });
  }

  @override
  Future<void> speak(String text) async {
    final failure = Completer<void>();
    _failure = failure;
    try {
      await Future.any<void>([
        tts.speak(text).then((result) {
          if (result == 0) throw StateError('系统语音未能播放，请检查语音资源');
        }),
        failure.future,
      ]);
    } finally {
      if (identical(_failure, failure)) _failure = null;
    }
  }

  @override
  Future<void> stop() async {
    if (_failure != null && !_failure!.isCompleted) _failure!.complete();
    await tts.stop();
  }

  @override
  Future<void> rate(double value) async {
    await tts.setSpeechRate(value);
  }

  @override
  Future<void> voice(Map<String, String> value) async {
    preferredVoice = value;
    await tts.setVoice(value);
  }

  @override
  Future<List<Map<String, String>>> voices() async {
    final values = await tts.getVoices;
    if (values is! List) return [];
    return values
        .map(
          (v) => Map<String, String>.from(
            (v as Map).map((k, v) => MapEntry(k.toString(), v.toString())),
          ),
        )
        .toList();
  }

  @override
  void progress(void Function(int, int) callback) {
    tts.setProgressHandler((text, start, end, word) => callback(start, end));
  }
}

class ReadingPlayer extends ChangeNotifier {
  final LocalBook book;
  final bool trackHistory;
  final SpeechEngine engine;
  final TranslationSettings translationSettings;
  final ParagraphTranslator translator;
  void Function(LocalBook book)? onParagraphComplete;
  ParagraphLesson? _lesson;
  Future<(ParagraphLesson?, Object?, StackTrace?)>? _pendingLesson;
  (ParagraphLesson?, Object?, StackTrace?)? _lessonResult;
  bool _skipLesson = false;
  String _lessonKey = '';
  int _lessonEnd = 0, _lessonPhase = 0, _lessonCursor = 0;
  Duration _lessonWithin = Duration.zero;
  bool _studyActive = false;
  Future<void>? _backgroundStop;
  String? _lastSourceLanguage;
  String lessonText = '', lessonStatus = '';
  bool get translationMode => translationSettings.enabled;
  bool get offlineTranslationMode =>
      translationMode && translationSettings.provider == 'device';
  OfflineReadingBuffer? _offlineBuffer;
  String _offlineFingerprint = '';
  bool preparingOffline = false, _offlineRestarting = false;
  int offlinePrepared = 0, offlinePreparationTotal = 0;

  OfflineReadingBuffer get _buffer {
    if (_offlineBuffer == null ||
        _offlineFingerprint != translationSettings.fingerprint) {
      _offlineBuffer?.cancel();
      _offlineBuffer = OfflineReadingBuffer(book, translator);
      _offlineFingerprint = translationSettings.fingerprint;
    }
    return _offlineBuffer!;
  }

  List<ReadingParagraph> _offlineParagraphs(int count) => readingParagraphs(
    book,
    book.section,
    book.offset,
    count: count,
    stopAtSection: stopAtSection,
  );

  Future<void> _prepareOffline(int generation) async {
    final buffer = _buffer;
    final acquired = await PreparationScreen.begin();
    try {
      if (generation != _generation || disposed || !offlineTranslationMode) {
        return;
      }
      do {
        if (generation != _generation || disposed || !offlineTranslationMode) {
          return;
        }
        final background = translationSettings.includeBackground;
        preparingOffline = true;
        buffering = true;
        lessonStatus = '正在准备离线翻译，约需 60 秒';
        notifyListeners();
        await buffer.warmUp(
          _offlineParagraphs(2),
          translationSettings.resolvedTarget,
          background,
          (ready, total) {
            if (generation != _generation || disposed) return;
            offlinePrepared = ready;
            offlinePreparationTotal = total;
            notifyListeners();
          },
        );
        if (generation != _generation || disposed || !offlineTranslationMode) {
          return;
        }
        if (background == translationSettings.includeBackground) break;
      } while (true);
      buffer.lookAhead(
        _offlineParagraphs(3),
        translationSettings.resolvedTarget,
        translationSettings.includeBackground,
      );
    } finally {
      await PreparationScreen.end(acquired);
      if (generation == _generation && !disposed) {
        preparingOffline = false;
        lessonStatus = '';
        notifyListeners();
      }
    }
  }

  Future<void> _restartOfflineSettings() async {
    if (_offlineRestarting) return;
    _offlineRestarting = true;
    final resume = playing || buffering;
    try {
      final stopping = pause(source: 'translation_settings_change');
      final expectedGeneration = _generation;
      await stopping;
      if (expectedGeneration != _generation || disposed) return;
      _offlineBuffer = null;
      _offlineFingerprint = '';
      resetTranslation();
      if (resume && !disposed) unawaited(play());
    } finally {
      _offlineRestarting = false;
    }
  }

  void _translationChanged() {
    if (!disposed &&
        ready &&
        (playing || buffering) &&
        (_offlineBuffer != null || offlineTranslationMode) &&
        (_offlineFingerprint != translationSettings.fingerprint ||
            !offlineTranslationMode)) {
      unawaited(
        _restartOfflineSettings().catchError((Object e) {
          if (!disposed) {
            error = '切换离线翻译设置失败，请重试';
            notifyListeners();
          }
        }),
      );
    }
    if (!disposed &&
        _studyActive &&
        _lessonPhase == 2 &&
        !translationSettings.includeBackground) {
      _backgroundStop = engine.stop();
    }
    if (!disposed) notifyListeners();
  }

  void resetTranslation() {
    _lesson = null;
    _pendingLesson = null;
    _lessonResult = null;
    _skipLesson = false;
    _lessonKey = '';
    _lessonPhase = 0;
    _lessonCursor = 0;
    _lessonWithin = Duration.zero;
    lessonText = '';
    lessonStatus = '';
  }

  final Future<void> Function() persist;
  bool playing = false, ready = false, disposed = false, stopAtSection = false;
  bool buffering = false;
  String? error;
  double speed = .5;
  int _generation = 0, _base = 0, _spokenSection = -1;
  Timer? _sleep, _ticker;
  DateTime? sleepDeadline;
  final Map<int, ChapterTimeline> _timelines = {};
  final Stopwatch _clock = Stopwatch();
  Duration _within = Duration.zero;
  Future<void>? _initializing;
  Future<void> Function()? beforePlay;
  DateTime _lastSave = DateTime.now();
  Duration? _historyAudioPosition;
  int _historyFallbackMs = 0;
  final Future<bool> Function() backgroundPlayback;
  ReadingPlayer(
    this.book,
    this.engine,
    this.persist, {
    TranslationSettings? translationSettings,
    ParagraphTranslator? translator,
    this.trackHistory = true,
    Future<bool> Function()? backgroundPlayback,
  }) : backgroundPlayback =
           backgroundPlayback ?? PreparationScreen.isBackground,
       translationSettings =
           translationSettings ?? TranslationSettings.instance,
       translator =
           translator ??
           CachedParagraphTranslator(
             ConfiguredParagraphTranslator(
               translationSettings ?? TranslationSettings.instance,
             ),
             book.id,
           ) {
    this.translationSettings.addListener(_translationChanged);
    engine.progress((start, end) {
      if (!playing || disposed || book.section != _spokenSection) return;
      if (_studyActive) {
        notifyListeners();
        return;
      }
      if (!mediaClock) book.locate(book.section, _base + start);
      notifyListeners();
    });
    if (engine is SpeechTiming) {
      (engine as SpeechTiming).playbackProgress((position, duration) {
        if (!playing || disposed || book.section != _spokenSection) return;
        final previous = _historyAudioPosition;
        if (trackHistory && previous != null && position > previous) {
          ReadingHistory.instance.add(
            book,
            Duration(
              microseconds: ((position - previous).inMicroseconds / (speed * 2))
                  .round(),
            ),
          );
        }
        _historyAudioPosition = position;
        if (_studyActive) {
          _lessonWithin = position;
          buffering = false;
          notifyListeners();
          return;
        }
        _within = position;
        book.audioOffsetMs = position.inMilliseconds;
        final span = timeline.chunkAt(_base);
        if (span.start == _base && duration > Duration.zero) {
          timeline.measured[_base] = duration;
        }
        buffering = false;
        notifyListeners();
      });
    }
    _ticker = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (!playing || disposed || buffering) return;
      if (!mediaClock) {
        final now = _clock.elapsedMilliseconds;
        if (trackHistory && now > _historyFallbackMs) {
          ReadingHistory.instance.add(
            book,
            Duration(milliseconds: now - _historyFallbackMs),
          );
        }
        _historyFallbackMs = now;
        _within = Duration(
          milliseconds: (_clock.elapsedMilliseconds * speed * 2).round(),
        );
      }
      if (DateTime.now().difference(_lastSave).inSeconds >= 5) {
        _lastSave = DateTime.now();
        unawaited(_save());
      }
      notifyListeners();
    });
  }
  bool get mediaClock =>
      engine is SpeechTiming && (engine as SpeechTiming).hasMediaClock;
  ChapterTimeline get timeline => _timelines.putIfAbsent(
    book.section,
    () => ChapterTimeline(book.sections[book.section].text),
  );
  Duration get duration => timeline.duration;
  bool get durationExact => !translationMode && timeline.exact;
  Duration get position {
    if (_studyActive) return timeline.timeAt(book.offset);
    final base = (_spokenSection == book.section)
        ? timeline.timeAt(_base) + _within
        : timeline.timeAt(book.offset) +
              Duration(milliseconds: book.audioOffsetMs);
    return Duration(
      milliseconds: base.inMilliseconds.clamp(0, duration.inMilliseconds),
    );
  }

  SpeechSpan get sentence => timeline.sentenceAt(book.offset);
  Future<void> _save() async {
    try {
      if (trackHistory) unawaited(ReadingHistory.instance.save());
      await persist();
    } catch (e) {
      AppLog.instance.record(
        'audio',
        'progress_save_failed',
        fields: {'errorType': e.runtimeType.toString()},
      );
      error = '保存进度失败：$e';
      playing = false;
      unawaited(engine.stop());
    }
  }

  Future<void> initialize() => _initializing ??= _initialize();
  Future<void> _initialize() async {
    await translationSettings.load();
    await engine.prepare();
    await engine.rate(speed);
    ready = true;
  }

  static int chunkEnd(String text, int start, [int limit = 180]) {
    var end = (start + limit).clamp(0, text.length);
    if (end < text.length) {
      final cut = text.lastIndexOf(RegExp(r'[。！？；.!?\n]'), end - 1);
      if (cut > start + 30) end = cut + 1;
      final unit = text.codeUnitAt(end - 1);
      if (unit >= 0xd800 && unit <= 0xdbff) end--;
    }
    return end;
  }

  Future<void> play() async {
    if (playing || buffering || disposed) return;
    final generation = ++_generation;
    error = null;
    buffering = true;
    notifyListeners();
    try {
      if (!ready) await initialize();
      await beforePlay?.call();
      if (generation != _generation || disposed) return;
      if (offlineTranslationMode) await _prepareOffline(generation);
      if (generation != _generation || disposed) return;
      playing = true;
      notifyListeners();
      while (playing && generation == _generation && !disposed) {
        final index = book.section, text = book.sections[index].text;
        if (book.offset >= text.length) {
          if (index == book.sections.length - 1) {
            if (trackHistory) ReadingHistory.instance.complete(book);
            break;
          }
          if (stopAtSection) break;
          book.locate(index + 1, 0);
          _spokenSection = -1;
          await _save();
          notifyListeners();
          continue;
        }
        if (translationMode) {
          await _playTranslatedParagraph(generation);
          if (generation != _generation || disposed) return;
          continue;
        }
        if (_lastSourceLanguage != null && engine is SpeechLanguage) {
          await (engine as SpeechLanguage).language(_lastSourceLanguage!);
          if (generation != _generation || disposed) return;
          _lastSourceLanguage = null;
        }
        final start = book.offset;
        final end = timeline.chunkAt(start).end;
        if (end <= start) {
          book.locate(index, text.length);
          continue;
        }
        _base = start;
        _spokenSection = index;
        _within = Duration(milliseconds: book.audioOffsetMs);
        if (mediaClock) (engine as SpeechTiming).startPosition(_within);
        final utterance = text.substring(start, end);
        _historyAudioPosition = null;
        _historyFallbackMs = 0;
        if (engine is NextSpeech) {
          final next = end < text.length
              ? text.substring(end, timeline.chunkAt(end).end)
              : null;
          (engine as NextSpeech).nextText(next);
        }
        if (engine is AheadSpeech) {
          final ahead = <String>[];
          var section = index, offset = end;
          while (ahead.length < 4) {
            final source = book.sections[section].text;
            if (offset >= source.length) {
              if (section == book.sections.length - 1 || stopAtSection) break;
              section++;
              offset = 0;
              continue;
            }
            final line = _timelines.putIfAbsent(
              section,
              () => ChapterTimeline(source),
            );
            final limit = line.chunkAt(offset).end;
            if (limit <= offset) break;
            ahead.add(source.substring(offset, limit));
            offset = limit;
          }
          (engine as AheadSpeech).ahead(ahead);
        }
        buffering = mediaClock;
        _clock
          ..reset()
          ..start();
        notifyListeners();
        if (utterance.trim().isNotEmpty) await engine.speak(utterance);
        if (generation != _generation || disposed) return;
        _clock.stop();
        if (!mediaClock && timeline.chunkAt(start).start == start) {
          timeline.measured[start] = Duration(
            milliseconds: (_clock.elapsedMilliseconds * speed * 2).round(),
          );
        }
        book.locate(index, end);
        _within = Duration.zero;
        _spokenSection = -1;
        if (DateTime.now().difference(_lastSave).inSeconds >= 5) {
          _lastSave = DateTime.now();
          await _save();
        }
        notifyListeners();
      }
    } catch (e) {
      if (generation == _generation && !disposed) {
        AppLog.instance.record(
          'audio',
          'playback_failed',
          fields: {
            'errorType': e.runtimeType.toString(),
            'phase': translationMode && _lessonKey.isNotEmpty
                ? [
                    'original',
                    'translation',
                    'background',
                    'repeat',
                  ][_lessonPhase.clamp(0, 3)]
                : 'reading',
          },
        );
        error = '听书失败：$e';
      }
    }
    if (generation == _generation && !disposed) {
      playing = false;
      buffering = false;
      _clock.stop();
      await engine.stop();
      await _save();
      notifyListeners();
    }
  }

  String originalSpeechLanguage(String text) {
    if (translationSettings.sourceLanguage != 'auto') {
      return translationSettings.sourceLanguage;
    }
    if (RegExp(r'[\u3040-\u30ff]').hasMatch(text)) return 'ja';
    final han = RegExp(r'[\u3400-\u9fff]').allMatches(text).length;
    final latin = RegExp(r'[A-Za-z]').allMatches(text).length;
    if (han > 0 && han * 2 >= latin) return 'zh';
    final previous = _lastSourceLanguage?.split('-').first;
    if (previous != null && !['zh', 'ja'].contains(previous)) {
      return _lastSourceLanguage!;
    }
    return 'en';
  }

  Future<bool> _backgroundBeforeReady(Future<ParagraphLesson> future) async {
    var ready = false;
    final settled = future.then<void>(
      (_) {
        ready = true;
      },
      onError: (Object _, StackTrace _) {
        ready = true;
      },
    );
    while (!ready) {
      if (await backgroundPlayback()) return true;
      if (!ready) {
        await Future.any<void>([
          settled,
          Future<void>.delayed(const Duration(milliseconds: 250)),
        ]);
      }
    }
    return false;
  }

  Future<void> _playTranslatedParagraph(int generation) async {
    final section = book.section;
    final source = book.sections[section].text;
    final start = book.offset;
    final end = translationParagraphEnd(
      source,
      start,
      offlineTranslationMode ? 3000 : 12000,
    );
    if (end <= start || source.substring(start, end).trim().isEmpty) {
      book.locate(section, (end + 1).clamp(0, source.length));
      return;
    }
    final original = source.substring(start, end);
    final key = '$section:$start:$end:${translationSettings.fingerprint}';
    final target = translationSettings.resolvedTarget;
    final sourcePosition = TranslationPosition.inBook(
      book,
      section,
      start,
      end,
    );
    _studyActive = true;
    _spokenSection = section;
    try {
      if (_lessonKey != key) {
        resetTranslation();
        _lessonKey = key;
        _lessonEnd = end;
        book.locate(section, start);
        book.audioOffsetMs = 0;
      }
      if (offlineTranslationMode) {
        final paragraph = ReadingParagraph(
          section,
          start,
          end,
          original,
          book.sections[section].title,
        );
        if (_lesson == null) {
          lessonStatus = '正在准备下一段离线翻译';
          buffering = true;
          notifyListeners();
          final future = _buffer.ensure(
            paragraph,
            target,
            translationSettings.includeBackground,
          );
          // Long silent waits let iOS suspend an audio app. In the background,
          // narrate the original while the existing inference job keeps running.
          if (await _backgroundBeforeReady(future)) {
            late final Future<(ParagraphLesson?, Object?, StackTrace?)> pending;
            pending = future.then<(ParagraphLesson?, Object?, StackTrace?)>(
              (value) {
                if (!disposed &&
                    _lessonKey == key &&
                    identical(_pendingLesson, pending)) {
                  _lesson = value;
                  _lessonResult = (value, null, null);
                  _lastSourceLanguage = value.sourceLanguage;
                }
                return (value, null, null);
              },
              onError: (Object error, StackTrace stack) {
                if (!disposed &&
                    _lessonKey == key &&
                    identical(_pendingLesson, pending)) {
                  _lessonResult = (null, error, stack);
                }
                return (null, error, stack);
              },
            );
            _pendingLesson = pending;
          } else {
            final value = await future;
            if (generation != _generation || disposed) return;
            _lesson = value;
            _lastSourceLanguage = value.sourceLanguage;
          }
          if (generation != _generation || disposed) return;
        }
        _buffer.lookAhead(
          _offlineParagraphs(3),
          target,
          translationSettings.includeBackground,
        );
      }
      if (_lesson == null && _pendingLesson == null && !_skipLesson) {
        if (_lessonResult?.$2 != null) {
          _lessonPhase = 0;
          _lessonCursor = 0;
          _lessonWithin = Duration.zero;
        }
        _lessonResult = null;
        // Attach both success and failure handlers immediately. A fast service
        // failure must not interrupt the original or become an unhandled Future.
        late final Future<(ParagraphLesson?, Object?, StackTrace?)> pending;
        pending =
            Future<ParagraphLesson>.sync(
              () => translator.translate(
                original: original,
                targetLanguage: target,
                bookTitle: book.title,
                chapterTitle: book.sections[section].title,
                includeBackground: translationSettings.includeBackground,
              ),
            ).then<(ParagraphLesson?, Object?, StackTrace?)>(
              (value) {
                if (!disposed &&
                    _lessonKey == key &&
                    identical(_pendingLesson, pending)) {
                  _lesson = value;
                  _lessonResult = (value, null, null);
                  _lastSourceLanguage = value.sourceLanguage;
                }
                return (value, null, null);
              },
              onError: (Object error, StackTrace stack) {
                final outcome = (null, error, stack);
                if (!disposed &&
                    _lessonKey == key &&
                    identical(_pendingLesson, pending)) {
                  _lessonResult = outcome;
                }
                return outcome;
              },
            );
        _pendingLesson = pending;
      }
      if (engine is NextSpeech) (engine as NextSpeech).nextText(null);
      if (engine is AheadSpeech) (engine as AheadSpeech).ahead([]);
      while (_lessonPhase < 4 && generation == _generation && !disposed) {
        if (!translationSettings.enabled ||
            _lessonKey != key ||
            !key.endsWith(translationSettings.fingerprint)) {
          resetTranslation();
          return;
        }
        if (_lessonPhase > 0 && _lesson == null) {
          if (_skipLesson || _lessonResult == null) {
            if (!_skipLesson) {
              _skipLesson = true;
              _pendingLesson = null;
              _lessonWithin = Duration.zero;
              if (!offlineTranslationMode &&
                  translator is TranslationCancellation) {
                TranslationTrace.cancel(
                  translator as TranslationCancellation,
                  'original_deadline',
                );
              }
              AppLog.instance.record(
                'translation',
                'deadline_missed',
                fields: {
                  'reason': 'original_finished',
                  ...sourcePosition.fields,
                },
              );
            }
            final notice = switch (target.split('-').first) {
              'zh' => '本次翻译未及时获得 AI 响应',
              'es' => 'La traducción no recibió respuesta de la IA a tiempo.',
              'fr' => 'La traduction n’a pas reçu de réponse à temps.',
              'de' => 'Die Übersetzung hat nicht rechtzeitig eine KI-Antwort erhalten.',
              'ja' => '翻訳の応答が間に合いませんでした。',
              _ => 'The AI translation was not ready in time.',
            };
            lessonStatus = '提示';
            lessonText = notice;
            buffering = true;
            notifyListeners();
            if (engine is SpeechLanguage) {
              await (engine as SpeechLanguage).language(target);
            }
            if (generation != _generation || disposed) return;
            if (mediaClock) {
              (engine as SpeechTiming).startPosition(_lessonWithin);
            }
            buffering = mediaClock;
            notifyListeners();
            await engine.speak(notice);
            if (generation != _generation || disposed) return;
            _lessonPhase = 4;
            _lessonCursor = 0;
            _lessonWithin = Duration.zero;
            break;
          }
          final outcome = _lessonResult!;
          _pendingLesson = null;
          if (outcome.$2 != null) {
            Error.throwWithStackTrace(outcome.$2!, outcome.$3!);
          }
          _lesson = outcome.$1!;
          _lastSourceLanguage = _lesson!.sourceLanguage;
        }
        if (_lessonPhase == 2) {
          if (!translationSettings.includeBackground) {
            _lessonPhase++;
            _lessonCursor = 0;
            _lessonWithin = Duration.zero;
            continue;
          }
          if (!_lesson!.backgroundAvailable) {
            if (offlineTranslationMode && await backgroundPlayback()) {
              // Keep real audio moving; missing enrichment can be cached later.
              _buffer
                  .ensure(
                    ReadingParagraph(
                      section,
                      start,
                      end,
                      original,
                      book.sections[section].title,
                    ),
                    target,
                    true,
                  )
                  .then<void>((_) {}, onError: (Object _, StackTrace _) {});
              _lessonPhase++;
              _lessonCursor = 0;
              _lessonWithin = Duration.zero;
              continue;
            }
            lessonStatus = '正在生成背景介绍';
            buffering = true;
            notifyListeners();
            final value = offlineTranslationMode
                ? await _buffer.ensure(
                    ReadingParagraph(
                      section,
                      start,
                      end,
                      original,
                      book.sections[section].title,
                    ),
                    target,
                    true,
                  )
                : await translator.translate(
                    original: original,
                    targetLanguage: target,
                    bookTitle: book.title,
                    chapterTitle: book.sections[section].title,
                    includeBackground: true,
                  );
            if (generation != _generation || disposed) return;
            _lesson = ParagraphLesson(
              translation: _lesson!.translation,
              background: value.background,
              sourceLanguage: _lesson!.sourceLanguage,
              backgroundGenerated: true,
            );
            if (!translationSettings.includeBackground) continue;
          }
        }
        await _backgroundStop;
        _backgroundStop = null;
        if (generation != _generation || disposed) return;
        final text = switch (_lessonPhase) {
          0 || 3 => original,
          1 => _lesson!.translation,
          _ => _lesson!.background,
        };
        lessonStatus = ['原文', '译文', '背景介绍', '原文复读'][_lessonPhase];
        lessonText = text;
        buffering = true;
        notifyListeners();
        if (engine is SpeechLanguage) {
          await (engine as SpeechLanguage).language(
            _lessonPhase == 0 || _lessonPhase == 3
                ? (translationSettings.sourceLanguage != 'auto'
                      ? translationSettings.sourceLanguage
                      : _lesson?.sourceLanguage ??
                            originalSpeechLanguage(original))
                : target,
          );
          if (generation != _generation || disposed) return;
        }
        while (_lessonCursor < text.length &&
            generation == _generation &&
            !disposed) {
          if (_lessonPhase == 2 && !translationSettings.includeBackground) {
            break;
          }
          if (!translationSettings.enabled) break;
          final limit = chunkEnd(
            text,
            _lessonCursor,
            engine is NextSpeech ? (engine as NextSpeech).chunkLimit : 160,
          );
          if (engine is NextSpeech) {
            final nextLimit = limit < text.length
                ? chunkEnd(text, limit, (engine as NextSpeech).chunkLimit)
                : limit;
            (engine as NextSpeech).nextText(
              limit < text.length ? text.substring(limit, nextLimit) : null,
            );
          }
          if (mediaClock) (engine as SpeechTiming).startPosition(_lessonWithin);
          _historyAudioPosition = null;
          _historyFallbackMs = 0;
          buffering = mediaClock;
          _clock
            ..reset()
            ..start();
          notifyListeners();
          await engine.speak(text.substring(_lessonCursor, limit));
          if (generation != _generation || disposed) return;
          _clock.stop();
          _lessonCursor = limit;
          _lessonWithin = Duration.zero;
        }
        _lessonPhase++;
        _lessonCursor = 0;
        _lessonWithin = Duration.zero;
      }
      if (generation == _generation &&
          !disposed &&
          translationSettings.enabled) {
        book.locate(
          section,
          _lessonEnd < source.length && source[_lessonEnd] == '\n'
              ? _lessonEnd + 1
              : _lessonEnd,
        );
        book.audioOffsetMs = 0;
        resetTranslation();
        await _save();
        if (error == null) {
          try {
            onParagraphComplete?.call(book);
          } catch (error) {
            AppLog.instance.record(
              'sync',
              'paragraph_callback_failed',
              fields: {'errorType': error.runtimeType.toString()},
            );
          }
        }
      }
    } finally {
      if (generation == _generation) {
        _studyActive = false;
        _spokenSection = -1;
        _within = Duration.zero;
        _clock.stop();
      }
    }
  }

  Future<void> pause({String source = 'playback_pause'}) async {
    _offlineBuffer?.cancel();
    preparingOffline = false;
    offlinePrepared = 0;
    offlinePreparationTotal = 0;
    final wasStudy = _studyActive;
    if (translator is TranslationCancellation) {
      TranslationTrace.cancel(translator as TranslationCancellation, source);
    }
    _pendingLesson = null;
    _generation++;
    playing = false;
    buffering = false;
    _clock.stop();
    if (!_studyActive && _spokenSection == book.section && mediaClock) {
      book.audioOffsetMs = _within.inMilliseconds;
    }
    await engine.stop();
    if (wasStudy) {
      _studyActive = false;
      _spokenSection = -1;
      _within = Duration.zero;
      book.audioOffsetMs = 0;
    }
    await _save();
    if (!disposed) notifyListeners();
  }

  Future<void> seek(int section, int offset) async {
    final resume = playing || buffering;
    await pause(source: 'seek_position');
    resetTranslation();
    book.locate(section, offset);
    _spokenSection = -1;
    _within = Duration.zero;
    await _save();
    if (!disposed) notifyListeners();
    if (resume) unawaited(play());
  }

  Future<void> seekTime(Duration target) async {
    final resume = playing || buffering;
    final time = Duration(
      milliseconds: target.inMilliseconds.clamp(0, duration.inMilliseconds),
    );
    final (span, within) = timeline.atTime(time);
    await pause(source: 'seek_time');
    resetTranslation();
    book.locate(book.section, span.start);
    if (mediaClock) {
      book.audioOffsetMs = within.inMilliseconds;
    } else if (span.end > span.start) {
      final ratio =
          within.inMilliseconds / timeline.lengthOf(span).inMilliseconds;
      book.locate(
        book.section,
        span.start + ((span.end - span.start) * ratio).floor(),
      );
    }
    _spokenSection = -1;
    _within = Duration.zero;
    await _save();
    if (!disposed) notifyListeners();
    if (resume) unawaited(play());
  }

  Future<void> jump(int seconds) =>
      seekTime(position + Duration(seconds: seconds));
  Future<void> setSpeed(double value) async {
    final resume = playing || buffering;
    await pause(source: 'speed_change');
    speed = value;
    await initialize();
    await engine.rate(speed);
    if (!disposed) notifyListeners();
    if (resume) unawaited(play());
  }

  Future<void> setVoice(Map<String, String> value) async {
    final resume = playing || buffering;
    await pause(source: 'voice_change');
    await initialize();
    await engine.voice(value);
    _timelines.clear();
    if (resume) unawaited(play());
  }

  void sleep(int minutes) {
    _sleep?.cancel();
    sleepDeadline = minutes == 0
        ? null
        : DateTime.now().add(Duration(minutes: minutes));
    if (minutes > 0) {
      _sleep = Timer(Duration(minutes: minutes), () {
        sleepDeadline = null;
        unawaited(pause(source: 'sleep_timer'));
      });
    }
    notifyListeners();
  }

  @override
  void dispose() {
    if (disposed) return;
    _offlineBuffer?.cancel();
    if (translator is TranslationCancellation) {
      TranslationTrace.cancel(
        translator as TranslationCancellation,
        'reader_dispose',
      );
    }
    translationSettings.removeListener(_translationChanged);
    disposed = true;
    playing = false;
    _generation++;
    _sleep?.cancel();
    _ticker?.cancel();
    _clock.stop();
    if (engine is SpeechResources) {
      unawaited((engine as SpeechResources).close());
    } else {
      unawaited(engine.stop());
    }
    super.dispose();
  }
}
