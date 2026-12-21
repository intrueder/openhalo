/// Which state Home is in, and what follows from it apart from colours and widgets.
library;

import '../../../../halo/halo_controller.dart';
import '../../../core/halo/halo_scene.dart';
import '../../../core/theme/tokens.dart';

/// The state Home shows under the halo, in order of precedence: an alarm recap comes before a
/// failed command, which comes before the demo, the light, a low battery and plain "ready".
enum HomeMode {
  /// The alarm went off while the app was away.
  recap,

  /// The last command failed or was turned down by the device.
  failed,

  /// The simulated halo of demo mode.
  demo,

  /// The front light is on.
  light,

  /// The battery is low and the light is off.
  lowBattery,

  /// Nothing to report.
  ready,
}

/// What the status line in the header says; the screen picks the dot colour from it.
enum HomeConnection {
  simulated('Simulated'),
  lowBattery('Connected · battery low'),
  connected('Connected');

  const HomeConnection(this.label);

  final String label;
}

/// Everything Home derives from the [HaloController] that is not a colour or a widget.
final class HomeStatus {
  /// Works out the status from the plain values the controller reports.
  factory HomeStatus.from({
    required int alarmTriggers,
    required bool refused,
    required bool failed,
    required bool demo,
    required bool lightOn,
    required bool blinking,
    required bool lowBattery,
    required int? battery,
    required bool alarmArmed,
  }) {
    final recap = alarmTriggers > 0;
    final mode = recap
        ? HomeMode.recap
        : failed
        ? HomeMode.failed
        : demo
        ? HomeMode.demo
        : lightOn
        ? HomeMode.light
        : lowBattery
        ? HomeMode.lowBattery
        : HomeMode.ready;
    // The halo shows a refusal, not every failure: a command that failed without the device
    // turning it down leaves the halo as it was.
    final scene = recap
        ? const HaloScene(HaloKind.arc, hue: HaloHue.stop)
        : refused
        ? const HaloScene.refused()
        : demo
        ? const HaloScene.demo()
        : lightOn
        ? HaloScene.light(blinking: blinking)
        : lowBattery
        ? const HaloScene.lowBattery()
        : const HaloScene.idle();
    // Size of the halo, its distance from the header and the numeral in it.
    final (double size, double top, double numeral) = switch (mode) {
      HomeMode.recap => (280, 28, 120),
      HomeMode.failed => (240, 20, 80),
      HomeMode.demo => (300, 24, 96),
      _ => (320, 36, 104),
    };
    final once = alarmTriggers == 1;
    final (String? title, String? message) = switch (mode) {
      HomeMode.recap => (
        once
            ? 'The alarm went off once while you were away'
            : 'The alarm went off $alarmTriggers times while you were away',
        '${once ? 'It stopped by itself.' : 'It stopped by itself each time.'}'
            '${alarmArmed ? ' Your halo is still armed.' : ''}',
      ),
      HomeMode.failed => (null, null),
      HomeMode.demo => (null, 'A simulated halo. Nothing is sent to a device.'),
      HomeMode.light => (null, blinking ? 'Front light on, blinking' : 'Front light on, steady'),
      HomeMode.lowBattery => ('Time to plug it in', 'Everything still works for now.'),
      HomeMode.ready => (null, 'Ready to ride'),
    };
    return HomeStatus._(
      mode: mode,
      demo: demo,
      scene: scene,
      haloSize: size,
      haloTop: top,
      numeralSize: numeral,
      numeral: recap
          ? '$alarmTriggers'
          : battery == null
          ? '–'
          : '$battery',
      unit: recap || battery == null ? null : '%',
      caption: recap
          ? (once ? 'Alarm while away' : 'Alarms while away')
          : demo
          ? 'Battery, simulated'
          : lowBattery
          ? 'Battery low'
          : 'Battery',
      captionWarning: !recap && lowBattery && !demo,
      connection: demo
          ? HomeConnection.simulated
          : lowBattery
          ? HomeConnection.lowBattery
          : HomeConnection.connected,
      title: title,
      message: message,
    );
  }

  /// The status of [halo] as it is now.
  factory HomeStatus.of(HaloController halo) => HomeStatus.from(
    alarmTriggers: halo.alarmTriggers,
    refused: halo.refused != null,
    failed: halo.error != null,
    demo: halo.demo,
    lightOn: halo.lightOn,
    blinking: halo.saved?.lightBlinking ?? false,
    lowBattery: halo.lowBattery,
    battery: halo.state?.batteryPercent,
    alarmArmed: halo.saved?.alarmArmed ?? false,
  );

  const HomeStatus._({
    required this.mode,
    required this.demo,
    required this.scene,
    required this.haloSize,
    required this.haloTop,
    required this.numeralSize,
    required this.numeral,
    required this.unit,
    required this.caption,
    required this.captionWarning,
    required this.connection,
    required this.title,
    required this.message,
  });

  final HomeMode mode;

  /// The halo is simulated. The header, the demo marker and the buttons at the bottom follow
  /// this even while [mode] is [HomeMode.recap] or [HomeMode.failed].
  final bool demo;

  final HaloScene scene;

  /// The halo's size, its distance from the header and the numeral's size, before scaling.
  final double haloSize;
  final double haloTop;
  final double numeralSize;

  /// The numeral inside the halo: the alarm count during a recap, the battery level otherwise.
  final String numeral;
  final String? unit;
  final String caption;

  /// The caption warns of a low battery.
  final bool captionWarning;

  final HomeConnection connection;

  /// The headline under the halo, for the recap and a low battery.
  final String? title;

  /// The text under the halo; null while a failure shows instead.
  final String? message;
}
