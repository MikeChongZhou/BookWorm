import 'dart:async';

import '../diagnostics/app_log.dart';
import '../models/local_book.dart';
import 'paragraph_lesson.dart';
import 'translation_trace.dart';

class ReadingParagraph {
  final int section, start, end;
  final String original, chapter;
  const ReadingParagraph(
    this.section,
    this.start,
    this.end,
    this.original,
    this.chapter,
  );
}

/// Shared slicing keeps the reader, startup buffer and lookahead aligned.
int translationParagraphEnd(String text, int start, int limit) {
  var end = text.indexOf('\n', start);
  if (end < 0) end = text.length;
  if (end - start > limit) {
    end = start + limit;
    final cut = text.lastIndexOf(RegExp(r'[。！？；.!?\n]'), end - 1);
    if (cut > start + 30) end = cut + 1;
    final unit = text.codeUnitAt(end - 1);
    if (unit >= 0xd800 && unit <= 0xdbff) end--;
  }
  return end;
}

List<ReadingParagraph> readingParagraphs(
  LocalBook book,
  int section,
  int offset, {
  required int count,
  required bool stopAtSection,
}) {
  final result = <ReadingParagraph>[];
  while (section < book.sections.length && result.length < count) {
    final chapter = book.sections[section];
    if (offset >= chapter.text.length) {
      if (stopAtSection) break;
      section++;
      offset = 0;
      continue;
    }
    final end = translationParagraphEnd(chapter.text, offset, 3000);
    final text = chapter.text.substring(offset, end);
    if (text.trim().isNotEmpty) {
      result.add(ReadingParagraph(section, offset, end, text, chapter.title));
    }
    offset = end < chapter.text.length && chapter.text[end] == '\n'
        ? end + 1
        : end;
  }
  return result;
}

class _BufferedJob {
  final ReadingParagraph paragraph;
  final String target, key;
  final bool background;
  final int epoch;
  final done = Completer<ParagraphLesson>();
  _BufferedJob(
    this.paragraph,
    this.target,
    this.background,
    this.key,
    this.epoch,
  ) {
    // Background lookahead may not yet have a foreground listener.
    done.future.then<void>((_) {}, onError: (Object _, StackTrace _) {});
  }
}

/// A single serialized inference queue. Playback only consumes durable results;
/// ahead generation never touches the book's progress or speech engine.
class OfflineReadingBuffer {
  OfflineReadingBuffer(this.book, this.translator);
  final LocalBook book;
  final ParagraphTranslator translator;
  final Map<String, _BufferedJob> _jobs = {};
  final List<_BufferedJob> _queue = [];
  bool _running = false;
  int _epoch = 0;

  String _key(ReadingParagraph p, String target, bool background) =>
      '${p.section}:${p.start}:${p.end}:$target:$background';

  Future<ParagraphLesson> ensure(
    ReadingParagraph paragraph,
    String target,
    bool background, {
    bool priority = true,
  }) {
    final key = _key(paragraph, target, background);
    final previous = _jobs[key];
    if (previous != null) {
      if (priority && _queue.remove(previous)) _queue.insert(0, previous);
      return previous.done.future;
    }
    final job = _BufferedJob(paragraph, target, background, key, _epoch);
    _jobs[key] = job;
    if (priority) {
      _queue.insert(0, job);
    } else {
      _queue.add(job);
    }
    unawaited(_drain());
    return job.done.future;
  }

  Future<void> warmUp(
    List<ReadingParagraph> paragraphs,
    String target,
    bool background,
    void Function(int, int) progress,
  ) async {
    final epoch = _epoch;
    var ready = 0;
    progress(ready, paragraphs.length);
    for (final paragraph in paragraphs) {
      if (epoch != _epoch) throw StateError('离线翻译准备已取消');
      await ensure(paragraph, target, background);
      if (epoch != _epoch) throw StateError('离线翻译准备已取消');
      progress(++ready, paragraphs.length);
    }
  }

  void lookAhead(
    List<ReadingParagraph> paragraphs,
    String target,
    bool background,
  ) {
    final wanted = {for (final p in paragraphs) _key(p, target, background)};
    _queue.removeWhere((job) {
      if (wanted.contains(job.key)) return false;
      if (!job.done.isCompleted) {
        job.done.completeError(StateError('离线翻译预取窗口已变化'));
      }
      if (identical(_jobs[job.key], job)) _jobs.remove(job.key);
      return true;
    });
    // Keep at most the reading window in RAM; completed records live on disk.
    _jobs.removeWhere(
      (key, job) => job.done.isCompleted && !wanted.contains(key),
    );
    for (final paragraph in paragraphs) {
      ensure(
        paragraph,
        target,
        background,
        priority: false,
      ).then<void>((_) {}, onError: (Object _, StackTrace _) {});
    }
  }

  Future<void> _drain() async {
    if (_running) return;
    _running = true;
    try {
      while (_queue.isNotEmpty) {
        final job = _queue.removeAt(0);
        if (job.epoch != _epoch || job.done.isCompleted) continue;
        final position = TranslationPosition.inBook(
          book,
          job.paragraph.section,
          job.paragraph.start,
          job.paragraph.end,
        );
        try {
          final lesson = await TranslationTrace.at(
            position,
            () => translator.translate(
              original: job.paragraph.original,
              targetLanguage: job.target,
              bookTitle: book.title,
              chapterTitle: job.paragraph.chapter,
              includeBackground: job.background,
            ),
          );
          if (job.epoch != _epoch || job.done.isCompleted) continue;
          if (translator is DurableParagraphTranslator) {
            await (translator as DurableParagraphTranslator)
                .flushTranslations();
          }
          if (job.epoch != _epoch || job.done.isCompleted) continue;
          job.done.complete(lesson);
          AppLog.instance.record(
            'translation',
            'offlineBufferReady',
            fields: {'background': job.background, ...position.fields},
          );
        } catch (e, s) {
          if (!job.done.isCompleted) job.done.completeError(e, s);
          if (identical(_jobs[job.key], job)) _jobs.remove(job.key);
          if (job.epoch == _epoch) {
            AppLog.instance.record(
              'translation',
              'offlineBufferFailed',
              fields: {'type': e.runtimeType.toString(), ...position.fields},
            );
          }
        }
      }
    } finally {
      _running = false;
    }
  }

  /// Caller cancels the translator too. These futures settle immediately even
  /// when native cancellation still needs time to finish its cleanup.
  void cancel() {
    _epoch++;
    for (final job in _jobs.values) {
      if (!job.done.isCompleted) {
        job.done.completeError(StateError('离线翻译准备已取消'));
      }
    }
    _jobs.clear();
    _queue.clear();
  }
}
