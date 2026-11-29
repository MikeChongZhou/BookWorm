# BookWorm／书虫：实际进度

日期：2026-11-14（America/Detroit）

## 当前有效范围

以需求／系统设计 0.3 为准：本地导入、阅读、系统 TTS、OneDrive／iCloud／Google Drive 本人四端书籍与进度同步。**不加密保存，不做公共书库、交易、借阅、购买或分成。** 用户收敛范围后已授权本阶段实施，不再受 0.2 的“先确认商用全案”门槛约束。

## 已写入代码

- BookWorm／书虫可见名称；书架、听书和私人云三个入口。
- UTF-8 TXT、无 DRM EPUB 文字／章节、PDF 原页与文本提取；单本 ≤50 MB、PDF ≤2,000 页。
- 原件和解析内容普通文件保存、串行写入与临时替换、重复检测、损坏文件保留及旧数据迁移；旧笔记未删除。
- 目录、全文文字检索、前后节、字号与夜间；读听共享小节／字符位置，滚动按文字布局映射位置。
- 分段系统 TTS、暂停续播、语速／音色、定时、本节停止与进度保存；语音异常与保存失败可显示。
- OneDrive／Google Drive 用户授权与 API 连接器；iCloud CloudKit private Web Services 连接器。
- 私人云分块＋哈希校验＋最后提交清单；每设备独立进度，冲突由用户选位置；已处理的远端位置不会每次重复弹窗。
- 四端调试构建 CI 文件已上传 GitHub，运行结果以 Actions 页面为准。

## 验证记录

- 最新 `flutter analyze`：无问题。
- 最新 `flutter test`：13 项通过（解析、迁移、持久化、暂停续接、模拟云传递／损坏拒绝、OneDrive／Google 请求解析及界面）。
- macOS：最终代码 Debug 构建成功；本轮通过原生界面观察启动成功。
- iOS：最终代码模拟器 Debug 构建成功；尚未做真机文件／声音／后台行为测试。
- Android：最终代码 Debug APK 构建成功；尚未完成安卓真机听书与后台行为验收。
- Windows：当前主机无法构建，Windows CI 配置已上传；未以云构建结果代替本机验证。

## 尚未完成的明确边界

1. 三家云均缺真实开发者应用配置，默认安装包显示未配置；没有完成真实授权与四端互通验收。配置与已知风险见 cloud-setup.md；模拟云测试不是接通云账号的证据。
2. iCloud 的四端浏览器授权／安全回调与 token 轮换仍是重点技术验证项，不能以 API 代码存在标记为已支持。
3. EPUB 仅文字和章节，不含图文／复杂 CSS 完整渲染。扫描 PDF 无 OCR，第三方 DRM 不破解。
4. Android 前台媒体服务、锁屏／耳机与各端后台中断恢复尚未完整实现或真机验证；不能把基础 TTS 当后台播放全功能。
5. 第一阶段没有评论／笔记新 UI；旧原型笔记保留原数据，没有清空。全云删除、跨云迁移和多云镜像未做。
6. Debug 包不是商店签名发布包；云账号注册、签名与发行授权不能伪造。

## 下一步

先取得真实云应用配置完成三家云 × 四端验证；补充原生后台播放及四端真机验证。原商业远景后续另行确定，不自动恢复公共书库或加密开发。

用户额度规则：每阶段及长任务之间查询，任一适用窗口剩余 ≤5% 保存进度并停止，不自动使用重置券；等待用户指示恢复。

## 历史说明

早先误按网站路线创建的 owner-private Sites 项目从未发布。`.openai/hosting.json` 是遗留配置，当前 App 不依赖 Sites，不应自动部署该项目。

## 本轮可试用产物

- dist/BookWorm-macOS-debug.zip：本机调试版，已验证启动。
- dist/BookWorm-Android-debug.apk：调试签名 APK，已构建，未安装真机验收。
- build/ios/iphonesimulator/Runner.app：模拟器构建，不能直接作为真机安装包。
- Windows 本机未构建；CI 配置已上传。
- 三家云真实登录仍被缺少开发者应用配置阻塞；没有自动注册云应用或建立账号权限。

## GitHub 上传与签名 App

