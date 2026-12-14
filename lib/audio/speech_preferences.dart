import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Device-local voice identifiers are not portable across operating systems.
class SpeechPreferences extends ChangeNotifier {
  static final instance = SpeechPreferences();
  final Map<String, Map<String, Map<String, String>>> _voices = {};
  Future<void>? _loading;
  Future<void> _writes = Future.value();
  Future<void> load() => _loading ??= _load();
  Future<void> _load() async {
    try {
      final raw = (await SharedPreferences.getInstance()).getString(
        'speech_voices_v1',
      );
      if (raw == null) return;
      final data = jsonDecode(raw) as Map;
      for (final engine in data.keys.whereType<String>()) {
        final locales = data[engine];
        if (locales is! Map) continue;
        for (final locale in locales.keys.whereType<String>()) {
          if (locales[locale] is Map) {
            (_voices[engine] ??= {})[locale] = Map<String, String>.from(
              locales[locale],
            );
          }
        }
      }
    } catch (_) {
      /* Ignore obsolete or damaged voice settings. */
    }
  }

  static String language(String locale) =>
      locale.replaceAll('_', '-').split('-').first.toLowerCase();
  Map<String, String>? selected(String engine, [String? locale]) {
    final value =
        _voices[engine]?[locale == null ? 'default' : language(locale)];
    return value == null ? null : Map.of(value);
  }

  Future<void> select(String engine, Map<String, String> voice) async {
    await load();
    final task = _writes.catchError((_) {}).then((_) async {
      final next = {...?_voices[engine]};
      next['default'] = Map.of(voice);
      final locale = voice['locale'] ?? '';
      if (locale.isNotEmpty && !locale.contains('/')) {
        next[language(locale)] = Map.of(voice);
      }
      final data = {..._voices, engine: next};
      if (!await (await SharedPreferences.getInstance()).setString(
        'speech_voices_v1',
        jsonEncode(data),
      )) {
        throw StateError('无法保存声音设置');
      }
      _voices[engine] = next;
      notifyListeners();
    });
    _writes = task;
    await task;
  }
}
