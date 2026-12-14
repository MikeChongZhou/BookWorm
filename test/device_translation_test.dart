import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yuejian/translation/device_model_store.dart';
import 'package:yuejian/translation/device_translation_models.dart';
import 'package:yuejian/translation/device_translation_runtime.dart';
import 'package:yuejian/translation/translation_protocol.dart';
import 'package:yuejian/translation/translation_trace.dart';
import 'package:yuejian/diagnostics/app_log.dart';
import 'package:yuejian/translation/translation_settings.dart';

class RealHttpOverrides extends HttpOverrides {}

class FixtureModel extends DeviceTranslationModel {
  final Uri address;
  FixtureModel(this.address, List<int> data, {String? digest})
    : super(
        id: 'fixture',
        name: 'fixture',
        revision: 'fixed',
        bytes: data.length,
        sha256: digest ?? sha256.convert(data).toString(),
      );
  @override
  Uri get url => address;
}

class InstalledStore extends DeviceModelStore {
  bool available = true;
  @override
  Future<bool> isInstalled(DeviceTranslationModel m) async => available;
  @override
  Future<File> file(DeviceTranslationModel m) async =>
      File('/unused/${m.filename}');
  @override
  Future<void> remove(DeviceTranslationModel m) async {
    available = false;
  }
}

class FakeBackend implements DeviceInferenceBackend {
  int loads = 0, disposals = 0, cancellations = 0, calls = 0;
  Completer<void>? waitLoad;
  Completer<String>? waitResult;
  String result =
      '{"translation":"学习并经常温习它。","background":"这是学习方法。","sourceLanguage":"zh"}';
  @override
  Future<void> load(String path) async {
    loads++;
    await waitLoad?.future;
  }

  @override
  Future<String> generate(String system, String user) async {
    calls++;
    expect(system, contains('Classical or Literary Chinese'));
    expect(jsonDecode(user)['excerpt'], isNotEmpty);
    return waitResult?.future ?? result;
  }

  @override
  void cancel() {
    cancellations++;
    if (waitResult?.isCompleted == false) {
      waitResult!.completeError(StateError('cancelled'));
    }
  }

  @override
  Future<void> dispose() async {
    disposals++;
  }
}

