import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:yuejian/cloud/cloud_provider.dart';
import 'package:yuejian/cloud/library_sync.dart';
import 'package:yuejian/cloud/progress_sync.dart';
import 'package:yuejian/cloud/progress_upload_queue.dart';
import 'package:yuejian/importing/book_importer.dart';
import 'package:yuejian/storage/local_library.dart';

class RevisionCloud implements CloudProvider, CloudRevisions {
  final files = <String, Uint8List>{}, revisions = <String, String>{};
  final reads = <String>[], writes = <String>[], operations = <String>[];
  int listings = 0, version = 0;
  bool failContent = false;
  @override
  String get name => 'RevisionTest';
  @override
  bool get configured => true;
  @override
  Future<void> connect() async {}
  @override
  Future<void> disconnect() async {}
  @override
  String? revisionOf(String key) => revisions[key];
  @override
  Future<List<String>> list() async {
    listings++;
    return files.keys.toList();
  }

  @override
  Future<Uint8List> read(String key) async {
    reads.add(key);
    operations.add('read:$key');
    return files[key]!;
  }

  @override
  Future<void> write(String key, Uint8List data) async {
    operations.add('write:$key');
    if (failContent && key.endsWith('.part')) {
      throw const CloudFailure('offline');
    }
    writes.add(key);
    files[key] = data;
    revisions[key] = 'file:${++version}';
  }

