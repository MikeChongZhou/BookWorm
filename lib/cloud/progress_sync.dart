import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';

import '../diagnostics/app_log.dart';
import '../models/local_book.dart';
import '../storage/local_library.dart';
import 'cloud_provider.dart';

/// Keeps the existing per-book/per-device JSON protocol. Only the private local
/// cache is new; it is disposable and never authoritative over book progress.
class ProgressSync {
  final LocalLibrary library;
  final String device;
  ProgressSync(this.library, this.device);
  static final Map<String, Future<void>> _queues = {};
  String _scope(CloudProvider cloud) =>
      '${library.root.path}|${cloud.name}|$device';

  Future<T> _serial<T>(CloudProvider cloud, Future<T> Function() action) {
    final scope = _scope(cloud);
    final result = (_queues[scope] ?? Future<void>.value()).then(
      (_) => action(),
    );
    final tail = result.then<void>((_) {}).catchError((Object _) {});
    _queues[scope] = tail;
    tail.whenComplete(() {
      if (identical(_queues[scope], tail)) _queues.remove(scope);
    });
    return result;
  }

  String? _revision(CloudProvider cloud, String key) => cloud is CloudRevisions
      ? (cloud as CloudRevisions).revisionOf(key)
      : null;

  static int compare(Map a, Map b) {
    for (final key in ['section', 'offset', 'audioOffsetMs']) {
      final x = (a[key] as num?)?.toInt() ?? 0;
      final y = (b[key] as num?)?.toInt() ?? 0;
      if (x != y) return x.compareTo(y);
    }
    return 0;
  }

  static String fingerprint(Map p) =>
      '${p['section']}:${p['offset']}:${p['audioOffsetMs'] ?? 0}';

  static bool _valid(Map p, String key) =>
      p['id'] is String &&
      p['device'] is String &&
      key == 'position-${p['id']}-${p['device']}.json' &&
      p['section'] is int &&
      (p['section'] as int) >= 0 &&
      p['offset'] is int &&
      (p['offset'] as int) >= 0 &&
      (p['audioOffsetMs'] == null || p['audioOffsetMs'] is int);

  Future<bool> _upload(
    CloudProvider cloud,
    Set<String> keys,
    Map snapshot,
    _ProgressCache cache, {
    bool ownWriter = false,
  }) async {
    final key = 'position-${snapshot['id']}-$device.json';
    var payload = Map<String, dynamic>.from(snapshot)..['device'] = device;
    // Returning to an earlier page must not erase this device's furthest
    // previously uploaded position.
    final previous = cache.sent[key]?['position'];
    if (previous is Map && compare(previous, payload) > 0) {
      payload = Map<String, dynamic>.from(previous);
    }
    final remote = cache.received[key]?['position'];
    if (remote is Map && compare(remote, payload) > 0) {
      payload = Map<String, dynamic>.from(remote);
    }
    final revision = _revision(cloud, key);
    final sent = cache.sent[key];
    if (keys.contains(key) &&
        (ownWriter || (revision != null && sent?['revision'] == revision)) &&
        sent?['fingerprint'] == fingerprint(payload)) {
      return false;
    }
    await cloud.write(
      key,
      Uint8List.fromList(utf8.encode(jsonEncode(payload))),
    );
    keys.add(key);
    final nextRevision = _revision(cloud, key);
    cache.sent[key] = {
      'fingerprint': fingerprint(payload),
      'position': payload,
      'revision': nextRevision,
    };
    cache.received[key] = {'revision': nextRevision, 'position': payload};
    return true;
  }

  Future<bool> push(CloudProvider cloud, Map<String, dynamic> snapshot) =>
      _serial(cloud, () async {
        final cache = await _ProgressCache.open(library, _scope(cloud));
        final key = 'position-${snapshot['id']}-$device.json';
        final keys = <String>{};
        try {
          if (cache.sent.containsKey(key)) {
            keys.add(key);
          } else {
            // Initial recovery only; regular paragraph uploads use the saved
            // own-device checkpoint and never enumerate the whole cloud.
            keys.addAll(await cloud.list());
            if (keys.contains(key)) {
              final remote = Map<String, dynamic>.from(
                jsonDecode(utf8.decode(await cloud.read(key))) as Map,
              );
              if (!_valid(remote, key)) {
                throw const CloudFailure('Invalid cloud progress');
              }
              cache.received[key] = {
                'revision': _revision(cloud, key),
                'position': remote,
              };
            }
          }
          return await _upload(cloud, keys, snapshot, cache, ownWriter: true);
        } finally {
          await cache.save();
        }
      });