Future<dynamic> translate(
  DeviceTranslationRuntime r, {
  String model = 'qwen3.5-2b',
  bool background = true,
  String original = '学而时习之',
}) => r.translate(
  modelId: model,
  original: original,
  targetLanguage: 'zh',
  bookTitle: '论语',
  chapterTitle: '学而',
  includeBackground: background,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('English target explicitly controls translation and rejects obvious Chinese paraphrases', () {
    final prompt = readingTranslationPrompt('en-US', true);
    expect(
      prompt,
      contains('Write BOTH translation and background in English'),
    );
    expect(prompt, contains('directly into English'));
    const wrong =
        '{"translation":"学习并温习它。","background":"This concerns learning.","sourceLanguage":"zh"}';
    expect(
      () => parseReadingTranslation(wrong, true, targetLanguage: 'en'),
      throwsFormatException,
    );
    expect(
      parseReadingTranslation(wrong, true, targetLanguage: 'zh').translation,
      isNotEmpty,
    );
    expect(
      clearlyWrongTranslationLanguage(
        'Confucius (孔子) encouraged learning.',
        'en',
      ),
      false,
    );
  });

  test('progress and cancellation retain request position and metadata without content', () async {
    final folder = await Directory.systemTemp.createTemp('bookworm-trace-');
    addTearDown(() => folder.delete(recursive: true));
    final log = AppLog(directory: () async => folder);
    final backend = FakeBackend()..waitResult = Completer<String>();
    final runtime = DeviceTranslationRuntime(
      store: InstalledStore(),
      backendFactory: () => backend,
      log: log,
      progressInterval: const Duration(milliseconds: 5),
      readTokenMetrics: () async => {
        'pid': pid,
        'generationStartedMicros': DateTime.now().microsecondsSinceEpoch,
        'generatedTokens': 37,
        'lastTokenAt': '2026-12-14T15:18:30.000Z',
      },
    );
    final pending = TranslationTrace.at(
      const TranslationPosition('book-hash', 3, 7, 100, 200),
      () => translate(runtime),
    );
    final cancelled = expectLater(pending, throwsStateError);
    for (var i = 0; i < 100 && backend.calls == 0; i++) {
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
    await Future<void>.delayed(const Duration(milliseconds: 25));
    runtime.cancel(source: 'seek_position');
    runtime.cancel(source: 'reader_dispose'); // Preserve FIRST cause.
    await cancelled;
    await runtime.close();
    final exported = utf8.decode(await log.export());
    final rows = exported
        .split('\n')
        .where((l) => l.startsWith('{'))
        .map((l) => jsonDecode(l) as Map)
        .toList();
    final progress = rows.firstWhere((r) => r['event'] == 'deviceProgress');
    final finalRow = rows.lastWhere((r) => r['event'] == 'deviceCancelled');
    expect(progress['chapterIndex'], 3);
    expect(progress['paragraphIndex'], 7);
    expect(progress['startOffset'], 100);
    expect(progress['endOffset'], 200);
    expect(progress['generatedTokens'], 37);
    expect(progress['lastTokenAt'], '2026-12-14T15:18:30.000Z');
    expect(progress['sourceChars'], '学而时习之'.runes.length);
    expect(progress['inputChars'], greaterThan(progress['sourceChars'] as int));
    expect(finalRow['request'], progress['request']);
    expect(finalRow['cancelSource'], 'seek_position');
    expect(exported, isNot(contains('学而时习之')));
    expect(exported, isNot(contains('Classical or Literary Chinese')));
    runtime.dispose();
  });

  test(
    'all new device selections persist and switch through the existing runtime',
    () async {
      SharedPreferences.setMockInitialValues({});
      final settings = TranslationSettings();
      final backend = FakeBackend();
      final runtime = DeviceTranslationRuntime(
        store: InstalledStore(),
        backendFactory: () => backend,
      );
      for (final id in ['qwen3.5-0.8b', 'qwen3-0.6b', 'hunyuan-0.5b']) {
        await settings.update(provider: 'device', model: id);
        final saved = TranslationSettings();
        await saved.load();
        expect(saved.deviceModel, id);
        await translate(runtime, model: id);
        expect(runtime.loadedId, id);
      }
      expect(backend.loads, 3);
      await runtime.unload();
      runtime.dispose();
    },
  );

  test(
    'device selection persists independently of online and Ollama settings',
    () async {
      SharedPreferences.setMockInitialValues({});
      final s = TranslationSettings();
      await s.update(
        provider: 'local',
        model: 'old-ollama',
        endpoint: 'http://localhost:11434',
      );
      await s.update(
        provider: 'online',
        model: 'old-online',
        endpoint: 'https://example.com/v1',
      );
      await s.update(provider: 'device', model: 'qwen3.5-4b');
      expect(s.endpoint, '');
      expect(s.model, 'qwen3.5-4b');
      final reloaded = TranslationSettings();
      await reloaded.load();
      expect(reloaded.provider, 'device');
      expect(reloaded.deviceModel, 'qwen3.5-4b');
      expect(reloaded.localModel, 'old-ollama');
      expect(reloaded.onlineModel, 'old-online');
      await expectLater(s.update(model: 'unknown'), throwsArgumentError);
      await expectLater(
        s.update(endpoint: 'https://example.com'),
        throwsArgumentError,
      );
    },
  );
  test(
    'uses only selected downloaded model; reuses context and switches safely',
    () async {
      final backends = <FakeBackend>[];
      final r = DeviceTranslationRuntime(
        store: InstalledStore(),
        backendFactory: () {
          final b = FakeBackend();
          backends.add(b);
          return b;
        },
      );
      addTearDown(r.close);
      expect((await translate(r)).translation, contains('学习'));
      expect((await translate(r, background: false)).background, '');
      expect(backends.length, 1);
      await translate(r, model: 'qwen3.5-4b');
      expect(backends.length, 2);
      expect(backends.first.disposals, 1);
      expect(r.loadedId, 'qwen3.5-4b');
    },
  );
  test('preload readies a model without generating text', () async {
    final backend = FakeBackend();
    final r = DeviceTranslationRuntime(
      store: InstalledStore(),
      backendFactory: () => backend,
    );
    addTearDown(r.close);
    await r.prepare('qwen3.5-2b');
    expect(r.loadedId, 'qwen3.5-2b');
    expect(backend.loads, 1);
    expect(backend.calls, 0);
    await translate(r);
    expect(backend.loads, 1);
    expect(backend.calls, 1);
  });
  test(
    'missing model never starts inference or falls back to a server',
    () async {
      final store = InstalledStore()..available = false;
      var started = false;
      final r = DeviceTranslationRuntime(
        store: store,
        backendFactory: () {
          started = true;
          return FakeBackend();
        },
      );
      addTearDown(r.close);
      await expectLater(translate(r), throwsStateError);
      expect(started, false);
    },
  );
  test(
    'cancel during loading discards result and does not start generation',
    () async {
      final backend = FakeBackend()..waitLoad = Completer<void>();
      final r = DeviceTranslationRuntime(
        store: InstalledStore(),
        backendFactory: () => backend,
      );
      addTearDown(r.close);
      final result = expectLater(translate(r), throwsStateError);
      while (backend.loads == 0) {
        await Future<void>.delayed(Duration.zero);
      }
      r.cancel();
      backend.waitLoad!.complete();
      await result;
      expect(backend.calls, 0);
      expect(backend.disposals, 0);
      expect(r.loadedId, 'qwen3.5-2b');
      await translate(r);
      expect(backend.loads, 1);
    },
  );
  test(
    'cancelled queued paragraphs never generate stale translations',
    () async {
      final backend = FakeBackend()..waitResult = Completer<String>();
      final r = DeviceTranslationRuntime(
        store: InstalledStore(),
        backendFactory: () => backend,
      );
      addTearDown(r.close);
      final first = expectLater(translate(r), throwsStateError);
      while (backend.calls == 0) {
        await Future<void>.delayed(Duration.zero);
      }
      final second = expectLater(translate(r), throwsStateError);
      r.cancel();
      await Future.wait([first, second]);
      expect(backend.calls, 1);
    },
  );
  test(
    'cancelled generation keeps the loaded model for the next paragraph',
    () async {
      final backend = FakeBackend()..waitResult = Completer<String>();
      final r = DeviceTranslationRuntime(
        store: InstalledStore(),
        backendFactory: () => backend,
      );
      addTearDown(r.close);
      final cancelled = expectLater(translate(r), throwsStateError);
      while (backend.calls == 0) {
        await Future<void>.delayed(Duration.zero);
      }
      r.cancel();
      await cancelled;
      expect(r.loadedId, 'qwen3.5-2b');
      expect(r.error, isNull);
      expect(backend.disposals, 0);
      backend.waitResult = null;
      expect((await translate(r)).translation, isNotEmpty);
      expect(backend.loads, 1);
    },
  );
  test('timeout cancels native work and frees the model', () async {
    final backend = FakeBackend()..waitResult = Completer<String>();
    final r = DeviceTranslationRuntime(
      store: InstalledStore(),
      backendFactory: () => backend,
      generationTimeout: const Duration(milliseconds: 20),
    );
    addTearDown(r.close);
    await expectLater(translate(r), throwsStateError);
    expect(backend.cancellations, greaterThan(0));
    expect(backend.disposals, 1);
    expect(r.loadedId, isNull);
  });
  test('invalid JSON and oversized input are not cached as success', () async {
    final backend = FakeBackend()
      ..result = '{"translation":"", "sourceLanguage":"lzh"}';
    final r = DeviceTranslationRuntime(
      store: InstalledStore(),
      backendFactory: () => backend,
    );
    addTearDown(r.close);
    await expectLater(translate(r), throwsStateError);
    await expectLater(translate(r, original: '字' * 3001), throwsStateError);
    expect(backend.calls, 1);
    expect(() => parseReadingTranslation('[]', true), throwsFormatException);
  });
  test('idle timer releases context', () async {
    final backend = FakeBackend();
    final r = DeviceTranslationRuntime(
      store: InstalledStore(),
      backendFactory: () => backend,
      idleDuration: const Duration(milliseconds: 20),
    );
    addTearDown(r.close);
    await translate(r);
    await Future<void>.delayed(const Duration(milliseconds: 60));
    expect(r.loadedId, isNull);
    expect(backend.disposals, 1);
  });
  group('model downloads', () {
    late Directory dir;
    late HttpServer server;
    late DeviceModelStore store;
    final data = utf8.encode('GGUF${'model-data' * 500}');
    setUp(() async {
      dir = await Directory.systemTemp.createTemp('bookworm-device-model-');
      server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      store = DeviceModelStore(
        directory: () async => dir,
        clientFactory: () => HttpOverrides.runWithHttpOverrides(
          HttpClient.new,
          RealHttpOverrides(),
        )..findProxy = (_) => 'DIRECT',
      );
    });
    tearDown(() async {
      await store.close();
      store.dispose();
      await server.close(force: true);
      await dir.delete(recursive: true);
    });
    FixtureModel model({String? digest}) => FixtureModel(
      Uri.parse('http://127.0.0.1:${server.port}/model'),
      data,
      digest: digest,
    );
    test(
      'only publishes complete hash-verified GGUF, deletion keeps other files',
      () async {
        server.listen((request) async {
          request.response.contentLength = data.length;
          request.response.add(data);
          await request.response.close();
        });
        final m = model();
        expect(await store.isInstalled(m), false);
        await store.download(m);
        expect(await store.isInstalled(m), true);
        final unrelated = await File('${dir.path}/book.epub')
            .writeAsString('keep');
        await store.remove(m);
        expect(await store.isInstalled(m), false);
        expect(await unrelated.exists(), true);
      },
    );
    test('resumes partial file with matching Content-Range', () async {
      final m = model();
      final f = await store.file(m);
      await f.parent.create(recursive: true);
      await File('${f.path}.part').writeAsBytes(data.sublist(0, 100));
      server.listen((request) async {
        expect(request.headers.value('range'), 'bytes=100-');
        request.response.statusCode = 206;
        request.response.headers.set(
          'content-range',
          'bytes 100-${data.length - 1}/${data.length}',
        );
        request.response.contentLength = data.length - 100;
        request.response.add(data.sublist(100));
        await request.response.close();
      });
      await store.download(m);
      expect(await store.isInstalled(m), true);
    });
    test('restarts safely when server ignores Range', () async {
      final m = model();
      final f = await store.file(m);
      await f.parent.create(recursive: true);
      await File('${f.path}.part').writeAsBytes(data.sublist(0, 100));
      server.listen((request) async {
        request.response.contentLength = data.length;
        request.response.add(data);
        await request.response.close();
      });
      await store.download(m);
      expect(await store.isInstalled(m), true);
    });
    test('cancel retains partial data and retry resumes it', () async {
      final large = utf8.encode('GGUF${'resume-data' * 20000}');
      final m = FixtureModel(
        Uri.parse('http://127.0.0.1:${server.port}/model'),
        large,
      );
      server.listen((request) async {
        final range = request.headers.value('range');
        if (range == null) {
          request.response.bufferOutput = false;
          request.response.contentLength = large.length;
          request.response.add(large.sublist(0, 65536));
          await request.response.flush();
        } else {
          final offset = int.parse(range.substring(6, range.length - 1));
          request.response.statusCode = 206;
          request.response.headers.set(
            'content-range',
            'bytes $offset-${large.length - 1}/${large.length}',
          );
          request.response.contentLength = large.length - offset;
          request.response.add(large.sublist(offset));
          await request.response.close();
        }
      });
      final interrupted = expectLater(store.download(m), throwsA(anything));
      final received = () async {
        while (store.receivedBytes == 0) {
          await Future<void>.delayed(Duration.zero);
        }
      }();
      await received.timeout(const Duration(seconds: 5));
      store.cancel();
      await interrupted;
      expect(await store.isInstalled(m), false);
      final partialSize = await File('${(await store.file(m)).path}.part')
          .length();
      expect(partialSize, greaterThan(0));
      expect(partialSize, lessThan(large.length));
      await store.download(m);
      expect(await store.isInstalled(m), true);
    });
    test('rejects corrupted data and never publishes it', () async {
      server.listen((request) async {
        request.response.contentLength = data.length;
        request.response.add(data);
        await request.response.close();
      });
      final m = model(digest: '0' * 64);
      await expectLater(store.download(m), throwsFormatException);
      expect(await store.isInstalled(m), false);
      expect(await (await store.file(m)).exists(), false);
    });
    test('does not load unverified or replaced files', () async {
      final m = model();
      final f = await store.file(m);
      await f.parent.create(recursive: true);
      await f.writeAsBytes(data);
      expect(await store.isInstalled(m), false);
      server.listen((request) async {
        request.response.contentLength = data.length;
        request.response.add(data);
        await request.response.close();
      });
      await store.download(m);
      expect(await store.isInstalled(m), true);
      await f.setLastModified(DateTime(2000));
      expect(await store.isInstalled(m), false);
    });
  });
}
