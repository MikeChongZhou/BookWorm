// Real-device long-running audio + offline inference test. No simulator or
// fake speech engine. Uses a separate cache identity and never saves book
// progress or listening history. Restore lib/main.dart after the test.
import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:llamadart/bookworm_cpu_governor.dart';
import 'package:yuejian/audio/book_audio_handler.dart';
import 'package:yuejian/audio/melo_speech.dart';
import 'package:yuejian/audio/reading_player.dart';
import 'package:yuejian/diagnostics/app_log.dart';
import 'package:yuejian/models/local_book.dart';
import 'package:yuejian/storage/local_library.dart';
import 'package:yuejian/translation/device_translation_runtime.dart';
import 'package:yuejian/translation/translation_file.dart';
import 'package:yuejian/translation/translation_settings.dart';

final display = ValueNotifier<String>('正在准备真实锁屏听书测试');
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    MaterialApp(
      home: Scaffold(
        appBar: AppBar(title: const Text('书虫锁屏长测')),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: ValueListenableBuilder<String>(
              valueListenable: display,
              builder: (_, text, _) =>
                  Text(text, style: const TextStyle(fontSize: 22)),
            ),
          ),
        ),
      ),
    ),
  );
  WidgetsBinding.instance.addPostFrameCallback((_) => unawaited(soak()));
}

