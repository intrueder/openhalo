import '../../../../core/permissions.dart';
import '../../../../halo/data/halo_scan.dart';

/// The screen the pairing flow shows, with the data that screen needs. [PairingViewModel] says
/// which one applies; the flow turns each into its step widget.
sealed class PairingStep {
  const PairingStep();

  /// A name that changes exactly when the screen does, so that a new screen fades in and an
  /// update of the same one does not.
  String get id => switch (this) {
    PairingWelcome() => 'welcome',
    PairingPermission(:final index) => 'permission$index',
    PairingBluetoothPermission() => 'bluetoothPermission',
    PairingBluetoothOff() => 'bluetoothOff',
    PairingSearching() => 'searching',
    PairingNotFound() => 'notFound',
    PairingFound() => 'found',
    PairingConnecting() => 'connecting',
    PairingLocked() => 'recover1',
    PairingPassword() => 'password',
    PairingAwaitingRestart() => 'recover2',
    PairingFinishByHand() => 'recover3',
    PairingRestartNoticed() => 'noticed',
    PairingPaired() => 'paired',
    PairingDone() => 'done',
    PairingOutOfRange() => 'outOfRange',
  };
}

/// First launch: what the app is, and the two ways in.
final class PairingWelcome extends PairingStep {
  const PairingWelcome();
}

/// One permission of the walkthrough after Welcome: number [index] of [count].
final class PairingPermission extends PairingStep {
  const PairingPermission({required this.permission, required this.index, required this.count});

  final AppPermission permission;
  final int index;
  final int count;
}

/// The search needs the Bluetooth permission, which was skipped or refused earlier.
final class PairingBluetoothPermission extends PairingStep {
  const PairingBluetoothPermission({required this.refused});

  /// Android no longer shows its dialog: only the system settings can grant it.
  final bool refused;
}

/// Bluetooth is switched off, or this phone has none.
final class PairingBluetoothOff extends PairingStep {
  const PairingBluetoothOff({required this.unsupported});

  final bool unsupported;
}

/// The search is running and nothing has answered yet.
final class PairingSearching extends PairingStep {
  const PairingSearching();
}

/// Nothing answered, or the user asked why nothing shows up.
final class PairingNotFound extends PairingStep {
  const PairingNotFound({required this.searching});

  /// A quiet search is running right now.
  final bool searching;
}

/// The devices in range, closest first.
final class PairingFound extends PairingStep {
  const PairingFound({required this.devices, required this.searching});

  final List<FoundHalo> devices;

  /// The search is still going on.
  final bool searching;
}

/// What a [PairingConnecting] step is waiting for.
enum PairingTask {
  /// The simulated halo of demo mode is starting.
  demo,

  /// The old pairing of a locked device is being erased.
  erasing,

  /// A device is being paired or connected.
  pairing,
}

/// The link is being set up; [progress] goes from 0 to 1.
final class PairingConnecting extends PairingStep {
  const PairingConnecting({
    required this.task,
    required this.name,
    required this.progress,
    required this.canCancel,
  });

  final PairingTask task;

  /// The device, in words: its saved name, the label it was picked by, or "your halo".
  final String name;
  final double progress;

  /// Stopping is only harmless while nothing is stored about this device.
  final bool canCancel;
}

/// The device holds a password nobody has any more: explain, and ask before erasing it.
final class PairingLocked extends PairingStep {
  const PairingLocked();
}

/// The user still has the device password and types it.
final class PairingPassword extends PairingStep {
  const PairingPassword();
}

/// The reset is sent; the device applies it when it restarts.
final class PairingAwaitingRestart extends PairingStep {
  const PairingAwaitingRestart({required this.watching});

  /// The app looks for the device by itself.
  final bool watching;
}

/// Finishing the recovery by hand, for when the app did not notice the restart by itself.
final class PairingFinishByHand extends PairingStep {
  const PairingFinishByHand({required this.name, required this.notYet});

  final String name;

  /// The last try found the device still locked: it has not restarted.
  final bool notYet;
}

/// The device came back after its restart and paired again by itself, at [at].
final class PairingRestartNoticed extends PairingStep {
  const PairingRestartNoticed({required this.at});

  final DateTime at;
}

/// The celebration of a new pairing.
final class PairingPaired extends PairingStep {
  const PairingPaired();
}

/// Connected and acknowledged: the flow is over and shows nothing.
final class PairingDone extends PairingStep {
  const PairingDone();
}

/// A paired halo that does not answer.
final class PairingOutOfRange extends PairingStep {
  const PairingOutOfRange({
    required this.name,
    required this.battery,
    required this.retrying,
    required this.automatic,
    required this.alarmArmed,
  });

  final String name;

  /// The last battery level the device reported, if it was connected since the app started.
  final int? battery;
  final bool retrying;

  /// The app tries again by itself.
  final bool automatic;
  final bool alarmArmed;
}

/// How the pairing flow names a device it found.
extension FoundHaloLabel on FoundHalo {
  /// The name with the end of the address, which tells two halos apart: "SmartHalo 2 · A4:1F".
  String get label {
    final parts = id.split(':');
    return parts.length < 6 ? name : '$name · ${parts[4]}:${parts[5]}';
  }
}
