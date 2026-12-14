import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yuejian/downloads/book_catalog.dart';
import 'package:yuejian/downloads/custom_sources.dart';
import 'package:yuejian/downloads/public_catalog_policy.dart';
import 'package:yuejian/storage/local_library.dart';

CatalogBook entry(
  String title, {
  String id = 'item',
  List<String> subjects = const [],
}) => CatalogBook(
  id: id,
  title: title,
  author: '',
  source: '文硕阁',
  pageUrl: 'https://books.test/normal.epub',
  subjects: subjects,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  test(
    'known adult editions, traditional variants and renamed IDs are excluded',
    () {
      for (final title in [
        '金瓶梅词话',
        '新刻繡像批評金瓶梅',
        '肉蒲團',
        '繡榻野史',
        '龍陽逸史',
        'Fanny Hill',
        'The Romance of Lust',
        '色情小说选',
      ]) {
        expect(entry(title).allowed, false, reason: title);
      }
      expect(entry('重新命名的书', id: 'wenshuoge:11420').allowed, false);
      expect(
        PublicCatalogPolicy.allows(
          title: 'Book',
          url: 'https://books.test/%E8%82%89%E8%92%B2%E5%9C%98.epub',
        ),
        false,
      );
      expect(entry('New work', subjects: ['Erotic fiction']).allowed, false);
      expect(
        PublicCatalogPolicy.allows(
          title: 'Download',
          url: 'https://raw.githubusercontent.com/zhpelo/wenshuoge/main/ebookfiles/11420/a.epub',
        ),
        false,
      );
    },
  );

  test('ordinary fiction, medicine and incidental words stay available', () {
    for (final title in [
      '红楼梦',
      '道德经',
      '妇科学',
      '人体解剖学',
      'Pride and Prejudice',
      'The Pearl',
    ]) {
      expect(entry(title).allowed, true, reason: title);
    }
    for (final description in [
      '观察各种竹的形色情状',
      '本书强调戒色情，保精运气',
      '讨论禁止淫书的历史',
      '以男女艳情或别绪离愁为中心的词派',
    ]) {
      expect(
        PublicCatalogPolicy.allows(title: '古籍', description: description),
        true,
      );
    }
  });

  test('CSV adult metadata is filtered and ordinary rows remain', () {
    final csv =
        '编号,书名,副标题,作者,译者,简介,字数\n'
        '11420,金瓶梅,,作者,,简介,100\n'
        '999901,陌生书名,,作者,,一部色情小说,100\n'
        '4675,竹谱,,作者,,观察各种竹的形色情状,100\n'
        '2,道德经,,老子,,经典,100\n'
        '3,古籍,,作者,,研究"古代"史料,100\n';
    expect(parseWenshuoge(csv).map((b) => b.title), ['竹谱', '道德经', '古籍']);
  });

  test(
    'Standard and OPDS tags exclude new adult titles without losing pagination',
    () {
      final standard = parseStandardPage((
        '''<html><ol class="ebooks-list"><li about="/ebooks/a/safe"><span property="schema:name">Safe book</span></li><li about="/ebooks/a/other"><span property="schema:name">Other book</span><a href="/ebooks/subjects/erotica">Erotica</a></li></ol><a rel="next" href="/ebooks?page=2"/></html>''',
        'https://standardebooks.org/ebooks',
      ));
      expect(standard.$1.map((b) => b.title), ['Safe book']);
      expect(standard.$2, 'https://standardebooks.org/ebooks?page=2');
      final opds = discoverBooks((
        '''<feed><entry><title>Unfamiliar</title><category term="Erotic fiction"/><link type="application/epub+zip" href="/a.epub"/></entry><entry><title>Safe</title><link type="application/epub+zip" href="/b.epub"/></entry><link rel="next" href="?page=2"/></feed>''',
        'https://books.test/opds',
        'https://books.test/opds',
      ));
      expect(opds.$1.map((b) => b.title), ['Safe']);
      expect(opds.$2, contains('https://books.test/opds?page=2'));
      final html = discoverBooks((
        '<a href="/fanny-hill.epub">Download</a><a href="/normal.epub">Normal</a>',
        'https://books.test/list',
        'https://books.test/list',
      ));
      expect(html.$1.map((b) => b.title), ['Normal']);
    },
  );

  test(
    'legacy cached adult rows are removed on offline load and from disk',
    () async {
      final folder = await Directory.systemTemp.createTemp(
        'bookworm-clean-catalog-',
      );
      addTearDown(() => folder.delete(recursive: true));
      final file = File('${folder.path}/catalog.json');
      await file.writeAsString(
        jsonEncode([entry('金瓶梅').toJson(), entry('道德经', id: 'safe').toJson()]),
      );
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('catalog_scan_day', '2026-12-05');
      var requests = 0;
      final catalog = BookCatalog(
        directory: () async => folder,
        client: MockClient((_) async {
          requests++;
          return http.Response('', 503);
        }),
      );
      addTearDown(catalog.dispose);
      await catalog.load();
      expect(catalog.books.map((b) => b.title), ['道德经']);
      expect(requests, 0);
      expect(prefs.getString('catalog_scan_day'), isNull);
      expect(await file.readAsString(), isNot(contains('金瓶梅')));
      await catalog.refresh();
      expect(catalog.books.map((b) => b.title), ['道德经']);
      expect(catalog.error, isNotEmpty);
    },
  );

  test('manual preview cannot reintroduce adult entries; stale download is rejected', () async {
    final folder = await Directory.systemTemp.createTemp(
      'bookworm-catalog-guard-',
    );
    addTearDown(() => folder.delete(recursive: true));
    final catalog = BookCatalog(directory: () async => folder);
    addTearDown(catalog.dispose);
    await catalog.addSource('https://books.test/list', [
      entry('Fanny Hill'),
      entry('Safe', id: 'safe'),
    ]);
    expect(catalog.books.map((b) => b.title), ['Safe']);
    var imported = false;
    final libraryDir = Directory('${folder.path}/library');
    await catalog.download(
      entry('Fanny Hill'),
      LocalLibrary(libraryDir),
      (_) => imported = true,
    );
    expect(imported, false);
    expect(catalog.downloadStates['item'], '此书不在公共书库提供范围内');
    expect(await libraryDir.exists(), false);
    expect(
      encodeCatalog([entry('金瓶梅'), entry('Safe')]),
      isNot(contains('金瓶梅')),
    );
  });

  test('live directory snapshot retains ordinary works and removes reviewed titles', () {
    final parsed = parseWenshuoge(
      File(Platform.environment['BOOKWORM_CATALOG_SNAPSHOT']!)
          .readAsStringSync(),
    );
    expect(parsed.any((b) => b.id == 'wenshuoge:11420'), false);
    expect(parsed.any((b) => b.id == 'wenshuoge:10888'), false);
    expect(parsed.any((b) => b.id == 'wenshuoge:4675'), true);
    expect(parsed.any((b) => b.id == 'wenshuoge:7788'), true);
    expect(parsed.length, greaterThan(12000));
  }, skip: Platform.environment['BOOKWORM_CATALOG_SNAPSHOT'] == null);
}
