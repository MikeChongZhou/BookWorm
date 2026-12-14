/// Pinned, text-only GGUFs. No vision projector is needed or downloaded.
class DeviceTranslationModel {
  final String id, name, revision, sha256;
  final int bytes;
  final String? repository, artifactName;
  const DeviceTranslationModel({
    required this.id,
    required this.name,
    required this.revision,
    required this.sha256,
    required this.bytes,
    this.repository,
    this.artifactName,
  });
  String get filename => artifactName ?? '$name-Q4_K_M.gguf';
  Uri get url => Uri.https(
    'huggingface.co',
    '/${repository ?? 'unsloth/$name-GGUF'}/resolve/$revision/$filename',
  );
  String get downloadSize => '${(bytes / 1000000000).toStringAsFixed(2)} GB';
  static const all = [
    DeviceTranslationModel(
      id: 'qwen3.5-0.8b',
      name: 'Qwen3.5-0.8B',
      revision: '6ab461498e2023f6e3c1baea90a8f0fe38ab64d0',
      sha256:
          'bd258782e35f7f458f8aced1adc053e6e92e89bc735ba3be89d38a06121dc517',
      bytes: 532517120,
    ),
    DeviceTranslationModel(
      id: 'qwen3-0.6b',
      name: 'Qwen3-0.6B',
      revision: '50968a4468ef4233ed78cd7c3de230dd1d61a56b',
      sha256:
          'ac2d97712095a558e31573f62f466a3f9d93990898b0ec79d7c974c1780d524a',
      bytes: 396705472,
    ),
    DeviceTranslationModel(
      id: 'hunyuan-0.5b',
      name: 'Hunyuan-0.5B-Instruct',
      repository: 'bartowski/tencent_Hunyuan-0.5B-Instruct-GGUF',
      artifactName: 'tencent_Hunyuan-0.5B-Instruct-Q4_K_M.gguf',
      revision: '13f644b4c489c577f186b77f268e5e598a3ad4c7',
      sha256:
          '0820d20c5fb0e4d5e1b9ec660aae6996676280486c9dae17475708efe60b3f2d',
      bytes: 354970464,
    ),
    DeviceTranslationModel(
      id: 'qwen3.5-2b',
      name: 'Qwen3.5-2B',
      revision: 'f6d5376be1edb4d416d56da11e5397a961aca8ae',
      sha256:
          'aaf42c8b7c3cab2bf3d69c355048d4a0ee9973d48f16c731c0520ee914699223',
      bytes: 1280835840,
    ),
    DeviceTranslationModel(
      id: 'qwen3.5-4b',
      name: 'Qwen3.5-4B',
      revision: 'e87f176479d0855a907a41277aca2f8ee7a09523',
      sha256:
          '00fe7986ff5f6b463e62455821146049db6f9313603938a70800d1fb69ef11a4',
      bytes: 2740937888,
    ),
  ];
  static DeviceTranslationModel byId(String id) => all.firstWhere(
    (m) => m.id == id,
    orElse: () => throw ArgumentError('Unknown device translation model'),
  );
}
