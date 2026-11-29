import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../diagnostics/app_log.dart';

/// Only translation API keys use the background-readable iOS namespace.
/// Cloud credentials and all other keychain items retain their own policies.
class TranslationCredentials {
  static const backgroundOptions = IOSOptions(
    accessibility: KeychainAccessibility.first_unlock_this_device,
    synchronizable: false,
  );
  final FlutterSecureStorage storage;
  final bool ios;
  final Map<String, String?> _cache = {};
  Future<void> _queue = Future.value();

  TranslationCredentials({FlutterSecureStorage? storage, bool? ios})
    : storage =
          storage ??
          const FlutterSecureStorage(
            mOptions: MacOsOptions(usesDataProtectionKeychain: false),
          ),
      ios = ios ?? Platform.isIOS;

  String _storedKey(String key) => ios ? '${key}_background_v1' : key;

  Future<T> _serialize<T>(Future<T> Function() task) {
    final result = _queue.then((_) => task());
    _queue = result.then<void>((_) {}).catchError((Object _) {});
    return result;
  }

  Future<String?> read(String key) => _serialize(() async {
    if (_cache.containsKey(key)) return _cache[key];
    try {
      var value = await storage.read(
        key: _storedKey(key),
        iOptions: ios ? backgroundOptions : null,
      );
      if (ios && value == null) {
        // Different account names permit non-destructive migration: save and
        // verify the new item BEFORE deleting the old unlocked-only item.
        value = await storage.read(key: key);
        if (value != null) {
          await storage.write(
            key: _storedKey(key),
            value: value,
            iOptions: backgroundOptions,
          );
          final saved = await storage.read(
            key: _storedKey(key),
            iOptions: backgroundOptions,
          );
          if (saved != value) throw StateError('密钥迁移校验失败，请解锁后重试');
          await storage.delete(key: key);
          AppLog.instance.record('translation', 'credential_migrated');
        }
      }
      // Do not cache absence: a later foreground migration may find the key.
      if (value != null) _cache[key] = value;
      return value;
    } on PlatformException catch (error) {
      final locked = '${error.message} ${error.details}'.contains('-25308');
      AppLog.instance.record(
        'translation',
        'credential_read_failed',
        fields: {
          'errorType': 'PlatformException',
          'code': locked ? 'keychain_locked' : 'keychain_error',
          if (locked) 'nativeCode': -25308,
        },
      );
      if (locked) {
        throw StateError('系统暂时无法读取翻译密钥，请解锁并打开书虫后重试');
      }
      rethrow;
    }
  });

  Future<void> save(String key, String value) => _serialize(() async {
    await storage.write(
      key: _storedKey(key),
      value: value,
      iOptions: ios ? backgroundOptions : null,
    );
    // New namespace must be durable before removing the legacy entry.
    if (ios) {
      final saved = await storage.read(
        key: _storedKey(key),
        iOptions: backgroundOptions,
      );
      if (saved != value) throw StateError('密钥保存校验失败，请重试');
      await storage.delete(key: key);
    }
    _cache[key] = value;
  });

  Future<void> clear(String key) => _serialize(() async {
    _cache.remove(key);
    await storage.delete(
      key: _storedKey(key),
      iOptions: ios ? backgroundOptions : null,
    );
    if (ios) await storage.delete(key: key);
  });

  void forgetMemory() => _cache.clear();
}