Future<void> soak() async {
  final report = <String, dynamic>{
    'startedAt': DateTime.now().toUtc().toIso8601String(),
    'status': 'preparing',
    'requiredContinuousLockSeconds': 900,
    'cpuTarget': .4,
    'samples': <Map<String, dynamic>>[],
    'completedParagraphs': 0,
  };
  final docs = await getApplicationDocumentsDirectory();
  final output = File('${docs.path}/bookworm-background-soak.json');
  Future<void> save() async {
    final temp = File('${output.path}.tmp');
    await temp.writeAsString(jsonEncode(report), flush: true);
    await temp.rename(output.path);
  }

  ReadingPlayer? player;
  try {
    final settings = TranslationSettings.instance;
    await settings.load();
    // Test-only in-memory selection. Never overwrite the user's saved settings.
    settings.enabled = true;
    settings.provider = 'device';
    final prefs = await SharedPreferences.getInstance();
    report['speechEngine'] =
        prefs.getString('bookworm_speech_engine') ?? 'system';
    report['model'] = settings.deviceModel;
    final root = await getApplicationSupportDirectory();
    final library = LocalLibrary(Directory('${root.path}/BookWorm'));
    final books = await library.load();
    final source = books.firstWhere((b) => b.readable);
    final book = LocalBook(
      id: 'background-soak-${DateTime.now().millisecondsSinceEpoch}',
      title: source.title,
      author: source.author,
      format: source.format,
      sections: source.sections,
      section: source.section,
      offset: source.offset,
    );
    // LocalBook's constructor doesn't clamp/copy via locate, so preserve source
    // cursor explicitly without touching the persisted user's book.
    book.section = source.section;
    book.offset = source.offset;
    final cache = await TranslationFile.open(book.id);
    await BookAudioHandler.initialize();
    final p = ReadingPlayer(
      book,
      SelectedSpeech(),
      () async {},
      trackHistory: false,
    );
    player = p;
    p.onParagraphComplete = (_) => report['completedParagraphs'] =
        (report['completedParagraphs'] as int) + 1;
    await BookAudioHandler.instance!.attach(p);
    unawaited(p.play());
    final clock = Stopwatch()..start();
    int? lockedSince;
    var announced = false;
    final audible = Stopwatch();
    final gap = Stopwatch();
    var longestGap = 0, largestSampleGap = 0, previousSampleMs = 0;
    var cacheAtFirstLock = -1;
    void playbackChanged() {
      if (p.playing && !p.buffering) {
        audible.start();
        if (gap.isRunning) {
          if (gap.elapsedMilliseconds > longestGap) longestGap = gap.elapsedMilliseconds;
          gap..stop()..reset();
        }
      } else {
        audible.stop();
        if (announced && p.buffering) gap.start();
      }
    }
    p.addListener(playbackChanged);
    final before = <int, int>{}, sleeps = <int, int>{};
    var totalBackgroundCalls = 0, totalSleepMicros = 0;
    while (clock.elapsed < const Duration(minutes: 30)) {
      await Future<void>.delayed(const Duration(seconds: 5));
      playbackChanged();
      final sampleNow = clock.elapsedMilliseconds;
      if (previousSampleMs > 0 && sampleNow - previousSampleMs > largestSampleGap) largestSampleGap = sampleNow - previousSampleMs;
      previousSampleMs = sampleNow;
      final state = await DeviceTranslationRuntime.instance.resourceStatus();
      final metrics = await IOSCpuGovernor.readMetrics();
      final locked =
          state['background'] == true &&
          state['protectedDataAvailable'] == false;
      if (p.playing && !p.buffering && !announced) {
        announced = true;
        report['status'] = 'awaiting_lock';
        report['audioReadyAt'] = DateTime.now().toUtc().toIso8601String();
        display.value = '已开始真实听书，请按侧键锁屏。\n目标：连续锁屏 15 分钟';
      }
      if (locked && announced) {
        lockedSince ??= clock.elapsedMilliseconds;
        if (cacheAtFirstLock < 0) cacheAtFirstLock = cache.entries.length;
        report['status'] = 'locked_running';
      } else {
        lockedSince = null;
        if (announced) report['status'] = 'awaiting_lock';
      }
      final span = lockedSince == null
          ? 0
          : (clock.elapsedMilliseconds - lockedSince) ~/ 1000;
      final worker = metrics['worker'] as int?;
      if (worker != null) {
        final calls = metrics['backgroundDecodeCalls'] as int? ?? 0;
        final sleep = metrics['sleepMicros'] as int? ?? 0;
        totalBackgroundCalls += (calls - (before[worker] ?? 0)).clamp(
          0,
          1 << 31,
        );
        totalSleepMicros += (sleep - (sleeps[worker] ?? 0)).clamp(0, 1 << 53);
        before[worker] = calls;
        sleeps[worker] = sleep;
      }
      final row = <String, dynamic>{
        'time': DateTime.now().toUtc().toIso8601String(),
        'elapsedMs': clock.elapsedMilliseconds,
        'background': state['background'],
        'locked': locked,
        'cpuSeconds': state['cpuSeconds'],
        'cpuPercent': state['cpuPercent'],
        'thermalState': state['thermalState'],
        'playing': p.playing,
        'buffering': p.buffering,
        'preparing': p.preparingOffline,
        'audibleMs': audible.elapsedMilliseconds,
        'longestBufferGapMs': gap.elapsedMilliseconds > longestGap ? gap.elapsedMilliseconds : longestGap,
        'maxSampleGapMs': largestSampleGap,
        'phase': p.lessonStatus,
        'section': book.section,
        'offset': book.offset,
        'cacheEntries': cache.entries.length,
        'backgroundDecodeCalls': totalBackgroundCalls,
        'budgetSleepMs': totalSleepMicros ~/ 1000,
      };
      (report['samples'] as List).add(row);
      report.addAll({
        'continuousLockedSeconds': span,
        'cacheEntries': cache.entries.length,
        'backgroundDecodeCalls': totalBackgroundCalls,
        'budgetSleepMs': totalSleepMicros ~/ 1000,
      });
      await save();
      if (p.error != null) {
        report.addAll({'status': 'failed', 'reason': 'player_error'});
        break;
      }
      if (announced && !p.playing && !p.buffering) {
        report.addAll({'status': 'failed', 'reason': 'playback_stopped'});
        break;
      }
      if (span >= 900) {
        report['status'] =
            totalBackgroundCalls > 0 &&
                totalSleepMicros > 0 &&
                cache.entries.length > cacheAtFirstLock
            ? 'completed'
            : 'inconclusive_no_background_generation';
        break;
      }
    }
    if (report['status'] == 'locked_running' ||
        report['status'] == 'awaiting_lock') {
      report['status'] = 'incomplete';
    }
    display.value = '测试结束：${report['status']}';
  } catch (e) {
    report.addAll({'status': 'failed', 'errorType': e.runtimeType.toString()});
    display.value = '测试未完成，请查看报告';
  } finally {
    await player?.pause();
    await DeviceTranslationRuntime.instance.unload();
    await AppLog.instance.flush();
    report['finishedAt'] = DateTime.now().toUtc().toIso8601String();
    await save();
  }
}
