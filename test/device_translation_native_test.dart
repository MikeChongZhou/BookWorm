import 'dart:io';
import 'dart:convert';
import 'dart:ffi';

import 'package:flutter_test/flutter_test.dart';
import 'package:llamadart/bookworm_cpu_governor.dart';
import 'package:yuejian/translation/device_translation_runtime.dart';
import 'package:yuejian/translation/device_translation_models.dart';
import 'package:yuejian/translation/translation_protocol.dart';

// Explicit opt-in: never downloads models or runs inference in ordinary tests.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  // Flutter tests do not launch the App's SwiftPM-linked executable.
  final nativeLibrary = Platform.environment['BOOKWORM_NATIVE_LIBRARY'];
  if (nativeLibrary != null) DynamicLibrary.open(nativeLibrary);
  final target = Platform.environment['BOOKWORM_NATIVE_TARGET'] ?? 'zh';
  final promptTarget =
      Platform.environment['BOOKWORM_NATIVE_PROMPT_TARGET'] ?? target;
  const paths = {
    'qwen3.5-2b': 'BOOKWORM_QWEN_2B_PATH',
    'qwen3.5-4b': 'BOOKWORM_QWEN_4B_PATH',
    'qwen3.5-0.8b': 'BOOKWORM_QWEN_08B_PATH',
    'qwen3-0.6b': 'BOOKWORM_QWEN_06B_PATH',
    'hunyuan-0.5b': 'BOOKWORM_HUNYUAN_05B_PATH',
  };
  for (final entry in paths.entries) {
    final model = DeviceTranslationModel.byId(entry.key);
    final path = Platform.environment[entry.value];
    test(
      'native ${model.name} produces a complete reading lesson offline',
      () async {
        final backend = LlamaDeviceInferenceBackend(cpuOnly: true);
        try {
          await backend.load(path!);
          final cancelled = expectLater(
            backend.generate(
              readingTranslationPrompt(promptTarget, true),
              '{"book":"论语","chapter":"学而","excerpt":"学而时习之，不亦说乎？"}',
            ),
            throwsA(anything),
          );
          await Future<void>.delayed(const Duration(milliseconds: 200));
          backend.cancel();
          await cancelled;
          final generationClock = Stopwatch()..start();
          final result = await backend.generate(
            readingTranslationPrompt(promptTarget, true),
            '{"book":"论语","chapter":"学而","excerpt":"学而时习之，不亦说乎？有朋自远方来，不亦乐乎？"}',
          );
          final reportDirectory =
              Platform.environment['BOOKWORM_NATIVE_REPORT_DIRECTORY'];
          if (reportDirectory != null) {
            final folder = Directory(reportDirectory);
            await folder.create(recursive: true);
            // This opt-in test uses only the public Analects fixture above.
            await File('${folder.path}/${model.id}-$target.json').writeAsString(
              jsonEncode({
                'model': model.id,
                'target': target,
                'elapsedMs': generationClock.elapsedMilliseconds,
                'fixture': 'public-analects-xue-er',
                'output': jsonDecode(result),
              }),
            );
          }
          final lesson = parseReadingTranslation(
            result,
            true,
            targetLanguage: target,
          );
          expect(lesson.translation, isNotEmpty);
          expect(lesson.translation, isNot(contains('translation')));
          expect(lesson.sourceLanguage, startsWith('zh'));
          expect(lesson.background, isNotEmpty);
          if (target.split('-').first == 'en') {
            final latin = RegExp(r'[A-Za-z]')
                .allMatches(lesson.translation)
                .length;
            final cjk = RegExp(r'[\u4e00-\u9fff]')
                .allMatches(lesson.translation)
                .length;
            // Public fixture only; report metadata, not generated book content.
            // ignore: avoid_print
            print(
              'target=en translationLatinLetters=$latin translationCjkChars=$cjk',
            );
            expect(latin, greaterThan(20));
            expect(latin, greaterThan(cjk));
            expect(
              RegExp(r'[A-Za-z]').allMatches(lesson.background).length,
              greaterThan(20),
            );
          }
          final metrics = await IOSCpuGovernor.readMetrics();
          expect(metrics['pid'], pid);
          expect(metrics['generatedTokens'], greaterThan(0));
          expect(
            DateTime.tryParse(metrics['lastTokenAt'] as String),
            isNotNull,
          );
        } finally {
          await backend.dispose();
        }
      },
      skip: path == null ? 'Set ${entry.value} to a downloaded GGUF' : false,
      timeout: const Timeout(Duration(minutes: 5)),
    );
  }
}
