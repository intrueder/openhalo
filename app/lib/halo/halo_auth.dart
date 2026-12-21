import 'package:sh2_core/sh2_core.dart';

import 'data/halo_store.dart';

/// Which password the device accepted on a new connection.
sealed class AuthOutcome {
  const AuthOutcome();
}

/// The saved password: the device is paired with this app. [recovered] when it just came back
/// from a password reset.
final class SavedPasswordAccepted extends AuthOutcome {
  const SavedPasswordAccepted(this.halo, {required this.recovered});
  final SavedHalo halo;
  final bool recovered;
}

/// The password the user typed in.
final class TypedPasswordAccepted extends AuthOutcome {
  const TypedPasswordAccepted(this.halo);
  final SavedHalo halo;
}

/// The empty password: an un-paired device. It still needs [halo]'s password, which must be
/// stored before it is sent, as it is then the only copy.
final class DeviceUnpaired extends AuthOutcome {
  const DeviceUnpaired(this.halo, {required this.recovered});
  final SavedHalo halo;
  final bool recovered;
}

/// No password worked: the device holds one this app does not know.
final class DeviceLocked extends AuthOutcome {
  const DeviceLocked();
}

/// Tries the passwords in order: [saved]'s, then [typed], then the empty one. [checkpoint] runs
/// after every reply and throws when the attempt was given up meanwhile.
Future<AuthOutcome> authenticateHalo(
  Sh2Session session, {
  required String id,
  required String name,
  required SavedHalo? saved,
  required String? typed,
  required void Function() checkpoint,
}) async {
  Future<bool> tries(List<int> password) async {
    final accepted = await session.authenticate(password);
    checkpoint();
    return accepted;
  }

  if (saved != null && await tries(saved.password.codeUnits)) {
    return SavedPasswordAccepted(
      saved.copyWith(awaitingReboot: false),
      recovered: saved.awaitingReboot,
    );
  }
  if (typed != null && typed.isNotEmpty && await tries(typed.codeUnits)) {
    return TypedPasswordAccepted(SavedHalo(id: id, name: saved?.name ?? name, password: typed));
  }
  if (await tries(const [])) {
    return DeviceUnpaired(
      SavedHalo(
        id: id,
        name: saved?.name ?? name,
        password: saved?.password ?? Sh2Crypto.generatePassword(),
        alarmArmed: saved?.alarmArmed ?? false,
        tapCode: saved?.tapCode ?? '',
      ),
      recovered: saved?.awaitingReboot ?? false,
    );
  }
  return const DeviceLocked();
}