  void resetCounts() {
    reads.clear();
    writes.clear();
    operations.clear();
    listings = 0;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  Future<LocalLibrary> store() async {
    final folder = await Directory.systemTemp.createTemp('bookworm-progress');
    addTearDown(() => folder.delete(recursive: true));
    return LocalLibrary(folder);
  }

  Future<String> seed(LocalLibrary library) async {
    final bytes = Uint8List.fromList(utf8.encode('abcdefghijklmnopqrstuvwxyz'));
    final book = await BookImporter().parse('Example.txt', bytes);
    await library.install(book, bytes);
    return book.id;
  }

  Uint8List peer(String id, int offset) => Uint8List.fromList(
    utf8.encode(
      jsonEncode({
        'id': id,
        'device': 'bbbb',
        'section': 0,
        'offset': offset,
        'audioOffsetMs': 0,
        'modified': 1,
      }),
    ),
  );

  test('unchanged sync uses one listing and zero content or position transfers across instances', () async {
    final library = await store();
    final id = await seed(library);
    final cloud = RevisionCloud();
    await LibrarySync(library, 'aaaa').run(cloud);
    cloud.resetCounts();
    await LibrarySync(library, 'aaaa').run(cloud);
    expect(cloud.listings, 1);
    expect(cloud.reads, isEmpty);
    expect(cloud.writes, isEmpty);
    final book = (await library.load()).single..locate(0, 7);
    await library.save(book);
    cloud.resetCounts();
    await LibrarySync(library, 'aaaa').run(cloud);
    expect(cloud.writes, ['position-$id-aaaa.json']);
    expect(cloud.reads, isEmpty);
  });

  test('cached peer position is reapplied after active reading ends; only revised record is fetched', () async {
    final library = await store();
    final id = await seed(library);
    final cloud = RevisionCloud();
    await LibrarySync(library, 'aaaa').run(cloud);
    await cloud.write('position-$id-bbbb.json', peer(id, 10));
    var book = (await library.load()).single;
    await ProgressSync(
      library,
      'aaaa',
    ).sync(cloud, cloud.files.keys.toSet(), [book], liveBook: (_) => book);
    expect((await library.load()).single.offset, 0);
    cloud.resetCounts();
    book = (await library.load()).single;
    await ProgressSync(
      library,
      'aaaa',
    ).sync(cloud, cloud.files.keys.toSet(), [book]);
    expect((await library.load()).single.offset, 10);
    expect(cloud.reads, isEmpty);
    await cloud.write('position-$id-bbbb.json', peer(id, 15));
    cloud.resetCounts();
    await LibrarySync(library, 'aaaa').run(cloud);
    expect(cloud.reads, ['position-$id-bbbb.json']);
    expect((await library.load()).single.offset, 15);
  });

  test(
    'remote deletion invalidates sent cache and missing progress is recreated',
    () async {
      final library = await store();
      final id = await seed(library);
      final cloud = RevisionCloud();
      await LibrarySync(library, 'aaaa').run(cloud);
      final key = 'position-$id-aaaa.json';
      cloud.files.remove(key);
      cloud.revisions.remove(key);
      cloud.resetCounts();
      await LibrarySync(library, 'aaaa').run(cloud);
      expect(cloud.writes, [key]);
    },
  );

  test(
    'progress is saved and uploaded before failing large content transfer',
    () async {
      final library = await store();
      final id = await seed(library);
      final cloud = RevisionCloud()..failContent = true;
      await cloud.write('position-$id-bbbb.json', peer(id, 12));
      cloud.resetCounts();
      await expectLater(
        LibrarySync(library, 'aaaa').run(cloud),
        throwsA(isA<CloudFailure>()),
      );
      expect((await library.load()).single.offset, 12);
      final position = cloud.operations.indexOf('write:position-$id-aaaa.json');
      final content = cloud.operations.indexWhere((s) => s.endsWith('.part'));
      expect(position, greaterThanOrEqualTo(0));
      expect(content, greaterThan(position));
    },
  );

  test('paragraph uploads neither scan nor transfer books after initial sync; never regress', () async {
    final library = await store();
    final id = await seed(library);
    final cloud = RevisionCloud();
    await LibrarySync(library, 'aaaa').run(cloud);
    cloud.resetCounts();
    final book = (await library.load()).single..locate(0, 9);
    await ProgressSync(library, 'aaaa').push(cloud, book.position());
    await ProgressSync(library, 'aaaa').push(cloud, book.position());
    book.locate(0, 3);
    await ProgressSync(library, 'aaaa').push(cloud, book.position());
    expect(cloud.listings, 0);
    expect(cloud.reads, isEmpty);
    expect(cloud.writes, ['position-$id-aaaa.json']);
    expect(
      jsonDecode(utf8.decode(cloud.files['position-$id-aaaa.json']!))['offset'],
      9,
    );
  });

  test('minute poll does only one listing when unchanged and fetches only new books', () async {
    final a = await store(), b = await store();
    await seed(a);
    final cloud = RevisionCloud();
    await LibrarySync(a, 'aaaa').run(cloud);
    cloud.resetCounts();
    final result = await LibrarySync(b, 'bbbb').pollNewBooks(cloud);
    expect(result.downloaded, 1);
    expect(cloud.listings, 1);
    expect(cloud.writes.where((s) => !s.startsWith('position-')), isEmpty);
    cloud.resetCounts();
    final next = await LibrarySync(b, 'bbbb').pollNewBooks(cloud);
    expect(next.downloaded, 0);
    expect(cloud.listings, 1);
    expect(cloud.reads, isEmpty);
    expect(cloud.writes, isEmpty);
  });

  test('queue coalesces in-flight progress and retains failed work without spinning', () async {
    final calls = <int>[];
    final gate = Completer<void>();
    var offline = true;
    final queue = ProgressUploadQueue((p) async {
      calls.add(p['offset'] as int);
      if (calls.length == 1) await gate.future;
      if (offline) throw const SocketException('offline');
    }, debounce: Duration.zero);
    addTearDown(queue.close);
    Map<String, dynamic> snapshot(int n) => {
      'id': 'book',
      'section': 0,
      'offset': n,
    };
    queue.submit(snapshot(1));
    while (calls.isEmpty) {
      await Future<void>.delayed(Duration.zero);
    }
    queue.submit(snapshot(8));
    queue.submit(snapshot(11));
    gate.complete();
    await queue.flush();
    expect(calls, [1]);
    offline = false;
    await queue.flush();
    expect(calls, [1, 11]);
  });
}
