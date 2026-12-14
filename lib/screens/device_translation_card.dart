import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import '../translation/device_model_store.dart';
import '../translation/device_translation_models.dart';
import '../translation/device_translation_runtime.dart';
import '../translation/translation_settings.dart';

class DeviceTranslationCard extends StatefulWidget {
  const DeviceTranslationCard({super.key});
  @override
  State<DeviceTranslationCard> createState() => _DeviceTranslationCardState();
}

class _DeviceTranslationCardState extends State<DeviceTranslationCard> {
  final store = DeviceModelStore.instance;
  final runtime = DeviceTranslationRuntime.instance;
  final settings = TranslationSettings.instance;
  String? error;
  @override
  void initState() {
    super.initState();
    store.initialize().catchError((Object _) {
      if (mounted) setState(() => error = context.tr('无法读取离线模型目录'));
    });
  }

  Future<void> download(DeviceTranslationModel model) async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('${context.tr('下载模型')} ${model.name}'),
        content: Text(
          '${model.downloadSize}\n${context.tr('建议使用 Wi-Fi，并预留足够存储空间。下载中断后可继续；校验完成后才能使用。')}',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text(context.tr('取消')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(context.tr('下载模型')),
          ),
        ],
      ),
    );
    if (accepted != true || store.busy) return;
    if (mounted) setState(() => error = null);
    try {
      await store.download(model);
    } catch (_) {
      if (mounted) {
        setState(() => error = context.tr(store.error ?? '模型下载失败，请重试'));
      }
    }
  }

  Future<void> remove(DeviceTranslationModel model) async {
    final accepted = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text('${context.tr('删除模型')} ${model.name}?'),
        content: Text(context.tr('只删除模型，保留书籍、翻译文件及阅读进度。')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text(context.tr('取消')),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(context.tr('删除模型')),
          ),
        ],
      ),
    );
    if (accepted != true) return;
    try {
      await runtime.remove(model);
    } catch (_) {
      if (mounted) setState(() => error = context.tr('无法删除模型，请稍后重试'));
    }
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([store, runtime, settings]),
    builder: (context, _) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const SizedBox(height: 12),
        Text(context.tr('下载后直接在手机运行，无需网络、API 密钥或电脑。模型不随书籍同步。')),
        Text(
          context.tr(
            '小模型占用更少内存，但翻译和背景介绍质量可能下降。4B 占用更多内存，可能发热或因内存不足退出。背景介绍仅供参考。',
          ),
        ),
        for (final model in DeviceTranslationModel.all)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text('${model.name} · ${model.downloadSize}'),
            subtitle: Text(
              context.tr(
                store.activeId == model.id
                    ? store.verifying
                          ? '正在校验模型'
                          : '正在下载模型'
                    : store.installed.contains(model.id)
                    ? '已下载'
                    : '未下载',
              ),
            ),
            leading: RadioGroup<String>(
              groupValue: settings.deviceModel,
              onChanged: (v) async {
                if (v == null) return;
                try {
                  await runtime.unload(source: 'model_switch');
                  await settings.update(provider: 'device', model: v);
                } catch (_) {
                  if (mounted) setState(() => error = context.tr('无法切换离线模型'));
                }
              },
              child: Radio<String>(value: model.id),
            ),
            trailing: store.activeId == model.id
                ? TextButton(
                    onPressed: store.cancel,
                    child: Text(context.tr('取消')),
                  )
                : store.installed.contains(model.id)
                ? IconButton(
                    tooltip: context.tr('删除模型'),
                    onPressed: store.busy ? null : () => remove(model),
                    icon: const Icon(Icons.delete_outline),
                  )
                : TextButton(
                    onPressed: store.busy ? null : () => download(model),
                    child: Text(context.tr('下载模型')),
                  ),
          ),
        if (store.activeId != null)
          Text(
            '${(store.receivedBytes / 1000000000).toStringAsFixed(2)} / ${DeviceTranslationModel.byId(store.activeId!).downloadSize}',
          ),
        Text(
          context.tr(switch (runtime.state) {
            'loading' => '正在加载离线翻译模型，首次加载可能较慢',
            'generating' => '正在本机生成翻译',
            'ready' => '离线翻译模型已就绪',
            _ => '离线模型将在需要翻译时加载',
          }),
        ),
        if (runtime.loadedId != settings.deviceModel &&
            store.installed.contains(settings.deviceModel))
          TextButton(
            onPressed: runtime.busy
                ? null
                : () async {
                    try {
                      runtime.observeMemoryPressure();
                      await runtime.prepare(settings.deviceModel);
                    } catch (_) {
                      /* Runtime exposes a safe localized error. */
                    }
                  },
            child: Text(context.tr('加载模型')),
          ),
        if (runtime.loadedId != null)
          TextButton(
            onPressed: runtime.busy ? null : runtime.unload,
            child: Text(context.tr('释放模型内存')),
          ),
        if (error != null || runtime.error != null)
          Text(
            error ?? context.tr(runtime.error!),
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
      ],
    ),
  );
}
