# 手机端离线翻译

实现状态：本地开发，尚未上传 GitHub 或发布 TestFlight。产品版本仍为 1.0.12+13。

## 使用

设置 → 翻译阅读 → 翻译方式，提供三个独立选项：

- 设备离线模型：iPhone / Android 直接通过 llama.cpp 执行 GGUF，不连接服务端。
- 电脑或局域网模型（Ollama）：保留原来的 `/api/chat` 网络接口。
- 在线服务：保留 API 供应商、密钥、模型及目标语言配置。

设备离线选项默认选中 2B，但不会自动下载或自动开启翻译。用户点“下载模型”，确认下载体积后开始。下载中断可重试续传；完成大小、GGUF 文件头及 SHA256 校验后发布为可用文件。可选“加载模型”提前加载，或在第一段翻译时加载。首次加载期间原文照常播放，短段可能先结束并跳过译文，成功加载的模型保留给下一段。

## 模型清单

仅使用文本推理，无需视觉投影文件。权重单独下载，不打进安装包，也不参与书籍云同步。

| 模型 | 格式 | 精确字节数 | 约下载体积 |
|---|---|---:|---:|
| Qwen3.5-0.8B | Q4_K_M GGUF | 532,517,120 | 0.53 GB |
| Qwen3-0.6B | Q4_K_M GGUF | 396,705,472 | 0.40 GB |
| Hunyuan-0.5B-Instruct | Q4_K_M GGUF | 354,970,464 | 0.35 GB |
| Qwen3.5-2B | Q4_K_M GGUF | 1,280,835,840 | 1.28 GB |
| Qwen3.5-4B | Q4_K_M GGUF | 2,740,937,888 | 2.74 GB |

固定下载来源、commit、文件 SHA256 见 `lib/translation/device_translation_models.dart`。