- 私有仓库 MikeChongZhou/BookWorm 已创建并上传，初次源码远程提交 6980c20b88734ea6e5d3a25bb0b533d12baefcdb，树 e539352fb8aa03f9bf2a564ad0ddfa0ccaf1375f 与本地一致。
- macOS Release 编译成功，嵌套框架及主 App 已用 Developer ID 签名并通过严格验证；未提交 Apple 公证。
- iOS Release archive 和 development IPA 导出成功，版本 1.0.0 (1)，描述文件到期 2027-08-01，登记设备 2 台（不在仓库保存设备标识）。
- 未安装用户手机、未上传 App Store／TestFlight；默认占位图标仍待替换。
- 云登录配置仍缺失，不因签名构建成功而标记云同步实测通过。

## 1.0.1 About 更新

- 按用户要求参考 STG 新增 About，并确认署名／版权为 Fairy Phoenix Foundation。
- 版本由安装包动态读取；新增使用、隐私、普通文件保存、功能边界和第三方许可证／反馈入口。
- macOS 原生 About 菜单连接 Flutter 共用 About 页面。
- 查明旧包三家云连接失败的直接原因是构建中没有真实云应用配置；未注册登录能力不等于用户账号错误。
- 未配置云入口改为“本版本尚未启用登录／查看说明”，本轮没有声称修复实际云授权。
- 静态检查通过；16 项测试通过，新增 About、许可证入口／链接复制与云说明路径覆盖。
- 1.0.1 macOS Release 编译成功，实际菜单 About 路径已验证；iOS 开发签名 IPA 导出成功。版本化签名产物保存在 dist/，macOS 未公证，iOS 仍限已登记设备。

## 2026-11-14 / 1.0.2

- 已撤销同步文件夹选择方案；私人云嵌入设置，主导航三项为书架／听书／设置，macOS Settings… 与 ⌘, 可打开设置。
- 语言默认跟随系统，可手动选择简体中文、English、Español，自动保存、实时切换。22 项测试通过，静态分析无问题；已在签名 macOS App 中实际验证中文切换与恢复跟随系统。
- 已参考 STG 的账号和系统 iCloud 接入，隔离客户端和存储容器。Google 四端身份配置已注册（Apple 同包标识共享一个 iOS 类型客户端，另有 Android 本地签名、Android 辅助 Web、Windows 桌面客户端），仅在本机配置文件保存参数，测试用户可登录。
- Apple 原生容器已创建、App ID 已绑定，专属 Developer ID 描述文件嵌入 macOS 包；iOS development archive/IPA 已签名生成。macOS 已真实登录 iCloud 和 Google Drive，两者均完成空库同步；跨设备传递仍未验收。
- 用户指定 OneDrive 注册必须使用 mike.castlepines@gmail.com，该账号无 Entra 目录；另一个 Microsoft 账号虽有 Default Directory，用户未同意用它注册书虫。等待指定账号完成 Azure／Entra 开通，不借用 STG client ID。
- 用户确认新包标识 com.fairyphoenix.bookworm；旧包标识被 Apple 拒绝注册，新旧应用并存，旧本地书库需另行迁移／重导入。
- 后续真实 Google 验证：成功授权并完成原创示例书导入后的同步，自动同步随后继续成功。示例保留，未操作旧版私人书籍；另一设备下载与位置续接仍需验收。

## 2026-11-15 / 1.0.3

指定账号已开通 Azure 免费账号及默认 Entra 目录；BookWorm OneDrive 原生应用注册、个人账号类型、双回调和两项最小委托权限均已完成。没有复用 STG 身份或数据，没有创建虚拟机／存储账户等 Azure 资源。

macOS 真实 OneDrive 登录与示例书同步成功，重启后再次同步成功；原有 Google／iCloud 配置保留。macOS 与 iOS 1.0.3 (4) 签名安装包已生成，22 项回归测试通过。跨设备下载及阅读续接、iPhone／Android／Windows 实机云授权仍未验收。截图见 dist/BookWorm-1.0.3-onedrive-connected.png。

## 2026-11-15 / 1.0.4 · Melo 与同步状态

