import 'dart:async';
import 'dart:io';

import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'speech_model_spec.dart';

/// Shared, device-local model installation. Books and cloud storage are untouched.
class MeloModel extends ChangeNotifier {
  static final instance = MeloModel();
  static const folder = 'vits-melo-tts-zh_en';
  static const archiveHash =
      'e58351ed7149f290a54534538badd4077cdbe6fddc964b24d0bee870415d1514';
  static const archiveBytes = 167006755;
  String selected = 'system';
  final Set<String> _installed = {};
  bool get installed => isInstalled('melo');
  bool isInstalled(String id) => _installed.contains(id);
  bool busy = false;
  int received = 0;
  int totalBytes = archiveBytes;
  String? error;
  String phase = '';
  Future<void>? _loading;
  Future<Directory> get root async => Directory(
    '${(await getApplicationSupportDirectory()).path}/speech-models',
  );
  Future<String> get path async => pathFor('melo');
  Future<String> pathFor(String id) async =>
      '${(await root).path}/${SpeechModelSpec.forId(id).folder}';

  Future<void> load() => _loading ??= _load();
  Future<void> _load() async {
    final saved = (await SharedPreferences.getInstance()).getString(
      'bookworm_speech_engine',
    );
    selected = SpeechModelSpec.all.any((s) => s.id == saved)
        ? saved!
        : 'system';
    for (final spec in SpeechModelSpec.all) {
      if (await File('${await pathFor(spec.id)}/.complete').exists()) {
        _installed.add(spec.id);
      }
    }
    notifyListeners();
  }

  Future<void> select(String value) async {
    if (value != 'system') SpeechModelSpec.forId(value);
    if (value != 'system' && !isInstalled(value)) {
      throw StateError('请先在设置中下载所选离线语音');
    }
    if (!await (await SharedPreferences.getInstance()).setString(
      'bookworm_speech_engine',
      value,
    )) {
      throw StateError('无法保存语音设置');
    }
    selected = value;
    notifyListeners();
  }

  Future<void> install({
    String modelId = 'melo',
    String? downloadUrl,
    String? expectedHash,
    int? expectedBytes,
  }) async {
    if (busy) return;
    final spec = SpeechModelSpec.forId(modelId);
    final url = Uri.parse(downloadUrl ?? spec.url);
    final hash = expectedHash ?? spec.hash;
    final size = expectedBytes ?? spec.bytes;
    if (url.scheme != 'https' ||
        url.host.isEmpty ||
        url.userInfo.isNotEmpty ||
        !RegExp(r'^[a-fA-F0-9]{64}$').hasMatch(hash) ||
        size <= 0 ||
        size > 1024 * 1024 * 1024) {
      throw const FormatException(
        '模型需要 HTTPS 下载地址、64 位 SHA-256 及正确的文件字节数（最多 1 GB）',
      );
    }
    busy = true;
    received = 0;
    totalBytes =
        size + spec.dependencies.fold(0, (total, asset) => total + asset.bytes);
    error = null;
    phase = '下载 ${spec.label} 模型中';
    notifyListeners();
    final client = HttpClient()
      ..connectionTimeout = const Duration(seconds: 30);
    Directory? work;
    try {
      final base = await root;
      await base.create(recursive: true);
      work = await base.createTemp('${spec.id}-install-');
      final archive = File('${work.path}/model.tar.bz2');
      await downloadVerifiedModel(client, url, archive, size, hash, (count) {
        received = count;
        notifyListeners();
      });
      phase = '校验并安装 ${spec.label} 模型中';
      notifyListeners();
      final stagingPath = work.path;
      await compute(extractSpeechModel, [stagingPath, spec.id]);
      for (final asset in spec.dependencies) {
        final file = File('${work.path}/${spec.folder}/${asset.filename}');
        // Assets bundled in a custom archive are covered by its verified SHA.
        if (await file.exists()) {
          if (await file.length() == 0) {
            throw FormatException('模型文件为空：${asset.filename}');
          }
          totalBytes -= asset.bytes;
          continue;
        }
        phase = '下载 ${spec.label} ${asset.filename}';
        final previous = received;
        await downloadVerifiedModel(
          client,
          Uri.parse(asset.url),
          file,
          asset.bytes,
          asset.hash,
          (count) {
            received = previous + count;
            notifyListeners();
          },
        );
      }
      await File('${work.path}/${spec.folder}/.complete')
          .writeAsString(hash.toLowerCase());
      final destination = Directory(await pathFor(modelId));
      final backup = Directory('${destination.path}.previous');
      if (await backup.exists()) await backup.delete(recursive: true);
      if (await destination.exists()) await destination.rename(backup.path);
      try {
        await Directory('${work.path}/${spec.folder}').rename(destination.path);
      } catch (_) {
        if (await backup.exists()) await backup.rename(destination.path);
        rethrow;
      }
      if (await backup.exists()) await backup.delete(recursive: true);
      if (downloadUrl != null) {
        final prefs = await SharedPreferences.getInstance();
        await prefs.setString('custom_${modelId}_url', downloadUrl);
        await prefs.setString('custom_${modelId}_hash', hash.toLowerCase());
        await prefs.setInt('custom_${modelId}_bytes', size);
      }
      _installed.add(modelId);
    } catch (e) {
      error = e.toString();
    } finally {
      client.close(force: true);
      if (work != null && await work.exists()) {
        await work.delete(recursive: true);
      }
      busy = false;
      phase = '';
      notifyListeners();
    }
  }
}

