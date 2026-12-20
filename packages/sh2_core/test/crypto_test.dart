import 'dart:typed_data';

import 'package:sh2_core/sh2_core.dart';
import 'package:test/test.dart';

Uint8List hex(String s) {
  final clean = s.replaceAll(RegExp(r'\s'), '');
  return Uint8List.fromList([
    for (var i = 0; i < clean.length; i += 2) int.parse(clean.substring(i, i + 2), radix: 16),
  ]);
}

void main() {
  // RFC 5903 section 8.1, 256-bit random ECP group.
  final i = BigInt.parse(
    'C88F01F510D9AC3F70A292DAA2316DE544E9AAB8AFE84049C62A9C57862D1433',
    radix: 16,
  );
  final gi = hex(
    'DAD0B65394221CF9B051E1FECA5787D098DFE637FC90B9EF945D0C3772581180'
    '5271A0461CDB8252D61F1C456FA3E59AB1F45B33ACCF5F58389E0577B8990BB3',
  );
  final gr = hex(
    'D12DFB5289C8D4F81208B70270398C342296970A0BCCB74C736FC7554494BF63'
    '56FBF3CA366CC23E8157854C13C58D6AAC23F046ADA30F8353E74F33039872AB',
  );
  final shared = hex('D6840F6B42F6EDAFD13116E0E12565202FEF8E9ECE7DCE03812464D04B9442DE');

  test('public key is X||Y big-endian (RFC 5903 vector)', () {
    expect(Sh2Crypto.keyPairFromPrivate(i).publicXY, gi);
  });

  test('link keys are the ECDH secret with the seed at bytes 16..19 (RFC 5903 vector)', () {
    final seed = hex('deadbeef');
    final keys = Sh2Crypto.deriveKeys(Sh2Crypto.keyPairFromPrivate(i), gr, seed);
    expect(keys.key, shared.sublist(0, 16));
    expect(keys.iv, [...seed, ...shared.sublist(20, 32)]);
  });

  test('a public key off the curve is rejected', () {
    final bad = Uint8List.fromList(gr)..[63] ^= 1;
    expect(
      () => Sh2Crypto.deriveKeys(Sh2Crypto.generateKeyPair(), bad, hex('00000000')),
      throwsA(isA<Sh2Exception>()),
    );
  });

  test('both sides of a random handshake derive the same keys', () {
    final a = Sh2Crypto.generateKeyPair();
    final b = Sh2Crypto.generateKeyPair();
    final seed = hex('01020304');
    final ka = Sh2Crypto.deriveKeys(a, b.publicXY, seed);
    final kb = Sh2Crypto.deriveKeys(b, a.publicXY, seed);
    expect(ka.key, kb.key);
    expect(ka.iv, kb.iv);
  });

  test('AES-128-CBC matches NIST SP 800-38A and pads with PKCS#7', () {
    final keys = LinkKeys(
      hex('2b7e151628aed2a6abf7158809cf4f3c'),
      hex('000102030405060708090a0b0c0d0e0f'),
    );
    final plain = hex('6bc1bee22e409f96e93d7e117393172a');
    final cipher = Sh2Crypto.encrypt(keys, plain);
    expect(cipher.length, 32, reason: 'a full block gains a block of padding');
    expect(cipher.sublist(0, 16), hex('7649abac8119b246cee98e9b12e9197d'));
    expect(Sh2Crypto.decrypt(keys, cipher), plain);
  });

  test('decrypting with the wrong keys fails with Sh2Exception', () {
    final good = LinkKeys(Sh2Crypto.randomBytes(16), Sh2Crypto.randomBytes(16));
    final cipher = Sh2Crypto.encrypt(good, hex('0003'));
    var failures = 0;
    for (var n = 0; n < 50; n++) {
      try {
        Sh2Crypto.decrypt(LinkKeys(Sh2Crypto.randomBytes(16), good.iv), cipher);
      } on Sh2Exception {
        failures++;
      }
    }
    expect(failures, greaterThan(40)); // a wrong key rarely leaves valid padding
    expect(() => Sh2Crypto.decrypt(good, hex('0102')), throwsA(isA<Sh2Exception>()));
  });

  test('reset challenge is SHA-256(seed || salt)', () {
    // SHA-256 of 4 + 16 zero bytes.
    expect(
      Sh2Crypto.resetChallenge(Uint8List(4), salt: Uint8List(16)),
      hex('de47c9b27eb8d300dbb5f2c353e632c393262cf06340c4fa7f1b40c4cbd36f90'),
    );
    expect(Sh2Crypto.resetChallenge(hex('11223344')).length, 32);
  });

  test('generated passwords are 32 alphanumeric characters', () {
    final p = Sh2Crypto.generatePassword();
    expect(p, matches(RegExp(r'^[A-Za-z0-9]{32}$')));
    expect(p, isNot(Sh2Crypto.generatePassword()));
  });

  test('link keys must be 16 bytes each and cannot be changed', () {
    expect(() => LinkKeys(Uint8List(15), Uint8List(16)), throwsArgumentError);
    expect(() => LinkKeys(Uint8List(16), Uint8List(17)), throwsArgumentError);
    final source = Uint8List(16);
    final keys = LinkKeys(source, Uint8List(16));
    source[0] = 1;
    expect(keys.key[0], 0, reason: 'the keys are a copy');
    expect(() => keys.key[0] = 1, throwsUnsupportedError);
  });

  test('the reset salt cannot be changed', () {
    expect(() => Sh2Crypto.resetSalt[0] = 0, throwsUnsupportedError);
  });
}
