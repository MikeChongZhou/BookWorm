import 'dart:async';

import '../diagnostics/app_log.dart';
import 'progress_sync.dart';

/// Coalesces real progress changes. No heartbeat traffic or polling.
class ProgressUploadQueue {
  final Future<void> Function(Map<String, dynamic>) send;
  final Duration debounce;
  final Map<String, Map<String, dynamic>> _pending = {};
  Future<void>? _running;
  bool _closed = false;
  ProgressUploadQueue(
    this.send, {
    this.debounce = const Duration(milliseconds: 750),
  });

  void submit(Map<String, dynamic> snapshot) {
    if (_closed) return;
    final id = snapshot['id'] as String;
    final previous = _pending[id];
    if (previous == null || ProgressSync.compare(snapshot, previous) >= 0) {
      _pending[id] = Map<String, dynamic>.from(snapshot);
    }
    retry();
  }

  void retry() {
    if (_closed || _running != null || _pending.isEmpty) return;
    _running = _drain().whenComplete(() => _running = null);
  }

  Future<void> _drain() async {
    while (!_closed && _pending.isNotEmpty) {
      await Future<void>.delayed(debounce);
      if (_closed) return;
      final id = _pending.keys.first;
      final snapshot = _pending.remove(id)!;
      try {
        await send(snapshot);
      } catch (error) {
        final next = _pending[id];
        if (next == null || ProgressSync.compare(snapshot, next) > 0) {
          _pending[id] = snapshot;
        }
        AppLog.instance.record(
          'sync',
          'paragraph_progress_pending',
          fields: {'errorType': error.runtimeType.toString()},
        );
        // Retry on another completed paragraph or foreground resume, never
        // spin an offline background loop.
        return;
      }
    }
  }

  Future<void> flush() async {
    retry();
    await _running;
  }

  void close() {
    _closed = true;
  }
}