- 设置新增系统自带 TTS / MeloTTS 二选一，本机持久化；默认仍为系统。Melo 选择时下载官方 sherpa ONNX 中文／英文资源（167,006,755 bytes），固定 SHA-256 校验、文件流解压、临时目录安装后提交；失败保留系统选项并可重试。
- 四端使用 sherpa_onnx 2.0.1 + audioplayers 6.8.1，本地 CPU 推理在长驻 isolate 中运行。80 字以内片段、下一片段预生成、临时 WAV 播放与退出清理；音频不上传私人云。Melo 无逐字时间戳，暂停按当前片段起点续播，可能重读；系统语音继续使用系统回调位置。
- 同步移除不定进度条与完成弹出提示，在状态条展示上传／下载的完整书籍文件数、阅读进度处理及最终状态；底层 part/manifest/position 不计为用户文件数。损坏或失败文件不递增成功计数。
- MIT 模型版权与许可原文随 App 打包，第三方许可证页面可查看。模型包自身 LICENSE 同样保留。
- Windows 已接入共用实现与原生依赖，现有 GitHub Actions Windows 构建保留；本机无 Windows 编译环境，不能声称 Windows 实机验收。手机音频中断、后台／锁屏与实际性能仍需设备验收。

1.0.4 验证结果：最终静态分析无问题，22 项常规测试通过；大模型原生测试单独运行通过。macOS Release 编译、Developer ID 签名与 strict 验签通过；真实 App 完成模型联网下载／校验／安装，示例书显示正常播放及暂停，无语音错误；实际云同步完成为纯文字状态。iOS 模拟器与 development IPA、Android debug APK 编译通过。三个版本化产物和 SHA-256 清单位于 dist/BookWorm-1.0.4-*。macOS 未公证，iOS 仅登记设备，Android 为调试签名；Windows 本轮未编译，未上传本轮源码到 GitHub。

## 2026-11-15 / 1.0.5 (6) — 读听与下载改造

需求与验收记录见 reading-experience-v0.3.md。新增完整章节／封面、轻量进度保存、非阻塞开书、独立后台音频会话与迷你播放器、章节时间轴／20 秒命令、分页原文／句级高亮／本地笔记／翻页及颜色字体控制。新增两源公版下载与每日缓存扫描，云自动同步改为每日一次，并在读听时安全让出。GitHub 每次上传升级版本号的规则已写入 AGENTS.md。

33 项回归通过，静态分析无问题；《红楼梦》真实本地性能和两个真实书源下载均已验证。iOS 模拟器原生音频前台连续约 90 秒通过。用户指定 Mike Backup iPhone 验收，已安装保留原书库的正常应用版本，未把测试入口装到手机；用户现已确认系统 TTS“持续播放，锁屏控制正常”。未据此声称四端或 Melo 锁屏已完成。每日任务无常驻服务器，完全退出后在下次运行补做。

后续源码 1.0.5（7）补充 EPUB 结构章节识别、旧版章节／进度迁移，以及自动同步仅提示、不弹出进度冲突窗口（由用户手动查看）。最终 iOS 开发 IPA、Android 调试 APK、Developer ID 签名 macOS ZIP 均已构建，使用 build7 文件名保留构建 6；未覆盖手机上的已验收构建 6。待上传 GitHub 并核验 Windows CI；TestFlight 尚未上传。

## 2026-11-16 / 1.0.6 (8) — 语速选项

听书语速改为 0.7、0.8、0.9、1.0、1.1、1.2 倍，按钮与选项统一显示一位小数。静态分析通过；包含此修改的 iOS Release 本地编译及 Mike Backup iPhone 覆盖安装成功，书库保留。已核实共享 Runner Scheme 的 Run 为 Release、Debug executable 关闭；独立自动启动因手机锁屏被系统拒绝，未声称手机界面验收通过。

此前 1.0.5（7）已于 2026-11-15 上传 GitHub 和 TestFlight，Apple 返回 Upload succeeded。本次按发布规则升级为 1.0.6（8），GitHub 与 TestFlight 提交结果以 dist 中发布回执为准。

## 2026-11-20 / 本地开发 — 历史、自定义来源与自动进度

