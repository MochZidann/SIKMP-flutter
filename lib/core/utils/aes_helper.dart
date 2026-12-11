import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:pointycastle/export.dart';

/// Helper enkripsi & dekripsi simetris AES-256-CBC (PKCS7 + Random IV)
/// menggunakan PointyCastle, interoperabel 100% dengan App\Services\AesCryptoService di Laravel.
class AesHelper {
  AesHelper._();

  static const String prefix = 'ENC::';
  static const String _keyUtf8 = 'SIKMP_KOPDES_AES256_KEY_2026_V1!';

  static final Uint8List _aesKeyBytes = Uint8List.fromList(utf8.encode(_keyUtf8));
  static final Random _secureRandom = Random.secure();

  /// Header standar agar backend API mengaktifkan transport payload terenkripsi AES.
  static const Map<String, String> transportHeaders = {
    'X-AES-Transport': '1',
  };

  /// Mengecek apakah nilai sudah terenkripsi dengan format `ENC::<iv>:<cipher>`.
  static bool isEncrypted(String? value) {
    if (value == null || !value.startsWith(prefix)) return false;

    final payload = value.substring(prefix.length);
    final sepIndex = payload.indexOf(':');
    if (sepIndex <= 0 || sepIndex >= payload.length - 1) return false;

    final ivPart = payload.substring(0, sepIndex);
    final cipherPart = payload.substring(sepIndex + 1);

    try {
      final ivBytes = base64Decode(ivPart);
      final cipherBytes = base64Decode(cipherPart);
      return ivBytes.length == 16 && cipherBytes.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  static PaddedBlockCipher _createCipher(bool forEncryption, Uint8List ivBytes) {
    final cipher = PaddedBlockCipherImpl(
      PKCS7Padding(),
      CBCBlockCipher(AESEngine()),
    );
    cipher.init(
      forEncryption,
      PaddedBlockCipherParameters<ParametersWithIV<KeyParameter>, Null>(
        ParametersWithIV<KeyParameter>(KeyParameter(_aesKeyBytes), ivBytes),
        null,
      ),
    );
    return cipher;
  }

  /// Mengenkripsi plaintext menjadi `ENC::<iv_base64>:<cipher_base64>`.
  static String? encryptText(String? plaintext) {
    if (plaintext == null || plaintext.isEmpty) return plaintext;
    if (isEncrypted(plaintext)) return plaintext;

    final ivBytes = Uint8List.fromList(
      List<int>.generate(16, (_) => _secureRandom.nextInt(256)),
    );
    final inputBytes = Uint8List.fromList(utf8.encode(plaintext));
    final cipher = _createCipher(true, ivBytes);
    final encryptedBytes = cipher.process(inputBytes);

    return '$prefix${base64Encode(ivBytes)}:${base64Encode(encryptedBytes)}';
  }

  /// Mendekripsi ciphertext `ENC::<iv_base64>:<cipher_base64>` kembali ke plaintext.
  /// Mengembalikan nilai asli jika data masih plaintext (backward-compatible).
  static String? decryptText(String? value) {
    if (value == null || value.isEmpty || !isEncrypted(value)) return value;

    final payload = value.substring(prefix.length);
    final sepIndex = payload.indexOf(':');
    if (sepIndex <= 0 || sepIndex >= payload.length - 1) return value;

    final ivPart = payload.substring(0, sepIndex);
    final cipherPart = payload.substring(sepIndex + 1);

    try {
      final ivBytes = Uint8List.fromList(base64Decode(ivPart));
      if (ivBytes.length != 16) return value;
      final cipherBytes = Uint8List.fromList(base64Decode(cipherPart));
      final cipher = _createCipher(false, ivBytes);
      final decryptedBytes = cipher.process(cipherBytes);
      return utf8.decode(decryptedBytes);
    } catch (_) {
      return value;
    }
  }

  /// Mengenkripsi daftar field string pada Map sebelum dikirim ke API.
  static Map<String, dynamic> encryptMapFields(
    Map<String, dynamic> source,
    List<String> fields,
  ) {
    final copy = Map<String, dynamic>.from(source);
    for (final field in fields) {
      final val = copy[field];
      if (val is String && val.isNotEmpty) {
        copy[field] = encryptText(val);
      }
    }
    return copy;
  }

  /// Mendekripsi daftar field string pada Map setelah diterima dari API.
  static Map<String, dynamic> decryptMapFields(
    Map<String, dynamic> source,
    List<String> fields,
  ) {
    final copy = Map<String, dynamic>.from(source);
    for (final field in fields) {
      final val = copy[field];
      if (val is String && val.isNotEmpty) {
        copy[field] = decryptText(val);
      }
    }
    return copy;
  }
}
