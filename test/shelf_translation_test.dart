import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yuejian/main.dart';
import 'package:yuejian/translation/translation_file.dart';
import 'package:yuejian/translation/paragraph_lesson.dart';

import 'reading_experience_test.dart' show FakeLibrary, sample;

void main() {
  testWidgets(
    'shelf translation menu cancels or deletes without removing book',
    (tester) async {
      SharedPreferences.setMockInitialValues({'bookworm_language': 'zh'});
      final book = sample()..locate(0, 3);
      late Directory root;
      late TranslationFile cache;
      await tester.runAsync(() async {
        root = await Directory.systemTemp.createTemp('shelf-cache');
        cache = await TranslationFile.open(
          book.id,
          directory: Directory('${root.path}/translations'),
        );
        cache.save(
          'a' * 64,
          const ParagraphLesson(translation: '译文', background: '背景'),
          backgroundGenerated: true,
        );
        await cache.flush();
      });
      addTearDown(() async {
        await root.delete(recursive: true);
      });
      await tester.pumpWidget(
        ReaderApp(
          library: FakeLibrary(book, Directory('${root.path}/BookWorm')),
          cloudProviders: const [],
        ),
      );
      await tester.pumpAndSettle();
      Future<void> settleIcon(bool visible) async {
        for (
          int i = 0;
          i < 60 &&
              (find.byIcon(Icons.translate).evaluate().isNotEmpty != visible);
          i++
        ) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 10)),
          );
          await tester.pump();
        }
        expect(
          find.byIcon(Icons.translate),
          visible ? findsOneWidget : findsNothing,
        );
      }

      await settleIcon(true);
      await tester.ensureVisible(find.byTooltip("书籍操作"));
      await tester.pumpAndSettle();
      for (final answer in ['取消', '删除翻译文件']) {
        await tester.tap(find.byTooltip('书籍操作'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('删除翻译文件'));
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsOneWidget);
        await tester.tap(find.text(answer));
        await tester.pumpAndSettle();
        await settleIcon(answer == '取消');
      }
      expect(cache.entries, isEmpty);
      expect(book.offset, 3);
      expect(find.text(book.title), findsWidgets);
      await tester.tap(find.byTooltip('书籍操作'));
      await tester.pumpAndSettle();
      expect(find.text('删除翻译文件'), findsNothing);
      await tester.pumpWidget(const SizedBox());
    },
  );
}
