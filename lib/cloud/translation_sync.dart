import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show compute;

import '../translation/translation_file.dart';
import 'cloud_provider.dart';

/// Reading progress selects the winning device; its entire translation file
/// replaces the other copy. No entry merging or file-content conflict choice.
class TranslationSync {
  final Directory directory;
  final String device;
  TranslationSync(this.directory, String deviceId)
    : device = sha256
          .convert(utf8.encode(deviceId))
          .toString()
          .substring(0, 16);
  static final Map<String, Future<void>> _queues = {};
  static final Map<String, Set<String>> _partsUploaded = {};
  static const partSize = 192 * 1024, maxSize = 64 * 1024 * 1024;
  String _scope(CloudProvider cloud) =>
      '${directory.path}|${cloud.name}|$device';
  Future<void> _serial(CloudProvider cloud, Future<void> Function() action) {
    final key = _scope(cloud);
    final task = (_queues[key] ?? Future<void>.value())
        .catchError((_) {})
        .then((_) => action());
    final tail = task.catchError((_) {});
    _queues[key] = tail;
    tail.whenComplete(() {
      if (identical(_queues[key], tail)) _queues.remove(key);
    });
    return task;
  }

  static bool validBook(String id) => RegExp(r'^[a-f0-9]{64}$').hasMatch(id);
  static final manifestPattern = RegExp(
    r'^translation-([a-f0-9]{64})\.manifest$',
  );

  Future<void> sync(
    CloudProvider cloud,
    Set<String> known,
    Iterable<String> bookIds, {
    bool upload = true,
    Map<String, Map<String, dynamic>> positions = const {},
  }) => _serial(cloud, () async {
    for (final id in bookIds.where(validBook)) {
      final cache = await TranslationFile.open(id, directory: directory);
      final revision = cache.revision;
      await cache.flush();
      final localEpoch = await cache.epoch(cloud.name);
      var remoteEmpty = false;
      for (final key
          in known
              .where(
                (key) =>
                    key == 'translation-$id.manifest' &&
                    manifestPattern.hasMatch(key),
              )
              .toList()) {
        if (revision != cache.revision) break;
        final raw = await cloud.read(key);
        if (raw.length > 256 * 1024) throw const CloudFailure('翻译文件目录过大');
        final manifest = jsonDecode(utf8.decode(raw));
        if (manifest is! Map ||
            manifest['schema'] != 1 ||
            manifest['bookId'] != id ||
            manifest['hash'] is! String ||
            manifest['size'] is! int ||
            manifest['size'] < 0 ||
            manifest['size'] > maxSize ||
            manifest['parts'] is! List ||
            (manifest['parts'] as List).length > 512) {
          throw const CloudFailure('云端翻译文件格式无效');
        }
        final localPosition = positions[id] ?? const <String, dynamic>{};
        final remotePosition = manifest['position'];
        if (remotePosition is! Map ||
            !['section', 'offset', 'audioOffsetMs'].every(
              (key) => remotePosition[key] is int && remotePosition[key] >= 0,
            )) {
          throw const CloudFailure('云端翻译阅读进度无效');
        }
        final remoteEpoch = manifest['resetEpoch'] ?? 0;
        if (remoteEpoch is! int ||
            remoteEpoch < 0 ||
            remoteEpoch > 9007199254740991) {
          throw const CloudFailure('云端翻译文件格式无效');
        }
        if (remoteEpoch < localEpoch) break;
        if (remoteEpoch > 0 && manifest['size'] == 0) {
          if (manifest['parts'].isNotEmpty ||
              manifest['hash'] != sha256.convert(const <int>[]).toString()) {
            throw const CloudFailure('云端翻译文件校验失败');
          }
          if (revision != cache.revision) break;
          if (remoteEpoch > localEpoch) {
            await cache.deleteLocal(
              provider: cloud.name,
              remoteEpoch: remoteEpoch,
            );
          }
          remoteEmpty = true;
          break;
        }
        // Within one generation only reading progress selects the direction. Equal progress keeps
        // the current local copy; the file contents are never compared.
        if (remoteEpoch == localEpoch &&
            cache.entries.isNotEmpty &&
            _compare(remotePosition, localPosition) <= 0) {
          continue;
        }
        final bytes = BytesBuilder(copy: false);
        for (final p in manifest['parts']) {
          if (p is! Map ||
              p['hash'] is! String ||
              !RegExp(r'^[a-f0-9]{64}$').hasMatch(p['hash']) ||
              p['size'] is! int ||
              p['size'] < 1 ||
              p['size'] > partSize) {
            throw const CloudFailure('云端翻译文件分块无效');
          }
          final partKey = 'translation-part-${p['hash']}.bin';
          final localPart = File(
            '${directory.path}/.cloud-parts/${p['hash']}.bin',
          );
          Uint8List? content;
          if (await localPart.exists()) {
            final local = await localPart.readAsBytes();
            if (local.length == p['size'] &&
                sha256.convert(local).toString() == p['hash']) {
              content = local;
            }
          }
          content ??= await cloud.read(partKey);
          if (content.length != p['size'] ||
              sha256.convert(content).toString() != p['hash']) {
            throw const CloudFailure('翻译文件校验失败');
          }
          if (bytes.length + content.length > maxSize) {
            throw const CloudFailure('翻译文件过大');
          }
          bytes.add(content);
          await localPart.parent.create(recursive: true);
          await localPart.writeAsBytes(content, flush: true);
        }
        final content = bytes.takeBytes();
        if (content.length != manifest['size'] ||
            sha256.convert(content).toString() != manifest['hash']) {
          throw const CloudFailure('翻译文件校验失败');
        }
        final rows = await compute(_decodeRows, content);
        if (rows is! List) throw const CloudFailure('翻译文件格式无效');
        if (revision != cache.revision) break;
        await cache.replace(
          rows,
          provider: cloud.name,
          remoteEpoch: remoteEpoch > localEpoch ? remoteEpoch : null,
        );
        // Do not upload the just-downloaded file again with an older position.
        positions = {
          ...positions,
          id: Map<String, dynamic>.from(remotePosition),
        };
      }
      if (upload &&
          revision == cache.revision &&
          !(remoteEmpty && cache.entries.isEmpty)) {
        await _upload(cloud, id, cache, known, positions[id] ?? const {});
      }
    }
  });

