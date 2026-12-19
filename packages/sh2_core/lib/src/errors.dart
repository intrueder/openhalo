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

/// A protocol failure: a malformed frame or reply, or a closed link.
class Sh2Exception implements Exception {
  Sh2Exception(this.message);
  final String message;

  @override
  String toString() => message;
}

/// The device did not reply in time.
class Sh2TimeoutException extends Sh2Exception {
  Sh2TimeoutException(String step) : super('No reply from the device ($step)');
}

/// The device replied with a return code other than OK.
class Sh2CommandException extends Sh2Exception {
  Sh2CommandException(this.step, this.returnCode)
      : super('$step: device answered ${ReturnCode.name(returnCode)}');
  final String step;
  final int returnCode;
}
