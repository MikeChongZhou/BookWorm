/// Registry shared by the installer, settings and native inference worker.
/// New architectures must explicitly define their assets and runtime adapter.
class SpeechModelSpec {
  final String id, label, folder, hash;
  final int bytes;
  final List<String> requiredFiles;
  const SpeechModelSpec({
    required this.id,
    required this.label,
    required this.folder,
    required this.hash,
    required this.bytes,
    required this.requiredFiles,
  });

  String get url =>
      'https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/$folder.tar.bz2';

  static const all = [
    SpeechModelSpec(
      id: 'melo',
      label: 'Melo VITS',
      folder: 'vits-melo-tts-zh_en',
      hash: 'e58351ed7149f290a54534538badd4077cdbe6fddc964b24d0bee870415d1514',
      bytes: 167006755,
      requiredFiles: [
        'model.onnx',
        'tokens.txt',
        'lexicon.txt',
        'date.fst',
        'number.fst',
        'phone.fst',
      ],
    ),
    SpeechModelSpec(
      id: 'kokoro',
      label: 'Kokoro',
      folder: 'kokoro-int8-multi-lang-v1_1',
      hash: '259c9c8bc906d6078e4e0570421885dabb68b539c2f970fcbb890a58eeaf3e9c',
      bytes: 147052523,
      requiredFiles: [
        'tokens.txt',
        'voices.bin',
        'lexicon-us-en.txt',
        'lexicon-zh.txt',
        'date-zh.fst',
        'number-zh.fst',
        'phone-zh.fst',
      ],
    ),
    SpeechModelSpec(
      id: 'zipvoice',
      label: 'ZipVoice',
      folder: 'sherpa-onnx-zipvoice-distill-int8-zh-en-emilia',
      hash: '77219c8b40f4ee8d73a7f902305ff6c1128ef9b54461c41b4ca6ed890b6c2803',
      bytes: 109162785,
      requiredFiles: [
        'tokens.txt',
        'encoder.int8.onnx',
        'decoder.int8.onnx',
        'lexicon.txt',
      ],
    ),
  ];
  static const vocoderBytes = 54157409;
  static const vocoderHash =
      'bcb3b970e384161c4d634f0bb9e999ff1c471b34c9bc0b1049a5014065ed3cc0';
  static const vocoderUrl =
      'https://github.com/k2-fsa/sherpa-onnx/releases/download/vocoder-models/vocos_24khz.onnx';
  static const englishLexiconBytes = 6305773;
  static const englishLexiconHash =
      '8b67ae549a465eee78f92ecb74644ad90c3c58ce65f19c68baf85878a10ef73a';
  static const englishLexiconUrl =
      'https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models/lexicon-en-us.txt';
  List<SpeechModelAsset> get dependencies => id == 'zipvoice'
      ? const [
          SpeechModelAsset(
            'vocos_24khz.onnx',
            vocoderUrl,
            vocoderHash,
            vocoderBytes,
          ),
          SpeechModelAsset(
            'lexicon-en-us.txt',
            englishLexiconUrl,
            englishLexiconHash,
            englishLexiconBytes,
          ),
        ]
      : const [];
  int get downloadBytes =>
      bytes + dependencies.fold(0, (total, asset) => total + asset.bytes);
  static SpeechModelSpec forId(String id) => all.firstWhere(
    (spec) => spec.id == id,
    orElse: () => throw ArgumentError('Unsupported TTS architecture: $id'),
  );
}

class SpeechModelAsset {
  final String filename, url, hash;
  final int bytes;
  const SpeechModelAsset(this.filename, this.url, this.hash, this.bytes);
}
