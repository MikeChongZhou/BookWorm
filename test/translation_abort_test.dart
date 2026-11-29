import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:http/http.dart' as http;
import 'package:yuejian/translation/translation_settings.dart';
import 'package:yuejian/translation/paragraph_translator.dart';

class AbortClient extends http.BaseClient {
  final started = Completer<void>();
  bool aborted = false;
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    expect(request, isA<http.AbortableRequest>());
    started.complete();
    await (request as http.AbortableRequest).abortTrigger;
    aborted = true;
    throw http.RequestAbortedException();
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'cancellation aborts the active HTTP request, not only future retries',
    () async {
      SharedPreferences.setMockInitialValues({});
      FlutterSecureStorage.setMockInitialValues({});
      final settings = TranslationSettings();
      await settings.update(model: 'test');
      final client = AbortClient();
      final translator = ConfiguredParagraphTranslator(
        settings,
        client: client,
      );
      final request = translator.translate(
        original: 'Hello',
        targetLanguage: 'zh',
        bookTitle: 'Test',
        chapterTitle: 'One',
        includeBackground: false,
      );
      final check = expectLater(request, throwsStateError);
      await client.started.future;
      translator.cancelPending();
      await check;
      expect(client.aborted, isTrue);
      settings.dispose();
    },
  );
}
