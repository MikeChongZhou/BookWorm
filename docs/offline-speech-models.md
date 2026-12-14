# 离线听书模型

设置 → 听书语音提供四个并列选项：系统自带 TTS、Melo、Kokoro、ZipVoice。
共用 Dart 安装器、sherpa-onnx 2.0.1 原生推理隔离线程及文件音频播放器，覆盖 iOS、Android、macOS、Windows；不依赖 Ollama 或服务器。

| 选项 | 默认发布包 | 首次下载 | 使用方式 |
| --- | --- | --- | --- |
| 系统自带 TTS | 设备语音资源 | 由操作系统管理 | 使用系统已安装音色 |
| Melo | vits-melo-tts-zh_en | 167,006,755 字节 | 中英文，单音色 |
| Kokoro | kokoro-int8-multi-lang-v1_1 | 147,052,523 字节 | 中英文，103 个音色，默认中文音色 SID 3 |
| ZipVoice | sherpa-onnx-zipvoice-distill-int8-zh-en-emilia | 主包 109,162,785 + Vocos 54,157,409 + 英文词典 6,305,773 = 169,625,967 字节 | 中英文，4 步蒸馏推理；先导入自己的参考 WAV 和逐字对应文字 |

表中是下载字节数，非安装占用或运行内存。模型不打包进 App，不进入书库或私人云。安装后听书无需模型服务联网；翻译服务是否联网由其配置决定。

## 设置和迁移

旧的 `bookworm_speech_engine=melo`、Melo 目录与完整标记继续有效。各架构独立安装、保存自定义网址及校验值；更换一种不会删除另一种。
正在听书时不会切换引擎或替换模型。暂停后设置切换会释放旧播放器，在重新打开书籍时应用新引擎。Kokoro 可从听书页面的声音选择切换音色。

ZipVoice 设置中的“导入 ZipVoice 参考音色”接受 1–15 秒、单声道、16 位 PCM WAV（8–48 kHz，最多 3 MiB）及对应文字。音频与文字配对校验并在本机原子替换；缺少参考时明确提示补充，不偷偷选用模型包里的示例人物声音。推荐短于 3 秒的清晰录音以降低推理成本。没有内置录音或任意音频格式转码功能。

## 添加模型网址

选择模型架构，再填写 HTTPS tar.bz2 网址、压缩包 SHA-256、准确字节数（最多 1 GiB）。支持的架构及布局：

- Melo VITS：`model.onnx`、`tokens.txt`、`lexicon.txt`、`dict/`、`date.fst`、`number.fst`、`phone.fst`。
- Kokoro 中英文：`model.int8.onnx` 或 `model.onnx`、`voices.bin`、`tokens.txt`、`lexicon-us-en.txt`、`lexicon-zh.txt`、`date-zh.fst`、`number-zh.fst`、`phone-zh.fst`。支持符合此布局的 v1.0/v1.1 包；具体音色编号由模型决定。
- ZipVoice Distill INT8 中英文：`encoder.int8.onnx`、`decoder.int8.onnx`、`tokens.txt`、`lexicon.txt`；若包内没有 `vocos_24khz.onnx` 或 `lexicon-en-us.txt`，安装器补充下载官方声码器／英文词典并逐个校验 SHA-256。

压缩包必须只有一个顶层目录；拒绝目录穿越、多根目录和链接。后台解压、验证必需文件后才替换旧安装；下载、校验或解压失败保留旧版本。手工下载不代表任意架构、任意 ONNX 文件可以直接运行。

后续增加架构需在 `SpeechModelSpec` 注册资源及必需文件，并在 `offlineTtsConfig` / 工作线程添加推理适配；不在四端各自复制安装逻辑。

## 许可

Kokoro 官方模型包含 Apache-2.0 许可。ZipVoice 代码是 Apache-2.0，但上述 Emilia 预训练权重在官方模型卡中标为 CC-BY-NC，仅限非商用；不能以代码许可推断权重可商用。Vocos 是 MIT。设置及关于页面包含相关提示和许可文本，发布商业版本时需换用已获得适当授权的权重。

来源：

- https://k2-fsa.github.io/sherpa/onnx/tts/pretrained_models/kokoro.html
- https://k2-fsa.github.io/sherpa/onnx/tts/zipvoice.html
- https://huggingface.co/k2-fsa/ZipVoice#4-license
- https://huggingface.co/charactr/vocos-mel-24khz

## 验证

单元检查覆盖旧设置迁移、架构隔离、配置路由、路径穿越拒绝、缺失文件、参考 WAV 与文字配对及坏文件保留原参考、下载大小和哈希。

`test/offline_models_native_test.dart` 可通过 `BOOKWORM_KOKORO_ARCHIVE`、`BOOKWORM_ZIPVOICE_ARCHIVE`、`BOOKWORM_VOCODER`、`BOOKWORM_EN_LEXICON`、`BOOKWORM_SHERPA_LIB` 启用真实模型原生生成检查。`BOOKWORM_SHERPA_LIB` 遵循 sherpa 的目录参数约定，不是动态库文件路径。

本轮未运行模拟器；手机速度、耗电、长时间锁屏连续听书仍需真机验收。

本轮检查记录（2026-11-29）：

- `flutter analyze --no-pub`：无问题。
- `speech_models_test`、`custom_sources_test`、`translation_reading_test`：28 项通过。
- 真实模型原生检查：Kokoro、ZipVoice 分别生成中文与英文非静音 WAV，并正常释放实例，2 项通过。
- 验证在 macOS 原生库完成，不代表 Android／iOS／Windows 真机验收；本轮未重新生成分发包、未改版本号或上传。
- 已知质量限制：Kokoro 官方词典前端会跳过未收录英文词。本轮测试出现 `makes` 不在词典的提示；音频非静音检查不等于逐词完整性或自然度验收。暂推荐英语长文优先使用系统语音或 ZipVoice。