/// Legacy entry point retained for existing Melo installations and native checks.
void extractMelo(String staging) => extractSpeechModel([staging, 'melo']);

/// File-backed decoding and validation run outside the UI isolate.
/// Only one top-level model directory is accepted; its name can vary by mirror.
void extractSpeechModel(List<String> args) {
  final staging = args[0];
  final spec = SpeechModelSpec.forId(args[1]);
  final compressed = InputFileStream('$staging/model.tar.bz2');
  final tarPath = '$staging/model.tar';
  final output = OutputFileStream(tarPath);
  try {
    BZip2Decoder().decodeStream(compressed, output, verify: true);
  } finally {
    compressed.closeSync();
    output.closeSync();
  }
  final input = InputFileStream(tarPath);
  String? top;
  try {
    final archive = TarDecoder().decodeStream(input, verify: true);
    for (final entry in archive) {
      final parts = entry.name.replaceAll('\\', '/').split('/');
      if (parts.first.isEmpty ||
          parts.first == '.' ||
          parts.first.contains(':') ||
          parts.contains('..') ||
          entry.isSymbolicLink ||
          (top != null && parts.first != top)) {
        throw const FormatException('不安全的模型文件路径');
      }
      top ??= parts.first;
    }
    if (top == null) throw const FormatException('空模型包');
    extractArchiveToDiskSync(
      archive,
      staging,
      throwOnError: true,
      maxSize: 1024 * 1024 * 1024,
    );
  } finally {
    input.closeSync();
  }
  final source = Directory('$staging/$top');
  validateSpeechModel(source.path, spec.id);
  final destination = '$staging/${spec.folder}';
  if (source.path != destination) source.renameSync(destination);
  File('$destination/.complete').writeAsStringSync(spec.hash);
}

void validateSpeechModel(String folder, String modelId) {
  final spec = SpeechModelSpec.forId(modelId);
  for (final name in spec.requiredFiles) {
    final file = File('$folder/$name');
    if (!file.existsSync() || file.lengthSync() == 0) {
      throw FormatException('模型缺少文件：$name');
    }
  }
  if (modelId == 'melo' && !Directory('$folder/dict').existsSync()) {
    throw const FormatException('模型缺少词典');
  }
  if (modelId == 'kokoro' &&
      !['model.onnx', 'model.int8.onnx'].any(
        (name) =>
            File('$folder/$name').existsSync() &&
            File('$folder/$name').lengthSync() > 0,
      )) {
    throw const FormatException('模型缺少 model.onnx 或 model.int8.onnx');
  }
}

/// All components are verified before an installed model is replaced.
Future<void> downloadVerifiedModel(
  HttpClient client,
  Uri url,
  File file,
  int size,
  String hash,
  void Function(int) progress,
) async {
  final response = await (await client.getUrl(url))
      .close()
      .timeout(const Duration(seconds: 60));
  if (response.statusCode != 200) {
    throw HttpException('模型下载失败：HTTP ${response.statusCode}');
  }
  final sink = file.openWrite();
  var received = 0;
  var updated = DateTime.now();
  try {
    await for (final bytes in response.timeout(const Duration(seconds: 60))) {
      received += bytes.length;
      if (received > size) throw const FormatException('模型大小不匹配');
      sink.add(bytes);
      if (DateTime.now().difference(updated).inMilliseconds > 200) {
        progress(received);
        updated = DateTime.now();
      }
    }
  } finally {
    await sink.close();
  }
  if (received != size) throw const FormatException('模型下载不完整');
  if ((await sha256.bind(file.openRead()).first).toString() !=
      hash.toLowerCase()) {
    throw const FormatException('模型校验失败，请重新下载');
  }
  progress(received);
}
