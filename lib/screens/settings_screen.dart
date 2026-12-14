import 'package:file_picker/file_picker.dart';

import 'package:flutter/material.dart';

import '../l10n/app_strings.dart';
import 'translation_settings_card.dart';
import 'diagnostics_card.dart';
import '../settings/language_settings.dart';
import '../audio/melo_model.dart';
import '../audio/speech_model_spec.dart';
import '../audio/zipvoice_reference.dart';
import '../audio/book_audio_handler.dart';
import '../audio/speech_preferences.dart';
import '../audio/melo_speech.dart';
import '../audio/reading_player.dart';

import 'package:shared_preferences/shared_preferences.dart';

class SettingsPanel extends StatelessWidget {
  final VoidCallback openCloud;
  final VoidCallback openAbout;
  const SettingsPanel({
    super.key,
    required this.openCloud,
    required this.openAbout,
  });
  @override
  Widget build(BuildContext context) {
    final language = LanguageScope.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.tr('设置'),
          style: Theme.of(context).textTheme.headlineMedium,
        ),
        const SizedBox(height: 20),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.tr('应用语言'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  key: ValueKey(language.value),
                  initialValue: language.value,
                  decoration: InputDecoration(
                    border: const OutlineInputBorder(),
                    labelText: context.tr('应用语言'),
                  ),
                  items: [
                    DropdownMenuItem(
                      value: 'system',
                      child: Text(context.tr('跟随系统')),
                    ),
                    const DropdownMenuItem(value: 'zh', child: Text('简体中文')),
                    const DropdownMenuItem(value: 'en', child: Text('English')),
                    const DropdownMenuItem(value: 'es', child: Text('Español')),
                  ],
                  onChanged: (value) async {
                    if (value == null) return;
                    try {
                      await language.select(value);
                    } catch (_) {
                      if (context.mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text(context.tr('无法保存语言设置，请重试'))),
                        );
                      }
                    }
                  },
                ),
                const SizedBox(height: 12),
                Text(context.tr('语言选择会保存在本机，跟随系统时会随系统语言变化。')),
              ],
            ),
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.cloud_outlined),
            title: Text(context.tr('私人云')),
            trailing: const Icon(Icons.chevron_right),
            onTap: openCloud,
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.info_outline),
            title: Text(context.tr('关于书虫')),
            trailing: const Icon(Icons.chevron_right),
            onTap: openAbout,
          ),
        ),
        const TranslationSettingsCard(),
        const SpeechSettingsCard(),
        const DiagnosticsCard(),
      ],
    );
  }
}

class SpeechSettingsCard extends StatefulWidget {
  const SpeechSettingsCard({super.key});
  @override
  State<SpeechSettingsCard> createState() => _SpeechSettingsCardState();
}