- Listen 导航改为 History／历史；显示累计读听时长、读完／在读／未读／总书籍数，提供在读和未读两栏、每本书时长及标记读完／恢复在读。已读完数量可点击查看清单。历史时长从本次功能起记录，仅本机保存；旧进度可用于分类，不能补算旧时长。前台阅读及实际音频时间计时，后台纯阅读、暂停、等待语音、跳转位置不增加时长；听完最后章节自动标为读完。
- 私人云同步不再弹出位置选择；按章节、正文偏移、同句音频偏移采用最远位置，再保存本机并回写本设备进度。不依据修改时间选择较近位置，不同字体屏幕分页不参与比较。自动同步仍每日一次并在读听时让出。
- 下载页增加添加／管理书源，输入单本或多本汇集网站；预览后保存。支持 HTTPS、UTF-8 静态下载链接、OPDS/Atom、同站分页和详情页，每源每次最多 30 页／1000 本；支持 EPUB／PDF／TXT，目录按日更新、失败保留缓存，移除书源保留本地下载。动态脚本、登录站点及其他结构需要单独适配。没有大陆测试节点，不能据本地网络验证宣称大陆可下载。
- 设置增加模型包网址、SHA-256、精确字节数输入；只接入当前 Melo VITS 中文／英文兼容目录格式，保留内容校验和解包路径校验，失败保留原模型，安装成功记录来源。其他模型架构不因输入网址就自动兼容。正在听书时禁止替换模型。
- iOS 分段播放末尾提前申请有限时长的系统后台交接保护，恢复播放即释放，停止／失败亦释放；系统 TTS 和 Melo 由仅预取下一段扩为预取后续四段并包含下一章节，取消后停止继续排队，缓存仍有界。正常播完释放音频交接资源，超时在系统日志记录。不能将此机制当永久后台保活或声称已完成长时间真机验收。

验证：41 项初始回归通过、3 项按需测试跳过；静态分析无问题；iOS Release（Swift 原生修改）和 Android Debug 编译成功。后台模拟器真实系统 TTS 集成通过：90 秒观察，实际播放约 85.5 秒，自动跨章，生命周期记录包含 hidden／paused，无播放错误；暂停和前后 20 秒通过。随后发现 duck 中断未恢复的明确缺陷并补充修复与回归，最终构建与全套测试另行记录。30–60 分钟真机锁屏验收及大陆网络测试仍需另外记录。本阶段未升级版本号，未上传 GitHub／TestFlight。

模拟器测试期间临时将 Run 设为 Debug，测试完已恢复 Release；仅为 Debug 模拟器设置当前架构编译，修复 Swift 插件不支持的架构错误，不改变 Release 真机配置。

最终补充：修复系统 duck 中断导致暂停后不恢复；允许系统中断结束后自动续播，但用户手动暂停／停止会取消续播意图。已增加回归，最终 42 项测试通过、3 项按需跳过，静态分析无问题。两源本机网络实测目录 7,889 本（文硕阁 6,341，Standard Ebooks 1,548），《论语》与 Confessions of Zeno 均完成下载和导入；该结果不代表大陆可用性。macOS Release 编译与 Developer ID 严格签名通过，实际 History 界面确认：总 3 本、在读 2 本、未读 1 本，标签切换和清单正常。新增界面补齐中文／英文／西班牙文。

本地测试包采用 2026-11-20-local 文件名，保留产品版本 1.0.6（8）；不得与已发布的同版本旧包混淆。Mike Backup iPhone 安装因设备锁定、开发者磁盘映像无法挂载而被拒绝，已请求用户解锁，尚未成功安装本轮改动。Windows 原生编译和长时间真机验收未宣称完成。

最终实测补充：自定义模型网址使用官方兼容 Melo 包，在隔离临时目录完成 167,006,755 字节下载、SHA-256 校验、结构安装、原生长驻 isolate 合成 WAV 及释放，测试通过，未覆盖用户模型。完整常规回归 42 项通过、4 项按需测试默认跳过；其中网络目录／下载、模型网址下载／推理、模拟器后台播放分别显式运行通过。最终 iOS／Android／macOS 均已重建，macOS 最终包 Developer ID 严格验签通过，书源／模型入口及预览界面已实际检查；正常入口及 Release Run 配置已恢复。最终路径见 dist/five-changes-build-status.json；备机安装仍待用户解锁。本轮未发布。

