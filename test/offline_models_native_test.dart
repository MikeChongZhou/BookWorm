import 'dart:async';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuejian/audio/melo_model.dart';
import 'package:yuejian/audio/melo_speech.dart';
import 'package:yuejian/audio/speech_model_spec.dart';

void main() {
  for (final modelId in ['kokoro', 'zipvoice']) {
    test(
      'real $modelId archive extracts and native worker produces audio',
      () async {
        final spec = SpeechModelSpec.forId(modelId);
        final archive = File(
          Platform.environment['BOOKWORM_${modelId.toUpperCase()}_ARCHIVE']!,
        );
        expect(await archive.length(), spec.bytes);
        expect(
          (await sha256.bind(archive.openRead()).first).toString(),
          spec.hash,
        );
        final staging = await Directory.systemTemp.createTemp(
          'bookworm-$modelId-native-',
        );
        addTearDown(() => staging.delete(recursive: true));
        await archive.copy('${staging.path}/model.tar.bz2');
        await Isolate.run(() => extractSpeechModel([staging.path, modelId]));
        final path = '${staging.path}/${spec.folder}';
        var referencePath = '';
        if (modelId == 'zipvoice') {
          final vocoder = File(Platform.environment['BOOKWORM_VOCODER']!);
          expect(
            (await sha256.bind(vocoder.openRead()).first).toString(),
            SpeechModelSpec.vocoderHash,
          );
          await vocoder.copy('$path/vocos_24khz.onnx');
          await File(Platform.environment['BOOKWORM_EN_LEXICON']!)
              .copy('$path/lexicon-en-us.txt');
          referencePath = '${staging.path}/reference';
          await Directory(referencePath).create();
          // Official test fixture is used only here, never selected as an app voice.
          await File('$path/test_wavs/news-female.wav')
              .copy('$referencePath/reference.wav');
          await File('$referencePath/reference.txt')
              .writeAsString('各位村民, 大家新年好! 近期, 湖北省武汉市等多个地区');
        }
        final receive = ReceivePort();
        final messages = StreamIterator<dynamic>(receive);
        final worker = await Isolate.spawn(meloWorker, [
          receive.sendPort,
          path,
          Platform.environment['BOOKWORM_SHERPA_LIB']!,
          modelId,
          if (modelId == 'zipvoice') referencePath,
        ]);
        addTearDown(() {
          worker.kill();
          receive.close();
        });
        await messages.moveNext();
        expect(messages.current[0], -2, reason: '${messages.current}');
        expect(messages.current[1], modelId == 'kokoro' ? 103 : 1);
        await messages.moveNext();
        expect(messages.current, isA<SendPort>());
        final sender = messages.current as SendPort;
        for (var i = 1; i <= 2; i++) {
          final wav = '${staging.path}/$i.wav';
          sender.send([
            i,
            i == 1
                ? '书虫离线听书测试。今天的天气很好。'
                : 'Reading books makes every day better.',
            wav,
            modelId == 'kokoro' ? (i == 1 ? 3 : 0) : 0,
          ]);
          await messages.moveNext();
          expect(messages.current, [i, true, wav]);
          final bytes = await File(wav).readAsBytes();
          expect(String.fromCharCodes(bytes.take(4)), 'RIFF');
          expect(
            bytes.length,
            greaterThan(10000),
            reason: '$modelId utterance $i',
          );
          final data = ByteData.sublistView(bytes);
          var peak = 0;
          for (var offset = 44; offset + 1 < bytes.length; offset += 2) {
            final value = data.getInt16(offset, Endian.little).abs();
            if (value > peak) peak = value;
          }
          expect(peak, greaterThan(100), reason: 'Audio should not be silent');
        }
        sender.send([3, null]);
        await messages.moveNext();
        expect(messages.current, [3, true, 'closed']);
        await messages.cancel();
      },
      skip:
          Platform.environment['BOOKWORM_${modelId.toUpperCase()}_ARCHIVE'] ==
          null,
      timeout: const Timeout(Duration(minutes: 5)),
    );
  }
}
