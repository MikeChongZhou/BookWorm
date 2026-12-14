import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:yuejian/audio/melo_model.dart';
import 'package:yuejian/audio/melo_speech.dart';
import 'package:yuejian/audio/speech_model_spec.dart';
import 'package:yuejian/audio/zipvoice_reference.dart';

class RealNetwork extends HttpOverrides {}

class LocalModels extends MeloModel {
  final Directory directory;
  LocalModels(this.directory);
  @override
  Future<Directory> get root async => directory;
}

Uint8List referenceWave({int channels = 1, int seconds = 2}) {
  final bytes = Uint8List(44 + 16000 * 2 * seconds);
  final b = ByteData.sublistView(bytes);
  for (final item in [(0, 'RIFF'), (8, 'WAVE'), (12, 'fmt '), (36, 'data')]) {
    bytes.setRange(item.$1, item.$1 + 4, item.$2.codeUnits);
  }
  b.setUint32(4, bytes.length - 8, Endian.little);
  b.setUint32(16, 16, Endian.little);
  b.setUint16(20, 1, Endian.little);
  b.setUint16(22, channels, Endian.little);
  b.setUint32(24, 16000, Endian.little);
  b.setUint32(28, 32000, Endian.little);
  b.setUint16(32, 2, Endian.little);
  b.setUint16(34, 16, Endian.little);
  b.setUint32(40, bytes.length - 44, Endian.little);
  return bytes;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late Directory root;
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    root = await Directory.systemTemp.createTemp('bookworm-models-check-');
  });
  tearDown(() => root.delete(recursive: true));

  test(
    'legacy Melo choice and files survive adding new architectures',
    () async {
      SharedPreferences.setMockInitialValues({
        'bookworm_speech_engine': 'melo',
      });
      final old = Directory('${root.path}/${MeloModel.folder}');
      await old.create();
      await File('${old.path}/.complete').writeAsString('legacy');
      final models = LocalModels(root);
      await models.load();
      expect(models.selected, 'melo');
      expect(models.installed, true);
      expect(models.isInstalled('kokoro'), false);
      await expectLater(models.select('kokoro'), throwsStateError);
      await models.select('system');
      expect(models.installed, true);
    },
  );

  test(
    'Kokoro and ZipVoice installs are independent and choice persists',
    () async {
      for (final id in ['kokoro', 'zipvoice']) {
        final dir = Directory(
          '${root.path}/${SpeechModelSpec.forId(id).folder}',
        );
        await dir.create();
        await File('${dir.path}/.complete').writeAsString('verified');
      }
      final models = LocalModels(root);
      await models.load();
      for (final id in ['kokoro', 'zipvoice']) {
        await models.select(id);
        final reload = LocalModels(root);
        await reload.load();
        expect(reload.selected, id);
        expect(reload.isInstalled('kokoro'), true);
        expect(reload.isInstalled('zipvoice'), true);
      }
      expect(models.installed, false);
      await expectLater(models.select('unknown'), throwsArgumentError);
    },
  );

  test('ZipVoice download size includes vocoder and English lexicon', () {
    final spec = SpeechModelSpec.forId('zipvoice');
    expect(spec.downloadBytes, 169625967);
    expect(spec.dependencies.map((a) => a.filename), [
      'vocos_24khz.onnx',
      'lexicon-en-us.txt',
    ]);
  });

  test('each architecture config routes to its own native model', () async {
    final path = root.path;
    final melo = offlineTtsConfig(path, 'melo');
    expect(melo.model.vits.model, '$path/model.onnx');
    expect(melo.model.kokoro.model, isEmpty);
    final kokoro = offlineTtsConfig(path, 'kokoro');
    expect(kokoro.model.kokoro.model, '$path/model.onnx');
    await File('$path/model.int8.onnx').writeAsBytes([1]);
    expect(
      offlineTtsConfig(path, 'kokoro').model.kokoro.model,
      '$path/model.int8.onnx',
    );
    expect(kokoro.model.vits.model, isEmpty);
    expect(kokoro.model.kokoro.lexicon, contains('lexicon-zh.txt'));
    final zipvoice = offlineTtsConfig(path, 'zipvoice');
    expect(zipvoice.model.zipvoice.vocoder, '$path/vocos_24khz.onnx');
    expect(zipvoice.model.zipvoice.encoder, '$path/encoder.int8.onnx');
    expect(zipvoice.model.vits.model, isEmpty);
    expect(zipvoice.ruleFsts, isEmpty);
    expect(() => offlineTtsConfig(path, 'unknown'), throwsArgumentError);
  });

  test(
    'model extraction rejects traversal before writing outside staging',
    () async {
      final archive = Archive()
        ..addFile(ArchiveFile('bad/../escape.txt', 1, [1]));
      await File('${root.path}/model.tar.bz2')
          .writeAsBytes(BZip2Encoder().encode(TarEncoder().encode(archive)));
      expect(
        () => extractSpeechModel([root.path, 'kokoro']),
        throwsFormatException,
      );
      expect(await File('${root.path}/escape.txt').exists(), false);
    },
  );

  test(
    'wrong architecture and empty required assets fail validation',
    () async {
      final path = root.path;
      for (final name in SpeechModelSpec.forId('kokoro').requiredFiles) {
        await File('$path/$name').writeAsBytes([1]);
      }
      expect(() => validateSpeechModel(path, 'kokoro'), throwsFormatException);
      await File('$path/model.int8.onnx').writeAsBytes([1]);
      validateSpeechModel(path, 'kokoro');
      expect(() => validateSpeechModel(path, 'melo'), throwsFormatException);
      expect(
        () => validateSpeechModel(path, 'zipvoice'),
        throwsFormatException,
      );
      await File('$path/voices.bin').writeAsBytes([]);
      expect(() => validateSpeechModel(path, 'kokoro'), throwsFormatException);
    },
  );

  test('reference import validates mono duration and keeps previous files on error', () async {
    final wave = referenceWave();
    validateReferenceWave(wave);
    expect(
      () => validateReferenceWave(referenceWave(channels: 2)),
      throwsFormatException,
    );
    expect(
      () => validateReferenceWave(referenceWave(seconds: 16)),
      throwsFormatException,
    );
    expect(
      () => validateReferenceWave(wave.sublist(0, 50)),
      throwsFormatException,
    );
    await ZipVoiceReference.install(root, wave, '我的参考录音。');
    final original = File('${root.path}/zipvoice-reference/reference.wav');
    expect(await original.readAsBytes(), wave);
    await expectLater(
      ZipVoiceReference.install(root, referenceWave(channels: 2), '坏文件'),
      throwsFormatException,
    );
    await expectLater(
      ZipVoiceReference.install(root, wave, ''),
      throwsFormatException,
    );
    expect(await original.readAsBytes(), wave);
    expect(
      await File('${root.path}/zipvoice-reference/reference.txt')
          .readAsString(),
      '我的参考录音。',
    );
  });

  test(
    'component downloads verify exact bytes and hash',
    () => HttpOverrides.runWithHttpOverrides(() async {
      final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
      final serving = server.forEach((request) async {
        request.response.add([1, 2, 3]);
        await request.response.close();
      });
      final client = HttpClient();
      try {
        final uri = Uri.parse('http://127.0.0.1:${server.port}/component');
        final target = File('${root.path}/component');
        await downloadVerifiedModel(
          client,
          uri,
          target,
          3,
          sha256.convert([1, 2, 3]).toString(),
          (_) {},
        );
        expect(await target.readAsBytes(), [1, 2, 3]);
        await expectLater(
          downloadVerifiedModel(client, uri, target, 3, '0' * 64, (_) {}),
          throwsFormatException,
        );
        await expectLater(
          downloadVerifiedModel(client, uri, target, 2, '0' * 64, (_) {}),
          throwsFormatException,
        );
      } finally {
        client.close(force: true);
        await server.close(force: true);
        await serving;
      }
    }, RealNetwork()),
  );
}
