// One-off, signed on-device diagnostic target. Does not change reading progress,
// translation preferences, cached translations, or cloud data.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:yuejian/diagnostics/app_log.dart';
import 'package:yuejian/storage/local_library.dart';
import 'package:yuejian/translation/device_model_store.dart';
import 'package:yuejian/translation/device_translation_models.dart';
import 'package:yuejian/translation/device_translation_runtime.dart';
import 'package:yuejian/translation/translation_protocol.dart';
import 'package:yuejian/translation/translation_settings.dart';

const channel = MethodChannel('bookworm/audio_transition');
final status = ValueNotifier<String>('准备同段对照测试');

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    MaterialApp(
      home: Scaffold(
        appBar: AppBar(title: const Text('书虫 · 离线翻译测速')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ValueListenableBuilder<String>(
              valueListenable: status,
              builder: (_, value, _) =>
                  Text(value, style: const TextStyle(fontSize: 22)),
            ),
          ),
        ),
      ),
    ),
  );
  WidgetsBinding.instance.addPostFrameCallback((_) {
    unawaited(runBenchmark());
  });
}

Future<void> runBenchmark() async {
  final report = <String, dynamic>{
    'startedAt': DateTime.now().toUtc().toIso8601String(),
    'platform': Platform.operatingSystem,
    'status': 'preparing',
    'cpuThreads': 2,
    'contextTokens': 8192,
    'maxOutputTokens': 4096,
    'timeoutSecondsPerCase': 240,
    'usesCache': false,
    'cases': <Map<String, dynamic>>[],
  };
  final documents = await getApplicationDocumentsDirectory();
  final output = File('${documents.path}/bookworm-device-benchmark.json');
  Future<void> save() => output.writeAsString(
    const JsonEncoder.withIndent('  ').convert(report),
    flush: true,
  );
  void record(
    String event, {
    int? elapsedMs,
    bool? background,
    String? reason,
  }) {
    AppLog.instance.record(
      'translation_benchmark',
      event,
      fields: {
        'model': report['model'],
        'elapsedMs': ?elapsedMs,
        'background': ?background,
        'reason': ?reason,
      },
    );
    // Only metadata is written to console; never excerpts or generated text.
    // ignore: avoid_print
    print(
      'BOOKWORM_BENCHMARK $event ${jsonEncode({'elapsedMs': ?elapsedMs, 'background': ?background, 'reason': ?reason})}',
    );
  }

  final backend = LlamaDeviceInferenceBackend(cpuOnly: true);
  bool previousIdleTimer = false;
  try {
    previousIdleTimer =
        await channel.invokeMethod<bool>('diagnosticScreenAwake', true) ??
        false;
    final settings = TranslationSettings.instance;
    await settings.load();
    final model = DeviceTranslationModel.byId(settings.deviceModel);
    final store = DeviceModelStore.instance;
    if (!await store.isInstalled(model)) {
      throw StateError('model_not_downloaded');
    }
    final root = await getApplicationSupportDirectory();
    final books = await LocalLibrary(Directory('${root.path}/BookWorm')).load();
    final book = books.firstWhere((b) => b.readable);
    final section = book.sections[book.section];
    var start = book.offset;
    var end = section.text.indexOf('\n', start);
    if (end < 0) end = section.text.length;
    while (start < section.text.length &&
        section.text.substring(start, end).trim().isEmpty) {
      start = end + 1;
      if (start >= section.text.length) break;
      end = section.text.indexOf('\n', start);
      if (end < 0) end = section.text.length;
    }
    if (start >= section.text.length) {
      throw StateError('no_paragraph_at_position');
    }
    // Current position can point at a short chapter heading. For a useful
    // reading benchmark choose the next body paragraph in this same chapter.
    if (section.text.substring(start, end).trim().runes.length < 40) {
      var candidateStart = end + 1;
      while (candidateStart < section.text.length) {
        var candidateEnd = section.text.indexOf('\n', candidateStart);
        if (candidateEnd < 0) candidateEnd = section.text.length;
        final length = section.text
            .substring(candidateStart, candidateEnd)
            .trim()
            .runes
            .length;
        if (length >= 40 && length <= 3000) {
          start = candidateStart;
          end = candidateEnd;
          break;
        }
        candidateStart = candidateEnd + 1;
      }
    }
    final original = section.text.substring(start, end);
    if (original.runes.length > 3000) throw StateError('paragraph_too_long');
    final target = settings.resolvedTarget;
    report.addAll({
      'model': model.id,
      'sourceSelection': 'most_recent_book_body_paragraph_from_position',
      'sourceSha256': sha256.convert(utf8.encode(original)).toString(),
      'inputCharacters': original.runes.length,
      'sectionIndex': book.section,
      'paragraphOffset': start,
      'targetLanguage': target,
    });
    await save();
    status.value = '正在加载 ${model.name}';
    final loadClock = Stopwatch()..start();
    await backend.load((await store.file(model)).path);
    loadClock.stop();
    report['loadMs'] = loadClock.elapsedMilliseconds;
    record('loaded', elapsedMs: loadClock.elapsedMilliseconds);
    // Reuse exactly the same payload in both cases. No playback is started,
    // so no original-finished deadline or speech CPU contention can cancel it.
    final payload = jsonEncode({
      'book': book.title,
      'chapter': section.title,
      'excerpt': original,
    });
    for (final background in [false, true]) {
      final clock = Stopwatch()..start();
      final row = <String, dynamic>{
        'includeBackground': background,
        'status': 'running',
        'sourceSha256': report['sourceSha256'],
      };
      (report['cases'] as List).add(row);
      report['status'] = 'running';
      await save();
      final label = background ? '翻译＋背景介绍' : '仅翻译';
      status.value = '$label\n计时中，最多等待 240 秒';
      record('caseStart', background: background);
      final heartbeat = Timer.periodic(const Duration(seconds: 10), (_) {
        status.value = '$label\n已用 ${clock.elapsed.inSeconds} 秒 / 240 秒';
        record(
          'progress',
          elapsedMs: clock.elapsedMilliseconds,
          background: background,
        );
      });
      final work = backend.generate(
        readingTranslationPrompt(target, background),
        payload,
      );
      try {
        final text = await work.timeout(
          const Duration(seconds: 240),
          onTimeout: () {
            clock.stop();
            backend.cancel();
            throw TimeoutException('benchmark_limit');
          },
        );
        clock.stop();
        final lesson = parseReadingTranslation(text, background);
        row.addAll({
          'status': 'success',
          'translationCharacters': lesson.translation.runes.length,
          'backgroundCharacters': lesson.background.runes.length,
          'sourceLanguage': lesson.sourceLanguage,
        });
      } catch (e) {
        clock.stop();
        row.addAll({
          'status': e is TimeoutException ? 'timeout' : 'failed',
          'errorType': e.runtimeType.toString(),
          'reason': DeviceTranslationRuntime.failureReason(e),
        });
        backend.cancel();
        // Wait for native task cleanup before starting the second case.
        await work.then<void>((_) {}, onError: (Object _, StackTrace _) {});
      } finally {
        heartbeat.cancel();
        row['elapsedMs'] = clock.elapsedMilliseconds;
        record(
          row['status'] as String,
          elapsedMs: clock.elapsedMilliseconds,
          background: background,
          reason: row['reason'] as String?,
        );
        await save();
      }
    }
    report['status'] = 'completed';
    report['completedAt'] = DateTime.now().toUtc().toIso8601String();
    status.value = (report['cases'] as List)
        .map(
          (r) =>
              '${r['includeBackground'] == true ? '翻译＋背景介绍' : '仅翻译'}：${r['status']}，${(r['elapsedMs'] / 1000).toStringAsFixed(2)} 秒',
        )
        .join('\n\n');
    await save();
    record('completed');
  } catch (e) {
    report.addAll({
      'status': 'failed',
      'errorType': e.runtimeType.toString(),
      'reason': DeviceTranslationRuntime.failureReason(e),
    });
    status.value = '测试未完成，请查看测速日志';
    await save();
    record('failed', reason: report['reason'] as String);
  } finally {
    await backend.dispose();
    await channel.invokeMethod<void>(
      'diagnosticScreenAwake',
      previousIdleTimer,
    );
    await AppLog.instance.flush();
  }
}
