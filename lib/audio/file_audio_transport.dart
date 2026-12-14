import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';

import 'package:audioplayers/audioplayers.dart';

abstract interface class SpeechTiming {
  bool get hasMediaClock;
  void playbackProgress(
    void Function(Duration position, Duration duration) callback,
  );
  void startPosition(Duration position);
}

/// One media clock for rendered system speech and Melo speech, including resume.
class FileAudioTransport {
  final AudioPlayer player = AudioPlayer();
  Completer<void>? _done;
  StreamSubscription<void>? _completed;
  StreamSubscription<Duration>? _position;
  void Function(Duration, Duration)? progress;
  Duration start = Duration.zero, _duration = Duration.zero;
  double speed = 1;
  int _generation = 0;
  bool closed = false;
  static const _transition = MethodChannel('bookworm/audio_transition');
  bool _holding = false;
  Future<void> _hold() async {
    if (!Platform.isIOS || _holding || closed) return;
    _holding = true;
    try {
      await _transition.invokeMethod<void>('begin');
    } catch (_) {
      _holding = false;
    }
  }

  Future<void> _release() async {
    if (!Platform.isIOS || !_holding) return;
    _holding = false;
    try {
      await _transition.invokeMethod<void>('end');
    } catch (_) {}
  }

  Future<void> prepare() async {
    // Flutter frame callbacks stop when the screen is locked. The media clock
    // must keep polling native playback independently of UI frames.
    player.positionUpdater = TimerPositionUpdater(
      getPosition: () async {
        try {
          return await player.getCurrentPosition();
        } catch (e, stack) {
          _fail(e, stack);
          return null;
        }
      },
      interval: const Duration(milliseconds: 250),
    );
    await player.setReleaseMode(ReleaseMode.stop);
    await player.setAudioContext(
      AudioContext(
        iOS: AudioContextIOS(category: AVAudioSessionCategory.playback),
        android: const AudioContextAndroid(
          contentType: AndroidContentType.speech,
          usageType: AndroidUsageType.media,
          audioFocus: AndroidAudioFocus.gain,
        ),
      ),
    );
    _completed = player.onPlayerComplete.listen((_) {
      progress?.call(_duration, _duration);
      if (_done?.isCompleted == false) _done!.complete();
    }, onError: _fail);
    _position = player.onPositionChanged.listen((p) {
      if (player.state == PlayerState.playing &&
          _duration > Duration.zero &&
          _duration - p < const Duration(seconds: 5)) {
        unawaited(_hold());
      }
      if (player.state == PlayerState.playing &&
          _done?.isCompleted == false &&
          _duration > Duration.zero) {
        progress?.call(p, _duration);
      }
    }, onError: _fail);
  }

  void _fail(Object error, StackTrace stack) {
    if (!closed && _done?.isCompleted == false) {
      _done!.completeError(error, stack);
    }
  }

  Future<void> play(String file, {void Function()? prefetch}) async {
    if (closed) return;
    final generation = _generation;
    final done = Completer<void>();
    // Source errors can arrive before the caller reaches the completion await.
    unawaited(done.future.catchError((Object _) {}));
    _done = done;
    try {
      await _hold();
      _duration = Duration.zero;
      await player.setSource(DeviceFileSource(file));
      if (generation != _generation || closed) return;
      _duration = await player.getDuration() ?? Duration.zero;
      final position = Duration(
        milliseconds: start.inMilliseconds.clamp(0, _duration.inMilliseconds),
      );
      start = Duration.zero;
      await player.setPlaybackRate(speed);
      if (position > Duration.zero) await player.seek(position);
      if (generation != _generation || closed) return;
      await player.resume();
      await _release();
      if (generation != _generation || closed) {
        await player.stop();
        return;
      }
      progress?.call(position, _duration);
      prefetch?.call();
      await done.future;
    } catch (_) {
      await _release();
      rethrow;
    } finally {
      if (generation != _generation || closed) await _release();
      if (identical(_done, done)) _done = null;
    }
  }

  Future<void> stop() async {
    _generation++;
    if (_done?.isCompleted == false) _done!.complete();
    await player.stop();
    await _release();
  }

  Future<void> close() async {
    closed = true;
    await stop();
    await _completed?.cancel();
    await _position?.cancel();
    await player.dispose();
  }
}
