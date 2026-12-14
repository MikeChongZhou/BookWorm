import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yuejian/audio/reading_player.dart';
import 'package:yuejian/models/local_book.dart';
import 'package:yuejian/translation/offline_reading_buffer.dart';
import 'package:yuejian/translation/paragraph_lesson.dart';
import 'package:yuejian/translation/translation_file.dart';
import 'package:yuejian/translation/translation_settings.dart';
import 'package:yuejian/translation/translation_trace.dart';

import 'translation_reading_test.dart' show LessonSpeech, waitFor;

class Request {
  final String original;
  final position = TranslationTrace.position;
  final bool background;
  final done = Completer<ParagraphLesson>();
  Request(this.original, this.background);
  void complete() => done.complete(
    ParagraphLesson(
      translation: '译文：$original',
      background: background ? '背景：$original' : '',
      sourceLanguage: 'zh',
      backgroundGenerated: background,
    ),
  );
}

class BufferTranslator implements ParagraphTranslator, TranslationCancellation {
  final requests = <Request>[];
  int active = 0, maximumActive = 0;
  @override
  Future<ParagraphLesson> translate({
    required String original,
    required String targetLanguage,
    required String bookTitle,
    required String chapterTitle,
    required bool includeBackground,
  }) async {
    final request = Request(original, includeBackground);
    requests.add(request);
    active++;
    if (active > maximumActive) maximumActive = active;
    try {
      return await request.done.future;
    } finally {
      active--;
    }
  }

  @override
  void cancelPending() {
    for (final r in requests) {
      if (!r.done.isCompleted) r.done.completeError(StateError('cancelled'));
    }
  }
}

