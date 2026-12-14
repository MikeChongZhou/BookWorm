import 'dart:async';
import 'dart:convert';

import 'package:crypto/crypto.dart';

import '../models/local_book.dart';
import 'paragraph_lesson.dart';

/// Numeric positions only. No book/chapter titles or source text enter logs.
class TranslationPosition {
  final String bookRef;
  final int chapterIndex, paragraphIndex, startOffset, endOffset;
  const TranslationPosition(
    this.bookRef,
    this.chapterIndex,
    this.paragraphIndex,
    this.startOffset,
    this.endOffset,
  );

  factory TranslationPosition.inBook(
    LocalBook book,
    int section,
    int start,
    int end,
  ) {
    final text = book.sections[section].text;
    final previousBreak = start == 0 ? -1 : text.lastIndexOf('\n', start - 1);
    final preceding = previousBreak < 0
        ? ''
        : text.substring(0, previousBreak + 1);
    final paragraph =
        preceding.split('\n').where((s) => s.trim().isNotEmpty).length + 1;
    return TranslationPosition(
      sha256.convert(utf8.encode(book.id)).toString().substring(0, 16),
      section + 1,
      paragraph,
      start,
      end,
    );
  }
  Map<String, Object?> get fields => {
    'bookRef': bookRef,
    'chapterIndex': chapterIndex,
    'paragraphIndex': paragraphIndex,
    'startOffset': startOffset,
    'endOffset': endOffset,
  };
}

/// Per-invocation async context survives cache/delegate wrappers. A prefetch
/// queue must bind the position when draining EACH job, never from the cursor.
class TranslationTrace {
  static final _positionKey = Object(), _cancelKey = Object();
  static TranslationPosition? get position =>
      Zone.current[_positionKey] as TranslationPosition?;
  static String get cancelSource =>
      Zone.current[_cancelKey] as String? ?? 'unspecified';
  static T at<T>(TranslationPosition position, T Function() action) =>
      runZoned(action, zoneValues: {_positionKey: position});
  static void cancel(TranslationCancellation translator, String source) =>
      runZoned(translator.cancelPending, zoneValues: {_cancelKey: source});
}
