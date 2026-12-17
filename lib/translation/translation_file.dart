import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path_provider/path_provider.dart';

import '../diagnostics/app_log.dart';
import 'paragraph_lesson.dart';
import 'translation_protocol.dart';

/// One append-only translation file per book. Incomplete final records are
/// ignored; preceding records survive an interrupted write.
class TranslationFile {
  static final changes = StreamController<String>.broadcast();
  static final availability = StreamController<(String, bool)>.broadcast();
  static String filename(String id) =>
      '${sha256.convert(utf8.encode(id))}.translations.jsonl';
  static final Map<String, Future<TranslationFile>> _open = {};
  static Future<Directory> defaultDirectory() async => Directory(
    '${(await getApplicationSupportDirectory()).path}/translations',
  );
  static Future<TranslationFile> open(
    String bookId, {
    Directory? directory,
  }) async {
    final root = directory ?? await defaultDirectory();
    final file = File('${root.path}/${filename(bookId)}');
    return _open.putIfAbsent(file.path, () async {
      final cache = TranslationFile._(bookId, file);
      final backup = File('${file.path}.bak');
      if (!await file.exists() && await backup.exists()) {
        await backup.copy(file.path);
      }
      if (await file.exists()) {
        try {
          await for (final line
              in file
                  .openRead()
                  .transform(const Utf8Decoder(allowMalformed: true))
                  .transform(const LineSplitter())) {
            try {
              cache._accept(jsonDecode(line));
            } catch (_) {
              /* damaged record */
            }
          }
        } catch (_) {
          /* Available records remain usable. */
        }
      }
      return cache;
    });
  }

  final String bookId;
  final File file;
  final Map<String, Map<String, dynamic>> entries = {};
  Future<void> _writes = Future.value();
  TranslationFile._(this.bookId, this.file);
  static String key(
    String original,
    String target,
    String book,
    String chapter,
  ) => sha256
      .convert(
        utf8.encode(
          jsonEncode([
            1,
            original,
            target.replaceAll('_', '-').toLowerCase(),
            book,
            chapter,
          ]),
        ),
      )
      .toString();

  bool _accept(dynamic value) {
    if (value is! Map ||
        value['schema'] != 1 ||
        value['bookId'] != bookId ||
        value['key'] is! String ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(value['key']) ||
        value['translation'] is! String ||
        (value['translation'] as String).trim().isEmpty ||
        (value['translation'] as String).length > 30000 ||
        value['background'] is! String ||
        (value['background'] as String).length > 12000 ||
        value['sourceLanguage'] is! String ||
        !RegExp(r'^[a-z]{2,3}(?:-[A-Za-z0-9]{2,8})*$')
            .hasMatch(value['sourceLanguage']) ||
        value['backgroundGenerated'] is! bool) {
      return false;
    }
    final row = <String, dynamic>{
      for (final key in [
        'schema',
        'bookId',
        'key',
        'translation',
        'background',
        'sourceLanguage',
        'backgroundGenerated',
      ])
        key: value[key],
    };
    entries[row['key']] = row;
    return true;
  }

  ParagraphLesson? read(String key) {
    final row = entries[key];
    if (row == null) return null;
    return ParagraphLesson(
      translation: row['translation'],
      background: row['background'],
      sourceLanguage: row['sourceLanguage'],
      backgroundGenerated: row['backgroundGenerated'],
    );
  }

  void save(
    String key,
    ParagraphLesson lesson, {
    required bool backgroundGenerated,
  }) {
    append({
      'schema': 1,
      'bookId': bookId,
      'key': key,
      'translation': lesson.translation,
      'background': lesson.background,
      'sourceLanguage': lesson.sourceLanguage,
      'backgroundGenerated': backgroundGenerated,
    });
  }

  int _revision = 0;
  int get revision => _revision;
  final Map<String, int> _epochs = {};
  File _marker(String provider) =>
      File('${file.path}.${sha256.convert(utf8.encode(provider))}.reset');

  Future<int> epoch(String provider) async {
    final existing = _epochs[provider];
    if (existing != null) return existing;
    final marker = _marker(provider);
    final value = await marker.exists()
        ? int.parse(await marker.readAsString())
        : 0;
    return _epochs.putIfAbsent(provider, () => value);
  }

  Future<void> _recordEpoch(String provider, int value) async {
    await _marker(provider).writeAsString('$value', flush: true);
    _epochs[provider] = value;
  }

  // The generation survives restarts. Older snapshots cannot revive a deletion.
  Future<void> deleteLocal({required String provider, int? remoteEpoch}) {
    _revision++;
    final previous = snapshot();
    entries.clear();
    _writes = _writes.catchError((_) {}).then((_) async {
      try {
        final prior = await epoch(provider);
        final now = DateTime.now().microsecondsSinceEpoch;
        final value = remoteEpoch ?? (now > prior ? now : prior + 1);
        await file.parent.create(recursive: true);
        for (final candidate in [
          File('${file.path}.bak'),
          File('${file.path}.tmp'),
        ]) {
          if (await candidate.exists()) await candidate.delete();
        }
        await _recordEpoch(provider, value);
        try {
          if (await file.exists()) await file.delete();
        } catch (_) {
          await _recordEpoch(provider, prior);
          rethrow;
        }
        availability.add((file.path, false));
      } catch (_) {
        for (final row in previous) {
          entries.putIfAbsent(row['key'] as String, () => row);
        }
        rethrow;
      }
    });
    return _writes;
  }

