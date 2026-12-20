import 'dart:typed_data';

import 'crypto.dart';
import 'errors.dart';

/// Framing of the vendor GATT service. A message of at most 80 bytes is split over four 20-byte
/// payload characteristics; a 2-byte control value {length, encrypted} completes it.
abstract final class Sh2Frame {
  static const chunkSize = 20;
  static const maxMessage = 80;

  /// Longest command that still fits after encryption: PKCS#7 always adds at least one byte.
  static const maxEncryptedPlaintext = 79;

  /// 16-bit service the device advertises; usable as a scan filter.
  static const advertisedService = '5348';
  static const manufacturerId = 0x0466;

  static const service = '92540000-d6ed-4617-a4b4-d749f57710ce';

  /// Central to device, and the device's replies.
  static const downControl = '92540001-d6ed-4617-a4b4-d749f57710ce';
  static const downPayload = [
    '92540010-d6ed-4617-a4b4-d749f57710ce',
    '92540011-d6ed-4617-a4b4-d749f57710ce',
    '92540012-d6ed-4617-a4b4-d749f57710ce',
    '92540013-d6ed-4617-a4b4-d749f57710ce',
  ];

  /// Unsolicited messages from the device; active once authenticated.
  static const upControl = '92540101-d6ed-4617-a4b4-d749f57710ce';
  static const upPayload = [
    '92540110-d6ed-4617-a4b4-d749f57710ce',
    '92540111-d6ed-4617-a4b4-d749f57710ce',
    '92540112-d6ed-4617-a4b4-d749f57710ce',
    '92540113-d6ed-4617-a4b4-d749f57710ce',
  ];

  /// All characteristics the client must enable notifications on.
  static const notifying = [...downPayload, downControl, ...upPayload, upControl];

  /// Encodes [message], encrypted when [keys] is given. The chunks go to payload 0, 1, ... and
  /// the control value is written last.
  static ({List<Uint8List> chunks, Uint8List control}) encode(Uint8List message, [LinkKeys? keys]) {
    final body = keys == null ? message : Sh2Crypto.encrypt(keys, message);
    if (body.length > maxMessage) {
      throw Sh2ProtocolException(
        'Message of ${body.length} bytes exceeds the maximum of $maxMessage',
      );
    }
    final chunks = <Uint8List>[
      for (var i = 0; i < body.length; i += chunkSize)
        body.sublist(i, i + chunkSize > body.length ? body.length : i + chunkSize),
    ];
    return (chunks: chunks, control: Uint8List.fromList([body.length, keys == null ? 0 : 1]));
  }

  /// Decodes a message from its control value and the four payload slots (unused ones null).
  static Uint8List decode(Uint8List control, List<Uint8List?> slots, [LinkKeys? keys]) {
    if (control.length < 2) throw Sh2ProtocolException('Control value is too short');
    final length = control[0];
    final all = BytesBuilder();
    for (final slot in slots) {
      if (slot != null) all.add(slot);
    }
    if (all.length < length) {
      throw Sh2ProtocolException('Received ${all.length} payload bytes, control announced $length');
    }
    final body = all.toBytes().sublist(0, length);
    if (control[1] == 0) return body;
    if (keys == null) throw Sh2ProtocolException('Encrypted message received before the handshake');
    return Sh2Crypto.decrypt(keys, body);
  }
}