用户随后解锁 Mike Backup iPhone，最终本地 Release 包已覆盖安装成功，未卸载应用或清理书库。用户不确定此前停止所用引擎，长时间真机测试应分别覆盖系统 TTS 和 Melo；目前不宣称长测通过。

## 2026-11-20 / 1.0.7 (9) — 发布准备

用户授权升级并上传 GitHub／TestFlight，本批版本统一升级为 1.0.7（9）。包含 History 统计与清单、书籍网站与兼容模型网址、自动最远进度合并、iOS 音频交接及系统中断恢复。42 项常规回归、静态检查，以及真实书源下载、兼容模型网址下载／校验／推理、模拟器锁屏跨章测试均已通过；正常 Release 测试版已安装并独立启动于 Mike Backup iPhone。30–60 分钟真机长测、Windows 原生构建及大陆网络可用性仍未验收。提交结果与 Apple 回执另存 dist/BookWorm-1.0.7-build9-release-status.json。

## 2026-11-20 / 三平台分发构建 10

用户要求 Android／macOS／Windows 安装包由 GitHub 提供。三平台功能共用已发布源码；Windows 媒体插件升级 0.0.6、限定 C++20，修复新 MSVC 误入实验协程头的编译错误；Windows 应用版本升级 1.0.8（10）。Android／macOS 本轮只重新分发，保留产品版本 1.0.7 并滚动构建号至 10；iOS 保持 1.0.7（9）。版本由 release/platforms.json 及显式构建参数管理，不改动已发布 iOS 版本。

Windows 云客户端配置经用户明确授权保存为 GitHub Actions 的 CLOUD_CONFIG_WINDOWS 加密 Secret，无账号登录令牌或书籍，未写入源码。Windows Release 在 GitHub 构建并暂存到草稿 Release，随后加入本机签名的 macOS 包与沿用原测试签名的 Android Release APK。修复 CI 模拟器临时 Run 配置，拆分 Android 构建并关闭桌面 fail-fast，避免平台间相互取消。依赖升级后静态检查及 42 项回归通过。结果与资产下载链接另存 dist/three-platform-release-status.json。

三平台发布续接：Android 1.0.7（10）APK 与 Developer ID 签名 macOS 1.0.7（10）ZIP 已生成并核验版本，位于 dist/。GitHub 提交 542751e 已触发 Windows 构建，插件在 C++20 下因 wchar_t* 输出到窄字符流失败（C2280／C2088）；本地已切回 C++17 并限定插件使用编译器建议的协程兼容宏，尚未上传或验证。Windows 仍按 1.0.8（10）同批次重试，不再次滚动版本。GitHub Release apps-build10 尚未创建／发布，三个安装包还未公开下载。详见 dist/three-platform-release-status.json。


## 2026-11-23 并发读听与翻页方向发布

本批共享实现更新：阅读、听书不再延后私人云传输或公版目录刷新；云同步状态与书籍处理状态分离。公版及私人云下载先写临时文件，完成并校验后再发布到书库；重复入库在写入队列中检查，保留已有书籍进度。正在使用的书籍不被远端进度跳转，闲置书籍合并时复核最新本地进度。左滑、上滑下一页，右滑、下滑上一页。

上传版本：iOS／Android／macOS 1.0.8（11），Windows 1.0.9（11）；本地 iOS Pods 已按锁文件恢复，未升级插件。修改后的 Dart 静态检查通过。按用户要求不运行模拟测试，交由用户验收。GitHub 和 TestFlight 最终提交回执另存 dist。


## 2026-11-26 私人云同步性能优化（本地未发布）

新增 schema 2：只传原始书籍与小型描述清单，不重复传解析正文／封面，不把整本原件 Base64 放入 JSON；下载端重新解析。Drive 使用 4 MiB 分块、最多 4 并发；Apple 原生 iCloud 保持单对象 2 MiB 上限，采用 1 MiB 分块与 2 并发；CloudKit 文本记录接口仍需 Base64，保留 192 KiB 分块、3 并发。内容哈希命名的已完成分块可跨失败上传复用；下载保留经校验的隐藏临时分块，验证全书哈希并解析完成才入库。小块写入重试最多 3 次，清单最后提交。状态条报告文件数、当前书籍完成 MB／总 MB、实际网络完成字节平均 MB/s；不阻塞读听。

