import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

import 'errors.dart';

/// AES key and IV of one BLE connection.
class LinkKeys {
  /// Copies [key] and [iv], each 16 bytes.
  LinkKeys(Uint8List key, Uint8List iv) : key = _frozen16(key, 'key'), iv = _frozen16(iv, 'iv');

  final Uint8List key;
  final Uint8List iv;

  static Uint8List _frozen16(Uint8List bytes, String name) {
    if (bytes.length != 16) throw ArgumentError.value(bytes.length, name, 'must be 16 bytes');
    return Uint8List.fromList(bytes).asUnmodifiableView();
  }
}

/// Our ephemeral P-256 key pair for one handshake.
class CentralKeyPair {
  CentralKeyPair._(this._private, this.publicXY);
  final ECPrivateKey _private;

  /// Public key in wire format: big-endian X||Y, 64 bytes.
  final Uint8List publicXY;
}

/// Link security of the SmartHalo 2: ECDH on NIST P-256, then AES-128-CBC with PKCS#7 padding.
abstract final class Sh2Crypto {
  /// Salt of the unauthenticated password reset: `auth_salt` in `auth.c` of the published
  /// firmware (github.com/smarthalo-community/smarthalo-firmware).
  static final Uint8List resetSalt = Uint8List.fromList(const [
    0x70, 0x5f, 0x71, 0xc5, 0x90, 0x61, 0x9e, 0x0c, //
    0xb9, 0x9d, 0x34, 0x70, 0x7d, 0x23, 0x60, 0xd8,
  ]).asUnmodifiableView();

  static final ECDomainParameters _curve = ECCurve_secp256r1();
  static final Random _random = Random.secure();
  static const _passwordAlphabet = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789';

  static Uint8List randomBytes(int count) =>
      Uint8List.fromList(List.generate(count, (_) => _random.nextInt(256)));

  static CentralKeyPair generateKeyPair() {
    final fortuna = FortunaRandom()..seed(KeyParameter(randomBytes(32)));
    final generator = ECKeyGenerator()
      ..init(ParametersWithRandom(ECKeyGeneratorParameters(_curve), fortuna));
    return keyPairFromPrivate(generator.generateKeyPair().privateKey.d!);
  }

  /// The key pair of private scalar [d]. For tests with known vectors and simulated devices.
  static CentralKeyPair keyPairFromPrivate(BigInt d) {
    final q = (_curve.G * d)!;
    final xy = Uint8List(64)
      ..setRange(0, 32, _to32(q.x!.toBigInteger()!))
      ..setRange(32, 64, _to32(q.y!.toBigInteger()!));
    return CentralKeyPair._(ECPrivateKey(d, _curve), xy.asUnmodifiableView());
  }

  /// Derives the link keys: the 32-byte ECDH secret with bytes 16..19 replaced by the device's
  /// seed. The first half is the AES key, the second half the IV.
  static LinkKeys deriveKeys(CentralKeyPair central, Uint8List peripheralXY, Uint8List seed) {
    if (peripheralXY.length != 64) throw ArgumentError('public key must be 64 bytes');
    if (seed.length != 4) throw ArgumentError('seed must be 4 bytes');
    final x = _toBigInt(peripheralXY.sublist(0, 32));
    final y = _toBigInt(peripheralXY.sublist(32, 64));
    final curve = _curve.curve;
    final fx = curve.fromBigInteger(x);
    final fy = curve.fromBigInteger(y);
    // A point off the curve would leak bits of our private key through the shared secret.
    if (fy * fy != fx * fx * fx + curve.a! * fx + curve.b!) {
      throw Sh2ProtocolException('The device sent an invalid public key');
    }
    final agreement = ECDHBasicAgreement()..init(central._private);
    final shared = agreement.calculateAgreement(ECPublicKey(curve.createPoint(x, y), _curve));
    final secret = _to32(shared)..setRange(16, 20, seed);
    return LinkKeys(secret.sublist(0, 16), secret.sublist(16, 32));
  }

  static Uint8List encrypt(LinkKeys keys, Uint8List plaintext) => _aes(true, keys, plaintext);

  static Uint8List decrypt(LinkKeys keys, Uint8List ciphertext) {
    if (ciphertext.isEmpty || ciphertext.length % 16 != 0) {
      throw Sh2ProtocolException('Encrypted message has an invalid length (${ciphertext.length})');
    }
    try {
      return _aes(false, keys, ciphertext);
    } on Sh2Exception {
      rethrow;
    } catch (_) {
      // Wrong keys show up as invalid padding.
      throw Sh2ProtocolException('Could not decrypt the message from the device');
    }
  }

  static Uint8List _aes(bool encrypt, LinkKeys keys, Uint8List data) {
    final cipher = PaddedBlockCipherImpl(PKCS7Padding(), CBCBlockCipher(AESEngine()))
      ..init(
        encrypt,
        PaddedBlockCipherParameters<CipherParameters, CipherParameters>(
          ParametersWithIV(KeyParameter(keys.key), keys.iv),
          null,
        ),
      );
    return cipher.process(data);
  }

  /// Challenge of the password reset: SHA-256(seed || salt).
  static Uint8List resetChallenge(Uint8List seed, {Uint8List? salt}) {
    if (seed.length != 4) throw ArgumentError('seed must be 4 bytes');
    return SHA256Digest().process(Uint8List.fromList([...seed, ...salt ?? resetSalt]));
  }

  /// A new 32-character device password, every character equally likely.
  static String generatePassword() => String.fromCharCodes(
    List.generate(
      32,
      (_) => _passwordAlphabet.codeUnitAt(_random.nextInt(_passwordAlphabet.length)),
    ),
  );

  static BigInt _toBigInt(Uint8List bytes) =>
      bytes.fold(BigInt.zero, (value, byte) => (value << 8) | BigInt.from(byte));

  static Uint8List _to32(BigInt value) {
    final out = Uint8List(32);
    var rest = value;
    for (var i = 31; i >= 0; i--) {
      out[i] = (rest & BigInt.from(0xff)).toInt();
      rest >>= 8;
    }
    return out;
  }
}
