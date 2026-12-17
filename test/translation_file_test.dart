import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yuejian/translation/translation_file.dart';
import 'package:yuejian/translation/paragraph_lesson.dart';
import 'package:yuejian/audio/speech_preferences.dart';
import 'package:yuejian/cloud/translation_sync.dart';
import 'package:yuejian/storage/local_library.dart';
import 'package:yuejian/importing/book_importer.dart';
import 'package:yuejian/cloud/library_sync.dart';
import 'package:yuejian/cloud/native_icloud_provider.dart';

import 'cloud_transfer_test.dart' show TransferCloud;

class CounterTranslator implements ParagraphTranslator {
  int calls = 0;
  bool fail = false;
  @override
  Future<ParagraphLesson> translate({
    required String original,
    required String targetLanguage,
    required String bookTitle,
    required String chapterTitle,
    required bool includeBackground,
  }) async {
    if (fail) throw StateError('AI should not be called');
    calls++;
    return ParagraphLesson(
      translation: targetLanguage == 'en' ? 'Translation $calls' : '译文 $calls',
      background: includeBackground ? '背景' : '',
    );
  }
}

Future<ParagraphLesson> lesson(
  ParagraphTranslator translator, {
  bool background = true,
  String original = '原文',
  String target = 'en',
}) => translator.translate(
  original: original,
  targetLanguage: target,
  bookTitle: '书',
  chapterTitle: '章',
  includeBackground: background,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory temp;
  const bookId =
      'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa';
  setUp(() async {
    temp = await Directory.systemTemp.createTemp('bookworm-translation-files-');
    SharedPreferences.setMockInitialValues({});
  });
  tearDown(() => temp.delete(recursive: true));

  test(
    'delete clears cloud and ahead device, then regenerates from scratch',
    () async {
      final cloud = TransferCloud();
      final a = TranslationSync(temp, 'A');
      final other = Directory('${temp.path}/other');
      final b = TranslationSync(other, 'B');
      final source = CounterTranslator();
      final translator = CachedParagraphTranslator(
        source,
        bookId,
        directory: temp,
      );
      await lesson(translator);
      final local = await TranslationFile.open(bookId, directory: temp);
      await a.upload(cloud, bookId);
      await b.sync(cloud, cloud.files.keys.toSet(), [bookId], upload: false);
      final peer = await TranslationFile.open(bookId, directory: other);
      expect(peer.entries, isNotEmpty);
      await local.deleteLocal(provider: cloud.name);
      expect(await local.file.exists(), isFalse);
      expect(local.entries, isEmpty);
      await a.sync(cloud, cloud.files.keys.toSet(), [bookId], upload: false);
      expect(local.entries, isEmpty);
      await a.upload(cloud, bookId);
      final manifest = jsonDecode(
        utf8.decode(cloud.files['translation-$bookId.manifest']!),
      );
      expect(manifest['size'], 0);
      expect(manifest['parts'], isEmpty);
      await b.upload(cloud, bookId, position: {'offset': 999});
      expect(peer.entries, isEmpty);
      expect(await peer.file.exists(), isFalse);
      expect((await lesson(translator)).translation, 'Translation 2');
      await a.upload(cloud, bookId);
      await b.sync(cloud, cloud.files.keys.toSet(), [bookId], upload: false);
      expect(peer.entries.values.single['translation'], 'Translation 2');
    },
  );

  test('English target repairs a cached Chinese paraphrase while preserving valid cache reuse', () async {
    final cache = await TranslationFile.open(bookId, directory: temp);
    final key = TranslationFile.key('原文', 'en', '书', '章');
    cache.save(
      key,
      const ParagraphLesson(
        translation: '这是一段错误的中文释义。',
        background: 'English background.',
      ),
      backgroundGenerated: true,
    );
    final source = CounterTranslator();
    final translator = CachedParagraphTranslator(
      source,
      bookId,
      directory: temp,
    );
    final repaired = await lesson(translator);
    expect(repaired.translation, 'Translation 1');
    expect(source.calls, 1);
    expect((await lesson(translator)).translation, 'Translation 1');
    expect(source.calls, 1);
    await translator.flushTranslations();
    expect(cache.read(key)?.translation, 'Translation 1');
  });

  test('per-book file is durable, target/text sensitive, and independent of model service', () async {
    final delegate = CounterTranslator();
    final translator = CachedParagraphTranslator(
      delegate,
      bookId,
      directory: temp,
    );
    final first = await lesson(translator);
    expect((await lesson(translator)).translation, first.translation);
    expect(delegate.calls, 1);
    final file = await TranslationFile.open(bookId, directory: temp);
    await file.flush();
    expect(await file.file.readAsString(), contains('Translation'));
    final otherService = CounterTranslator()..fail = true;
    expect(
      (await lesson(
        CachedParagraphTranslator(otherService, bookId, directory: temp),
      )).background,
      '背景',
    );
    // Reopening from disk through a fresh path simulates another app session.
    final fresh = Directory('${temp.path}/reopened')..createSync();
    await file.file.copy('${fresh.path}/${file.file.uri.pathSegments.last}');
    expect(
      (await lesson(
        CachedParagraphTranslator(otherService, bookId, directory: fresh),
      )).translation,
      first.translation,
    );
    await lesson(translator, target: 'zh');
    await lesson(translator, original: '不同原文');
    expect(delegate.calls, 3);
    await file.flush();
  });

  test('background enrichment preserves translation and empty completed context is cached', () async {
    final source = CounterTranslator();
    final translator = CachedParagraphTranslator(
      source,
      bookId,
      directory: temp,
    );
    final initial = await lesson(translator, background: false);
    final enriched = await lesson(translator);
    expect(enriched.translation, initial.translation);
    expect(enriched.background, '背景');
    await lesson(translator);
    expect(source.calls, 2);
    final cache = await TranslationFile.open(bookId, directory: temp);
    final key = TranslationFile.key('empty', 'en', '书', '章');
    cache.save(
      key,
      const ParagraphLesson(
        translation: 'Translation',
        backgroundGenerated: true,
      ),
      backgroundGenerated: true,
    );
    source.fail = true;
    expect((await lesson(translator, original: 'empty')).background, isEmpty);
    await cache.flush();
  });

  test(
    'corrupt trailing record does not discard earlier or subsequent records',
    () async {
      final digest = sha256.convert(utf8.encode(bookId));
      final file = File('${temp.path}/$digest.translations.jsonl');
      final row = {
        'schema': 1,
        'bookId': bookId,
        'key': TranslationFile.key('原文', 'en', '书', '章'),
        'translation': '已保存',
        'background': '',
        'sourceLanguage': 'zh',
        'backgroundGenerated': false,
      };
      await file.writeAsString('${jsonEncode(row)}\n{"broken":');
      final cache = await TranslationFile.open(bookId, directory: temp);
      expect(cache.read(row['key'] as String)?.translation, '已保存');
      cache.save(
        TranslationFile.key('next', 'en', '书', '章'),
        const ParagraphLesson(translation: '下一段'),
        backgroundGenerated: false,
      );
      await cache.flush();
      final restored = Directory('${temp.path}/restored')..createSync();
      await file.copy('${restored.path}/${file.uri.pathSegments.last}');
      expect(
        (await TranslationFile.open(
          bookId,
          directory: restored,
        )).entries.length,
        2,
      );
    },
  );

  test('faster reading progress replaces the entire translation file without merging', () async {
    final cloud = TransferCloud();
    final a = Directory('${temp.path}/a'),
        b = Directory('${temp.path}/b'),
        c = Directory('${temp.path}/c');
    final cacheA = await TranslationFile.open(bookId, directory: a);
    final cacheB = await TranslationFile.open(bookId, directory: b);
    cacheA.save(
      TranslationFile.key('原文', 'en', '书', '章'),
      const ParagraphLesson(translation: '译文 A'),
      backgroundGenerated: false,
    );
    cacheA.save(
      TranslationFile.key('slow-only', 'en', '书', '章'),
      const ParagraphLesson(translation: '较慢设备独有内容'),
      backgroundGenerated: false,
    );
    cacheB.save(
      TranslationFile.key('原文', 'en', '书', '章'),
      const ParagraphLesson(translation: '译文 B', background: '背景'),
      backgroundGenerated: true,
    );
    cacheB.save(
      TranslationFile.key('另一段', 'en', '书', '章'),
      const ParagraphLesson(translation: '另一译文'),
      backgroundGenerated: false,
    );
    await TranslationSync(
      a,
      'A',
    ).upload(cloud, bookId, position: {'section': 0, 'offset': 5});
    await TranslationSync(
      b,
      'B',
    ).upload(cloud, bookId, position: {'section': 0, 'offset': 10});
    final keys = cloud.files.keys.toSet();
    await TranslationSync(a, 'A').sync(
      cloud,
      keys,
      [bookId],
      positions: {
        bookId: {'section': 0, 'offset': 5},
      },
    );
    await TranslationSync(c, 'C').sync(cloud, keys, [bookId], upload: false);
    final source = CounterTranslator()..fail = true;
    final cached = await lesson(
      CachedParagraphTranslator(source, bookId, directory: c),
    );
    expect(cached.background, '背景');
    expect(
      (await TranslationFile.open(bookId, directory: c)).entries.length,
      2,
    );
    expect(
      cacheA.read(TranslationFile.key('原文', 'en', '书', '章'))?.background,
      '背景',
    );
    expect(
      cacheA.read(TranslationFile.key('slow-only', 'en', '书', '章')),
      isNull,
    );
    expect(
      cloud.files.keys.where(TranslationSync.manifestPattern.hasMatch).length,
      1,
    );
    expect(
      cloud.files.values.every(
        (bytes) => bytes.length <= TranslationSync.partSize,
      ),
      true,
    );
    await Future.wait([
      cacheA.flush(),
      cacheB.flush(),
      (await TranslationFile.open(bookId, directory: c)).flush(),
    ]);
  });

  test(
    'failed immutable-part upload never publishes a translation manifest',
    () async {
      final cache = await TranslationFile.open(bookId, directory: temp);
      cache.save(
        TranslationFile.key('原文', 'en', '书', '章'),
        const ParagraphLesson(translation: '译文'),
        backgroundGenerated: false,
      );
      final cloud = _FailingCloud();
      await expectLater(
        TranslationSync(temp, 'failed').upload(cloud, bookId),
        throwsStateError,
      );
      expect(
        cloud.files.keys.where(TranslationSync.manifestPattern.hasMatch),
        isEmpty,
      );
      await cache.flush();
    },
  );

  test(
    'iCloud filename validation permits only bounded translation identities',
    () {
      expect(
        NativeICloudProvider.validKey('translation-$bookId.manifest'),
        true,
      );
      expect(
        NativeICloudProvider.validKey('translation-part-$bookId.bin'),
        true,
      );
      expect(
        NativeICloudProvider.validKey('../translation-$bookId.manifest'),
        false,
      );
      expect(
        NativeICloudProvider.validKey('translation-$bookId-invalid.manifest'),
        false,
      );
    },
  );

  test(
    'saved records notify the background queue only after local persistence',
    () async {
      final cache = await TranslationFile.open(bookId, directory: temp);
      final changed = TranslationFile.changes.stream.firstWhere(
        (id) => id == bookId,
      );
      cache.save(
        TranslationFile.key('event', 'en', '书', '章'),
        const ParagraphLesson(translation: '译文'),
        backgroundGenerated: false,
      );
      await changed;
      expect(await cache.file.readAsString(), contains('译文'));
      await cache.flush();
    },
  );

  test(
    'whole-file overwrite reuses already uploaded transport parts',
    () async {
      final cloud = TransferCloud();
      final cache = await TranslationFile.open(bookId, directory: temp);
      for (var i = 0; i < 12; i++) {
        cache.save(
          TranslationFile.key('paragraph $i', 'en', '书', '章'),
          ParagraphLesson(translation: '译' * 15000),
          backgroundGenerated: false,
        );
      }
      final sync = TranslationSync(temp, 'reuse');
      await sync.upload(cloud, bookId);
      final previous = Map<String, int>.from(cloud.writes);
      await sync.upload(cloud, bookId);
      for (final key in previous.keys.where((key) => key.endsWith('.bin'))) {
        expect(cloud.writes[key], previous[key]);
      }
      cache.save(
        TranslationFile.key('another', 'en', '书', '章'),
        const ParagraphLesson(translation: '新译文'),
        backgroundGenerated: false,
      );
      await sync.upload(cloud, bookId);
      final stableParts = previous.keys.where((key) => key.endsWith('.bin'));
      expect(stableParts.length, greaterThan(1));
      for (final key in stableParts) {
        expect(cloud.writes[key], previous[key]);
      }
      await cache.flush();
    },
  );

  test(
    'corrupt remote translation parts cannot replace local cached text',
    () async {
      final source = Directory('${temp.path}/source'),
          target = Directory('${temp.path}/target');
      final cache = await TranslationFile.open(bookId, directory: source);
      cache.save(
        TranslationFile.key('原文', 'en', '书', '章'),
        const ParagraphLesson(translation: '译文'),
        backgroundGenerated: false,
      );
      final cloud = TransferCloud();
      await TranslationSync(source, 'sender').upload(cloud, bookId);
      final part = cloud.files.keys.firstWhere((key) => key.endsWith('.bin'));
      cloud.files[part]![0] ^= 1;
      await expectLater(
        TranslationSync(
          target,
          'receiver',
        ).sync(cloud, cloud.files.keys.toSet(), [bookId]),
        throwsA(isA<Exception>()),
      );
      expect(
        (await TranslationFile.open(bookId, directory: target)).entries,
        isEmpty,
      );
      await cache.flush();
    },
  );

  test('voice choice persists per engine and per language', () async {
    final voices = SpeechPreferences();
    await voices.select('system', {'name': 'Chinese', 'locale': 'zh-CN'});
    await voices.select('system', {'name': 'English', 'locale': 'en-US'});
    await voices.select('kokoro', {
      'identifier': '3',
      'name': 'Kokoro',
      'locale': 'zh-CN',
    });
    final restored = SpeechPreferences();
    await restored.load();
    expect(restored.selected('system', 'zh-Hans')?['name'], 'Chinese');
    expect(restored.selected('system', 'en-GB')?['name'], 'English');
    expect(restored.selected('kokoro')?['identifier'], '3');
    expect(restored.selected('melo'), isNull);
  });

  test(
    'full sync chooses translation direction before merging reading progress',
    () async {
      final library = LocalLibrary(Directory('${temp.path}/reader/library'));
      final bytes = Uint8List.fromList(
        utf8.encode('abcdefghijklmnopqrstuvwxyz'),
      );
      final book = await BookImporter().parse('test.txt', bytes);
      await library.install(book, bytes);
      final local = await TranslationFile.open(
        book.id,
        directory: Directory('${library.root.parent.path}/translations'),
      );
      local.save(
        TranslationFile.key('原文', 'en', '书', '章'),
        const ParagraphLesson(translation: '慢端'),
        backgroundGenerated: false,
      );
      final remoteDir = Directory('${temp.path}/other');
      final remote = await TranslationFile.open(book.id, directory: remoteDir);
      remote.save(
        TranslationFile.key('原文', 'en', '书', '章'),
        const ParagraphLesson(translation: '快端'),
        backgroundGenerated: false,
      );
      final cloud = TransferCloud();
      await TranslationSync(remoteDir, 'other').upload(
        cloud,
        book.id,
        position: {'section': 0, 'offset': 10, 'audioOffsetMs': 0},
      );
      cloud.files['position-${book.id}-bbbb.json'] = Uint8List.fromList(
        utf8.encode(
          jsonEncode({...book.position(), 'device': 'bbbb', 'offset': 10}),
        ),
      );
      await LibrarySync(library, 'aaaa').run(cloud);
      expect(
        local.read(TranslationFile.key('原文', 'en', '书', '章'))?.translation,
        '快端',
      );
      expect((await library.load()).single.offset, 10);
      await Future.wait([local.flush(), remote.flush()]);
    },
  );

  test(
    'minute polling imports translation sidecar even when no new book exists',
    () async {
      final library = LocalLibrary(Directory('${temp.path}/reader/library'));
      final bytes = utf8.encode('已有书籍。');
      final book = await BookImporter().parse('test.txt', bytes);
      await library.install(book, bytes);
      final sourceDir = Directory('${temp.path}/source');
      final cache = await TranslationFile.open(book.id, directory: sourceDir);
      cache.save(
        TranslationFile.key('原文', 'en', '书', '章'),
        const ParagraphLesson(translation: '译文', background: '背景'),
        backgroundGenerated: true,
      );
      final cloud = TransferCloud();
      await TranslationSync(sourceDir, 'source').upload(cloud, book.id);
      final result = await LibrarySync(library, 'reader').pollNewBooks(cloud);
      expect(result.downloaded, 0);
      final target = await TranslationFile.open(
        book.id,
        directory: Directory('${library.root.parent.path}/translations'),
      );
      expect(target.entries.length, 1);
      await Future.wait([cache.flush(), target.flush()]);
    },
  );
}

class _FailingCloud extends TransferCloud {
  @override
  Future<void> write(String key, List<int> bytes) async =>
      throw StateError('offline');
}
