import 'dart:io';

import 'package:package_info_plus/package_info_plus.dart';

import 'diagnostics/app_log.dart';
import 'translation/translation_settings.dart';
import 'translation/translation_file.dart';
import 'cloud/cloud_error.dart';

import 'cloud/native_icloud_provider.dart';

import 'package:flutter_localizations/flutter_localizations.dart';

import 'settings/language_settings.dart';
import 'screens/settings_screen.dart';
import 'l10n/app_strings.dart';

import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter/foundation.dart';
import 'package:file_picker/file_picker.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models/local_book.dart';
import 'storage/local_library.dart';
import 'importing/book_importer.dart';
import 'cloud/cloud_provider.dart';
import 'cloud/drive_providers.dart';
import 'cloud/icloud_provider.dart';
import 'cloud/library_sync.dart';
import 'cloud/progress_sync.dart';
import 'cloud/translation_sync.dart';
import 'cloud/progress_upload_queue.dart';
import 'cloud/sync_diagnostics.dart';
import 'screens/reader_screen.dart';
import 'screens/about_screen.dart';
import 'audio/book_audio_handler.dart';
import 'downloads/book_catalog.dart';
import 'screens/downloads_screen.dart';
import 'screens/history_screen.dart';
import 'history/reading_history.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  FlutterError.onError = (details) {
    AppLog.instance.record(
      'app',
      'flutter_error',
      fields: {'errorType': details.exception.runtimeType.toString()},
    );
    FlutterError.presentError(details);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    AppLog.instance.record(
      'app',
      'unhandled_error',
      fields: {'errorType': error.runtimeType.toString()},
    );
    return false;
  };
  final info = await PackageInfo.fromPlatform();
  AppLog.instance.record(
    'app',
    'start',
    fields: {
      'platform': Platform.operatingSystem,
      'version': info.version,
      'build': info.buildNumber,
    },
  );
  // Best effort foreground migration/preload; missing credentials never block startup.
  unawaited(
    TranslationSettings.instance.prepareCredential().catchError((Object _) {}),
  );
  await BookAudioHandler.initialize();
  LicenseRegistry.addLicense(() async* {
    yield LicenseEntryWithLineBreaks([
      'Qwen3.5 · Qwen Team / Alibaba',
    ], await rootBundle.loadString('assets/licenses/qwen35.txt'));
    yield LicenseEntryWithLineBreaks([
      'Qwen3 · Qwen Team / Alibaba',
    ], await rootBundle.loadString('assets/licenses/qwen3.txt'));
    yield LicenseEntryWithLineBreaks([
      'Hunyuan-0.5B · Tencent',
    ], await rootBundle.loadString('assets/licenses/hunyuan.txt'));
    yield LicenseEntryWithLineBreaks([
      'MeloTTS model · MyShell.ai',
    ], await rootBundle.loadString('assets/licenses/melo.txt'));
    yield LicenseEntryWithLineBreaks([
      'Kokoro-82M · hexgrad',
    ], await rootBundle.loadString('assets/licenses/kokoro.txt'));
    yield LicenseEntryWithLineBreaks([
      'ZipVoice · code Apache-2.0 / Emilia weights CC-BY-NC',
    ], await rootBundle.loadString('assets/licenses/zipvoice.txt'));
    yield LicenseEntryWithLineBreaks([
      'Vocos · Charactr Inc.',
    ], await rootBundle.loadString('assets/licenses/vocos.txt'));
  });
  runApp(const ReaderApp());
}

class ReaderApp extends StatefulWidget {
  final LocalLibrary? library;
  final List<CloudProvider>? cloudProviders;
  const ReaderApp({super.key, this.library, this.cloudProviders});
  @override
  State<ReaderApp> createState() => _ReaderAppState();
}

class _ReaderAppState extends State<ReaderApp> {
  final languages = LanguageSettings();
  bool ready = false;
  @override
  void initState() {
    super.initState();
    languages.load().whenComplete(() {
      if (mounted) setState(() => ready = true);
    });
  }

  @override
  void dispose() {
    languages.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LanguageScope(
    settings: languages,
    child: ListenableBuilder(
      listenable: languages,
      builder: (context, _) => MaterialApp(
        debugShowCheckedModeBanner: false,
        title: 'BookWorm',
        locale: languages.locale,
        supportedLocales: AppStrings.supportedLocales,
        localeResolutionCallback: AppStrings.resolve,
        localizationsDelegates: const [
          AppStrings.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        theme: ThemeData(
          useMaterial3: true,
          colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xff48664e)),
          scaffoldBackgroundColor: const Color(0xfff6f6f0),
          fontFamilyFallback: const ['PingFang SC', 'Microsoft YaHei'],
        ),
        home: ready
            ? LibraryScreen(
                library: widget.library,
                cloudProviders: widget.cloudProviders,
              )
            : const Scaffold(body: Center(child: CircularProgressIndicator())),
      ),
    ),
  );
}

