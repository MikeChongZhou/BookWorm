import 'dart:io';

import 'package:flutter/services.dart';

/// Only prevents automatic screen sleep during foreground startup preparation.
/// It grants no background execution time and is always released in finally.
class PreparationScreen {
  static const _channel = MethodChannel('bookworm/audio_transition');
  static Future<bool> isBackground() async {
    if (!Platform.isIOS) return false;
    try {
      final state = await _channel.invokeMethod<Map>('resourceStatus');
      return state?['background'] == true;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> begin() async {
    if (!Platform.isIOS && !Platform.isAndroid) return false;
    try {
      await _channel.invokeMethod<void>('beginPreparation');
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> end(bool acquired) async {
    if (!acquired) return;
    try {
      await _channel.invokeMethod<void>('endPreparation');
    } catch (_) {
      /* Missing platform support must not interrupt reading. */
    }
  }
}
