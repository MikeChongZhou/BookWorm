import 'dart:typed_data';

import '../diagnostics/app_log.dart';
import 'cloud_provider.dart';

class SyncDiagnostics {
  final String provider;
  final Map<String, ({int elapsedMs, int requests, int bytes})> phases = {};
  SyncDiagnostics(this.provider);
  Future<T> measure<T>(
    String phase,
    Future<T> Function() work, {
    bool request = false,
    int Function(T)? bytes,
  }) async {
    final watch = Stopwatch()..start();
    var size = 0;
    try {
      final value = await work();
      size = bytes?.call(value) ?? 0;
      return value;
    } finally {
      final previous = phases[phase];
      phases[phase] = (
        elapsedMs: (previous?.elapsedMs ?? 0) + watch.elapsedMilliseconds,
        requests: (previous?.requests ?? 0) + (request ? 1 : 0),
        bytes: (previous?.bytes ?? 0) + size,
      );
    }
  }

  void finish() {
    for (final entry in phases.entries) {
      AppLog.instance.record(
        'sync',
        'phase_summary',
        fields: {
          'provider': provider,
          'phase': entry.key,
          'elapsedMs': entry.value.elapsedMs,
          'requests': entry.value.requests,
          'bytes': entry.value.bytes,
        },
      );
    }
  }
}

class MeasuredCloud
    implements CloudProvider, CloudTransferLimits, CloudRevisions {
  final CloudProvider delegate;
  final SyncDiagnostics trace;
  final int maxWorkers;
  MeasuredCloud(this.delegate, this.trace, {this.maxWorkers = 4});
  @override
  String get name => delegate.name;
  @override
  bool get configured => delegate.configured;
  @override
  int get transferChunkBytes => delegate is CloudTransferLimits
      ? (delegate as CloudTransferLimits).transferChunkBytes
      : 4 * 1024 * 1024;
  @override
  int get transferWorkers => delegate is CloudTransferLimits
      ? (delegate as CloudTransferLimits).transferWorkers.clamp(1, maxWorkers)
      : maxWorkers;
  @override
  String? revisionOf(String key) => delegate is CloudRevisions
      ? (delegate as CloudRevisions).revisionOf(key)
      : null;
  @override
  Future<void> connect() => delegate.connect();
  @override
  Future<void> disconnect() => delegate.disconnect();
  @override
  Future<List<String>> list() =>
      trace.measure('listing', delegate.list, request: true);
  String _phase(String key, bool write) => key.startsWith('position-')
      ? (write ? 'position_write' : 'position_read')
      : key.endsWith('.manifest')
      ? (write ? 'manifest_write' : 'manifest_read')
      : (write ? 'content_upload' : 'content_download');
  @override
  Future<Uint8List> read(String key) => trace.measure(
    _phase(key, false),
    () => delegate.read(key),
    request: true,
    bytes: (value) => value.length,
  );
  @override
  Future<void> write(String key, Uint8List bytes) => trace.measure(
    _phase(key, true),
    () => delegate.write(key, bytes),
    request: true,
    bytes: (_) => bytes.length,
  );
}