class _SpeechSettingsCardState extends State<SpeechSettingsCard> {
  final model = MeloModel.instance;
  String? error;
  int selectionRevision = 0;
  bool loadingVoices = false;
  Future<void> customModel() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    final url = TextEditingController(
      text: prefs.getString(
        'custom_${model.selected == 'system' ? 'melo' : model.selected}_url',
      ),
    );
    final hash = TextEditingController(
      text: prefs.getString(
        'custom_${model.selected == 'system' ? 'melo' : model.selected}_hash',
      ),
    );
    final size = TextEditingController(
      text: prefs
          .getInt(
            'custom_${model.selected == 'system' ? 'melo' : model.selected}_bytes',
          )
          ?.toString(),
    );
    var architecture = model.selected == 'system' ? 'melo' : model.selected;
    final result = await showDialog<List<String>>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, updateDialog) => AlertDialog(
          title: Text(context.tr('添加模型网址')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<String>(
                  initialValue: architecture,
                  decoration: InputDecoration(labelText: context.tr('模型架构')),
                  items: SpeechModelSpec.all
                      .map(
                        (s) =>
                            DropdownMenuItem(value: s.id, child: Text(s.label)),
                      )
                      .toList(),
                  onChanged: (value) {
                    if (value == null) return;
                    updateDialog(() {
                      architecture = value;
                      url.text = prefs.getString('custom_${value}_url') ?? '';
                      hash.text = prefs.getString('custom_${value}_hash') ?? '';
                      size.text =
                          prefs.getInt('custom_${value}_bytes')?.toString() ??
                          '';
                    });
                  },
                ),
                Text(
                  context.tr(
                    '支持 Melo VITS、Kokoro 和 ZipVoice Distill INT8 中英文 ONNX 模型包（tar.bz2）。请选择匹配的架构，包内须含模型、词表、词典与规则文件；Kokoro 还需 voices.bin，ZipVoice 会补充下载声码器和英文词典。请确认许可证允许使用。',
                  ),
                ),
                TextField(
                  controller: url,
                  decoration: InputDecoration(
                    labelText: context.tr('HTTPS 模型包网址'),
                  ),
                ),
                TextField(
                  controller: hash,
                  decoration: InputDecoration(labelText: 'SHA-256'),
                ),
                TextField(
                  controller: size,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: context.tr('文件大小（字节）'),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, [
                url.text.trim(),
                hash.text.trim(),
                size.text.trim(),
                architecture,
              ]),
              child: Text(context.tr('校验并安装')),
            ),
          ],
        ),
      ),
    );
    // Dialog fields may still be animating out; dispose after the route animation.
    await Future<void>.delayed(const Duration(milliseconds: 300));
    url.dispose();
    hash.dispose();
    size.dispose();
    if (result == null || !mounted) return;
    final player = BookAudioHandler.instance?.player;
    if (player != null && (player.playing || player.buffering)) {
      setState(() => error = context.tr('请先停止听书再更换模型，当前播放不会被打断'));
      return;
    }
    try {
      if (player != null) {
        await BookAudioHandler.instance?.stop();
        await BookAudioHandler.instance?.detach(player);
        player.dispose();
      }
      await model.install(
        modelId: result[3],
        downloadUrl: result[0],
        expectedHash: result[1],
        expectedBytes: int.tryParse(result[2]) ?? 0,
      );
      if (model.error == null) await model.select(result[3]);
      if (mounted) setState(() => error = model.error);
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    }
  }

  Future<void> changeEngine(String? value) async {
    if (value == null) return;
    setState(() => error = null);
    try {
      final player = BookAudioHandler.instance?.player;
      if (player != null && (player.playing || player.buffering)) {
        throw StateError(context.tr('请先停止听书再更换模型，当前播放不会被打断'));
      }
      if (player != null) {
        await BookAudioHandler.instance?.stop();
        await BookAudioHandler.instance?.detach(player);
        player.dispose();
      }
      if (value != 'system' && !model.isInstalled(value)) {
        await model.install(modelId: value);
      }
      if (value != 'system' && !model.isInstalled(value)) {
        throw StateError(model.error ?? '离线模型安装未完成');
      }
      await model.select(value);
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    } finally {
      if (mounted) setState(() => selectionRevision++);
    }
  }

  Future<void> chooseVoice() async {
    if (model.busy || loadingVoices) return;
    setState(() => loadingVoices = true);
    final active = BookAudioHandler.instance?.player;
    final usingActive = active != null && !active.disposed;
    final speech = usingActive ? active.engine : SelectedSpeech();
    try {
      if (usingActive) {
        await active.initialize();
      } else {
        await speech.prepare();
      }
      final voices = await speech.voices();
      if (voices.isEmpty) throw StateError('没有可用声音，请先安装语音资源');
      if (!mounted) return;
      await SpeechPreferences.instance.load();
      if (!mounted) return;
      final selected = SpeechPreferences.instance.selected(model.selected);
      final chosen = await showModalBottomSheet<Map<String, String>>(
        context: context,
        showDragHandle: true,
        builder: (c) => SafeArea(
          child: ListView(
            children: voices
                .map(
                  (voice) => ListTile(
                    title: Text(voice['name'] ?? context.tr('声音')),
                    subtitle: Text(voice['locale'] ?? ''),
                    selected:
                        selected != null &&
                        (selected['identifier'] != null
                            ? selected['identifier'] == voice['identifier']
                            : selected['name'] == voice['name'] &&
                                  selected['locale'] == voice['locale']),
                    onTap: () => Navigator.pop(c, voice),
                  ),
                )
                .toList(),
          ),
        ),
      );
      if (chosen == null) return;
      await SpeechPreferences.instance.select(model.selected, chosen);
      if (usingActive && !active.disposed) await active.setVoice(chosen);
      if (mounted) setState(() => error = null);
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    } finally {
      if (!usingActive && speech is SpeechResources) {
        await (speech as SpeechResources).close();
      }
      if (mounted) setState(() => loadingVoices = false);
    }
  }

  Future<void> importReference() async {
    final player = BookAudioHandler.instance?.player;
    if (player != null && (player.playing || player.buffering)) {
      setState(() => error = context.tr('请先停止听书再更换模型，当前播放不会被打断'));
      return;
    }
    try {
      final files = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: ['wav'],
      );
      if (files.isEmpty || !mounted) return;
      if ((await files.single.length() ?? 0) > 3 * 1024 * 1024) {
        throw const FormatException('参考 WAV 不能超过 3 MB');
      }
      final bytes = await files.single.readAsBytes();
      validateReferenceWave(bytes);
      if (!mounted) return;
      final controller = TextEditingController();
      final text = await showDialog<String>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(context.tr('ZipVoice 参考文字')),
          content: TextField(
            controller: controller,
            maxLines: 5,
            maxLength: 2000,
            decoration: InputDecoration(hintText: context.tr('填写参考音频中说出的原文')),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c),
              child: Text(context.tr('取消')),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, controller.text),
              child: Text(context.tr('保存')),
            ),
          ],
        ),
      );
      await Future<void>.delayed(const Duration(milliseconds: 300));
      controller.dispose();
      if (text == null || !mounted) return;
      // Playback may have started while the file picker/dialog was open.
      final current = BookAudioHandler.instance?.player;
      if (current != null && (current.playing || current.buffering)) {
        throw StateError('请先停止听书再更换参考音色');
      }
      if (current != null) {
        await BookAudioHandler.instance?.stop();
        await BookAudioHandler.instance?.detach(current);
        current.dispose();
      }
      await ZipVoiceReference.install(await model.root, bytes, text);
      if (mounted) setState(() => error = null);
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text(context.tr('ZipVoice 参考音色已保存'))));
      }
    } catch (e) {
      if (mounted) setState(() => error = '$e');
    }
  }

  @override
  void initState() {
    super.initState();
    model.load().catchError((Object e) {
      if (mounted) setState(() => error = e.toString());
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: model,
    builder: (context, _) => Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.tr('听书语音'),
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              key: ValueKey('speech-${model.selected}-$selectionRevision'),
              initialValue: model.selected,
              decoration: InputDecoration(
                border: const OutlineInputBorder(),
                labelText: context.tr('语音引擎'),
              ),
              items: [
                DropdownMenuItem(
                  value: 'system',
                  child: Text(context.tr('系统自带 TTS')),
                ),
                for (final spec in SpeechModelSpec.all)
                  DropdownMenuItem(
                    value: spec.id,
                    child: Text('${spec.label} · 中文 / English'),
                  ),
              ],
              onChanged: model.busy || loadingVoices ? null : changeEngine,
            ),
            const SizedBox(height: 12),
            Text(
              context.tr(
                '系统语音使用设备已安装的音色。Melo 约 167 MB，Kokoro 约 147 MB，ZipVoice 含配套文件约 170 MB，安装后均可离线听书。',
              ),
            ),
            TextButton.icon(
              onPressed: model.busy || loadingVoices ? null : chooseVoice,
              icon: const Icon(Icons.record_voice_over_outlined),
              label: Text(context.tr(loadingVoices ? '正在读取声音' : '选择具体声音')),
            ),
            TextButton.icon(
              onPressed: model.busy ? null : customModel,
              icon: const Icon(Icons.add_link),
              label: Text(context.tr('添加模型网址')),
            ),
            const SizedBox(height: 8),
            Text(context.tr('离线模型暂按语音片段续播，暂停后可能重读当前片段；不提供逐字时间对齐。')),
            Text(
              context.tr(
                'ZipVoice 需要先导入 1–15 秒单声道 16 位 PCM WAV 和对应文字，建议使用自己的录音；参考音色仅存本机。',
              ),
            ),
            TextButton.icon(
              onPressed: model.busy ? null : importReference,
              icon: const Icon(Icons.record_voice_over),
              label: Text(context.tr('导入 ZipVoice 参考音色')),
            ),
            Text(context.tr('ZipVoice Emilia 预训练模型仅限非商用（CC-BY-NC）。')),
            if (model.busy)
              Text(
                context.tr(
                  '${model.phase}：${(model.received / model.totalBytes * 100).clamp(0, 100).toStringAsFixed(0)}%',
                ),
              ),
            if (!model.busy)
              for (final spec in SpeechModelSpec.all)
                Text(
                  '${spec.label}：${context.tr(model.isInstalled(spec.id) ? '已安装' : '未安装')}',
                ),
            if (error != null || model.error != null)
              Text(
                context.tr('语音设置失败：${error ?? model.error}'),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
          ],
        ),
      ),
    ),
  );
}
