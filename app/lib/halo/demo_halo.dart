import 'package:sh2_core/sh2_core.dart';
import 'package:sh2_core/simulator.dart';

import 'data/halo_link.dart';
import 'data/halo_store.dart';

/// The demo mode: a simulated device with plausible readings, and a store that keeps nothing.
class DemoHalo {
  final device = MockDevice()
    ..battery = 82
    ..temperature = 14
    ..pluggedIn = false
    ..lightOn = false;

  final store = TransientHaloStore();

  HaloLink link() => _DemoLink(device);
}

class _DemoLink implements HaloLink {
  _DemoLink(this.device);
  final MockDevice device;

  @override
  Sh2Transport get transport => device;

  /// The simulated device stays on, as a real one does when the phone disconnects.
  @override
  Future<void> disconnect() => device.reboot(keepPower: true);
}
