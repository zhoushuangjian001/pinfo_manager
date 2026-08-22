import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import '../../data/package/package_manifest.dart';

class PasswordCrypto {
  PasswordCrypto({Random? random, this.iterations = 120000})
    : _random = random ?? Random.secure();

  final Random _random;
  final int iterations;

  static const _saltLength = 16;
  static const _databaseKeyLength = 32;
  static const _aesNonceLength = 12;
  static const _keyBits = 256;

  final AesGcm _aesGcm = AesGcm.with256bits();

  Uint8List newDatabaseKey() => _randomBytes(_databaseKeyLength);

  Future<PasswordHash> hashPassword(String password) async {
    final salt = _randomBytes(_saltLength);
    final hash = await _deriveBytes(password, salt);
    return PasswordHash(hash: hash, salt: salt, iterations: iterations);
  }

  Future<bool> verifyPassword({
    required String password,
    required List<int> expectedHash,
    required List<int> salt,
    required int iterations,
  }) async {
    final actual = await _deriveBytes(
      password,
      salt,
      overrideIterations: iterations,
    );
    return _constantTimeEquals(actual, expectedHash);
  }

  Future<KeySlotEnvelope> wrapDatabaseKey({
    required String slotId,
    required String userId,
    required String username,
    required String password,
    required List<int> databaseKey,
    String slotType = 'admin_password',
  }) async {
    final salt = _randomBytes(_saltLength);
    final nonce = _randomBytes(_aesNonceLength);
    final wrappingKey = await _deriveSecretKey(password, salt);
    final box = await _aesGcm.encrypt(
      databaseKey,
      secretKey: wrappingKey,
      nonce: nonce,
    );

    return KeySlotEnvelope(
      id: slotId,
      slotType: slotType,
      userId: userId,
      username: username,
      kdfSaltBase64: base64Encode(salt),
      kdfParams: {
        'algorithm': 'pbkdf2_hmac_sha256',
        'iterations': iterations,
        'bits': _keyBits,
      },
      encryptedDatabaseKeyBase64: base64Encode(box.cipherText),
      nonceBase64: base64Encode(box.nonce),
      macBase64: base64Encode(box.mac.bytes),
      status: 'active',
    );
  }

  Future<Uint8List> unwrapDatabaseKey({
    required KeySlotEnvelope slot,
    required String password,
  }) async {
    final slotIterations = slot.kdfParams['iterations'] as int? ?? iterations;
    final salt = base64Decode(slot.kdfSaltBase64);
    final wrappingKey = await _deriveSecretKey(
      password,
      salt,
      overrideIterations: slotIterations,
    );
    final box = SecretBox(
      base64Decode(slot.encryptedDatabaseKeyBase64),
      nonce: base64Decode(slot.nonceBase64),
      mac: Mac(base64Decode(slot.macBase64)),
    );
    final plain = await _aesGcm.decrypt(box, secretKey: wrappingKey);
    return Uint8List.fromList(plain);
  }

  Future<SecretKey> _deriveSecretKey(
    String password,
    List<int> salt, {
    int? overrideIterations,
  }) {
    return Pbkdf2(
      macAlgorithm: Hmac.sha256(),
      iterations: overrideIterations ?? iterations,
      bits: _keyBits,
    ).deriveKey(secretKey: SecretKey(utf8.encode(password)), nonce: salt);
  }

  Future<Uint8List> _deriveBytes(
    String password,
    List<int> salt, {
    int? overrideIterations,
  }) async {
    final key = await _deriveSecretKey(
      password,
      salt,
      overrideIterations: overrideIterations,
    );
    return Uint8List.fromList(await key.extractBytes());
  }

  Uint8List _randomBytes(int length) {
    return Uint8List.fromList(
      List<int>.generate(length, (_) => _random.nextInt(256)),
    );
  }

  bool _constantTimeEquals(List<int> a, List<int> b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i += 1) {
      diff |= a[i] ^ b[i];
    }
    return diff == 0;
  }
}

class PasswordHash {
  const PasswordHash({
    required this.hash,
    required this.salt,
    required this.iterations,
  });

  final Uint8List hash;
  final Uint8List salt;
  final int iterations;
}