  Future<void> upload(
    CloudProvider cloud,
    String bookId, {
    Map<String, dynamic> position = const {},
  }) async {
    if (!validBook(bookId)) return;
    final cache = await TranslationFile.open(bookId, directory: directory);
    await cache.flush();
    if (cache.entries.isEmpty && await cache.epoch(cloud.name) == 0) return;
    final known = (await cloud.list()).toSet();
    await sync(cloud, known, [bookId], positions: {bookId: position});
  }

  static int _compare(Map a, Map b) {
    for (final key in ['section', 'offset', 'audioOffsetMs']) {
      final difference = ((a[key] as int?) ?? 0).compareTo(
        (b[key] as int?) ?? 0,
      );
      if (difference != 0) return difference;
    }
    return 0;
  }

  Future<void> _upload(
    CloudProvider cloud,
    String id,
    TranslationFile cache,
    Set<String>? known,
    Map<String, dynamic> position,
  ) async {
    final revision = cache.revision;
    final epoch = await cache.epoch(cloud.name);
    if (revision != cache.revision || (cache.entries.isEmpty && epoch == 0)) {
      return;
    }
    final bytes = cache.entries.isEmpty
        ? Uint8List(0)
        : await compute(_encodeRows, cache.snapshot());
    if (bytes.length > maxSize) throw const CloudFailure('翻译文件超过同步大小限制');
    final hash = sha256.convert(bytes).toString();
    final key = 'translation-$id.manifest';
    final parts = <Map<String, dynamic>>[];
    for (var start = 0; start < bytes.length; start += partSize) {
      final content = Uint8List.sublistView(
        bytes,
        start,
        (start + partSize).clamp(0, bytes.length),
      );
      final partHash = sha256.convert(content).toString();
      final partKey = 'translation-part-$partHash.bin';
      if (known == null
          ? !(_partsUploaded[_scope(cloud)]?.contains(partKey) ?? false)
          : !known.contains(partKey)) {
        await cloud.write(partKey, content);
        (_partsUploaded[_scope(cloud)] ??= {}).add(partKey);
      }
      known?.add(partKey);
      parts.add({'hash': partHash, 'size': content.length});
    }
    if (revision != cache.revision) return;
    // Publish only after every immutable part is confirmed.
    await cloud.write(
      key,
      Uint8List.fromList(
        utf8.encode(
          jsonEncode({
            'schema': 1,
            'bookId': id,
            if (epoch > 0) 'resetEpoch': epoch,
            'position': {
              for (final field in ['section', 'offset', 'audioOffsetMs'])
                field: position[field] ?? 0,
            },
            'hash': hash,
            'size': bytes.length,
            'parts': parts,
          }),
        ),
      ),
    );
    known?.add(key);
  }
}

Uint8List _encodeRows(List<Map<String, dynamic>> rows) =>
    Uint8List.fromList(utf8.encode(jsonEncode(rows)));
dynamic _decodeRows(Uint8List bytes) => jsonDecode(utf8.decode(bytes));
