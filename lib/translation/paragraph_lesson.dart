/// A model result is kept separate from the source book and reading position.
class ParagraphLesson {
  final String translation;
  final String background;
  final String sourceLanguage;
  final bool backgroundGenerated;
  bool get backgroundAvailable => backgroundGenerated || background.isNotEmpty;
  const ParagraphLesson({
    required this.translation,
    this.background = '',
    this.sourceLanguage = 'en',
    this.backgroundGenerated = false,
  });
}

abstract interface class ParagraphTranslator {
  Future<ParagraphLesson> translate({
    required String original,
    required String targetLanguage,
    required String bookTitle,
    required String chapterTitle,
    required bool includeBackground,
  });
}

abstract interface class TranslationCancellation {
  void cancelPending();
}

/// Signals completion of actual translation-file writes, not just RAM caching.
abstract interface class DurableParagraphTranslator {
  Future<void> flushTranslations();
}
