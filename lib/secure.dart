// رمزنگاری (بدون Flutter): PBKDF2 + AES-GCM.
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:cryptography/cryptography.dart';

final _rnd = Random.secure();
final _aes = AesGcm.with256bits();

List<int> randomBytes(int n) => List<int>.generate(n, (_) => _rnd.nextInt(256));
String randomCode([int n = 16]) => List.generate(n, (_) => _rnd.nextInt(10)).join();

Future<SecretKey> deriveKey(String password, List<int> salt, {int rounds = 60000}) =>
    Pbkdf2(macAlgorithm: Hmac.sha256(), iterations: rounds, bits: 256)
        .deriveKey(secretKey: SecretKey(utf8.encode(password)), nonce: salt);

Future<Uint8List> seal(SecretKey key, List<int> data, String context) async =>
    (await _aes.encrypt(data, secretKey: key, aad: utf8.encode(context))).concatenation();

/// اگر کلید یا متن دستکاری شده باشد خطا می‌دهد.
Future<List<int>> unseal(SecretKey key, List<int> data, String context) =>
    _aes.decrypt(SecretBox.fromConcatenation(data, nonceLength: 12, macLength: 16),
        secretKey: key, aad: utf8.encode(context));

// ---------- فایل پشتیبان رمزدار ----------
final _magic = ascii.encode('ASIAENC1');

bool isSealedFile(List<int> b) =>
    b.length > 24 && List.generate(8, (i) => b[i] == _magic[i]).every((x) => x);

Future<Uint8List> sealFile(String password, List<int> data) async {
  final salt = randomBytes(16);
  final body = await seal(await deriveKey(password, salt), data, 'backup');
  return Uint8List.fromList([..._magic, ...salt, ...body]);
}

Future<List<int>> openSealedFile(String password, List<int> b) async =>
    unseal(await deriveKey(password, b.sublist(8, 24)), b.sublist(24), 'backup');

// ---------- رمز برنامه ----------
Future<String> makePinHash(String pin) async {
  final salt = randomBytes(16);
  final key = await deriveKey(pin, salt, rounds: 30000);
  return 'v2\$${base64Encode(salt)}\$${base64Encode(await key.extractBytes())}';
}

Future<bool> checkPinHash(String pin, String stored) async {
  final p = stored.split('\$');
  if (p.length != 3 || p[0] != 'v2') return false;
  final key = await deriveKey(pin, base64Decode(p[1]), rounds: 30000);
  return base64Encode(await key.extractBytes()) == p[2];
}