Google Drive 新对象写入不再逐个重复全目录查询；同一会话并发请求共用授权刷新，Google 原生授权短时缓存。下载前先跳过本机已存在书籍，避免无用清单请求。旧 schema 1 云书籍可继续读取，已上传的旧书不主动迁移或重传；旧客户端不能读取新 schema 2，跨设备使用需同步更新。断点缓存仅在成功入库后清理，失败后保留供下次续传。

21 项同步、连接器、原生 iCloud 和本地数据单元检查通过，包含原件字节完整性、并发上限、上传／下载失败续传、重复分块、旧格式读取、Google 列举次数和 OAuth 单次刷新。本轮未运行模拟器／读听界面测试、未连接真实私人云测量 Mbps、未打包发布，不承诺实际网络耗时。


### 同步优化源码上传与 Windows 分发准备

用户要求生成新 Windows exe，准备通过 GitHub Actions 发布 Windows 1.0.11（13），使用既有 Release CRT 打包与原生启动检查。共享实现发生变更，因此 Android／macOS／iOS 源码版本升级为 1.0.9，但本次不构建这三端，不变更其构建号；既有 TestFlight 仍为 1.0.8（11）。实际 Windows 构建和发布结果另存 dist 回执。

## 2026-11-26 翻译阅读源码上传

新增四端共用逐段翻译听读：原文、译文、可选模型背景介绍、原文复读。目标语言默认跟随系统；支持本地 Ollama、在线兼容接口和 OpenRouter／OpenAI／Gemini 预设，OpenRouter PKCE 登录授权、其他两家官方 API 密钥绑定入口。密钥按服务地址隔离保存；背景开关在设置与播放页联动；高亮原文及翻译播放文字支持点击暂停／再次点击继续。详见 translation-reading.md。

本批共享源码产品版本滚动一次：iOS／Android／macOS 1.0.10，Windows 1.0.12。仅上传源码，不构建分发包，构建号保持原值；现有 TestFlight 和 GitHub 安装包不包含本批功能。9 项翻译／播放状态机／PKCE 单元检查通过。不调用真实在线模型，不运行模拟器／界面模拟测试；真实账号回调与四端真机效果仍待验收。


## 2026-11-27 日志、翻译与授权修复发布

四端共享代码新增本地轮转诊断日志与设置中导出，翻译请求的安全状态／重试日志、503 有界重试、429 分类、暂停取消后续重试、TTS 语言列表兼容，以及古今同语种翻译指令。Google Drive invalid_grant 改为明确重新授权提示，显式重连可恢复过期的本地 SDK 状态。实际 Mac 导出成功，重新授权后同步成功（上传 0，下载 20）。28 项相关单元检查通过，静态分析无问题；不运行模拟器。

本批源码上传只滚动一次版本：iOS／Android／macOS 1.0.11，Windows 1.0.13。iOS 分发构建号 12，Windows 分发构建号 14；Android 不打包且保留构建号 11，macOS 不重新打包且保留构建号 13。已有 Mac 安装包实际版本仍为 1.0.10（13），不会更名冒充新版。TestFlight 与 Windows 发布结果保存到本地 dist 回执，不把准备状态视为发布成功。


## 2026-11-28 background translation and incremental sync release

Shared source includes iOS translation-key migration to a background-readable device-only keychain namespace, concurrent original speech/model requests, a late-response announcement that advances without waiting, cancellation of stale HTTP requests, source-language selection, incremental progress-first synchronization, coalesced paragraph progress uploads and best-effort one-minute new-book polling. Existing cloud data formats remain readable. Google Drive/OneDrive revision metadata supports cache hits; providers without metadata refetch conservatively.

45 targeted checks and static analysis passed before release preparation; no simulator run. iOS/macOS/Android source version rolls once to 1.0.12, Windows to 1.0.14. Distribution builds: iOS 13, macOS 14, Windows 15. Android is not packaged and retains build 11. Runtime lock-screen/network behavior still requires physical-device acceptance. Actual upload and package outcomes are recorded locally in dist, not inferred from preparation.