- [Qwen3.5-0.8B GGUF](https://huggingface.co/unsloth/Qwen3.5-0.8B-GGUF)
- [Qwen3-0.6B GGUF](https://huggingface.co/unsloth/Qwen3-0.6B-GGUF)
- [Hunyuan-0.5B GGUF](https://huggingface.co/bartowski/tencent_Hunyuan-0.5B-Instruct-GGUF)
- [2B 官方模型](https://huggingface.co/Qwen/Qwen3.5-2B)
- [4B 官方模型](https://huggingface.co/Qwen/Qwen3.5-4B)
- [Unsloth 2B GGUF](https://huggingface.co/unsloth/Qwen3.5-2B-GGUF)
- [Unsloth 4B GGUF](https://huggingface.co/unsloth/Qwen3.5-4B-GGUF)

Qwen 模型为 Apache-2.0，Hunyuan 使用 Tencent Hunyuan Community License；各许可证见应用 About。模型能力不等于经过核实的历史资料，背景介绍仍为阅读辅助。

## 推理与生命周期

- 依赖固定为 llamadart 0.28.0 / llamadart_llama_cpp_flutter 0.28.0，只打包 llama.cpp，不带 LiteRT 或其他模型架构。
- 推理在依赖库的 worker isolate 中进行；手机先使用 CPU、2 个线程，避免锁屏时依赖 Metal/GPU 的后台执行。CPU 模式不构成 iOS 永久后台执行保证。
- 8192 token 上下文，最多生成 4096 token，关闭思考，约束 JSON 输出。
- 本地每段最多 3000 Unicode 字符，超长时明确失败，不截掉原文冒充完整译文。
- 同时只保留一个模型和一个推理任务；切换模型先释放旧模型。取消会废弃排队中的旧段落，原生清理完成后再重用资源。
- 四分钟生成超时会取消；闲置两分钟释放；设置中可手动释放；收到系统内存压力通知时取消并释放。
- 译文生成逻辑、文言文→现代中文/古英语→现代英语提示及结果验证与 API / Ollama 共用。
- 复用已有翻译文件缓存和私人云同步流程；缓存命中不运行模型。不会因离线失败偷偷回退在线。
- 日志仅记录模型 ID、耗时和异常类型，不记录原文、译文或原生异常正文。

## 平台构建

- iOS deployment target 从 15.0 调整为 16.4。
- Swift Package Manager 链接含隐私清单的预编译原生 XCFramework，其他尚未迁移的插件仍通过 CocoaPods。
- 共享 Apple companion 的要求使 macOS deployment target 从 12.0 调整为 14.0。桌面翻译界面仍使用原有 API/Ollama；本次不开放桌面设备离线选项。
- Flutter 3.47.1 首次 macOS 配置需要在 `flutter pub get` 后执行 `python3 scripts/prepare_macos_runtime.py`，再用 `flutter build macos --no-pub`。CI 已补充该引导，避免生成包仍标为 macOS 12.0 时的 SwiftPM 解析错误。
- Android 原生模型需要 64 位进程；32 位设备保留 API/Ollama。
- 模型占用的运行内存高于下载体积；4B 与离线 TTS 同时运行可能受设备内存、温度和 CPU 限制。

## 验证

普通测试：

```sh
flutter test --no-pub test/device_translation_test.dart test/translation_reading_test.dart test/translation_abort_test.dart test/translation_credentials_test.dart test/translation_file_test.dart
flutter analyze --no-pub
```

真实模型测试通过环境变量显式提供已下载 GGUF，不会在普通测试中下载模型或启动推理：
新增三款对应 `BOOKWORM_QWEN_08B_PATH`、`BOOKWORM_QWEN_06B_PATH`、`BOOKWORM_HUNYUAN_05B_PATH`。
macOS Flutter 测试不启动 SwiftPM 链接的 App，可用 `BOOKWORM_NATIVE_LIBRARY` 显式指定与 App 相同的 `llama.framework/llama`；普通测试无需此配置。

```sh
BOOKWORM_QWEN_2B_PATH=/absolute/path/Qwen3.5-2B-Q4_K_M.gguf \
BOOKWORM_QWEN_4B_PATH=/absolute/path/Qwen3.5-4B-Q4_K_M.gguf \
flutter test --no-pub test/device_translation_native_test.dart
```

macOS 的 flutter_tester 不链接 SwiftPM companion，真实推理测试须另行预加载同版本的 macOS 原生框架，或使用链接该框架的原生宿主。此限制不影响已链接框架的 iOS App。参见 [依赖库主机测试说明](https://llamadart.leehack.com/docs/platforms/apple-setup#pub-workspaces-and-host-tests)。

编译检查不能替代 iPhone / Android 真机上的断网、锁屏、内存及连续听书验收。

## 本次验证记录（2026-12-13）

- 47 项针对性单元/集成逻辑测试通过：下载、续传、取消、校验、预加载、模型切换、超时、设置持久化及原有翻译播放/缓存。
- 两档真实 GGUF 均通过 macOS 主机上的 CPU 推理测试，生成了完整的文言文白话翻译及背景 JSON；仅验证通路，不代表译文准确率或手机速度。
- iOS Release 无签名编译通过，检查到 `llama.framework` 和 Apple companion，框架最低系统版本为 16.4。
- Android ARM64 Debug 编译通过，检查到 llama.cpp 及 CPU 原生库。
- macOS config-only 构建配置通过；本次不构建桌面分发包。
- 静态分析无问题；未发布、未安装真机、未进行模拟器界面测试。iPhone/Android 的断网连续播放、锁屏和内存表现待真机验收。

### 真机日志跟进

2026-12-13 导出的 iOS 日志显示：原文结束触发 deadline_missed 后，本机推理被取消。旧实现在生成取消后释放整个模型，后续段落又冷加载。修正为等待原生任务清理后复用已加载模型；主动取消不再显示为模型故障。保留“译文未及时返回则提示并继续”的既定行为，不增加等待。

增加 `deviceLoadStart`、`deviceLoadReady`、`deviceGenerateStart`、`deviceCancelled` 及带固定错误分类的 `deviceFailed`，记录请求序号、阶段及耗时，不记录原生错误正文或书籍内容。两档真实模型均完成“取消后同一模型再次生成”测试；45 项相关回归通过。尚未安装本次修复到手机。

### iPhone 13 实测（2026-12-13）

在 Mike Backup iPhone 上安装独立 Release 测速入口 `tool/device_translation_benchmark.dart`，使用手机已有 Qwen3.5-2B Q4_K_M、CPU 2 线程、8192 token 上下文、最多 4096 输出 token，目标语言 zh-Hans-CN。绕过翻译缓存，不启动原文/TTS播放；两组分别限时240秒，模型加载耗时单独计算。输入不离开手机，报告仅保存字符数、段落摘要和计时元数据。

第一次当前位置为6字章节标题，仅翻译10.415秒，带背景19.046秒，不作为正文速度代表。随后在同章从当前位置选择一段109字正文，两组使用同一份输入（报告中SHA256一致）：

| 条件 | 生成耗时 | 译文字符数 | 背景字符数 | 结果 |
|---|---:|---:|---:|---|
| 仅翻译 | 20.755秒 | 159 | 0 | 成功 |
| 翻译＋背景介绍 | 29.820秒 | 167 | 140 | 成功 |

正文测试的模型加载另计1.677秒。此为每种条件一次实测，不是平均值；无并发TTS的前台测速不能保证锁屏或边听边翻译也有相同速度。

元数据报告：`diagnostics/iphone13-qwen35-2b-body-2026-12-13.json`，标题对照另存于同目录。测速不修改阅读进度、翻译缓存和翻译偏好，不滚动本地测试版本。

### 离线阅读预取流程

用户选择设备离线模型并开启翻译阅读后，按播放：

1. 提示“正在准备离线翻译，约需60秒”，显示已准备段数；这是估计，不会强制等待60秒。前台准备期间暂时防止自动熄屏，结束或取消后恢复。
2. 从当前位置准备两个非空段落（全书/本章不足两段时按实际数量），根据背景开关生成译文及背景。每段等待翻译文件真正写入完成，失败则提示，不能将仅在内存中的结果当作已保存。已有完整缓存直接复用。
3. 两段均已保存后开始原文、译文、可选背景及复读，同时预取第三段。随阅读推进，窗口保持为当前段及后两段，一次只运行一个模型生成任务。
4. 每次生成结果都写入现有翻译文件，触发既有云同步；预取不修改阅读进度。播放和后台预取分别运行，不因当前段原文播放结束而取消下一段生成。
5. 若进入新段落时它尚未准备好，在开始该段之前显示准备状态并等待；暂停、跳章、切换语言/模型或关闭阅读时取消旧队列。背景开关关闭时只要求译文；准备期间开启背景会先补齐两个段落，再开播。
6. 在线API及Ollama仍采用原来的并发请求/原文结束截止规则。本次仅调整设备离线模式。

离线每段最多3000个UTF-16码元，较长文本按相同的句末规则分段，预取和实际播放使用同一切分方法。原生生成超时上限为240秒/段；“约60秒”不是所有设备或段落的时限承诺。

新增针对性测试覆盖落盘门槛、两段准备、播放期间第三段生成、缓存复用、准备中暂停/跳章、背景开关变化及磁盘失败；与已有翻译/模型测试共52项通过。

本轮原生验证：iOS Release（正常入口、本地开发签名）及Android ARM64 Debug均编译通过。没有运行模拟器界面测试；连续锁屏播放和预取速度仍需手机实际使用验收。

本轮本地测试版已覆盖安装并启动到 Mike Backup iPhone，保留书库、进度及模型。版本号仍为1.0.12+13（本地开发不滚动版本）；未上传GitHub或TestFlight。

## 新增小模型验证（2026-12-14）

新增 Qwen3.5-0.8B、Qwen3-0.6B、Hunyuan-0.5B-Instruct，保留原 2B/4B
及原默认选择。三款下载均固定 commit、文件名、大小及 SHA256，实下载校验通过。
Hunyuan 的下载仓库/文件名与 Qwen 不同，采用独立配置，未将模型权重打包。
Qwen3 与 Hunyuan 许可证已加入 About 许可列表。

- 17 项设备模型设置/运行时/下载测试通过。
- 三款均在 Mac 加载 App 相同的 SwiftPM llama 框架，分别通过真实模型加载、
  主动取消、取消后复用、非空翻译及背景 JSON 解析验证。
- 静态分析及 git diff --check 通过。
- 这些是兼容性检查，不是文言文质量评测或 iPhone 速度/锁屏验收。
  未重启手机锁屏测试，未上传发布，未滚动版本号。

## 离线推理定位日志（2026-12-14）

每次真实模型请求记录同一 `request`，在加载、生成开始、每10秒生成进度、
成功、失败、取消请求和最终取消事件中关联以下元数据：

- `bookRef`：书籍内部 ID 的 SHA256 前16位，不是书名或文件路径。
- `chapterIndex`：目录章节序号，从1开始。
- `paragraphIndex`：章内非空原文段落序号，从1开始；长段切片仍归属原段。
- `startOffset` / `endOffset`：章节原文的零起始 UTF-16 字符偏移，结束不包含。
- `sourceChars`：原文 Unicode 字符数；`inputChars` / `inputBytes`：系统提示和
  JSON 用户输入的字符数/UTF-8字节数，不含引擎添加的聊天模板标记。
- `generatedTokens`：原生采样循环实际生成的 token 数，不以文本块数估算；
  不含 EOG，包含停止序列 token。`lastTokenAt` 为最后采样的 UTC 时间。
  原生元数据最多约1秒刷新一次，任务退出时强制刷新。采样尚未发生时无最后
  token 时间；无法获取当前请求的元数据时标记 `tokenMetricsAvailable=false`，
  不将上次请求的数据当作本次数据。
- `cancelSource`：最先触发取消的来源，例如 `playback_pause`、`media_pause`、
  `seek_position`、`seek_time`、`translation_settings_change`、`speed_change`、
  `voice_change`、`sleep_timer`、`audio_interruption`、`audio_route_change`、
  `book_switch`、`reader_dispose`、`model_switch`、`model_unload`、`model_remove`、
  `idle_release`、`memory_pressure`、`generation_timeout`、`runtime_close`。

预取队列按任务绑定位置，不读取已向前移动的播放光标。迟到提示以及预取完成/
失败日志也记录原文位置。日志不包含原文、译文、书名、章节标题或模型 token ID。
原生生成指标文件复用有限大小的临时元数据文件；正式诊断仍写入已有轮转日志，
通过设置中的导出日志功能获取。

验证：33项模型/预取/日志/CPU测试通过；三款小模型在Mac真实推理验证了计数与
最后token时间。手机锁屏长测没有重新启动；手机安装包需要重新编译安装。

## HY 英文正文修复（2026-12-14）

用户报告英文目标下，背景为英文而正文译文不是英文。本机用公共《论语》段落
在现有推理引擎中复现：旧提示得到的正文译文为19个汉字、0个拉丁字母。

修改：
- 目标语言同时使用明确名称（例如 English）和 locale；明确正文/背景均使用
  目标语言。历史语言转换示例也绑定当前目标，避免引导成现代中文释义。
- 对明显中文原文，JSON schema 将 sourceLanguage 约束为 zh；其他原文仍使用
  locale 格式约束，避免把目标英语误认为原文语种或返回无效标签。
- 英文目标下明显仍为中文的译文不会作为成功结果缓存；旧的此类缓存会重新
  获取并写回同一个键。正常英文缓存继续复用。此检查是文字系统的基本检查，
  不是通用语言识别或质量保证，允许英文中少量中文姓名/引用。

验证：57项缓存/模型设置/播放/离线预取测试通过。最终提示与语种约束下，
Qwen3.5-0.8B、Qwen3-0.6B、Hunyuan-0.5B 都通过本机实际推理的英文正文、
英文背景、原文zh标记与JSON解析测试。仅为固定公共样例兼容性验证，不代表
所有书籍英文翻译质量已通过验收。未启动手机锁屏测试，未更新手机安装包。
