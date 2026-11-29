import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:yuejian/translation/translation_credentials.dart';

class TestKeychain extends FlutterSecureStorage {
  final entries = <String, String>{};
  final calls = <String>[];
  bool locked = false, failWrite = false;
  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    calls.add('read:$key');
    if (locked && !key.endsWith('_background_v1')) {
      throw PlatformException(code: 'security', message: '-25308');
    }
    if (key.endsWith('_background_v1')) {
      expect(
        iOptions?.accessibility,
        KeychainAccessibility.first_unlock_this_device,
      );
      expect(iOptions?.synchronizable, isFalse);
    }
    return entries[key];
  }

  @override
  Future<void> write({
    required String key,
    required String? value,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    calls.add('write:$key');
    if (failWrite) throw PlatformException(code: 'disk');
    expect(
      iOptions?.accessibility,
      KeychainAccessibility.first_unlock_this_device,
    );
    entries[key] = value!;
  }

  @override
  Future<void> delete({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) async {
    calls.add('delete:$key');
    entries.remove(key);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test('legacy key is copied and verified before deletion, then cached for locked playback', () async {
    final storage = TestKeychain()..entries['service'] = 'private-key';
    final keys = TranslationCredentials(storage: storage, ios: true);
    expect(await keys.read('service'), 'private-key');
    expect(storage.calls, [
      'read:service_background_v1',
      'read:service',
      'write:service_background_v1',
      'read:service_background_v1',
      'delete:service',
    ]);
    storage.locked = true;
    storage.calls.clear();
    expect(await keys.read('service'), 'private-key');
    expect(storage.calls, isEmpty);
    // Fresh process after first unlock can read the migrated key while locked.
    expect(
      await TranslationCredentials(storage: storage, ios: true).read('service'),
      'private-key',
    );
  });

  test('failed migration retains original key; locked legacy access can retry after unlock', () async {
    final storage = TestKeychain()
      ..entries['service'] = 'private-key'
      ..failWrite = true;
    final keys = TranslationCredentials(storage: storage, ios: true);
    await expectLater(keys.read('service'), throwsA(isA<PlatformException>()));
    expect(storage.entries['service'], 'private-key');
    expect(storage.calls, isNot(contains('delete:service')));
    storage.failWrite = false;
    storage.locked = true;
    await expectLater(keys.read('service'), throwsStateError);
    expect(storage.entries['service'], 'private-key');
    storage.locked = false;
    expect(await keys.read('service'), 'private-key');
  });

  test(
    'save clear and per-service cache do not reuse removed or different keys',
    () async {
      final storage = TestKeychain();
      final keys = TranslationCredentials(storage: storage, ios: true);
      await keys.save('one', 'first');
      await keys.save('two', 'second');
      expect(await keys.read('one'), 'first');
      await keys.clear('one');
      expect(await keys.read('one'), isNull);
      expect(await keys.read('two'), 'second');
      expect(storage.entries.containsKey('one_background_v1'), isFalse);
      expect(storage.entries.containsKey('one'), isFalse);
    },
  );
}
