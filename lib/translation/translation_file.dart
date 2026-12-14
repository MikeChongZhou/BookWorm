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
  static final Map<String, Future<TranslationFile>> _open = {};
  static Future<Directory> defaultDirectory() async => Directory(
    '${(await getApplicationSupportDirectory()).path}/translations',
  );
  static Future<TranslationFile> open(
    String bookId, {
    Directory? directory,
  }) async {
    final root = directory ?? await defaultDirectory();
    final file = File(
      '${root.path}/${sha256.convert(utf8.encode(bookId))}.translations.jsonl',
    );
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
      changes.add(bookId);
    });
    unawaited(
      _writes.catchError((Object _) {
        AppLog.instance.record('translation', 'cache_write_failed');
      }),
    );
  }

  Future<void> replace(List<dynamic> rows) async {
    // Validate into an independent snapshot before replacing anything local.
    final incoming = TranslationFile._(bookId, file);
    for (final row in rows) {
      if (!incoming._accept(row)) throw const FormatException('翻译文件记录无效');
    }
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
      if (await backup.exists()) await backup.delete();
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
    final result = await delegate.translate(
      original: original,
      targetLanguage: targetLanguage,
      bookTitle: bookTitle,
      chapterTitle: chapterTitle,
      includeBackground: includeBackground,
    );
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
