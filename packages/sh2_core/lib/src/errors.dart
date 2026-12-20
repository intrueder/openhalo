/// First byte of every reply from the device.
abstract final class ReturnCode {
  static const ok = 0;
  static const fail = 1;
  static const denied = 2;
  static const unimplemented = 3;
  static const unnecessary = 4;

  static String name(int code) => switch (code) {
    ok => 'OK',
    fail => 'FAIL',
    denied => 'DENIED',
    unimplemented => 'UNIMPLEMENTED',
    unnecessary => 'UNNECESSARY',
    _ => 'code $code',
  };
}

/// A failure of the link to the device or of the protocol on it. The subtypes say which.
sealed class Sh2Exception implements Exception {
  Sh2Exception(this.message);
  final String message;

  @override
  String toString() => message;
}

/// The device sent something that does not decode, or a call came in an order the protocol does
/// not allow.
final class Sh2ProtocolException extends Sh2Exception {
  Sh2ProtocolException(super.message);
}

/// The Bluetooth link failed or was lost. A transport can subclass it to add detail.
class Sh2LinkException extends Sh2Exception {
  Sh2LinkException(super.message);

  static const lostMessage = 'The connection to the device was lost';
}

/// The device did not reply in time.
final class Sh2TimeoutException extends Sh2Exception {
  Sh2TimeoutException(String step) : super('No reply from the device ($step)');
}

/// The device replied with a return code other than OK.
final class Sh2CommandException extends Sh2Exception {
  Sh2CommandException(this.step, this.returnCode)
    : super('$step: device answered ${ReturnCode.name(returnCode)}');
  final String step;
  final int returnCode;
}
