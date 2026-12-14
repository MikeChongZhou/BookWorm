import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'device_translation_models.dart';

/// A download never becomes loadable until size, GGUF magic and SHA256 pass.
/// Partial files survive interruption and resume against a pinned revision.
class DeviceModelStore extends ChangeNotifier {
  static final instance = DeviceModelStore();
  DeviceModelStore({
    Future<Directory> Function()? directory,
    HttpClient Function()? clientFactory,
  }) : _directory = directory ?? getApplicationSupportDirectory,
       _clientFactory = clientFactory ?? HttpClient.new;
  final Future<Directory> Function() _directory;
  final HttpClient Function() _clientFactory;
  final Set<String> installed = {};
  String? activeId, error;
  int receivedBytes = 0;
  bool verifying = false;
  bool get busy => activeId != null;
  bool _cancelled = false;
  HttpClient? _client;
  Future<void>? _operation;
  Future<void>? _initializing;

  Future<Directory> get root async =>
      Directory('${(await _directory()).path}/translation-models');
  Future<File> file(DeviceTranslationModel model) async =>
      File('${(await root).path}/${model.filename}');
  Future<void> initialize() => _initializing ??= _scan();
  Future<void> _scan() async {
    for (final model in DeviceTranslationModel.all) {
      if (await isInstalled(model)) installed.add(model.id);
    }
    notifyListeners();
  }

  Future<bool> isInstalled(DeviceTranslationModel model) async {
    final f = await file(model);
    final marker = File('${f.path}.verified');
    if (!await f.exists() || !await marker.exists()) return false;
    final stat = await f.stat();
    // The marker is written only after validation; binding it to mtime detects
    // accidental replacement without hashing gigabytes on every paragraph.
    return stat.size == model.bytes &&
        await marker.readAsString() == _stamp(model, stat);
  }

  String _stamp(DeviceTranslationModel m, FileStat s) =>
      '${m.sha256}:${s.size}:${s.modified.microsecondsSinceEpoch}';

  Future<void> download(DeviceTranslationModel model) {
    if (busy) throw StateError('已有模型正在下载或校验');
    activeId = model.id;
    error = null;
    receivedBytes = 0;
    _cancelled = false;
    notifyListeners();
    final task = _download(model);
    _operation = task;
    return task;
  }

  void cancel() {
    _cancelled = true;
    _client?.close(force: true);
  }

  Future<void> remove(DeviceTranslationModel model) async {
    if (busy) throw StateError('请先结束模型下载');
    final f = await file(model);
    for (final path in [f.path, '${f.path}.verified', '${f.path}.part']) {
      final entry = File(path);
      if (await entry.exists()) await entry.delete();
    }
    installed.remove(model.id);
    notifyListeners();
  }

  Future<void> _download(DeviceTranslationModel model) async {
    RandomAccessFile? output;
    try {
      final f = await file(model);
      await f.parent.create(recursive: true);
      final partial = File('${f.path}.part');
      var offset = await partial.exists() ? await partial.length() : 0;
      if (offset > model.bytes) {
        await partial.delete();
        offset = 0;
      }
      receivedBytes = offset;
      if (offset < model.bytes) {
        final client = _clientFactory();
        _client = client;
        client.connectionTimeout = const Duration(seconds: 30);
        final request = await client.getUrl(model.url);
        request.headers.set(HttpHeaders.acceptEncodingHeader, 'identity');
        if (offset > 0) {
          request.headers.set(HttpHeaders.rangeHeader, 'bytes=$offset-');
        }
        final response = await request.close().timeout(
          const Duration(seconds: 60),
        );
        if (response.statusCode == 200) {
          offset = 0; // Server ignored Range: restart rather than concatenate.
        } else if (response.statusCode == 206) {
          final expected = 'bytes $offset-${model.bytes - 1}/${model.bytes}';
          if (response.headers.value(HttpHeaders.contentRangeHeader) !=
              expected) {
            throw const FormatException('模型续传响应无效');
          }
        } else {
          throw HttpException('模型下载返回 HTTP ${response.statusCode}');
        }
        if (response.contentLength >= 0 &&
            response.contentLength != model.bytes - offset) {
          throw const FormatException('模型下载大小不符');
        }
        output = await partial.open(
          mode: offset > 0 ? FileMode.append : FileMode.write,
        );
        receivedBytes = offset;
        var lastNotice = DateTime.now();
        await for (final data in response.timeout(
          const Duration(seconds: 60),
        )) {
          if (_cancelled) throw StateError('下载已取消，可稍后继续');
          if (receivedBytes + data.length > model.bytes) {
            throw const FormatException('模型下载大小超出预期');
          }
          await output.writeFrom(data);
          receivedBytes += data.length;
          if (DateTime.now().difference(lastNotice).inMilliseconds >= 250) {
            lastNotice = DateTime.now();
            notifyListeners();
          }
        }
        await output.flush();
        await output.close();
        output = null;
      }
      if (_cancelled) throw StateError('下载已取消，可稍后继续');
      verifying = true;
      notifyListeners();
      final valid = await validateFile(partial.path, model.bytes, model.sha256);
      if (!valid) {
        await partial.delete();
        throw const FormatException('模型校验失败，请重新下载');
      }
      if (_cancelled) throw StateError('下载已取消，可稍后继续');
      // Never replace a previously usable file until the new one is complete.
      await partial.rename(f.path);
      await File('${f.path}.verified')
          .writeAsString(_stamp(model, await f.stat()), flush: true);
      installed.add(model.id);
    } catch (e) {
      error = _cancelled
          ? '下载已取消，可稍后继续'
          : e is FormatException
          ? e.message
          : '模型下载失败，请检查网络和剩余存储空间后重试';
      rethrow;
    } finally {
      await output?.close();
      _client?.close(force: true);
      _client = null;
      activeId = null;
      verifying = false;
      _operation = null;
      notifyListeners();
    }
  }

  static Future<bool> validateFile(String path, int bytes, String hash) =>
      Isolate.run(() async {
        final f = File(path);
        if (!await f.exists() || await f.length() != bytes) return false;
        final input = await f.open();
        try {
          if (ascii.decode(await input.read(4), allowInvalid: true) != 'GGUF') {
            return false;
          }
        } finally {
          await input.close();
        }
        return (await sha256.bind(f.openRead()).first).toString() == hash;
      });

  Future<void> close() async {
    cancel();
    try {
      await _operation;
    } catch (_) {
      /* Download caller owns the error. */
    }
  }
}
