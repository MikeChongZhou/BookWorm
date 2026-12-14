import 'dart:collection';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:math' as math;

import 'package:ffi/ffi.dart';

/// Rolling whole-process CPU budget, measured in CPU microseconds per wall
/// microsecond (1.0 means one fully occupied core, not all phone cores).
class ProcessCpuBudget {
  ProcessCpuBudget({this.target = .4, this.burstMicros = 40000});
  final double target;
  final int burstMicros;
  final _samples = Queue<(int, int)>();
  void reset() => _samples.clear();
  int delayMicros(int wall, int cpu) {
    if (_samples.isNotEmpty &&
        (wall < _samples.last.$1 || cpu < _samples.last.$2)) {
      reset();
    }
    _samples.add((wall, cpu));
    while (_samples.length > 1 && wall - _samples.elementAt(1).$1 > 60000000) {
      _samples.removeFirst();
    }
    var debt = 0.0;
    // Both short and 60-second windows: don't spend a minute's budget in a burst.
    for (final window in [1000000, 10000000, 60000000]) {
      var base = _samples.first;
      for (final sample in _samples) {
        if (sample.$1 >= wall - window) break;
        base = sample;
      }
      final cpuUsed = cpu - base.$2;
      final elapsed = wall - base.$1;
      debt = math.max(debt, cpuUsed - elapsed * target - burstMicros);
    }
    return math.max(0, (debt / target).ceil());
  }
}

typedef _GetUsageNative = Int32 Function(Int32, Pointer<Void>);
typedef _GetUsageDart = int Function(int, Pointer<Void>);

class IOSCpuGovernor {
  IOSCpuGovernor({bool? enabled}) : enabled = enabled ?? Platform.isIOS;
  final bool enabled;
  static String get policyPath =>
      '${Directory.systemTemp.path}/bookworm-cpu-policy.json';
  static String get metricsPath =>
      '${Directory.systemTemp.path}/bookworm-cpu-metrics.json';
  static Future<Map<String, dynamic>> readMetrics() async {
    try {
      return Map<String, dynamic>.from(
        jsonDecode(await File(metricsPath).readAsString()) as Map,
      );
    } catch (_) {
      return {};
    }
  }

  final _clock = Stopwatch()..start();
  final _budget = ProcessCpuBudget();
  _GetUsageDart? _usage;
  Pointer<Uint8>? _buffer;
  int _lastPolicy = -1000000, _lastMetrics = -1000000;
  int _sleptMicros = 0, _decodeCalls = 0, _backgroundCalls = 0;
  final int _worker = DateTime.now().microsecondsSinceEpoch;
  int _generatedTokens = 0, _generationStartedMicros = 0;
  String? _lastTokenAt;
  void beginGeneration() {
    _generatedTokens = 0;
    _lastTokenAt = null;
    _generationStartedMicros = DateTime.now().microsecondsSinceEpoch;
    _writeMetrics(force: true);
  }

  void tokenGenerated() {
    _generatedTokens++;
    _lastTokenAt = DateTime.now().toUtc().toIso8601String();
    _writeMetrics();
  }

  void flushMetrics() => _writeMetrics(force: true);
  bool _background = true; // Fail conservatively if native policy isn't ready.
  bool Function()? isCancelled;
  bool get background {
    _refreshPolicy();
    return enabled && _background;
  }

  void _refreshPolicy() {
    if (!enabled || _clock.elapsedMicroseconds - _lastPolicy < 100000) return;
    _lastPolicy = _clock.elapsedMicroseconds;
    try {
      final value = jsonDecode(File(policyPath).readAsStringSync()) as Map;
      final next = value['pid'] == pid ? value['background'] != false : true;
      if (next != _background) {
        _background = next;
        _budget.reset();
      }
    } catch (_) {
      _background = true;
    }
  }

  int _cpuMicros() {
    _usage ??= DynamicLibrary.process()
        .lookupFunction<_GetUsageNative, _GetUsageDart>('getrusage');
    _buffer ??= calloc<Uint8>(256);
    if (_usage!(0, _buffer!.cast()) != 0) {
      throw StateError('CPU accounting unavailable');
    }
    // Darwin arm64 timeval has a 64-bit seconds field and a 32-bit usec
    // field followed by padding. Never interpret that padding as CPU time.
    final values = _buffer!.cast<Int64>();
    final userUsec = (_buffer! + 8).cast<Int32>().value;
    final systemUsec = (_buffer! + 24).cast<Int32>().value;
    return (values[0] + values[2]) * 1000000 + userUsec + systemUsec;
  }

  void waitForBudget() {
    if (!enabled) return;
    _refreshPolicy();
    if (!_background) {
      _writeMetrics();
      return;
    }
    while (_background && !(isCancelled?.call() ?? false)) {
      final delay = _budget.delayMicros(
        _clock.elapsedMicroseconds,
        _cpuMicros(),
      );
      _writeMetrics();
      if (delay <= 0) break;
      final wait = math.min(delay, 50000);
      final tick = Stopwatch()..start();
      // This is the native inference worker isolate, never the UI/audio isolate.
      sleep(Duration(microseconds: wait));
      _sleptMicros += tick.elapsedMicroseconds;
      _refreshPolicy();
    }
  }

  void beforeDecode() {
    waitForBudget();
    _decodeCalls++;
    if (background) _backgroundCalls++;
  }

  void afterDecode() {
    if (!enabled) return;
    if (background) {
      _budget.delayMicros(_clock.elapsedMicroseconds, _cpuMicros());
    }
    _writeMetrics();
  }

  void _writeMetrics({bool force = false}) {
    if (!force && _clock.elapsedMicroseconds - _lastMetrics < 1000000) return;
    _lastMetrics = _clock.elapsedMicroseconds;
    try {
      final f = File('$metricsPath.tmp');
      f.writeAsStringSync(
        jsonEncode({
          'pid': pid,
          'worker': _worker,
          'background': _background,
          'sleepMicros': _sleptMicros,
          'decodeCalls': _decodeCalls,
          'backgroundDecodeCalls': _backgroundCalls,
          'target': _budget.target,
          'generationStartedMicros': _generationStartedMicros,
          'generatedTokens': _generatedTokens,
          'lastTokenAt': _lastTokenAt,
        }),
      );
      f.renameSync(metricsPath);
    } catch (_) {
      /* Telemetry must not interrupt inference. */
    }
  }

  void dispose() {
    if (_buffer != null) calloc.free(_buffer!);
    _buffer = null;
  }
}
