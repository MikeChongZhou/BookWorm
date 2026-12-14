import 'dart:async';
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';

import 'package:flutter/widgets.dart';
import 'package:llamadart/llamadart.dart';
import 'package:llamadart/bookworm_cpu_governor.dart';
import 'package:flutter/services.dart';

import '../diagnostics/app_log.dart';
import 'device_model_store.dart';
import 'device_translation_models.dart';
import 'paragraph_lesson.dart';
import 'translation_protocol.dart';
import 'translation_trace.dart';

abstract interface class DeviceInferenceBackend {
  Future<void> load(String path);
  Future<String> generate(String system, String user);
  void cancel();
  Future<void> dispose();
}

/// Native inference runs in llamadart's worker isolate, never via HTTP/Ollama.
class LlamaDeviceInferenceBackend implements DeviceInferenceBackend {
  LlamaDeviceInferenceBackend({bool? cpuOnly})
    : cpuOnly = cpuOnly ?? (Platform.isIOS || Platform.isAndroid);
  final bool cpuOnly;
  LlamaEngine? _engine;
  ChatGenerationTask? _task;
  @override
  Future<void> load(String path) async {
    await LlamaLogging.configure(); // Disable native/Dart prompt logging.
    _engine = await LlamaEngine.load(
      LlamaModel(ModelSource.path(path)),
      params: ModelParams(
        contextSize: 8192,
        numberOfThreads: 2,
        numberOfThreadsBatch: 2,
        batchSize: 256,
        microBatchSize: 64,
        // Mobile CPU avoids dependence on GPU execution while locked.
        gpuLayers: cpuOnly ? 0 : ModelParams.maxGpuLayers,
      ),
    );
  }

  @override
  Future<String> generate(String system, String user) async {
    final engine = _engine;
    if (engine == null) throw StateError('离线模型尚未加载');
    final excerpt = (jsonDecode(user) as Map)['excerpt'] as String;
    final cjk = RegExp(r'[\u4e00-\u9fff]').allMatches(excerpt).length;
    final latin = RegExp(r'[A-Za-z]').allMatches(excerpt).length;
    // The original language is independent of the requested output language.
    final sourceHint = cjk > latin ? 'zh' : null;
    final task = engine.createTask(
      [
        LlamaChatMessage.fromText(role: LlamaChatRole.system, text: system),
        LlamaChatMessage.fromText(role: LlamaChatRole.user, text: user),
      ],
      enableThinking: false,
      chatTemplateKwargs: const {'enable_thinking': false},
      params: const GenerationParams(maxTokens: 4096, temp: 0.2),
      responseFormat: {
        'type': 'json_schema',
        'json_schema': {
          'name': 'reading_translation',
          'strict': true,
          'schema': {
            'type': 'object',
            'properties': {
              'translation': {'type': 'string'},
              'background': {'type': 'string'},
              'sourceLanguage': {
                'type': 'string',
                if (sourceHint != null)
                  'enum': [sourceHint]
                else
                  'pattern': r'^[a-z]{2,3}(?:-[A-Za-z0-9]{2,8})*$',
              },
            },
            'required': ['translation', 'background', 'sourceLanguage'],
            'additionalProperties': false,
          },
        },
      },
    );
    _task = task;
    try {
      final completion = await task.result;
      return completion.text;
    } finally {
      await task.done; // Native cleanup must finish before reusing the context.
      if (identical(_task, task)) _task = null;
    }
  }

  @override
  void cancel() => _task?.cancel();
  @override
  Future<void> dispose() async {
    cancel();
    await _task?.done;
    await _engine?.dispose();
    _engine = null;
  }
}

class _DeviceRequestTrace {
  final String model;
  final int request;
  final Map<String, Object?> fields;
  int generationStartedMicros = 0;
  String? cancelSource;
  _DeviceRequestTrace(this.model, this.request, this.fields);
}