class LibraryScreen extends StatefulWidget {
  final LocalLibrary? library;
  final List<CloudProvider>? cloudProviders;
  const LibraryScreen({super.key, this.library, this.cloudProviders});
  @override
  State<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends State<LibraryScreen>
    with WidgetsBindingObserver {
  static const appMenu = MethodChannel('bookworm/app_menu');
  String t(String text) => mounted ? context.tr(text) : text;
  final revision = ValueNotifier(0);
  bool settingsOpen = false;
  bool cloudOpen = false;
  void update(VoidCallback action) {
    if (!mounted) return;
    setState(action);
    revision.value++;
  }

  Future<void> openCloud() async {
    if (!mounted || cloudOpen) return;
    cloudOpen = true;
    try {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (pageContext) => ValueListenableBuilder<int>(
            valueListenable: revision,
            builder: (_, value, child) => Scaffold(
              appBar: AppBar(title: Text(pageContext.tr('私人云'))),
              body: ListView(
                padding: const EdgeInsets.all(24),
                children: [
                  if (status.isNotEmpty) syncStatusBar(),
                  cloudPanel(),
                ],
              ),
            ),
          ),
        ),
      );
    } finally {
      cloudOpen = false;
    }
  }

  Future<void> openSettings() async {
    if (!mounted || settingsOpen) return;
    settingsOpen = true;
    try {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (pageContext) => Scaffold(
            appBar: AppBar(title: Text(pageContext.tr('设置'))),
            body: ListView(
              padding: const EdgeInsets.all(24),
              children: [settingsPanel()],
            ),
          ),
        ),
      );
    } finally {
      settingsOpen = false;
    }
  }

  Widget settingsPanel() =>
      SettingsPanel(openCloud: openCloud, openAbout: openAbout);
  Widget miniPlayer(bool wide, Widget? navigation) {
    final handler = BookAudioHandler.instance;
    if (handler == null) return navigation ?? const SizedBox.shrink();
    return StreamBuilder(
      stream: handler.playbackState,
      builder: (context, snapshot) {
        final p = handler.player;
        return Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (p != null && p.ready && !p.disposed)
              Material(
                color: Theme.of(context).colorScheme.surfaceContainerLow,
                child: SafeArea(
                  top: false,
                  bottom: wide,
                  child: ListTile(
                    leading: const Icon(Icons.headphones_outlined),
                    title: Text(
                      p.book.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      p.book.sections[p.book.section].title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    onTap: () =>
                        openBook(p.book, listen: true, autoPlay: false),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: t(p.playing || p.buffering ? '暂停听书' : '播放'),
                          icon: Icon(
                            p.playing || p.buffering
                                ? Icons.pause
                                : Icons.play_arrow,
                          ),
                          onPressed: () async {
                            if (p.playing || p.buffering) {
                              await handler.pause();
                              unawaited(dailySync());
                              if (catalog.deferred) {
                                unawaited(catalog.refreshDaily());
                              }
                            } else {
                              await handler.play();
                            }
                          },
                        ),
                        IconButton(
                          tooltip: t('关闭听书'),
                          icon: const Icon(Icons.close),
                          onPressed: () async {
                            await handler.stop();
                            await handler.detach(p);
                            p.dispose();
                            unawaited(dailySync());
                            if (catalog.deferred) {
                              unawaited(catalog.refreshDaily());
                            }
                          },
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ?navigation,
          ],
        );
      },
    );
  }

  Widget syncStatusBar() => Semantics(
    liveRegion: true,
    child: Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      color: Theme.of(context).colorScheme.surfaceContainerLow,
      child: Row(
        children: [
          Expanded(
            child: Text(status, style: Theme.of(context).textTheme.bodySmall),
          ),
          if (hasRemotePositions)
            TextButton(
              onPressed: busy || syncing ? null : () => sync(),
              child: Text(t('检查其他设备进度')),
            ),
        ],
      ),
    ),
  );
  bool aboutOpen = false;
  Future<void> openAbout() async {
    if (!mounted || aboutOpen) return;
    aboutOpen = true;
    try {
      await Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => AboutScreen(
            enabledClouds: providers
                .where((p) => p.configured)
                .map((p) => p.name)
                .toList(),
          ),
        ),
      );
    } finally {
      aboutOpen = false;
    }
  }

  LocalLibrary? store;
  List<LocalBook> books = [];
  String? error;
  String status = '';
  String query = '';
  bool busy = false, loading = true, reading = false;
  bool syncing = false;
  bool checkingDailySync = false;
  bool deferredCloudSync = false;
  bool hasRemotePositions = false;
  String? openingBook;
  LocalBook? readingBook;
  LocalBook? liveBook(String id) {
    if (readingBook?.id == id) return readingBook;
    final player = BookAudioHandler.instance?.player;
    return player?.book.id == id ? player!.book : null;
  }

  bool get consuming =>
      reading ||
      (BookAudioHandler.instance?.player?.playing ?? false) ||
      (BookAudioHandler.instance?.player?.buffering ?? false);
  int tab = 0;
  SharedPreferences? prefs;
  String device = '';
  Timer? autoSync;
  Timer? bookPollTimer;
  final catalog = BookCatalog();
  late final providers =
      widget.cloudProviders ??
      <CloudProvider>[
        OneDriveProvider.production(),
        if (Platform.isIOS || Platform.isMacOS)
          NativeICloudProvider.production()
        else
          ICloudProvider.production(),
        GoogleDriveProvider.production(),
      ];
  final _translated = <String>{};
  StreamSubscription<(String, bool)>? _availability;
  Directory get _translationDir =>
      Directory('${store!.root.parent.path}/translations');
  void _watchTranslations() {
    final dir = _translationDir;
    final changed = <String>{};
    var scanning = true;
    _availability = TranslationFile.availability.stream.listen((event) {
      final (path, present) = event;
      if (scanning) changed.add(path);
      if (present ? _translated.add(path) : _translated.remove(path)) {
        update(() {});
      }
    });
    unawaited(() async {
      try {
        if (!await dir.exists()) return;
        await for (final item in dir.list(followLinks: false)) {
          if (!mounted) return;
          if (item is File &&
              item.path.endsWith('.translations.jsonl') &&
              !changed.contains('${dir.path}/${item.uri.pathSegments.last}')) {
            _translated.add('${dir.path}/${item.uri.pathSegments.last}');
          }
        }
      } on FileSystemException {
        AppLog.instance.record('translation', 'index_read_failed');
      } finally {
        scanning = false;
        changed.clear();
        if (mounted && _translated.isNotEmpty) update(() {});
      }
    }());
  }

  bool _hasTranslation(LocalBook book) => _translated.contains(
    '${_translationDir.path}/${TranslationFile.filename(book.id)}',
  );

  StreamSubscription<String>? _translationSubscription;
  Timer? _translationUploadTimer;
  final Set<String> _pendingTranslations = {};
  bool _uploadingTranslations = false;
  void _queueTranslation(String id) {
    if (!mounted) return;
    _pendingTranslations.add(id);
    _translationUploadTimer?.cancel();
    _translationUploadTimer = Timer(
      const Duration(seconds: 1),
      _uploadTranslations,
    );
  }

  Future<void> _uploadTranslations() async {
    final cloud = active, library = store;
    if (_uploadingTranslations ||
        cloud == null ||
        library == null ||
        !mounted) {
      return;
    }
    _uploadingTranslations = true;
    try {
      while (_pendingTranslations.isNotEmpty &&
          mounted &&
          identical(active, cloud)) {
        final id = _pendingTranslations.first;
        _pendingTranslations.remove(id);
        try {
          final book =
              liveBook(id) ?? books.where((book) => book.id == id).firstOrNull;
          if (book == null) continue;
          if (mounted) update(() => status = t('正在上传翻译文件'));
          await TranslationSync(
            Directory('${library.root.parent.path}/translations'),
            device,
          ).upload(cloud, id, position: book.position());
          if (mounted) update(() => status = t('翻译文件已同步'));
        } catch (error) {
          _pendingTranslations.add(id);
          AppLog.instance.record(
            'sync',
            'translation_upload_pending',
            fields: {
              'provider': cloud.name,
              'errorType': error.runtimeType.toString(),
            },
          );
          break;
        }
      }
    } finally {
      _uploadingTranslations = false;
    }
  }

  CloudProvider? active;
  late final paragraphUploads = ProgressUploadQueue((snapshot) async {
    final cloud = active, library = store;
    if (cloud == null || library == null) {
      throw const CloudFailure('Cloud unavailable');
    }
    final trace = SyncDiagnostics(cloud.name);
    try {
      final uploaded = await ProgressSync(
        library,
        device,
      ).push(MeasuredCloud(cloud, trace), snapshot);
      _queueTranslation(snapshot['id'] as String);
      AppLog.instance.record(
        'sync',
        uploaded
            ? 'paragraph_progress_uploaded'
            : 'paragraph_progress_unchanged',
        fields: {'provider': cloud.name},
      );
    } finally {
      trace.finish();
    }
  });
  @override
  void initState() {
    super.initState();
    _translationSubscription = TranslationFile.changes.stream.listen(
      _queueTranslation,
    );
    WidgetsBinding.instance.addObserver(this);
    appMenu.setMethodCallHandler((call) async {
      if (call.method == 'showAbout') unawaited(openAbout());
      if (call.method == 'showSettings') unawaited(openSettings());
    });
    unawaited(load());
    bookPollTimer = Timer.periodic(const Duration(minutes: 1), (_) {
      unawaited(pollCloudBooks());
    });
    autoSync = Timer.periodic(const Duration(hours: 1), (_) {
      unawaited(dailySync());
      unawaited(catalog.refreshDaily());
    });
  }

  @override
  void dispose() {
    appMenu.setMethodCallHandler(null);
    autoSync?.cancel();
    bookPollTimer?.cancel();
    _translationUploadTimer?.cancel();
    unawaited(_translationSubscription?.cancel() ?? Future<void>.value());
    unawaited(_availability?.cancel());
    paragraphUploads.close();
    catalog.dispose();
    revision.dispose();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    AppLog.instance.record(
      'app',
      'lifecycle',
      fields: {'appState': state.name},
    );
    if (state == AppLifecycleState.resumed) {
      paragraphUploads.retry();
      unawaited(
        TranslationSettings.instance.prepareCredential().catchError(
          (Object _) {},
        ),
      );
    }
    if (state == AppLifecycleState.resumed && active != null && !busy) {
      unawaited(dailySync());
    }
  }

  Future<void> load() async {
    try {
      prefs = await SharedPreferences.getInstance();
      unawaited(ReadingHistory.instance.load());
      device =
          prefs!.getString('bookworm_device') ??
          List.generate(
            16,
            (_) =>
                Random.secure().nextInt(256).toRadixString(16).padLeft(2, '0'),
          ).join();
      await prefs!.setString('bookworm_device', device);
      store = widget.library ?? await LocalLibrary.open();
      if (mounted) _watchTranslations();
      books = await store!.load();
      if (widget.library == null) unawaited(catalog.refreshDaily());
      final cloudName = prefs!.getString('bookworm_cloud');
      active = providers
          .where((p) => p.name == cloudName && p.configured)
          .firstOrNull;
      if (store!.warnings.isNotEmpty) error = store!.warnings.join('\n');
    } catch (e) {
      error = '无法打开本地书库：$e';
    }
    if (mounted) {
      update(() => loading = false);
      if (active != null) unawaited(dailySync());
    }
  }

  void toast(String text) {
    if (mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
    }
  }

  Future<void> refresh() async {
    books = await store!.load();
    if (mounted) update(() {});
  }

  Future<void> importBook() async {
    if (busy || store == null) return;
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['txt', 'epub', 'pdf'],
      );
      if (files.isEmpty) return;
      final file = files.single;
      if ((await file.length() ?? 0) > BookImporter.maxBytes) {
        toast(t('请选择不超过 50 MB 的书籍'));
        return;
      }
      if (!mounted) return;
      update(() {
        busy = true;
        status = t('正在读取 ${file.name}');
        error = null;
      });
      final bytes = await file.readAsBytes();
      final book = await BookImporter().parse(
        file.name,
        bytes,
        status: (s) {
          if (mounted) update(() => status = t(s));
        },
      );
      if (books.any((b) => b.id == book.id)) {
        toast(t('这本书已在书架，保留原有进度'));
        return;
      }
      await store!.install(book, bytes);
      await refresh();
      toast(t('已导入《${book.title}》'));
    } catch (e) {
      toast(t('导入失败：$e'));
    } finally {
      if (mounted) {
        update(() {
          busy = false;
          status = '';
        });
      }
    }
    if (active != null) unawaited(dailySync());
  }

  Future<void> openBook(
    LocalBook book, {
    bool listen = false,
    bool autoPlay = true,
  }) async {
    if (store == null || openingBook != null || reading) return;
    if (busy) {
      toast(t('正在处理书籍，请稍候'));
      return;
    }
    update(() => openingBook = book.id);
    final current = BookAudioHandler.instance?.player;
    if (current != null && current.book.id == book.id) book = current.book;
    reading = true;
    readingBook = book;
    try {
      await WidgetsBinding.instance.endOfFrame;
      final bytes = book.format == 'pdf'
          ? await store!.readSource(book.id)
          : null;
      if (!mounted) return;
      update(() => openingBook = null);
      await Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ReaderScreen(
            book: book,
            source: bytes,
            listen: listen,
            autoPlay: listen && autoPlay,
            persist: () => store!.save(book),
            onParagraphComplete: (completed) {
              if (mounted && active != null) {
                paragraphUploads.submit(completed.position());
              }
            },
          ),
        ),
      );
      await refresh();
    } catch (e) {
      toast(t('无法打开书籍：$e'));
    } finally {
      reading = false;
      readingBook = null;
      if (mounted) update(() => openingBook = null);
    }
    if (catalog.deferred && !consuming) unawaited(catalog.refreshDaily());
    if (active != null) unawaited(dailySync());
  }

  Future<void> pollCloudBooks() async {
    unawaited(_uploadTranslations());
    final cloud = active, library = store;
    if (cloud == null || library == null || busy || syncing || !mounted) return;
    update(() => syncing = true);
    try {
      final result = await LibrarySync(library, device).pollNewBooks(
        cloud,
        liveBook: liveBook,
        status: (value) {
          if (mounted) update(() => status = t(value));
        },
      );
      if (result.downloaded > 0) {
        await refresh();
        if (mounted) {
          update(
            () => status = t('同步完成：已上传 0 个文件，已下载 ${result.downloaded} 个文件'),
          );
        }
      }
    } catch (error) {
      AppLog.instance.record(
        'sync',
        'book_poll_failed',
        fields: {
          'provider': cloud.name,
          'reason': cloudFailureReason(error),
          'errorType': error.runtimeType.toString(),
        },
      );
      if (mounted && requiresCloudSignIn(error)) {
        update(() => status = t('私人云授权已失效，请在设置中的私人云重新授权；本机书籍已保留'));
      }
    } finally {
      if (mounted) update(() => syncing = false);
    }
  }

  Future<void> dailySync() async {
    final cloud = active;
    if (cloud == null ||
        busy ||
        syncing ||
        prefs == null ||
        checkingDailySync) {
      return;
    }
    checkingDailySync = true;
    try {
      final day = DateTime.now().toIso8601String().substring(0, 10);
      final key = 'bookworm_sync_day_${cloud.name}';
      if (prefs!.getString(key) == day && !deferredCloudSync) return;
      // Record the attempt to prevent failed/offline accounts retrying continuously.
      await prefs!.setString(key, day);
      deferredCloudSync = false;
      if (active == cloud) await sync(automatic: true);
    } finally {
      checkingDailySync = false;
    }
  }

  Future<void> sync({bool automatic = false}) async {
    final cloud = active;
    if (cloud == null || busy || syncing || store == null) return;
    final syncClock = Stopwatch()..start();
    AppLog.instance.record(
      'sync',
      'start',
      fields: {'provider': cloud.name, 'automatic': automatic},
    );
    update(() {
      syncing = true;
      status = t('连接 ${cloud.name}');
    });
    try {
      final result = await LibrarySync(store!, device).run(
        cloud,
        liveBook: liveBook,
        status: (s) {
          if (mounted) update(() => status = t(s));
        },
      );
      AppLog.instance.record(
        'sync',
        'completed',
        fields: {
          'provider': cloud.name,
          'uploaded': result.uploaded,
          'downloaded': result.downloaded,
          'elapsedMs': syncClock.elapsedMilliseconds,
        },
      );
      deferredCloudSync = result.deferred;
      if (result.deferred) {
        await prefs?.remove('bookworm_sync_day_${cloud.name}');
      }
      await refresh();
      // Sync has already persisted the furthest position, independent of timestamps.
      final player = BookAudioHandler.instance?.player;
      if (player != null && !player.playing && !player.buffering) {
        final merged = books.where((b) => b.id == player.book.id).firstOrNull;
        if (merged != null &&
            LibrarySync.isAhead(
              merged.section,
              merged.offset,
              merged.audioOffsetMs,
              player.book,
            )) {
          player.book.locate(merged.section, merged.offset);
          player.book.audioOffsetMs = merged.audioOffsetMs;
        }
      }
      hasRemotePositions = false;
      await refresh();
      await prefs?.setString(
        'bookworm_last_sync',
        DateTime.now().toIso8601String(),
      );
      await prefs?.setString(
        'bookworm_sync_day_${cloud.name}',
        DateTime.now().toIso8601String().substring(0, 10),
      );
      if (mounted) {
        update(
          () => status =
              t(
                '同步完成：已上传 ${result.uploaded} 个文件，已下载 ${result.downloaded} 个文件',
              ) +
              (hasRemotePositions ? ' · ${t('有其他设备进度，可手动查看')}' : ''),
        );
      }
    } catch (e) {
      AppLog.instance.record(
        'sync',
        'failed',
        fields: {
          'provider': cloud.name,
          'reason': cloudFailureReason(e),
          'errorType': e.runtimeType.toString(),
          'elapsedMs': syncClock.elapsedMilliseconds,
        },
      );
      if (mounted) {
        update(
          () => status = requiresCloudSignIn(e)
              ? t('私人云授权已失效，请在设置中的私人云重新授权；本机书籍已保留')
              : t('同步未完成，请稍后重试或导出日志；本机书籍已保留'),
        );
      }
    } finally {
      if (mounted) {
        update(() {
          syncing = false;
        });
      }
    }
  }

  Future<void> connect(CloudProvider cloud) async {
    if (busy || syncing) return;
    if (!cloud.configured) {
      await showCloudUnavailable(context, cloud.name);
      return;
    }
    update(() {
      busy = true;
      status = t('授权 ${cloud.name}');
    });
    try {
      await cloud.connect();
      active = cloud;
      await prefs!.setString('bookworm_cloud', cloud.name);
    } catch (e) {
      AppLog.instance.record(
        'sync',
        'connect_failed',
        fields: {
          'provider': cloud.name,
          'reason': cloudFailureReason(e),
          'errorType': e.runtimeType.toString(),
        },
      );
      toast(
        t(
          requiresCloudSignIn(e)
              ? '私人云授权已失效，请在设置中的私人云重新授权；本机书籍已保留'
              : '连接未完成，请重试或导出日志',
        ),
      );
    } finally {
      if (mounted) {
        update(() {
          busy = false;
          status = '';
        });
      }
    }
    if (active == cloud) await sync();
  }

  Future<void> _deleteTranslation(LocalBook book) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(t('删除翻译文件？')),
        content: Text(
          '${book.title}\n\n${active != null || prefs?.getString('bookworm_cloud') != null ? t('同步后，当前私人云和其他设备的旧译文也会清空。') : ''}${t('将暂停本书播放，删除本机译文和背景介绍，保留原书和阅读进度。下次开启翻译听书时按需重新生成。')}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text(t('取消')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(t('删除翻译文件')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      final cache = await TranslationFile.open(
        book.id,
        directory: _translationDir,
      );
      final player = BookAudioHandler.instance?.player;
      if (player != null && player.book.id == book.id) {
        await player.pause(source: 'translation_file_delete');
        player.resetTranslation();
      }
      final provider = active?.name ?? prefs?.getString('bookworm_cloud');
      await cache.deleteLocal(provider: provider ?? '');
      if (provider != null) _queueTranslation(book.id);
      toast(t('已删除翻译文件'));
    } catch (_) {
      toast(t('删除翻译文件失败'));
    }
  }

  Future<void> remove(LocalBook book) async {
    final yes = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(t('移除本机副本？')),
        content: Text(t('删除本机保存的书籍和进度。原始导入文件不变。私人云副本保留，下次同步会重新下载。')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text(t('取消')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(t('移除本机')),
          ),
        ],
      ),
    );
    if (yes == true) {
      try {
        final handler = BookAudioHandler.instance;
        final current = handler?.player;
        if (current != null && current.book.id == book.id) {
          await handler!.stop();
          await handler.detach(current);
          current.dispose();
        }
        await store!.remove(book);
        await refresh();
      } catch (e) {
        toast(t('移除失败：$e'));
      }
    }
  }

  Widget cloudPanel() => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        t('我的私人云'),
        style: TextStyle(fontSize: 28, fontWeight: FontWeight.w600),
      ),
      SizedBox(height: 12),
      Text(t('只在本人各设备之间传递书籍与读听位置。书籍按普通文件保存，不经过书虫服务器。')),
      SizedBox(height: 24),
      if (providers.every((p) => !p.configured)) ...[
        Card(
          child: Padding(
            padding: EdgeInsets.all(16),
            child: Text(
              t('当前测试版尚未启用三家私人云的账号登录。你可以继续使用本地读听；云同步将在完成接入并更新安装包后启用。'),
            ),
          ),
        ),
        SizedBox(height: 12),
      ],
      ...providers.map(
        (cloud) => Card(
          elevation: 0,
          color: Colors.white,
          child: ListTile(
            leading: Icon(
              cloud.name == 'iCloud'
                  ? Icons.cloud_outlined
                  : Icons.cloud_sync_outlined,
            ),
            title: Text(cloud.name),
            subtitle: Text(
              active == cloud
                  ? t('当前同步来源')
                  : cloud.configured
                  ? t('可以连接')
                  : t('本版本尚未启用登录'),
            ),
            trailing: cloud.configured
                ? OutlinedButton(
                    onPressed: busy || syncing ? null : () => connect(cloud),
                    child: Text(active == cloud ? t('重新授权') : t('连接')),
                  )
                : TextButton(
                    onPressed: () => showCloudUnavailable(context, cloud.name),
                    child: Text(t('查看说明')),
                  ),
          ),
        ),
      ),
      SizedBox(height: 20),
      if (active != null)
        Wrap(
          spacing: 12,
          children: [
            FilledButton.icon(
              onPressed: busy || syncing ? null : sync,
              icon: Icon(Icons.sync),
              label: Text(t('立即同步')),
            ),
            TextButton(
              onPressed: busy || syncing
                  ? null
                  : () async {
                      await active!.disconnect();
                      active = null;
                      await prefs!.remove('bookworm_cloud');
                      if (mounted) update(() {});
                    },
              child: Text(t('断开同步')),
            ),
          ],
        ),
      SizedBox(height: 24),
      Text(
        t(
          '同一书库使用一个主云；连接其他云会切换同步来源。\n自动同步每天最多一次，读听期间延后执行；也可手动立即同步。应用关闭期间的执行时机由系统决定。',
        ),
        style: TextStyle(color: Colors.grey),
      ),
      if (prefs?.getString('bookworm_last_sync') != null)
        Padding(
          padding: EdgeInsets.only(top: 12),
          child: Text(
            t(
              '最近同步：${prefs!.getString('bookworm_last_sync')!.replaceFirst('T', ' ').split('.').first}',
            ),
            style: TextStyle(fontSize: 12, color: Colors.grey),
          ),
        ),
    ],
  );
  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width > 800;
    final visible = books
        .where(
          (b) => '${b.title} ${b.author}'.toLowerCase().contains(
            query.toLowerCase(),
          ),
        )
        .toList();
    return Scaffold(
      body: SafeArea(
        child: Row(
          children: [
            if (wide)
              NavigationRail(
                selectedIndex: tab,
                onDestinationSelected: (v) => update(() => tab = v),
                labelType: NavigationRailLabelType.all,
                destinations: [
                  NavigationRailDestination(
                    icon: Icon(Icons.menu_book_outlined),
                    label: Text(t('书架')),
                  ),
                  NavigationRailDestination(
                    icon: Icon(Icons.history),
                    label: Text(t('历史')),
                  ),
                  NavigationRailDestination(
                    icon: Icon(Icons.download_outlined),
                    label: Text(t('下载')),
                  ),
                  NavigationRailDestination(
                    icon: Icon(Icons.settings_outlined),
                    label: Text(t('设置')),
                  ),
                ],
              ),
            Expanded(
              child: Column(
                children: [
                  Padding(
                    padding: EdgeInsets.all(24),
                    child: Row(
                      children: [
                        Icon(
                          Icons.auto_stories,
                          color: Color(0xff48664e),
                          size: 30,
                        ),
                        SizedBox(width: 12),
                        Text(
                          t('书虫'),
                          style: TextStyle(
                            fontSize: 26,
                            fontWeight: FontWeight.bold,
                            letterSpacing: 3,
                          ),
                        ),
                        if (wide) ...[
                          SizedBox(width: 12),
                          Text(
                            'BookWorm',
                            style: TextStyle(color: Colors.grey),
                          ),
                        ],
                        Spacer(),
                        IconButton(
                          tooltip: t('关于书虫'),
                          onPressed: openAbout,
                          icon: Icon(Icons.info_outline),
                        ),
                        if (active != null)
                          IconButton(
                            onPressed: busy || syncing ? null : sync,
                            tooltip: t('同步私人云'),
                            icon: Icon(Icons.sync),
                          ),
                        if (MediaQuery.sizeOf(context).width < 480)
                          IconButton.filled(
                            tooltip: t('导入书籍'),
                            onPressed: busy || loading || store == null
                                ? null
                                : importBook,
                            icon: Icon(Icons.add),
                          )
                        else
                          FilledButton.icon(
                            onPressed: busy || loading || store == null
                                ? null
                                : importBook,
                            icon: Icon(Icons.add),
                            label: Text(t('导入书籍')),
                          ),
                      ],
                    ),
                  ),
                  if (openingBook != null)
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          const SizedBox(width: 12),
                          Text(t('正在打开书籍…')),
                        ],
                      ),
                    ),
                  if (status.isNotEmpty) syncStatusBar(),
                  if (error != null)
                    MaterialBanner(
                      content: Text(t(error!)),
                      actions: [
                        TextButton(
                          onPressed: () {
                            update(() {
                              error = null;
                              loading = true;
                            });
                            unawaited(load());
                          },
                          child: Text(t('重试')),
                        ),
                      ],
                    ),
                  Expanded(
                    child: tab == 1 && !loading
                        ? HistoryPanel(
                            books: books,
                            open: (book) => openBook(book, listen: false),
                          )
                        : tab == 2
                        ? DownloadsPanel(
                            catalog: catalog,
                            library: store,
                            imported: (book) {
                              books = [
                                book,
                                ...books.where((b) => b.id != book.id),
                              ];
                              if (mounted) update(() {});
                            },
                          )
                        : loading
                        ? Center(child: CircularProgressIndicator())
                        : ListView(
                            padding: EdgeInsets.symmetric(
                              horizontal: wide ? 40 : 20,
                              vertical: 20,
                            ),
                            children: tab == 3
                                ? [settingsPanel()]
                                : [
                                    Text(
                                      tab == 0 ? t('我的书架') : t('听书空间'),
                                      style: TextStyle(
                                        fontSize: 30,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    SizedBox(height: 8),
                                    Text(
                                      tab == 0
                                          ? t('把喜欢的文字，留在身边。')
                                          : t('从上次停下的那句话，继续听。'),
                                      style: TextStyle(color: Colors.grey),
                                    ),
                                    SizedBox(height: 24),
                                    TextField(
                                      onChanged: (v) => update(() => query = v),
                                      decoration: InputDecoration(
                                        hintText: t('搜索书名、作者'),
                                        prefixIcon: Icon(Icons.search),
                                        filled: true,
                                        fillColor: Colors.white,
                                        border: OutlineInputBorder(
                                          borderRadius: BorderRadius.circular(
                                            14,
                                          ),
                                          borderSide: BorderSide.none,
                                        ),
                                      ),
                                    ),
                                    SizedBox(height: 28),
                                    if (visible.isEmpty)
                                      Padding(
                                        padding: EdgeInsets.symmetric(
                                          vertical: 60,
                                        ),
                                        child: Column(
                                          children: [
                                            Icon(
                                              Icons.menu_book_outlined,
                                              size: 68,
                                              color: Color(0xffa7b39e),
                                            ),
                                            SizedBox(height: 20),
                                            Text(
                                              query.isEmpty
                                                  ? t('从一本书开始')
                                                  : t('没有找到这本书'),
                                              style: TextStyle(fontSize: 22),
                                            ),
                                            SizedBox(height: 12),
                                            Text(
                                              t('本地导入 TXT、EPUB、PDF · 无需会员听书'),
                                              style: TextStyle(
                                                color: Colors.grey,
                                              ),
                                            ),
                                            SizedBox(height: 24),
                                            OutlinedButton.icon(
                                              onPressed: busy || store == null
                                                  ? null
                                                  : importBook,
                                              icon: Icon(Icons.add),
                                              label: Text(t('选择本地文件')),
                                            ),
                                          ],
                                        ),
                                      )
                                    else
                                      Wrap(
                                        spacing: 24,
                                        runSpacing: 26,
                                        children: visible
                                            .map(
                                              (b) => SizedBox(
                                                width: wide ? 165 : 145,
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    InkWell(
                                                      onTap: () => openBook(
                                                        b,
                                                        listen: tab == 1,
                                                      ),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            8,
                                                          ),
                                                      child: Container(
                                                        height: 210,
                                                        width: 165,
                                                        padding: EdgeInsets.all(
                                                          20,
                                                        ),
                                                        decoration: BoxDecoration(
                                                          color:
                                                              [
                                                                Color(
                                                                  0xffdce4d5,
                                                                ),
                                                                Color(
                                                                  0xffe9dfd0,
                                                                ),
                                                                Color(
                                                                  0xffdce3e7,
                                                                ),
                                                              ][books.indexOf(
                                                                    b,
                                                                  ) %
                                                                  3],
                                                          borderRadius:
                                                              BorderRadius.circular(
                                                                8,
                                                              ),
                                                          boxShadow: [
                                                            BoxShadow(
                                                              color: Color(
                                                                0x16000000,
                                                              ),
                                                              blurRadius: 12,
                                                              offset: Offset(
                                                                3,
                                                                6,
                                                              ),
                                                            ),
                                                          ],
                                                        ),
                                                        child: Column(
                                                          crossAxisAlignment:
                                                              CrossAxisAlignment
                                                                  .start,
                                                          children: [
                                                            Container(
                                                              width: 24,
                                                              height: 3,
                                                              color: Color(
                                                                0xff48664e,
                                                              ),
                                                            ),
                                                            SizedBox(
                                                              height: 20,
                                                            ),
                                                            Text(
                                                              b.title,
                                                              maxLines: 4,
                                                              overflow:
                                                                  TextOverflow
                                                                      .ellipsis,
                                                              style: TextStyle(
                                                                fontSize: 23,
                                                                fontWeight:
                                                                    FontWeight
                                                                        .w600,
                                                              ),
                                                            ),
                                                            Spacer(),
                                                            Text(
                                                              b.author,
                                                              maxLines: 1,
                                                              overflow:
                                                                  TextOverflow
                                                                      .ellipsis,
                                                              style: TextStyle(
                                                                fontSize: 12,
                                                              ),
                                                            ),
                                                          ],
                                                        ),
                                                      ),
                                                    ),
                                                    SizedBox(height: 12),
                                                    Row(
                                                      children: [
                                                        Expanded(
                                                          child: Text(
                                                            b.title,
                                                            maxLines: 1,
                                                            overflow:
                                                                TextOverflow
                                                                    .ellipsis,
                                                            style: TextStyle(
                                                              fontWeight:
                                                                  FontWeight
                                                                      .w600,
                                                            ),
                                                          ),
                                                        ),
                                                        if (_hasTranslation(b))
                                                          Tooltip(
                                                            message: t(
                                                              '已有翻译文件',
                                                            ),
                                                            child: Icon(
                                                              Icons.translate,
                                                              size: 17,
                                                              color:
                                                                  Theme.of(
                                                                        context,
                                                                      )
                                                                      .colorScheme
                                                                      .primary,
                                                              semanticLabel: t(
                                                                '已有翻译文件',
                                                              ),
                                                            ),
                                                          ),
                                                        PopupMenuButton<String>(
                                                          tooltip: t('书籍操作'),
                                                          onSelected: (s) {
                                                            if (s ==
                                                                'translation') {
                                                              unawaited(
                                                                _deleteTranslation(
                                                                  b,
                                                                ),
                                                              );
                                                            } else if (s ==
                                                                'remove') {
                                                              unawaited(
                                                                remove(b),
                                                              );
                                                            } else {
                                                              unawaited(
                                                                openBook(
                                                                  b,
                                                                  listen: true,
                                                                ),
                                                              );
                                                            }
                                                          },
                                                          itemBuilder: (_) => [
                                                            PopupMenuItem(
                                                              value: 'listen',
                                                              child: Text(
                                                                t('从当前位置听书'),
                                                              ),
                                                            ),
                                                            if (_hasTranslation(
                                                              b,
                                                            ))
                                                              PopupMenuItem(
                                                                value: 'translation',
                                                                child: Text(
                                                                  t('删除翻译文件'),
                                                                ),
                                                              ),
                                                            PopupMenuItem(
                                                              value: 'remove',
                                                              child: Text(
                                                                t('移除本机副本'),
                                                              ),
                                                            ),
                                                          ],
                                                        ),
                                                      ],
                                                    ),
                                                    Text(
                                                      t(
                                                        '${b.format.toUpperCase()} · ${(b.progress * 100).round()}% · 仅本人',
                                                      ),
                                                      style: TextStyle(
                                                        fontSize: 12,
                                                        color: Colors.grey,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            )
                                            .toList(),
                                      ),
                                    SizedBox(height: 30),
                                    Text(
                                      t('私人书籍保存在本机；连接私人云后可在本人设备间同步。'),
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: Colors.grey,
                                      ),
                                    ),
                                  ],
                          ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: miniPlayer(
        wide,
        wide
            ? null
            : NavigationBar(
                selectedIndex: tab,
                onDestinationSelected: (v) => update(() => tab = v),
                destinations: [
                  NavigationDestination(
                    icon: Icon(Icons.menu_book_outlined),
                    label: t('书架'),
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.history),
                    label: t('历史'),
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.download_outlined),
                    label: t('下载'),
                  ),
                  NavigationDestination(
                    icon: Icon(Icons.settings_outlined),
                    label: t('设置'),
                  ),
                ],
              ),
      ),
    );
  }
}
