import 'dart:io';
import 'dart:typed_data';

/// Reference assets are device-local and never enter the library or cloud sync.
class ZipVoiceReference {
  static Future<void> install(
    Directory root,
    Uint8List bytes,
    String text,
  ) async {
    if (text.trim().isEmpty || text.length > 2000) {
      throw const FormatException('请填写参考音频对应文字（最多 2000 字）');
    }
    if (bytes.length > 3 * 1024 * 1024) {
      throw const FormatException('参考 WAV 不能超过 3 MB');
    }
    validateReferenceWave(bytes);
    await root.create(recursive: true);
    final staging = await root.createTemp('zipvoice-reference-');
    final destination = Directory('${root.path}/zipvoice-reference');
    final backup = Directory('${destination.path}.previous');
    try {
      await File('${staging.path}/reference.wav')
          .writeAsBytes(bytes, flush: true);
      await File('${staging.path}/reference.txt')
          .writeAsString(text.trim(), flush: true);
      if (await backup.exists()) await backup.delete(recursive: true);
      if (await destination.exists()) await destination.rename(backup.path);
      try {
        await staging.rename(destination.path);
      } catch (_) {
        if (await backup.exists()) await backup.rename(destination.path);
        rethrow;
      }
      if (await backup.exists()) await backup.delete(recursive: true);
    } finally {
      if (await staging.exists()) await staging.delete(recursive: true);
    }
  }
}

/// Accept a short, mono PCM16 WAV, independently of native library availability.
void validateReferenceWave(Uint8List bytes) {
  const message = '请选择 1–15 秒、单声道、16 位 PCM WAV 参考音频';
  if (bytes.length < 44 ||
      String.fromCharCodes(bytes.sublist(0, 4)) != 'RIFF' ||
      String.fromCharCodes(bytes.sublist(8, 12)) != 'WAVE') {
    throw const FormatException(message);
  }
  final data = ByteData.sublistView(bytes);
  int? sampleRate;
  var samplesBytes = 0;
  for (var offset = 12; offset + 8 <= bytes.length;) {
    final name = String.fromCharCodes(bytes.sublist(offset, offset + 4));
    final length = data.getUint32(offset + 4, Endian.little);
    final start = offset + 8;
    if (start + length > bytes.length) throw const FormatException(message);
    if (name == 'fmt ') {
      if (length < 16 ||
          data.getUint16(start, Endian.little) != 1 ||
          data.getUint16(start + 2, Endian.little) != 1 ||
          data.getUint16(start + 14, Endian.little) != 16) {
        throw const FormatException(message);
      }
      sampleRate = data.getUint32(start + 4, Endian.little);
    }
    if (name == 'data') samplesBytes += length;
    offset = start + length + (length % 2);
  }
  if (sampleRate == null ||
      sampleRate < 8000 ||
      sampleRate > 48000 ||
      samplesBytes < sampleRate * 2 ||
      samplesBytes > sampleRate * 30 ||
      samplesBytes.isOdd) {
    throw const FormatException(message);
  }
}
