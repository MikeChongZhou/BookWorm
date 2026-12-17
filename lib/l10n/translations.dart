const translations = <String, List<String>>{
  "同步后，当前私人云和其他设备的旧译文也会清空。": [
    "Sync will also clear old translations in your connected cloud and on other devices. ",
    "La sincronización también borrará las traducciones anteriores en la nube conectada y otros dispositivos. ",
  ],
  "已有翻译文件": ["Translation saved", "Traducción guardada"],
  "删除翻译文件": ["Delete translation file", "Eliminar archivo de traducción"],
  "删除翻译文件？": ["Delete translation file?", "¿Eliminar archivo de traducción?"],
  "已删除翻译文件": ["Translation file deleted", "Archivo de traducción eliminado"],
  "删除翻译文件失败": [
    "Could not delete translation file",
    "No se pudo eliminar el archivo de traducción",
  ],
  "将暂停本书播放，删除本机译文和背景介绍，保留原书和阅读进度。下次开启翻译听书时按需重新生成。": [
    "Playback of this book will pause. Local translations and notes from the AI will be removed. Your book and progress will stay. Translations will regenerate as needed next time you listen with translation enabled.",
    "Se pausará este libro y se eliminarán las traducciones y explicaciones locales. Se conservarán el libro y el progreso. Se regenerarán al escuchar con traducción activada.",
  ],
  "译文会先保存，再开始播放；实际耗时取决于段落长度和设备。": [
    "Translations are saved before playback starts. Time depends on paragraph length and your device.",
    "Las traducciones se guardan antes de reproducir. El tiempo depende del texto y del dispositivo.",
  ],
  "正在准备下一段离线翻译": [
    "Preparing the next offline translation",
    "Preparando la siguiente traducción sin conexión",
  ],
  "正在准备离线翻译，约需 60 秒": [
    "Preparing offline translations, about 60 seconds",
    "Preparando traducciones sin conexión, unos 60 segundos",
  ],
  "加载模型": ["Load model", "Cargar modelo"],
  "离线模型运行失败，请释放内存、选择更小模型或切换服务": [
    "Offline inference failed. Free memory, choose a smaller model or switch services.",
    "Falló el modelo. Libera memoria, elige un modelo menor o cambia de servicio.",
  ],
  "离线翻译生成超时": [
    "Offline translation timed out",
    "La traducción agotó el tiempo",
  ],
  "离线翻译已取消": ["Offline translation cancelled", "Traducción cancelada"],
  "离线模型未返回有效译文，请重试或更换模型": [
    "The offline model returned an invalid translation. Retry or change models.",
    "El modelo devolvió una traducción inválida. Reintenta o cambia de modelo.",
  ],
  "模型下载失败，请检查网络和剩余存储空间后重试": [
    "Model download failed. Check your connection and free storage, then retry.",
    "Falló la descarga. Comprueba la conexión y el espacio libre.",
  ],
  "模型校验失败，请重新下载": [
    "Model verification failed. Download again.",
    "Falló la verificación. Vuelve a descargar el modelo.",
  ],
  "下载已取消，可稍后继续": [
    "Download cancelled; you can resume later",
    "Descarga cancelada; puedes reanudarla después",
  ],
  "释放模型内存": ["Release model memory", "Liberar memoria del modelo"],
  "离线模型将在需要翻译时加载": [
    "The offline model loads when translation is needed",
    "El modelo se carga cuando se necesita traducir",
  ],
  "离线翻译模型已就绪": [
    "Offline translation model ready",
    "Modelo de traducción listo",
  ],
  "正在本机生成翻译": [
    "Generating translation on this device",
    "Generando traducción en el dispositivo",
  ],
  "正在加载离线翻译模型，首次加载可能较慢": [
    "Loading offline translation model; the first load may take time",
    "Cargando el modelo; la primera carga puede tardar",
  ],
  "未下载": ["Not downloaded", "Sin descargar"],
  "已下载": ["Downloaded", "Descargado"],
  "正在下载模型": ["Downloading model", "Descargando modelo"],
  "正在校验模型": ["Verifying model", "Verificando modelo"],
  "小模型占用更少内存，但翻译和背景介绍质量可能下降。4B 占用更多内存，可能发热或因内存不足退出。背景介绍仅供参考。": [
    "Smaller models use less memory, but translation and background quality may be lower. 4B may cause heat or memory-related termination. Generated background is a reading aid.",
    "Los modelos pequeños usan menos memoria, pero pueden reducir la calidad. 4B puede causar calor o cierres por falta de memoria. El contexto generado es orientativo.",
  ],
  "下载后直接在手机运行，无需网络、API 密钥或电脑。模型不随书籍同步。": [
    "Runs on your phone after download, without a network, API key or computer. Models are not synced with books.",
    "Se ejecuta en el teléfono tras descargarlo, sin red, clave API ni ordenador. Los modelos no se sincronizan con los libros.",
  ],
  "无法切换离线模型": ["Cannot switch offline models", "No se puede cambiar el modelo"],
  "无法删除模型，请稍后重试": [
    "Cannot delete the model. Try again later.",
    "No se puede eliminar el modelo. Inténtalo más tarde.",
  ],
  "模型下载失败，请重试": [
    "Model download failed. Try again.",
    "Falló la descarga del modelo. Inténtalo de nuevo.",
  ],
  "只删除模型，保留书籍、翻译文件及阅读进度。": [
    "Only the model is deleted. Books, translations and reading progress are kept.",
    "Solo se elimina el modelo. Se conservan los libros, las traducciones y el progreso.",
  ],
  "建议使用 Wi-Fi，并预留足够存储空间。下载中断后可继续；校验完成后才能使用。": [
    "Use Wi-Fi and leave enough storage space. Interrupted downloads can resume; models become available after verification.",
    "Usa Wi-Fi y deja espacio suficiente. Las descargas interrumpidas pueden reanudarse; el modelo estará disponible tras verificarlo.",
  ],
  "无法读取离线模型目录": [
    "Cannot read the offline model directory",
    "No se puede leer el directorio de modelos",
  ],
  "删除模型": ["Delete model", "Eliminar modelo"],
  "下载模型": ["Download model", "Descargar modelo"],
  "设备离线翻译目前仅支持 iPhone 和 Android": [
    "On-device translation currently supports iPhone and Android",
    "La traducción en el dispositivo admite iPhone y Android",
  ],
  "电脑或局域网模型（Ollama）": [
    "Computer or LAN model (Ollama)",
    "Modelo en ordenador o red local (Ollama)",
  ],
  "设备离线模型": [
    "On-device offline models",
    "Modelos sin conexión en el dispositivo",
  ],
  "正在读取声音": ["Loading voices", "Cargando voces"],
  "正在上传翻译文件": ["Uploading translations", "Subiendo traducciones"],
  "翻译文件已同步": ["Translations synced", "Traducciones sincronizadas"],
  "选择具体声音": ["Choose voice", "Elegir voz"],
  "此书不在公共书库提供范围内": [
    "This book is not offered in the public catalog",
    "Este libro no se ofrece en el catálogo público",
  ],
  "系统语音使用设备已安装的音色。Melo 约 167 MB，Kokoro 约 147 MB，ZipVoice 含配套文件约 170 MB，安装后均可离线听书。":
      [
        "System TTS uses installed voices. Melo downloads about 167 MB, Kokoro 147 MB, and ZipVoice with its support files 170 MB. All work offline after setup.",
        "La voz del sistema usa voces instaladas. Melo descarga unos 167 MB, Kokoro 147 MB y ZipVoice con sus archivos adicionales 170 MB. Todos funcionan sin conexión tras la configuración.",
      ],
  "支持 Melo VITS、Kokoro 和 ZipVoice Distill INT8 中英文 ONNX 模型包（tar.bz2）。请选择匹配的架构，包内须含模型、词表、词典与规则文件；Kokoro 还需 voices.bin，ZipVoice 会补充下载声码器和英文词典。请确认许可证允许使用。":
      [
        "Supports Melo VITS, Kokoro and ZipVoice Distill INT8 Chinese/English ONNX tar.bz2 packages. Choose the matching architecture and include its required files. Kokoro needs voices.bin; ZipVoice downloads its vocoder and English lexicon separately. Check the model license.",
        "Admite paquetes ONNX tar.bz2 de Melo VITS, Kokoro y ZipVoice Distill INT8 chino/inglés. Elige la arquitectura y sus archivos correspondientes. Kokoro necesita voices.bin; ZipVoice descarga su vocoder y diccionario inglés aparte. Comprueba la licencia.",
      ],
  "ZipVoice 需要先导入 1–15 秒单声道 16 位 PCM WAV 和对应文字，建议使用自己的录音；参考音色仅存本机。": [
    "ZipVoice requires a 1–15 second mono PCM16 WAV and its transcript. Use your own recording. Reference voices stay on this device.",
    "ZipVoice requiere un WAV PCM16 mono de 1–15 segundos y su transcripción. Usa tu propia grabación. La voz de referencia permanece en este dispositivo.",
  ],
  "ZipVoice Emilia 预训练模型仅限非商用（CC-BY-NC）。": [
    "ZipVoice Emilia pretrained weights are for noncommercial use only (CC-BY-NC).",
    "Los pesos preentrenados ZipVoice Emilia son solo para uso no comercial (CC-BY-NC).",
  ],
  "导入 ZipVoice 参考音色": [
    "Import ZipVoice reference voice",
    "Importar voz de referencia ZipVoice",
  ],
  "ZipVoice 参考文字": [
    "ZipVoice reference transcript",
    "Transcripción de referencia ZipVoice",
  ],
  "填写参考音频中说出的原文": [
    "Enter the exact words spoken in the reference audio",
    "Introduce las palabras exactas del audio de referencia",
  ],
  "ZipVoice 参考音色已保存": [
    "ZipVoice reference voice saved",
    "Voz de referencia ZipVoice guardada",
  ],

  "模型架构": ["Model architecture", "Arquitectura del modelo"],
  "已安装": ["Installed", "Instalado"],
  "未安装": ["Not installed", "Sin instalar"],
  "系统语音使用设备已安装的音色。Melo 首次下载约 167 MB，Kokoro 约 147 MB，安装后均可离线听书。": [
    "System TTS uses installed device voices. Melo downloads about 167 MB and Kokoro about 147 MB. Both work offline after installation.",
    "La voz del sistema usa las voces instaladas. Melo descarga unos 167 MB y Kokoro unos 147 MB. Ambos funcionan sin conexión tras la instalación.",
  ],
  "离线模型暂按语音片段续播，暂停后可能重读当前片段；不提供逐字时间对齐。": [
    "Offline voices resume by audio chunk and may repeat the current chunk after pausing. Word-level timing is unavailable.",
    "Las voces locales reanudan por fragmentos y pueden repetir el fragmento actual al pausar. No hay sincronización por palabra.",
  ],
  "支持 Melo VITS 和 Kokoro 中英文 ONNX 模型包（tar.bz2）。请选择匹配的架构，包内须含模型、词表、词典与规则文件；Kokoro 还需 voices.bin。请确认许可证允许使用。":
      [
        "Supports Melo VITS and Chinese/English Kokoro ONNX tar.bz2 packages. Choose the matching architecture. Include the model, tokens, lexicons and rules; Kokoro also needs voices.bin. Check the model license before use.",
        "Admite paquetes ONNX tar.bz2 de Melo VITS y Kokoro chino/inglés. Elige la arquitectura correspondiente. Incluye modelo, tokens, diccionarios y reglas; Kokoro requiere voices.bin. Comprueba la licencia.",
      ],
  "原文语言": ["Original language", "Idioma original"],
  "自动识别": ["Automatic detection", "Detección automática"],
  "原文立即朗读；首段语言识别不准时可手动指定。": [
    "The original starts immediately. Select its language if the first paragraph is misidentified.",
    "El original se lee de inmediato. Selecciona el idioma si el primer párrafo no se identifica bien.",
  ],
  "诊断日志": ["Diagnostic logs", "Registros de diagnóstico"],
  "导出日志": ["Export logs", "Exportar registros"],
  "正在导出日志": ["Exporting logs", "Exportando registros"],
  "日志已导出": ["Logs exported", "Registros exportados"],
  "日志导出失败，请检查存储空间或保存位置后重试": [
    "Log export failed. Check storage or choose another location.",
    "Error al exportar. Comprueba el almacenamiento o elige otra ubicación.",
  ],
  "无法访问日志目录": [
    "Cannot access log folder",
    "No se puede acceder a la carpeta de registros",
  ],
  "仅保存在本机，最多约 4 MB；不记录密钥、登录令牌、书籍正文或译文，不自动上传。": [
    "Stored only on this device, up to about 4 MB. No keys, login tokens, book text or translations are recorded. No automatic upload.",
    "Solo en este dispositivo, hasta unos 4 MB. No incluye claves, tokens, textos ni traducciones. Sin subida automática.",
  ],
  "私人云授权已失效，请在设置中的私人云重新授权；本机书籍已保留": [
    "Cloud authorization expired. Reauthorize Private cloud in Settings. Local books are preserved.",
    "La autorización ha caducado. Vuelve a autorizar la nube privada en Ajustes. Los libros locales se conservan.",
  ],
  "同步未完成，请稍后重试或导出日志；本机书籍已保留": [
    "Sync incomplete. Retry later or export logs. Local books are preserved.",
    "Sincronización incompleta. Reintenta o exporta registros. Los libros locales se conservan.",
  ],
  "连接未完成，请重试或导出日志": [
    "Connection incomplete. Retry or export logs.",
    "Conexión incompleta. Reintenta o exporta registros.",
  ],
  "OpenAI（ChatGPT 系列）": ["OpenAI (ChatGPT models)", "OpenAI (modelos ChatGPT)"],
  "自定义兼容服务": ["Custom compatible service", "Servicio compatible personalizado"],
  "翻译模型": ["Translation model", "Modelo de traduccion"],
  "地址和默认模型已自动填写；在线调用使用服务商的 API 额度，可能产生费用。": [
    "Address and default model are filled automatically. API charges may apply.",
    "La direccion y el modelo se completan automaticamente. La API puede tener coste.",
  ],
  "已安全保存授权": ["Authorization securely saved", "Autorizacion guardada"],
  "尚未绑定授权": ["Authorization not connected", "Autorizacion sin conectar"],
  "正在等待登录授权": ["Waiting for sign-in authorization", "Esperando autorizacion"],
  "登录 OpenRouter 并授权": [
    "Sign in and authorize OpenRouter",
    "Iniciar sesion y autorizar OpenRouter",
  ],
  "网页账号登录不等于 API 授权；请登录官方页面获取 API 密钥，首次绑定一次即可。": [
    "Website sign-in does not grant API access. Get an API key on the official page and connect it once.",
    "Iniciar sesion en la web no autoriza la API. Obtiene una clave oficial y vincula una vez.",
  ],
  "登录官方页面并获取密钥": [
    "Sign in on official key page",
    "Abrir pagina oficial de claves",
  ],
  "移除本机授权": [
    "Remove authorization on this device",
    "Eliminar autorizacion local",
  ],
  "登录未完成，请重试或手动绑定 API 密钥": [
    "Sign-in incomplete. Retry or enter an API key manually.",
    "Inicio de sesion incompleto. Reintenta o introduce una clave API.",
  ],
  "无法打开服务页面": [
    "Cannot open service page",
    "No se puede abrir la pagina del servicio",
  ],
  "翻译阅读": ["Translation reading", "Lectura con traducción"],
  "开启翻译阅读": ["Enable translation reading", "Activar lectura con traducción"],
  "翻译方式": ["Translation provider", "Servicio de traducción"],
  "本地模型（Ollama）": ["Local model (Ollama)", "Modelo local (Ollama)"],
  "在线服务": ["Online service", "Servicio en línea"],
  "本地翻译服务": ["Local translation service", "Servicio de traducción local"],
  "在线翻译服务": ["Online translation service", "Servicio de traducción en línea"],
  "目标语言": ["Target language", "Idioma de destino"],
  "加入背景介绍": ["Include background context", "Incluir contexto"],
  "背景介绍": ["Background context", "Contexto"],
  "译文": ["Translation", "Traducción"],
  "原文复读": ["Original again", "Repetir original"],
  "正在生成译文": ["Generating translation", "Generando traducción"],
  "正在生成背景介绍": ["Generating background context", "Generando contexto"],
  "配置翻译服务": [
    "Configure translation service",
    "Configurar servicio de traducción",
  ],
  "模型名称": ["Model name", "Nombre del modelo"],
  "Ollama 地址": ["Ollama address", "Dirección de Ollama"],
  "API 基础地址（例如 https://服务地址/v1）": [
    "API base URL (for example https://service/v1)",
    "URL base de API (por ejemplo https://servicio/v1)",
  ],
  "API 密钥（留空保留已有密钥）": [
    "API key (leave blank to keep the existing key)",
    "Clave API (en blanco conserva la clave actual)",
  ],
  "每段依次播放：原文 → 译文 → 可选背景介绍 → 原文复读。": [
    "Each paragraph: original → translation → optional context → original again.",
    "Cada párrafo: original → traducción → contexto opcional → original de nuevo.",
  ],
  "原文 → 译文 → 可选背景介绍 → 原文复读": [
    "Original → translation → optional context → original again",
    "Original → traducción → contexto opcional → original de nuevo",
  ],
  "与播放页面共用此开关；模型生成的背景介绍仅供辅助理解。": [
    "Shared with the player. Model-generated context is a reading aid.",
    "Compartido con el reproductor. El contexto generado sirve de ayuda.",
  ],
  "进度按原文段落记录；背景介绍由模型生成，仅供参考。": [
    "Progress follows original paragraphs. Generated context is for reference.",
    "El progreso sigue los párrafos originales. El contexto generado es orientativo.",
  ],
  "朗读使用当前语音引擎；Melo 仅支持中文和英文，其他语言请选择系统语音并安装对应音色。": [
    "Uses the selected speech engine. Melo supports Chinese and English; for other languages, select system speech and install a matching voice.",
    "Usa el motor de voz elegido. Melo admite chino e inglés; para otros idiomas, elige la voz del sistema e instala una voz compatible.",
  ],
  "连接本机或局域网 Ollama。手机上的 localhost 指手机本身。Android 局域网请使用电脑的 .local 主机名或 HTTPS 地址。不会自动下载模型。":
      [
        "Connect to Ollama on this device or LAN. On a phone, localhost means the phone itself. For Android LAN access, use the computer’s .local hostname or HTTPS. Models are not downloaded automatically.",
        "Conecta con Ollama en este dispositivo o la red local. En un teléfono, localhost es el propio teléfono. En Android usa el nombre .local del ordenador o HTTPS. Los modelos no se descargan automáticamente.",
      ],
  "支持 OpenAI 兼容的 Chat Completions 服务。启用在线翻译后，当前段落、书名和章节会发送到此服务；可能产生服务费用。": [
    "Supports OpenAI-compatible Chat Completions services. Online translation sends the current paragraph, book title and chapter to your chosen service; service charges may apply.",
    "Admite servicios Chat Completions compatibles con OpenAI. La traducción en línea envía el párrafo, título y capítulo al servicio elegido; puede tener coste.",
  ],

  "正在解析已下载书籍": ["Preparing downloaded book", "Preparando el libro descargado"],
  "管理书源": ["Manage book sources", "Gestionar fuentes"],
  "添加／管理书源": ["Add / manage sources", "Añadir / gestionar fuentes"],
  "输入单本或多本书籍汇集网站。支持 OPDS、静态网页中的 EPUB／PDF／TXT 下载链接和同站分页；每次最多扫描 30 页、1000 本。需要登录或 JavaScript 的网站需单独适配。":
      [
        "Enter a website containing one or many books. Supports OPDS, static EPUB/PDF/TXT links and same-site pages, up to 30 pages and 1,000 books per scan. Sites requiring sign-in or JavaScript need a dedicated adapter.",
        "Introduce un sitio con uno o varios libros. Admite OPDS, enlaces estáticos EPUB/PDF/TXT y páginas del mismo sitio, hasta 30 páginas y 1000 libros por consulta. Los sitios con inicio de sesión o JavaScript necesitan adaptación.",
      ],
  "书籍网站网址": ["Book website URL", "URL del sitio de libros"],
  "正在检查连接并识别书籍…": [
    "Checking connection and finding books…",
    "Comprobando conexión y buscando libros…",
  ],
  "检查连接并预览": [
    "Check connection and preview",
    "Comprobar conexión y previsualizar",
  ],
  "添加此书源": ["Add this source", "Añadir esta fuente"],
  "内置书源": ["Built-in sources", "Fuentes incluidas"],
  "文硕阁（GitHub）\nStandard Ebooks\n大陆可用性需在当前网络检查，网页可访问不代表文件可下载。": [
    "Wenshuoge (GitHub)\nStandard Ebooks\nMainland access must be tested on the actual network. A working webpage does not guarantee file downloads.",
    "Wenshuoge (GitHub)\nStandard Ebooks\nEl acceso en China continental debe probarse en la red real. Poder abrir la página no garantiza la descarga.",
  ],
  "每天随目录检查更新；移除书源保留已下载书籍": [
    "Checked daily with the catalog. Removing a source keeps downloaded books.",
    "Se comprueba a diario. Eliminar la fuente conserva los libros descargados.",
  ],
  "移除书源": ["Remove source", "Eliminar fuente"],
  "添加模型网址": ["Add model URL", "Añadir URL de modelo"],
  "仅接受兼容当前 Melo VITS 中文／英文引擎的 tar.bz2 模型包，目录须为 vits-melo-tts-zh_en，含 ONNX、词表与词典。其他模型架构需额外适配。请确认模型许可证允许使用。":
      [
        "Accepts tar.bz2 packages compatible with the current Chinese/English Melo VITS engine. The vits-melo-tts-zh_en directory must contain ONNX, tokens and dictionaries. Other architectures need an adapter. Check the model license before use.",
        "Admite paquetes tar.bz2 compatibles con Melo VITS chino/inglés. La carpeta vits-melo-tts-zh_en debe contener ONNX, tokens y diccionarios. Otras arquitecturas requieren adaptación. Comprueba la licencia del modelo.",
      ],
  "HTTPS 模型包网址": ["HTTPS model package URL", "URL HTTPS del paquete"],
  "文件大小（字节）": ["File size (bytes)", "Tamaño del archivo (bytes)"],
  "校验并安装": ["Verify and install", "Verificar e instalar"],
  "请先停止听书再更换模型，当前播放不会被打断": [
    "Stop listening before replacing the model. Current playback will continue.",
    "Detén la escucha antes de cambiar el modelo. La reproducción actual continúa.",
  ],

  "历史": ["History", "Historial"],
  "阅读历史": ["Reading history", "Historial de lectura"],
  "小时": ["hr", "h"],
  "分钟": ["min", "min"],
  "读完": ["Finished", "Terminados"],
  "在读": ["Reading", "En lectura"],
  "未读": ["Unread", "Sin leer"],
  "总书籍": ["Total books", "Total de libros"],
  "读听时长": ["Reading & listening time", "Tiempo de lectura y escucha"],
  "累计读听时长": [
    "Total reading & listening time",
    "Tiempo total de lectura y escucha",
  ],
  "阅读状态": ["Reading status", "Estado de lectura"],
  "设为在读": ["Mark as reading", "Marcar en lectura"],
  "标记读完": ["Mark as finished", "Marcar terminado"],
  "暂无书籍": ["No books yet", "Sin libros"],
  "时长从此版本起记录，包含阅读和听书，仅保存在本机。": [
    "Time tracking starts with this version, includes reading and listening, and is stored on this device.",
    "El tiempo se registra desde esta versión, incluye lectura y escucha y se guarda en este dispositivo.",
  ],

  "有其他设备进度，可手动查看": [
    "Other device positions are available to review",
    "Hay posiciones de otros dispositivos para revisar",
  ],
  "检查其他设备进度": [
    "Review other device positions",
    "Revisar posiciones de otros dispositivos",
  ],
  "关闭听书": ["Close player", "Cerrar reproductor"],

  "同步已延后，优先读书与听书": [
    "Sync deferred while reading or listening",
    "Sincronización pospuesta mientras lees o escuchas",
  ],
  "目录更新已延后，优先读书与听书": [
    "Catalog update deferred while reading or listening",
    "Actualización del catálogo pospuesta mientras lees o escuchas",
  ],

  "下载": ["Downloads", "Descargas"],
  "公版书下载": ["Public-domain books", "Libros de dominio público"],
  "全部": ["All", "Todos"],
  "来源：文硕阁公版书目录、Standard Ebooks。免费下载到本地书架，支持离线读听。": [
    "Browse Wenshuoge’s public-domain catalog and Standard Ebooks. Download free books for offline reading and listening.",
    "Explora el catálogo de dominio público de Wenshuoge y Standard Ebooks. Descarga libros gratis para leer y escuchar sin conexión.",
  ],
  "公版标注来自书源；Standard Ebooks 按美国公版范围整理，不同地区可能不同。": [
    "Public-domain labels come from the sources. Standard Ebooks uses U.S. public-domain status; other regions may differ.",
    "Las etiquetas de dominio público proceden de las fuentes. Standard Ebooks aplica el dominio público de EE. UU.; puede variar en otras regiones.",
  ],
  "书库目录每天检查一次，离线时可搜索缓存目录。": [
    "The catalog is checked daily. Cached books remain searchable offline.",
    "El catálogo se comprueba a diario y se puede buscar en la caché sin conexión.",
  ],
  "更新目录": ["Update catalog", "Actualizar catálogo"],
  "目录正在后台更新，可先继续读书或听书。": [
    "Catalog updating in the background. You can keep reading or listening.",
    "El catálogo se actualiza en segundo plano. Puedes seguir leyendo o escuchando.",
  ],
  "没有找到书籍，可以调整搜索或更新目录。": [
    "No books found. Try another search or update the catalog.",
    "No se encontraron libros. Prueba otra búsqueda o actualiza el catálogo.",
  ],
  "重新下载": ["Download again", "Descargar de nuevo"],
  "已下载到本地书架": ["Downloaded to your library", "Descargado a tu biblioteca"],
  "定时": ["Timer", "Temporizador"],
  "已定时": ["Timer set", "Temporizador activo"],
  "定时停止": ["Sleep timer", "Temporizador de apagado"],
  "读完本章后停止": [
    "Stop at the end of this chapter",
    "Parar al terminar el capítulo",
  ],
  "声音": ["Voice", "Voz"],
  "原文": ["Text", "Texto"],
  "播放": ["Play", "Reproducir"],
  "笔记": ["Notes", "Notas"],
  "自动翻页": ["Auto turn", "Pasar páginas"],
  "颜色": ["Colors", "Colores"],
  "回退20秒": ["Rewind 20 seconds", "Retroceder 20 segundos"],
  "快进20秒": ["Forward 20 seconds", "Avanzar 20 segundos"],
  "回退一章": ["Previous chapter", "Capítulo anterior"],
  "前进一章": ["Next chapter", "Capítulo siguiente"],
  "预计": ["Estimated", "Estimado"],
  "正在准备语音…": ["Preparing speech…", "Preparando voz…"],
  "正在打开书籍…": ["Opening book…", "Abriendo libro…"],
  "关闭自动翻页": [
    "Turn off auto page turning",
    "Desactivar cambio automático de página",
  ],
  "字体大小": ["Font size", "Tamaño de letra"],
  "字体颜色": ["Text color", "Color del texto"],
  "背景颜色": ["Page color", "Color de fondo"],
  "停止时间": ["Stop at", "Parar a las"],
  "本地笔记": ["Local notes", "Notas locales"],
  "写下笔记": ["Write a note", "Escribe una nota"],
  "保存": ["Save", "Guardar"],
  "正在处理书籍，请稍候": [
    "Processing a book. Please wait.",
    "Procesando un libro. Espera un momento.",
  ],
  "正在更新公版书目录": [
    "Updating public-domain catalog",
    "Actualizando catálogo público",
  ],
  "更新未完成，仍可浏览已缓存目录": [
    "Update incomplete. Cached catalog is still available.",
    "Actualización incompleta. El catálogo en caché sigue disponible.",
  ],
  "正在获取下载地址": ["Finding download link", "Buscando enlace de descarga"],
  "正在导入本地书架": ["Adding to your library", "Añadiendo a tu biblioteca"],
  "另一文件正在下载，请稍后重试": [
    "Another file is downloading. Please retry shortly.",
    "Se está descargando otro archivo. Inténtalo de nuevo en breve.",
  ],
  "同一书库使用一个主云；连接其他云会切换同步来源。\n自动同步每天最多一次，读听期间延后执行；也可手动立即同步。应用关闭期间的执行时机由系统决定。": [
    "One cloud is active for your library. Connecting another switches the source.\nAutomatic sync runs at most once a day and is deferred while reading or listening. You can also sync manually. Background timing is controlled by the operating system.",
    "Una nube está activa para tu biblioteca. Conectar otra cambia la fuente.\nLa sincronización automática se realiza como máximo una vez al día y se pospone mientras lees o escuchas. También puedes sincronizar manualmente. El sistema controla los horarios en segundo plano.",
  ],

  "听书语音": ["Listening voice", "Voz de lectura"],
  "语音引擎": ["Speech engine", "Motor de voz"],
  "系统自带 TTS": ["System TTS", "TTS del sistema"],
  "系统语音使用设备已安装的音色。Melo 首次需下载约 167 MB，安装后可离线听书。": [
    "System TTS uses installed voices. Melo requires a 167 MB download, then works offline.",
    "El TTS del sistema usa las voces instaladas. Melo requiere descargar 167 MB y luego funciona sin conexión.",
  ],
  "Melo 暂按语音片段续播，暂停后可能重读当前片段；不提供逐字时间对齐。": [
    "Melo resumes at the start of the current audio segment and may repeat it after pausing. Word timestamps are unavailable.",
    "Melo reanuda al inicio del segmento actual y puede repetirlo tras una pausa. No hay marcas de tiempo por palabra.",
  ],
  "Melo 离线模型已安装": ["Melo offline model installed", "Modelo Melo instalado"],
  "Melo 离线模型未安装": [
    "Melo offline model not installed",
    "Modelo Melo no instalado",
  ],
  "下载 Melo 离线模型": ["Download Melo offline model", "Descargar modelo Melo"],
  "正在检查私人云文件": [
    "Checking private cloud files",
    "Comprobando archivos en la nube privada",
  ],
  "正在同步阅读进度": [
    "Syncing reading positions",
    "Sincronizando posiciones de lectura",
  ],

  '无法保存语言设置，请重试': [
    'Could not save language. Please retry.',
    'No se pudo guardar el idioma. Reintenta.',
  ],
  '同步私人云': ['Sync private cloud', 'Sincronizar nube privada'],
  '正在解析 PDF 页面': ['Parsing PDF pages', 'Analizando páginas PDF'],
  '下载私人书籍': ['Downloading private books', 'Descargando libros privados'],
  "设置": ["Settings", "Ajustes"],
  "私人云": ["Private cloud", "Nube privada"],
  "应用语言": ["App language", "Idioma de la aplicación"],
  "跟随系统": ["Follow system", "Seguir el sistema"],
  "语言选择会保存在本机，跟随系统时会随系统语言变化。": [
    "Your language choice is saved on this device. Follow system updates automatically.",
    "El idioma se guarda en este dispositivo. Seguir el sistema se actualiza automáticamente.",
  ],
  "书架": ["Library", "Biblioteca"],
  "听书": ["Listen", "Escuchar"],
  "书虫": ["BookWorm", "BookWorm"],
  "我的书架": ["My library", "Mi biblioteca"],
  "听书空间": ["Listening space", "Espacio de escucha"],
  "把喜欢的文字，留在身边。": [
    "Keep your favorite words close.",
    "Lleva contigo tus palabras favoritas.",
  ],
  "从上次停下的那句话，继续听。": [
    "Listen from where you left off.",
    "Escucha desde donde lo dejaste.",
  ],
  "搜索书名、作者": ["Search titles or authors", "Buscar títulos o autores"],
  "从一本书开始": ["Start with a book", "Empieza con un libro"],
  "没有找到这本书": ["No books found", "No se encontraron libros"],
  "本地导入 TXT、EPUB、PDF · 无需会员听书": [
    "Import TXT, EPUB, PDF · Listen without a subscription",
    "Importa TXT, EPUB, PDF · Escucha sin suscripción",
  ],
  "选择本地文件": ["Choose a local file", "Elegir un archivo local"],
  "导入书籍": ["Import book", "Importar libro"],
  "关于书虫": ["About BookWorm", "Acerca de BookWorm"],
  "关于书虫 · About": ["About BookWorm", "Acerca de BookWorm"],
  "立即同步": ["Sync now", "Sincronizar ahora"],
  "重试": ["Retry", "Reintentar"],
  "书籍操作": ["Book actions", "Opciones del libro"],
  "从当前位置听书": ["Listen from here", "Escuchar desde aquí"],
  "移除本机副本": ["Remove local copy", "Eliminar copia local"],
  "私人书籍保存在本机；连接私人云后可在本人设备间同步。": [
    "Private books stay on this device. Connect your personal cloud to sync across your devices.",
    "Los libros privados se guardan en este dispositivo. Conecta tu nube para sincronizar tus dispositivos.",
  ],
  "我的私人云": ["My private cloud", "Mi nube privada"],
  "只在本人各设备之间传递书籍与读听位置。书籍按普通文件保存，不经过书虫服务器。": [
    "Sync books and reading or listening positions only across your own devices. Books are stored as ordinary files, without a BookWorm server.",
    "Sincroniza libros y posiciones de lectura o escucha entre tus dispositivos. Se guardan como archivos normales, sin servidores de BookWorm.",
  ],
  "当前测试版尚未启用三家私人云的账号登录。你可以继续使用本地读听；云同步将在完成接入并更新安装包后启用。": [
    "Cloud sign-in is not configured in this build. Local reading and listening remain available. Cloud sync requires a configured app update.",
    "El inicio de sesión en la nube no está configurado en esta versión. Puedes leer y escuchar localmente. La sincronización requiere una actualización configurada.",
  ],
  "当前同步来源": ["Current sync provider", "Proveedor de sincronización actual"],
  "可以连接": ["Ready to connect", "Listo para conectar"],
  "本版本尚未启用登录": ["Sign-in not configured", "Inicio de sesión sin configurar"],
  "重新授权": ["Authorize again", "Autorizar de nuevo"],
  "连接": ["Connect", "Conectar"],
  "查看说明": ["View details", "Ver detalles"],
  "断开同步": ["Disconnect", "Desconectar"],
  "同一书库使用一个主云；连接其他云会切换同步来源。\nApp 打开时、读听返回书架后与停留书架期间会尝试同步。后台同步时机由系统决定。": [
    "Use one primary cloud per library. Connecting another cloud changes the sync provider.\nSync runs when the app opens, after returning to the library, and while the library is open. The system controls background scheduling.",
    "Usa una nube principal por biblioteca. Conectar otra cambia el proveedor.\nSe sincroniza al abrir la aplicación, al volver a la biblioteca y mientras está abierta. El sistema controla la ejecución en segundo plano.",
  ],
  "保留本机": ["Keep local position", "Conservar posición local"],
  "使用另一进度": ["Use other position", "Usar la otra posición"],
  "移除本机副本？": ["Remove local copy?", "¿Eliminar la copia local?"],
  "删除本机保存的书籍和进度。原始导入文件不变。私人云副本保留，下次同步会重新下载。": [
    "Remove the local book and position. The original import file is unchanged. The cloud copy remains and will download again on the next sync.",
    "Elimina el libro y la posición locales. El archivo original no cambia. La copia en la nube se conserva y se descargará en la próxima sincronización.",
  ],
  "取消": ["Cancel", "Cancelar"],
  "移除本机": ["Remove locally", "Eliminar del dispositivo"],
  "请选择不超过 50 MB 的书籍": [
    "Choose a book no larger than 50 MB",
    "Elige un libro de hasta 50 MB",
  ],
  "这本书已在书架，保留原有进度": [
    "This book is already in your library. Your position is preserved.",
    "Este libro ya está en tu biblioteca. Se conserva tu posición.",
  ],
  "目录与章节": ["Contents and chapters", "Índice y capítulos"],
  "书内搜索": ["Search in book", "Buscar en el libro"],
  "输入要查找的文字": ["Enter text to find", "Introduce el texto a buscar"],
  "搜索": ["Search", "Buscar"],
  "未找到文字；扫描 PDF 需要文本层": [
    "No text found. Scanned PDFs need a text layer.",
    "No se encontró texto. Los PDF escaneados necesitan una capa de texto.",
  ],
  "字号": ["Text size", "Tamaño del texto"],
  "夜间阅读": ["Night reading", "Lectura nocturna"],
  "朗读语速": ["Speech rate", "Velocidad de lectura"],
  "慢速": ["Slow", "Lenta"],
  "标准": ["Normal", "Normal"],
  "快速": ["Fast", "Rápida"],
  "选择系统声音": ["Choose system voice", "Elegir voz del sistema"],
  "读完本节后停止": ["Stop after this section", "Detener al terminar esta sección"],
  "不定时": ["No timer", "Sin temporizador"],
  "没有可用系统音色，请在系统中安装语音资源": [
    "No system voices available. Install a voice in system settings.",
    "No hay voces disponibles. Instala una voz en los ajustes del sistema.",
  ],
  "系统语音": ["System voice", "Voz del sistema"],
  "此页没有可提取文本，可切换原版阅读。扫描件暂不支持朗读。": [
    "No extractable text on this page. Switch to the original PDF. Scans cannot be read aloud yet.",
    "Esta página no contiene texto extraíble. Cambia al PDF original. Aún no se pueden leer los escaneos en voz alta.",
  ],
  "返回书架": ["Back to library", "Volver a la biblioteca"],
  "切换文字／朗读视图": ["Switch to text and speech", "Cambiar a texto y voz"],
  "切换 PDF 原版": ["Switch to original PDF", "Cambiar al PDF original"],
  "阅读与听书设置": ["Reading and listening settings", "Ajustes de lectura y escucha"],
  "目录": ["Contents", "Índice"],
  "上一节": ["Previous section", "Sección anterior"],
  "下一节": ["Next section", "Sección siguiente"],
  "暂停听书": ["Pause", "Pausar"],
  "版本信息暂不可用": ["Version unavailable", "Versión no disponible"],
  "正在读取版本…": ["Reading version…", "Consultando versión…"],
  "无法打开链接": ["Cannot open link", "No se puede abrir el enlace"],
  "复制链接": ["Copy link", "Copiar enlace"],
  "关闭": ["Close", "Cerrar"],
  "关于 BookWorm": ["About BookWorm", "Acerca de BookWorm"],
  "使用说明": ["How to use", "Cómo usar"],
  "隐私与数据": ["Privacy and data", "Privacidad y datos"],
  "当前版本说明": ["Current version", "Versión actual"],
  "第三方软件声明": ["Third-party software", "Software de terceros"],
  "查看全部开源许可证": [
    "View all open-source licenses",
    "Ver todas las licencias de código abierto",
  ],
  "包含随应用打包的许可原文与版权声明": [
    "Original licenses and copyright notices bundled with the app",
    "Licencias originales y avisos de derechos incluidos en la aplicación",
  ],
  "项目与反馈": ["Project and feedback", "Proyecto y comentarios"],
  "GitHub 项目（私有仓库，需访问权限）": [
    "GitHub project (private, access required)",
    "Proyecto de GitHub (privado, requiere acceso)",
  ],
  "问题反馈（需仓库访问权限）": [
    "Report an issue (repository access required)",
    "Informar de un problema (requiere acceso al repositorio)",
  ],
  "知道了": ["Got it", "Entendido"],
  "此测试版本尚未启用该云服务的登录，无法完成账号授权和同步。\n\n无需更换云盘账号；本地导入、阅读和听书仍可正常使用。启用云服务后，需要更新安装包再连接。":
      [
        "Cloud sign-in is not configured in this test build, so account authorization and sync are unavailable.\n\nYou do not need a different cloud account. Local import, reading and listening remain available. Install a configured update before connecting.",
        "El inicio de sesión de este servicio no está configurado en esta versión de prueba. No se puede autorizar ni sincronizar.\n\nNo necesitas cambiar de cuenta. Puedes importar, leer y escuchar localmente. Instala una actualización configurada antes de conectar.",
      ],
  "导入自己的电子书，安静阅读，或用系统语音继续听。支持 iOS、Android、Windows 和 macOS。": [
    "Import your ebooks, read quietly, or listen with system voices. Available for iOS, Android, Windows and macOS.",
    "Importa tus libros, lee con calma o escucha con las voces del sistema. Para iOS, Android, Windows y macOS.",
  ],
  "1. 在书架点击“导入书籍”，选择本地 TXT、EPUB 或 PDF。": [
    "1. Choose Import book in your library, then select a local TXT, EPUB or PDF.",
    "1. Pulsa Importar libro en la biblioteca y elige un TXT, EPUB o PDF local.",
  ],
  "2. 打开书籍阅读，或点击“从当前位置听书”；可调整系统声音、语速和定时停止。": [
    "2. Open a book to read or choose Listen from here. Adjust the voice, speed and sleep timer.",
    "2. Abre un libro para leer o elige Escuchar desde aquí. Ajusta la voz, la velocidad y el temporizador.",
  ],
  "3. 阅读和听书共用位置。选中文字可调整听书起点，进度会自动保存在本机。": [
    "3. Reading and listening share a position. Select text to set a listening start point. Progress is saved locally.",
    "3. La lectura y la escucha comparten posición. Selecciona texto para elegir dónde escuchar. El progreso se guarda localmente.",
  ],
  "4. 私人云启用后，本人各设备需要连接同一个云服务、同一个账号，才能传递书籍与读听进度。": [
    "4. When cloud sync is enabled, connect the same cloud service and account on your devices to sync books and progress.",
    "4. Cuando se active la nube, conecta el mismo servicio y cuenta en tus dispositivos para sincronizar libros y progreso.",
  ],
  "书籍和读听进度保存在你的设备上；启用同步后，也保存在你授权的私人云中，不会上传给开发者。": [
    "Books and progress stay on your devices and, when enabled, your authorized private cloud. They are not uploaded to the developer.",
    "Los libros y el progreso se guardan en tus dispositivos y, al activarla, en tu nube autorizada. No se envían al desarrollador.",
  ],
  "按你的选择，书籍以普通文件保存，不加密。私人云账号授权凭据仍由系统安全存储保护。": [
    "As requested, books are ordinary unencrypted files. Cloud account credentials are protected by system secure storage.",
    "Los libros se guardan sin cifrar, como solicitaste. Las credenciales de la nube se protegen con el almacenamiento seguro del sistema.",
  ],
  "导入不会改写原始文件。本机移除不会删除云副本，后续同步可能重新下载。": [
    "Importing does not change the original file. Removing a local copy does not delete the cloud copy, which may download again.",
    "Importar no modifica el archivo original. Eliminar una copia local no elimina la copia en la nube, que puede descargarse de nuevo.",
  ],
  "私人云登录尚未在此安装包中启用。当前可使用本地导入、阅读和听书；这不是云盘账号登录失败。": [
    "Cloud sign-in is not configured in this build. Local import, reading and listening are available. This is not an account sign-in failure.",
    "El inicio de sesión en la nube no está configurado. Puedes importar, leer y escuchar localmente. No es un fallo de tu cuenta.",
  ],
  "支持 UTF-8 TXT、EPUB 文字与章节、PDF 原版阅读。EPUB 暂不保留复杂图文排版；无文本层的扫描 PDF 暂不能朗读。": [
    "Supports UTF-8 TXT, EPUB text and chapters, and original PDF viewing. Complex EPUB layouts are not preserved. Scanned PDFs without text cannot be read aloud yet.",
    "Admite TXT UTF-8, texto y capítulos EPUB y PDF originales. No conserva diseños EPUB complejos. Los PDF escaneados sin texto aún no se leen en voz alta.",
  ],
  "系统语音的音色和可用性取决于设备上的语音资源。后台、锁屏和媒体键仍需逐平台完善验证。": [
    "System voices depend on installed voice resources. Background audio, lock-screen and media controls still require platform-specific validation.",
    "Las voces dependen de los recursos instalados. El audio en segundo plano, la pantalla bloqueada y los controles multimedia requieren validación por plataforma.",
  ],
  "使用 Flutter／Dart、PDFium、pdfrx、系统语音及云连接等开源组件。各组件版权与许可证归原作者所有。": [
    "Uses Flutter/Dart, PDFium, pdfrx, system speech and cloud components. Copyright and licenses belong to their respective authors.",
    "Utiliza Flutter/Dart, PDFium, pdfrx, voz del sistema y componentes de nube. Los derechos y licencias pertenecen a sus autores.",
  ],
};
