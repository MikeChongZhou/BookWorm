import 'package:flutter_test/flutter_test.dart';
import 'package:yuejian/models/local_book.dart';
import 'package:yuejian/translation/translation_trace.dart';

void main() {
  test(
    'positions use chapter and nonempty source paragraphs, not split chunks',
    () {
      final book = LocalBook(
        id: 'private-book-title',
        title: 'Private title',
        author: '',
        format: 'txt',
        sections: [
          const BookSection('Private chapter', '\n第一段。\n\n第二段😀接续。\n第三段。'),
        ],
      );
      final text = book.sections.first.text;
      final start = text.indexOf('第二段');
      final position = TranslationPosition.inBook(
        book,
        0,
        start,
        text.indexOf('\n', start),
      );
      final continuation = TranslationPosition.inBook(
        book,
        0,
        start + 4,
        start + 5,
      );
      expect(position.chapterIndex, 1);
      expect(position.paragraphIndex, 2);
      expect(continuation.paragraphIndex, 2);
      expect(position.startOffset, start);
      expect(position.bookRef, matches(RegExp(r'^[a-f0-9]{16}$')));
      expect(position.fields.toString(), isNot(contains('Private')));
      expect(position.fields.toString(), isNot(contains('private-book-title')));
    },
  );
}