  Future<List<LocalBook>> sync(
    CloudProvider cloud,
    Set<String> keys,
    List<LocalBook> books, {
    LocalBook? Function(String)? liveBook,
    bool Function()? yieldRequested,
  }) => _serial(cloud, () async {
    final cache = await _ProgressCache.open(library, _scope(cloud));
    final map = {for (final book in books) book.id: book};
    final candidates = keys.where((key) {
      final match = RegExp(r'^position-([a-f0-9]{64})-[a-f0-9]+\.json$')
          .firstMatch(key);
      return match != null && map.containsKey(match.group(1));
    }).toList();
    final snapshots = <Map<String, dynamic>>[];
    final changed = <LocalBook>[];
    final committed = <LocalBook>[];
    try {
      // Small independent records share a bounded pool instead of one RTT per
      // book/device in series. Snapshot revisions are captured before each read.
      var index = 0;
      var failed = false;
      await Future.wait(
        List.generate(4, (_) async {
          while (!failed && index < candidates.length) {
            final key = candidates[index++];
            if (yieldRequested?.call() == true) return;
            try {
              final revision = _revision(cloud, key);
              final cached = cache.received[key];
              Map<String, dynamic> payload;
              if (revision != null &&
                  cached?['revision'] == revision &&
                  cached?['position'] is Map) {
                payload = Map<String, dynamic>.from(cached!['position'] as Map);
              } else {
                payload = Map<String, dynamic>.from(
                  jsonDecode(utf8.decode(await cloud.read(key))) as Map,
                );
              }
              if (!_valid(payload, key)) {
                throw const CloudFailure('云端阅读进度格式无效');
              }
              cache.received[key] = {'revision': revision, 'position': payload};
              snapshots.add(payload);
            } catch (_) {
              failed = true;
              rethrow;
            }
          }
        }),
      );
      // Merge the maximum first, then commit once per idle book. Cached records
      // are merged again after a live book becomes idle, so no progress is lost.
      for (final payload in snapshots) {
        final book = map[payload['id']];
        if (book == null || liveBook?.call(book.id) != null) continue;
        final section = payload['section'] as int,
            offset = payload['offset'] as int;
        if (section >= book.sections.length ||
            offset > book.sections[section].text.length) {
          continue;
        }
        final audio = ((payload['audioOffsetMs'] as int?) ?? 0).clamp(
          0,
          24 * 60 * 60 * 1000,
        );
        final bounded = {...payload, 'audioOffsetMs': audio};
        if (compare(bounded, book.position()) > 0) {
          book.locate(section, offset);
          book.audioOffsetMs = audio;
          if (!changed.contains(book)) changed.add(book);
        }
      }
      for (final book in changed) {
        if (yieldRequested?.call() == true) return committed;
        final saved = await library.saveRemotePosition(
          book,
          isActive: () => liveBook?.call(book.id) != null,
        );
        if (saved) committed.add(book);
      }
      for (final book in books) {
        if (yieldRequested?.call() == true) return committed;
        final snapshot = (liveBook?.call(book.id) ?? book).position();
        await _upload(cloud, keys, snapshot, cache);
      }
      return committed;
    } finally {
      cache.received.removeWhere((key, _) => !keys.contains(key));
      cache.sent.removeWhere((key, _) => !keys.contains(key));
      await cache.save();
    }
  });
}

class _ProgressCache {
  final File file;
  final Map<String, Map<String, dynamic>> sent = {}, received = {};
  _ProgressCache(this.file);
  static Future<_ProgressCache> open(LocalLibrary library, String scope) async {
    final id = sha256.convert(utf8.encode(scope));
    final cache = _ProgressCache(File('${library.root.path}/.sync-$id.cache'));
    try {
      if (await cache.file.exists() &&
          await cache.file.length() <= 4 * 1024 * 1024) {
        final data = jsonDecode(await cache.file.readAsString()) as Map;
        if (data['schema'] == 1) {
          for (final pair in [
            (cache.sent, data['sent']),
            (cache.received, data['received']),
          ]) {
            for (final entry in (pair.$2 as Map).entries) {
              final row = Map<String, dynamic>.from(entry.value as Map);
              final position = row['position'];
              if (entry.key is String &&
                  position is Map &&
                  ProgressSync._valid(position, entry.key as String)) {
                pair.$1[entry.key as String] = row;
              }
            }
          }
        }
      }
    } catch (_) {
      cache.sent.clear();
      cache.received.clear();
      AppLog.instance.record('sync', 'cache_read_failed');
    }
    return cache;
  }

  Future<void> save() async {
    try {
      await file.parent.create(recursive: true);
      final temp = File('${file.path}.tmp');
      await temp.writeAsString(
        jsonEncode({'schema': 1, 'sent': sent, 'received': received}),
        flush: true,
      );
      if (Platform.isWindows && await file.exists()) await file.delete();
      await temp.rename(file.path);
    } catch (_) {
      // Cache loss costs requests, never books or authoritative progress.
      AppLog.instance.record('sync', 'cache_write_failed');
    }
  }
}