/// One model/context and one generation at a time across readers. Cancellation
/// invalidates queued calls too, so seeking cannot play a stale paragraph.
class DeviceTranslationRuntime extends ChangeNotifier
    with WidgetsBindingObserver {
  static final instance = DeviceTranslationRuntime();
  static bool get supported =>
      (Platform.isIOS || Platform.isAndroid) && sizeOf<IntPtr>() == 8;
  DeviceTranslationRuntime({
    DeviceModelStore? store,
    DeviceInferenceBackend Function()? backendFactory,
    AppLog? log,
    Future<Map<String, dynamic>> Function()? readTokenMetrics,
    this.progressInterval = const Duration(seconds: 10),
    this.idleDuration = const Duration(minutes: 2),
    this.generationTimeout = const Duration(minutes: 4),
  }) : _logger = log ?? AppLog.instance,
       _readTokenMetrics = readTokenMetrics ?? IOSCpuGovernor.readMetrics,
       store = store ?? DeviceModelStore.instance,
       _backendFactory = backendFactory ?? LlamaDeviceInferenceBackend.new;
  final DeviceModelStore store;
  final DeviceInferenceBackend Function() _backendFactory;
  final AppLog _logger;
  final Future<Map<String, dynamic>> Function() _readTokenMetrics;
  final Duration idleDuration, generationTimeout, progressInterval;
  Future<void> _tail = Future.value();
  DeviceInferenceBackend? _backend;
  String? loadedId;
  String state = 'idle';
  String? error;
  int _generation = 0, _requestSequence = 0;
  _DeviceRequestTrace? _activeTrace;
  bool _observing = false;
  int _nativeMemoryWarnings = 0;
  Timer? _resources;
  static const _resourceChannel = MethodChannel('bookworm/audio_transition');
  Future<Map<String, dynamic>> resourceStatus() async {
    if (!Platform.isIOS) return {};
    try {
      return Map<String, dynamic>.from(
        await _resourceChannel.invokeMethod<Map>('resourceStatus') ?? {},
      );
    } catch (_) {
      return {};
    }
  }

  Future<void> _sampleResources({bool initial = false}) async {
    final value = await resourceStatus();
    if (initial) _nativeMemoryWarnings = value['memoryWarnings'] as int? ?? 0;
    if (value.isEmpty) return;
    final metrics = await IOSCpuGovernor.readMetrics();
    _logger.record(
      'translation',
      'deviceResources',
      fields: {
        'phase': value['background'] == true ? 'background' : 'foreground',
        'cpuPercent': value['cpuPercent'],
        'locked': value['protectedDataAvailable'] == false,
        'thermalState': value['thermalState'],
        'sleepMs': ((metrics['sleepMicros'] as num? ?? 0) / 1000).round(),
      },
    );
  }

  Timer? _idle;
  bool get busy => state == 'loading' || state == 'generating';

  Future<T> _serialize<T>(Future<T> Function() action) {
    final result = Completer<T>();
    _tail = _tail.then((_) async {
      try {
        result.complete(await action());
      } catch (e, s) {
        result.completeError(e, s);
      }
    });
    return result.future;
  }

  void _setState(String value) {
    state = value;
    notifyListeners();
  }

  void cancel({String source = 'unspecified'}) {
    _generation++;
    final trace = _activeTrace;
    if (trace != null) {
      trace.cancelSource ??= source;
      _logger.record(
        'translation',
        'deviceCancelRequested',
        fields: {
          'model': trace.model,
          'request': trace.request,
          ...trace.fields,
          'cancelSource': trace.cancelSource,
        },
      );
    }
    _backend?.cancel();
  }

  Future<void> _refreshTokenMetrics(_DeviceRequestTrace trace) async {
    final metrics = await _readTokenMetrics();
    if (metrics['pid'] != pid ||
        trace.generationStartedMicros == 0 ||
        (metrics['generationStartedMicros'] as num? ?? 0) <
            trace.generationStartedMicros) {
      return;
    }
    trace.fields['tokenMetricsAvailable'] = true;
    trace.fields['generatedTokens'] = metrics['generatedTokens'];
    if (metrics['lastTokenAt'] != null) {
      trace.fields['lastTokenAt'] = metrics['lastTokenAt'];
    }
  }

  void observeMemoryPressure() {
    if (_observing) return;
    WidgetsBinding.instance.addObserver(this);
    _observing = true;
    if (Platform.isIOS) {
      unawaited(_sampleResources(initial: true));
      _resources = Timer.periodic(
        const Duration(seconds: 10),
        (_) => unawaited(_sampleResources()),
      );
    }
  }

  @override
  void didHaveMemoryPressure() {
    unawaited(_handleMemoryPressure());
  }

  Future<void> _handleMemoryPressure() async {
    final status = await resourceStatus();
    final warnings = status['memoryWarnings'] as int? ?? 0;
    if (Platform.isIOS &&
        status['background'] == true &&
        warnings <= _nativeMemoryWarnings) {
      _logger.record(
        'translation',
        'deviceMemoryNotice',
        fields: {'reason': 'background_cache_notice'},
      );
      return;
    }
    _nativeMemoryWarnings = warnings;
    _logger.record(
      'translation',
      'deviceMemoryNotice',
      fields: {'reason': 'memory_pressure'},
    );
    await unload(source: 'memory_pressure').catchError((Object _) {});
  }

  Future<ParagraphLesson> translate({
    required String modelId,
    required String original,
    required String targetLanguage,
    required String bookTitle,
    required String chapterTitle,
    required bool includeBackground,
  }) {
    final position = TranslationTrace.position;
    final generation = _generation;
    _idle?.cancel();
    return _serialize(() async {
      _idle?.cancel();
      void checkCancelled() {
        if (generation != _generation) throw StateError('离线翻译已取消');
      }

      checkCancelled();
      // Bound input without truncating the source or silently losing text.
      if (original.isEmpty || original.runes.length > 3000) {
        throw StateError('离线翻译每段最多支持 3000 字符，请使用较短段落或切换服务');
      }
      final model = DeviceTranslationModel.byId(modelId);
      if (!await store.isInstalled(model)) throw StateError('请先在设置中下载离线翻译模型');
      checkCancelled();
      final elapsed = Stopwatch()..start();
      final request = ++_requestSequence;
      error = null;
      var phase = 'loading';
      final system = readingTranslationPrompt(
        targetLanguage,
        includeBackground,
      );
      final user = jsonEncode({
        'book': bookTitle,
        'chapter': chapterTitle,
        'excerpt': original,
      });
      final trace = _DeviceRequestTrace(model.id, request, {
        ...?position?.fields,
        'sourceChars': original.runes.length,
        'inputChars': system.runes.length + user.runes.length,
        'inputBytes': utf8.encode(system).length + utf8.encode(user).length,
        'background': includeBackground,
        'tokenMetricsAvailable': false,
      });
      _activeTrace = trace;
      Timer? progress;
      var sampling = false;
      try {
        if (loadedId != model.id || _backend == null) {
          await _disposeBackend();
          checkCancelled();
          _setState('loading');
          _log('deviceLoadStart', model.id, request, elapsed);
          final backend = _backendFactory();
          _backend = backend;
          await backend.load((await store.file(model)).path);
          loadedId = model.id;
          _log('deviceLoadReady', model.id, request, elapsed);
        }
        checkCancelled();
        phase = 'generating';
        _log('deviceGenerateStart', model.id, request, elapsed);
        _setState('generating');
        final backend = _backend!;
        final metricsBefore = Platform.isIOS
            ? await IOSCpuGovernor.readMetrics()
            : <String, dynamic>{};
        trace.generationStartedMicros = DateTime.now().microsecondsSinceEpoch;
        progress = Timer.periodic(progressInterval, (_) async {
          if (sampling || !identical(_activeTrace, trace)) return;
          sampling = true;
          try {
            await _refreshTokenMetrics(trace);
            if (identical(_activeTrace, trace)) {
              _log(
                'deviceProgress',
                model.id,
                request,
                elapsed,
                phase: 'generating',
              );
            }
          } finally {
            sampling = false;
          }
        });
        final work = backend.generate(system, user);
        final content = await _generationResult(work, backend, metricsBefore);
        await _refreshTokenMetrics(trace);
        checkCancelled();
        final lesson = parseReadingTranslation(
          content,
          includeBackground,
          targetLanguage: targetLanguage,
        );
        _log('deviceSuccess', model.id, request, elapsed);
        return lesson;
      } catch (e) {
        await _refreshTokenMetrics(trace);
        if (generation != _generation && loadedId != null) {
          // generate() has awaited task.done. Its cancellation is complete;
          // the engine can serve another stateless request without reloading.
          error = null;
          _log(
            'deviceCancelled',
            model.id,
            request,
            elapsed,
            phase: phase,
            reason: 'request_cancelled',
          );
          throw StateError('离线翻译已取消');
        }
        final message = e is FormatException
            ? '离线模型未返回有效译文，请重试或更换模型'
            : e is TimeoutException
            ? '离线翻译生成超时'
            : '离线模型运行失败，请释放内存、选择更小模型或切换服务';
        error = message;
        _log(
          'deviceFailed',
          model.id,
          request,
          elapsed,
          phase: phase,
          reason: failureReason(e),
          type: e.runtimeType.toString(),
        );
        await _disposeBackend();
        throw StateError(message);
      } finally {
        progress?.cancel();
        if (identical(_activeTrace, trace)) _activeTrace = null;
        _setState(loadedId == null ? 'idle' : 'ready');
        _scheduleIdle();
      }
    });
  }

  Future<String> _generationResult(
    Future<String> work,
    DeviceInferenceBackend backend,
    Map<String, dynamic> before,
  ) async {
    if (!Platform.isIOS) {
      return work.timeout(
        generationTimeout,
        onTimeout: () {
          _activeTrace?.cancelSource ??= 'generation_timeout';
          backend.cancel();
          throw TimeoutException('离线翻译生成超时');
        },
      );
    }
    final result = Completer<String>();
    final clock = Stopwatch()..start();
    var checking = false;
    final timer = Timer.periodic(const Duration(seconds: 1), (_) async {
      if (checking || result.isCompleted) return;
      checking = true;
      try {
        final current = await IOSCpuGovernor.readMetrics();
        final base = current['worker'] == before['worker']
            ? (before['sleepMicros'] as num? ?? 0)
            : 0;
        final sleep = ((current['sleepMicros'] as num? ?? 0) - base).clamp(
          0,
          clock.elapsedMicroseconds,
        );
        if (clock.elapsedMicroseconds - sleep >=
                generationTimeout.inMicroseconds &&
            !result.isCompleted) {
          _activeTrace?.cancelSource ??= 'generation_timeout';
          backend.cancel();
          result.completeError(TimeoutException('离线翻译生成超时'));
        }
      } finally {
        checking = false;
      }
    });
    work.then(
      (value) {
        if (!result.isCompleted) result.complete(value);
      },
      onError: (Object e, StackTrace s) {
        if (!result.isCompleted) result.completeError(e, s);
      },
    );
    try {
      return await result.future;
    } finally {
      timer.cancel();
    }
  }

  void _log(
    String event,
    String model,
    int request,
    Stopwatch elapsed, {
    String? phase,
    String? reason,
    String? type,
  }) {
    _logger.record(
      'translation',
      event,
      fields: {
        if (_activeTrace?.model == model &&
            _activeTrace?.request == request) ...{
          ..._activeTrace!.fields,
          if (_activeTrace!.cancelSource != null)
            'cancelSource': _activeTrace!.cancelSource,
        },
        'model': model,
        'request': request,
        'elapsedMs': elapsed.elapsedMilliseconds,
        'phase': ?phase,
        'reason': ?reason,
        'type': ?type,
      },
    );
  }

  /// Return only fixed categories. Never log the underlying native message.
  static String failureReason(Object e) {
    if (e is TimeoutException) return 'generation_timeout';
    if (e is FormatException) return 'invalid_result';
    if (e is LlamaException) {
      final message = e.message.toLowerCase();
      if (message.contains('cancel')) return 'native_cancelled';
      if (message.contains('disposed') || message.contains('disposing')) {
        return 'runtime_disposed';
      }
      if (message.contains('already') || message.contains('in progress')) {
        return 'runtime_busy';
      }
      if (message.contains('memory') || message.contains('allocate')) {
        return 'allocation_failed';
      }
      if (message.contains('context')) return 'context_state';
      if (message.contains('model')) return 'model_state';
      if (e is LlamaStateException) return 'native_state';
    }
    return 'unclassified';
  }

  void _scheduleIdle() {
    _idle?.cancel();
    _idle = Timer(idleDuration, () {
      unawaited(unload(source: 'idle_release').catchError((Object _) {}));
    });
  }

  Future<void> prepare(String modelId) {
    final generation = _generation;
    _idle?.cancel();
    return _serialize(() async {
      _idle?.cancel();
      if (generation != _generation) return;
      final model = DeviceTranslationModel.byId(modelId);
      if (!await store.isInstalled(model)) throw StateError('请先在设置中下载离线翻译模型');
      if (generation != _generation) return;
      error = null;
      final request = ++_requestSequence;
      final elapsed = Stopwatch()..start();
      try {
        if (loadedId != model.id || _backend == null) {
          await _disposeBackend();
          _setState('loading');
          _log('deviceLoadStart', model.id, request, elapsed);
          final backend = _backendFactory();
          _backend = backend;
          await backend.load((await store.file(model)).path);
          loadedId = model.id;
          _log('deviceLoadReady', model.id, request, elapsed);
        }
      } catch (e) {
        _log(
          'deviceFailed',
          model.id,
          request,
          elapsed,
          phase: 'loading',
          reason: failureReason(e),
          type: e.runtimeType.toString(),
        );
        await _disposeBackend();
        error = '离线模型运行失败，请释放内存、选择更小模型或切换服务';
        throw StateError(error!);
      } finally {
        _setState(loadedId == null ? 'idle' : 'ready');
        _scheduleIdle();
      }
    });
  }

  Future<void> _disposeBackend() async {
    final old = _backend;
    _backend = null;
    loadedId = null;
    await old?.dispose();
  }

  Future<void> unload({String source = 'model_unload'}) {
    cancel(source: source);
    _idle?.cancel();
    return _serialize(() async {
      _idle?.cancel();
      await _disposeBackend();
      _setState('idle');
    });
  }

  Future<void> remove(DeviceTranslationModel model) {
    cancel(source: 'model_remove');
    _idle?.cancel();
    return _serialize(() async {
      _idle?.cancel();
      if (loadedId == model.id) await _disposeBackend();
      await store.remove(model);
      _setState(loadedId == null ? 'idle' : 'ready');
    });
  }

  Future<void> close() async {
    _resources?.cancel();
    if (_observing) WidgetsBinding.instance.removeObserver(this);
    _observing = false;
    await unload(source: 'runtime_close');
  }
}