class DurabilityGate
    implements ParagraphTranslator, DurableParagraphTranslator {
  final flush = Completer<void>();
  @override
  Future<void> flushTranslations() => flush.future;
  @override
  Future<ParagraphLesson> translate({
    required String original,
    required String targetLanguage,
    required String bookTitle,
    required String chapterTitle,
    required bool includeBackground,
  }) async => const ParagraphLesson(translation: '译文');
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory temp;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    temp = await Directory.systemTemp.createTemp('bookworm-offline-buffer-');
  });
  tearDown(() => temp.delete(recursive: true));
  LocalBook book({String text = '第一段。\n第二段。\n第三段。\n第四段。'}) => LocalBook(
    id: 'offline-buffer',
    title: '书',
    author: '作者',
    format: 'txt',
    sections: [BookSection('第一章', text), const BookSection('第二章', '第五段。')],
  );

  test('paragraph window skips blanks, crosses chapters and respects stop-at-section', () {
    final b = book(text: '\n第一段。\n\n第二段。\n');
    final paragraphs = readingParagraphs(
      b,
      0,
      0,
      count: 3,
      stopAtSection: false,
    );
    expect(paragraphs.map((p) => p.original), ['第一段。', '第二段。', '第五段。']);
    expect(readingParagraphs(b, 0, 0, count: 3, stopAtSection: true).length, 2);
    expect(b.offset, 0);
    final long = '字' * 3100;
    expect(translationParagraphEnd(long, 0, 3000), 3000);
  });

  test('ready means translation file flush has completed', () async {
    final b = book();
    final delegate = DurabilityGate();
    final buffer = OfflineReadingBuffer(b, delegate);
    var completed = false;
    final future = buffer
        .ensure(
          readingParagraphs(b, 0, 0, count: 1, stopAtSection: true).first,
          'zh',
          true,
        )
        .then((_) => completed = true);
    await Future<void>.delayed(const Duration(milliseconds: 10));
    expect(completed, false);
    delegate.flush.complete();
    await future;
    expect(completed, true);
  });

  test('two durable paragraphs precede playback; third generates concurrently without advancing progress', () async {
    final b = book();
    final delegate = BufferTranslator();
    final speech = LessonSpeech();
    final cached = CachedParagraphTranslator(delegate, b.id, directory: temp);
    final settings = TranslationSettings();
    await settings.update(
      provider: 'device',
      enabled: true,
      targetLanguage: 'zh',
    );
    final player = ReadingPlayer(
      b,
      speech,
      () async {},
      translationSettings: settings,
      translator: cached,
    );
    final playing = player.play();
    await waitFor(() => delegate.requests.length == 1);
    expect(player.preparingOffline, true);
    expect(player.lessonStatus, contains('60'));
    expect(speech.spoken, isEmpty);
    delegate.requests[0].complete();
    await waitFor(() => delegate.requests.length == 2);
    expect(speech.spoken, isEmpty);
    expect(player.offlinePrepared, 1);
    delegate.requests[1].complete();
    await waitFor(
      () => speech.spoken.isNotEmpty && delegate.requests.length == 3,
    );
    expect(speech.spoken.first, '第一段。');
    expect(player.preparingOffline, false);
    final file = await TranslationFile.open(b.id, directory: temp);
    expect(await file.file.readAsString(), contains('第二段'));
    expect(file.entries.length, 2);
    expect(b.offset, 0);
    expect(delegate.requests[2].original, '第三段。');
    expect(delegate.requests[2].position?.chapterIndex, 1);
    expect(delegate.requests[2].position?.paragraphIndex, 3);
    expect(
      delegate.requests[2].position?.startOffset,
      b.sections[0].text.indexOf('第三段'),
    );
    expect(delegate.requests[0].position?.paragraphIndex, 1);
    // Even an unfinished third request cannot block the first two paragraphs.
    for (var i = 0; i < 4; i++) {
      final previous = speech.spoken.length;
      speech.complete();
      await waitFor(() => speech.spoken.length > previous);
    }
    expect(speech.spoken.last, '第二段。');
    expect(delegate.maximumActive, 1);
    await player.pause();
    await playing;
    player.dispose();
    expect(player.error, isNull);
  });

  test('locked playback keeps narrating when prefetch is late without cancelling inference', () async {
    final b = book();
    final delegate = BufferTranslator();
    final speech = LessonSpeech();
    final settings = TranslationSettings();
    await settings.update(
      provider: 'device',
      enabled: true,
      targetLanguage: 'zh',
    );
    final cached = CachedParagraphTranslator(delegate, b.id, directory: temp);
    var locked = false;
    final player = ReadingPlayer(
      b,
      speech,
      () async {},
      translationSettings: settings,
      translator: cached,
      backgroundPlayback: () async => locked,
    );
    final playing = player.play();
    await waitFor(() => delegate.requests.length == 1);
    delegate.requests[0].complete();
    await waitFor(() => delegate.requests.length == 2);
    delegate.requests[1].complete();
    await waitFor(
      () => speech.spoken.isNotEmpty && delegate.requests.length == 3,
    );
    // Consume the two prepared paragraphs, leaving the third request unfinished.
    for (var i = 0; i < 7; i++) {
      final previous = speech.spoken.length;
      speech.complete();
      await waitFor(() => speech.spoken.length > previous);
    }
    speech.complete();
    await waitFor(() => player.buffering);
    locked = true;
    await waitFor(() => speech.spoken.last == '第三段。');
    expect(delegate.requests[2].done.isCompleted, false);
    speech.complete();
    await waitFor(() => speech.spoken.last.contains('未及时'));
    speech.complete();
    await waitFor(() => speech.spoken.last == '第四段。');
    expect(delegate.requests[2].done.isCompleted, false);
    expect(delegate.active, 1);
    delegate.requests[2].complete();
    await waitFor(() => delegate.requests.length == 4);
    final file = await TranslationFile.open(b.id, directory: temp);
    expect(file.entries.length, 3);
    await player.pause();
    await playing;
    player.dispose();
    expect(player.error, isNull);
  });

  test('pause during startup stops preparation and never starts speech or a second request', () async {
    final b = book();
    final delegate = BufferTranslator();
    final speech = LessonSpeech();
    final settings = TranslationSettings();
    await settings.update(provider: 'device', enabled: true);
    final player = ReadingPlayer(
      b,
      speech,
      () async {},
      translationSettings: settings,
      translator: CachedParagraphTranslator(delegate, b.id, directory: temp),
    );
    final playing = player.play();
    await waitFor(() => delegate.requests.isNotEmpty);
    await player.pause();
    await playing;
    expect(speech.spoken, isEmpty);
    expect(player.preparingOffline, false);
    expect(player.error, isNull);
    expect(delegate.requests.length, 1);
    player.dispose();
  });

  test('background disabled preloads translations only and uses durable cache on resume', () async {
    final b = book();
    final delegate = BufferTranslator();
    final speech = LessonSpeech();
    final settings = TranslationSettings();
    await settings.update(
      provider: 'device',
      enabled: true,
      includeBackground: false,
      targetLanguage: 'zh',
    );
    final player = ReadingPlayer(
      b,
      speech,
      () async {},
      translationSettings: settings,
      translator: CachedParagraphTranslator(delegate, b.id, directory: temp),
    );
    final first = player.play();
    await waitFor(() => delegate.requests.length == 1);
    delegate.requests[0].complete();
    await waitFor(() => delegate.requests.length == 2);
    delegate.requests[1].complete();
    await waitFor(
      () => speech.spoken.isNotEmpty && delegate.requests.length == 3,
    );
    expect(delegate.requests.every((r) => !r.background), true);
    await player.pause();
    await first;
    final second = player.play();
    await waitFor(() => speech.spoken.length == 2);
    expect(delegate.requests.where((r) => r.original == '第一段。').length, 1);
    expect(delegate.requests.where((r) => r.original == '第二段。').length, 1);
    await player.pause();
    await second;
    player.dispose();
  });

  test(
    'seeking during startup abandons old window and prepares the new position',
    () async {
      final b = book();
      final delegate = BufferTranslator();
      final speech = LessonSpeech();
      final settings = TranslationSettings();
      await settings.update(provider: 'device', enabled: true);
      final player = ReadingPlayer(
        b,
        speech,
        () async {},
        translationSettings: settings,
        translator: CachedParagraphTranslator(delegate, b.id, directory: temp),
      );
      final first = player.play();
      await waitFor(() => delegate.requests.length == 1);
      final target = b.sections[0].text.indexOf('第三段');
      await player.seek(0, target);
      await first;
      await waitFor(() => delegate.requests.length == 2);
      expect(delegate.requests.last.original, '第三段。');
      delegate.requests.last.complete();
      await waitFor(() => delegate.requests.length == 3);
      expect(delegate.requests.last.original, '第四段。');
      delegate.requests.last.complete();
      await waitFor(() => speech.spoken.isNotEmpty);
      expect(speech.spoken.first, '第三段。');
      await player.pause();
      player.dispose();
    },
  );

  test('enabling background during startup enriches both paragraphs before playback', () async {
    final b = book();
    final delegate = BufferTranslator();
    final speech = LessonSpeech();
    final settings = TranslationSettings();
    await settings.update(
      provider: 'device',
      enabled: true,
      includeBackground: false,
      targetLanguage: 'zh',
    );
    final player = ReadingPlayer(
      b,
      speech,
      () async {},
      translationSettings: settings,
      translator: CachedParagraphTranslator(delegate, b.id, directory: temp),
    );
    final playing = player.play();
    await waitFor(() => delegate.requests.length == 1);
    await settings.update(includeBackground: true);
    delegate.requests[0].complete();
    await waitFor(() => delegate.requests.length == 2);
    delegate.requests[1].complete();
    await waitFor(() => delegate.requests.length == 3);
    expect(speech.spoken, isEmpty);
    expect(delegate.requests[2].original, '第一段。');
    expect(delegate.requests[2].background, true);
    delegate.requests[2].complete();
    await waitFor(() => delegate.requests.length == 4);
    expect(speech.spoken, isEmpty);
    delegate.requests[3].complete();
    await waitFor(() => speech.spoken.isNotEmpty);
    final cache = await TranslationFile.open(b.id, directory: temp);
    expect(
      cache.entries.values.every((r) => r['backgroundGenerated'] == true),
      true,
    );
    await player.pause();
    await playing;
    player.dispose();
  });

  test('file write failure prevents playback instead of pretending startup is ready', () async {
    final parentFile = await File('${temp.path}/not-a-directory')
        .writeAsString('x');
    final b = book();
    final speech = LessonSpeech();
    final delegate = BufferTranslator();
    final settings = TranslationSettings();
    await settings.update(provider: 'device', enabled: true);
    final player = ReadingPlayer(
      b,
      speech,
      () async {},
      translationSettings: settings,
      translator: CachedParagraphTranslator(
        delegate,
        b.id,
        directory: Directory(parentFile.path),
      ),
    );
    final playing = player.play();
    await waitFor(() => delegate.requests.length == 1);
    delegate.requests[0].complete();
    await playing;
    expect(speech.spoken, isEmpty);
    expect(player.error, isNotNull);
    expect(player.playing, false);
    player.dispose();
  });
}