  void append(Map<String, dynamic> row) {
    if (!_accept(row)) return;
    final record = Map<String, dynamic>.from(entries[row['key']]!);
    _writes = _writes.catchError((_) {}).then((_) async {
      await file.parent.create(recursive: true);
      // Leading newline isolates a truncated prior record from this one.
      await file.writeAsString(
        '\n${jsonEncode(record)}\n',
        mode: FileMode.append,
        flush: true,
      );
      availability.add((file.path, true));
      changes.add(bookId);
    });
    unawaited(
      _writes.catchError((Object _) {
        AppLog.instance.record('translation', 'cache_write_failed');
      }),
    );
  }

  Future<void> replace(
    List<dynamic> rows, {
    String? provider,
    int? remoteEpoch,
  }) async {
    // Validate into an independent snapshot before replacing anything local.
    final incoming = TranslationFile._(bookId, file);
    for (final row in rows) {
      if (!incoming._accept(row)) throw const FormatException('翻译文件记录无效');
    }
    if (remoteEpoch != null) _revision++;
    entries
      ..clear()
      ..addAll(incoming.entries);
    _writes = _writes.catchError((_) {}).then((_) async {
      await file.parent.create(recursive: true);
      final temporary = File('${file.path}.tmp');
      await temporary.writeAsString(
        '${incoming.snapshot().map(jsonEncode).join('\n')}\n',
        flush: true,
      );
      // The old file remains recoverable until the new snapshot is installed.
      final backup = File('${file.path}.bak');
      if (await file.exists()) await file.copy(backup.path);
      if (Platform.isWindows && await file.exists()) await file.delete();
      try {
        await temporary.rename(file.path);
      } catch (_) {
        if (await backup.exists()) await backup.copy(file.path);
        rethrow;
      }
      if (remoteEpoch != null) await _recordEpoch(provider!, remoteEpoch);
      if (await backup.exists()) await backup.delete();
      availability.add((file.path, true));
    });
    await _writes;
  }

  Future<void> flush() => _writes;
  List<Map<String, dynamic>> snapshot() =>
      entries.values.map((row) => Map<String, dynamic>.from(row)).toList();
}

class CachedParagraphTranslator
    implements
        ParagraphTranslator,
        TranslationCancellation,
        DurableParagraphTranslator {
  final ParagraphTranslator delegate;
  int _generation = 0;
  final String bookId;
  final Directory? directory;
  CachedParagraphTranslator(this.delegate, this.bookId, {this.directory});
  @override
  Future<void> flushTranslations() async {
    final cache = await TranslationFile.open(bookId, directory: directory);
    await cache.flush();
  }

  @override
  void cancelPending() {
    _generation++;
    if (delegate is TranslationCancellation) {
      (delegate as TranslationCancellation).cancelPending();
    }
  }

  @override
  Future<ParagraphLesson> translate({
    required String original,
    required String targetLanguage,
    required String bookTitle,
    required String chapterTitle,
    required bool includeBackground,
  }) async {
    final generation = _generation;
    TranslationFile? cache;
    try {
      cache = await TranslationFile.open(bookId, directory: directory);
    } catch (_) {
      AppLog.instance.record('translation', 'cache_read_failed');
    }
    final key = TranslationFile.key(
      original,
      targetLanguage,
      bookTitle,
      chapterTitle,
    );
    final cached = cache?.read(key);
    final previous =
        cached != null &&
            !clearlyWrongTranslationLanguage(cached.translation, targetLanguage)
        ? cached
        : null;
    if (previous != null &&
        (!includeBackground || previous.backgroundAvailable)) {
      return previous;
    }
    if (generation != _generation) throw StateError('翻译请求已取消');
    final revision = cache?.revision;
    final result = await delegate.translate(
      original: original,
      targetLanguage: targetLanguage,
      bookTitle: bookTitle,
      chapterTitle: chapterTitle,
      includeBackground: includeBackground,
    );
    if (revision != cache?.revision || generation != _generation) {
      throw StateError('翻译请求已取消');
    }
    final value = ParagraphLesson(
      translation: previous?.translation ?? result.translation,
      background: includeBackground
          ? result.background
          : previous?.background ?? result.background,
      sourceLanguage: previous?.sourceLanguage ?? result.sourceLanguage,
      backgroundGenerated:
          includeBackground ||
          result.backgroundAvailable ||
          (previous?.backgroundAvailable ?? false),
    );
    cache?.save(key, value, backgroundGenerated: value.backgroundAvailable);
    return value;
  }
}
