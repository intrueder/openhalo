import 'package:flutter_test/flutter_test.dart';
import 'package:openhalo/ui/core/halo/halo_scene.dart';
import 'package:openhalo/ui/core/theme/tokens.dart';
import 'package:openhalo/ui/features/home/view_models/home_status.dart';

/// The status of a halo that is connected, idle and charged, with the given changes.
HomeStatus status({
  int alarmTriggers = 0,
  bool refused = false,
  bool failed = false,
  bool demo = false,
  bool lightOn = false,
  bool blinking = false,
  bool lowBattery = false,
  int? battery = 80,
  bool alarmArmed = false,
}) => HomeStatus.from(
  alarmTriggers: alarmTriggers,
  refused: refused,
  failed: failed,
  demo: demo,
  lightOn: lightOn,
  blinking: blinking,
  lowBattery: lowBattery,
  battery: battery,
  alarmArmed: alarmArmed,
);

void main() {
  group('each state', () {
    test('ready', () {
      final s = status();
      expect(s.mode, HomeMode.ready);
      expect(s.scene, const HaloScene.idle());
      expect((s.haloSize, s.haloTop, s.numeralSize), (320.0, 36.0, 104.0));
      expect((s.numeral, s.unit, s.caption), ('80', '%', 'Battery'));
      expect(s.captionWarning, isFalse);
      expect(s.connection, HomeConnection.connected);
      expect(s.connection.label, 'Connected');
      expect((s.title, s.message), (null, 'Ready to ride'));
      expect(s.demo, isFalse);
    });

    test('no battery level yet', () {
      final s = status(battery: null);
      expect((s.numeral, s.unit), ('–', null));
    });

    test('alarm recap, once and several times', () {
      final once = status(alarmTriggers: 1);
      expect(once.mode, HomeMode.recap);
      expect(once.scene, const HaloScene(HaloKind.arc, hue: HaloHue.stop));
      expect((once.haloSize, once.haloTop, once.numeralSize), (280.0, 28.0, 120.0));
      expect((once.numeral, once.unit, once.caption), ('1', null, 'Alarm while away'));
      expect(once.title, 'The alarm went off once while you were away');
      expect(once.message, 'It stopped by itself.');

      final three = status(alarmTriggers: 3, alarmArmed: true);
      expect((three.numeral, three.caption), ('3', 'Alarms while away'));
      expect(three.title, 'The alarm went off 3 times while you were away');
      expect(three.message, 'It stopped by itself each time. Your halo is still armed.');
    });

    test('refused', () {
      final s = status(refused: true, failed: true);
      expect(s.mode, HomeMode.failed);
      expect(s.scene, const HaloScene.refused());
      expect((s.haloSize, s.haloTop, s.numeralSize), (240.0, 20.0, 80.0));
      expect((s.title, s.message), (null, null));
    });

    test('failed without a refusal keeps the halo as it was', () {
      final s = status(failed: true);
      expect(s.mode, HomeMode.failed);
      expect(s.scene, const HaloScene.idle());
      expect((s.haloSize, s.haloTop, s.numeralSize), (240.0, 20.0, 80.0));
    });

    test('a refusal without an error changes the halo, not the layout', () {
      final s = status(refused: true);
      expect(s.mode, HomeMode.ready);
      expect(s.scene, const HaloScene.refused());
      expect((s.haloSize, s.haloTop, s.numeralSize), (320.0, 36.0, 104.0));
    });

    test('demo', () {
      final s = status(demo: true);
      expect(s.mode, HomeMode.demo);
      expect(s.demo, isTrue);
      expect(s.scene, const HaloScene.demo());
      expect((s.haloSize, s.haloTop, s.numeralSize), (300.0, 24.0, 96.0));
      expect(s.caption, 'Battery, simulated');
      expect(s.connection, HomeConnection.simulated);
      expect(s.connection.label, 'Simulated');
      expect(s.message, 'A simulated halo. Nothing is sent to a device.');
    });

    test('light on, steady and blinking', () {
      final steady = status(lightOn: true);
      expect(steady.mode, HomeMode.light);
      expect(steady.scene, const HaloScene.light());
      expect(steady.message, 'Front light on, steady');
      expect((steady.haloSize, steady.haloTop, steady.numeralSize), (320.0, 36.0, 104.0));

      final blinking = status(lightOn: true, blinking: true);
      expect(blinking.scene, const HaloScene.light(blinking: true));
      expect(blinking.message, 'Front light on, blinking');
    });

    test('low battery', () {
      final s = status(lowBattery: true, battery: 12);
      expect(s.mode, HomeMode.lowBattery);
      expect(s.scene, const HaloScene.lowBattery());
      expect((s.numeral, s.caption), ('12', 'Battery low'));
      expect(s.captionWarning, isTrue);
      expect(s.connection, HomeConnection.lowBattery);
      expect(s.connection.label, 'Connected · battery low');
      expect((s.title, s.message), ('Time to plug it in', 'Everything still works for now.'));
    });
  });

  group('precedence', () {
    test('the recap comes before everything', () {
      final s = status(
        alarmTriggers: 2,
        refused: true,
        failed: true,
        demo: true,
        lightOn: true,
        lowBattery: true,
      );
      expect(s.mode, HomeMode.recap);
      expect(s.scene, const HaloScene(HaloKind.arc, hue: HaloHue.stop));
      expect(s.caption, 'Alarms while away');
      expect(s.captionWarning, isFalse);
      // The header still tells a simulated halo apart.
      expect(s.connection, HomeConnection.simulated);
      expect(s.demo, isTrue);
    });

    test('a failure comes before the demo, the light and a low battery', () {
      final s = status(refused: true, failed: true, demo: true, lightOn: true, lowBattery: true);
      expect(s.mode, HomeMode.failed);
      expect(s.scene, const HaloScene.refused());
      expect(s.connection, HomeConnection.simulated);
      expect(s.caption, 'Battery, simulated');
    });

    test('a failure without a refusal shows the demo halo in demo mode', () {
      final s = status(failed: true, demo: true);
      expect(s.mode, HomeMode.failed);
      expect(s.scene, const HaloScene.demo());
    });

    test('the demo comes before the light and a low battery', () {
      final s = status(demo: true, lightOn: true, lowBattery: true);
      expect(s.mode, HomeMode.demo);
      expect(s.scene, const HaloScene.demo());
      expect(s.caption, 'Battery, simulated');
      expect(s.captionWarning, isFalse);
      expect(s.connection, HomeConnection.simulated);
    });

    test('the light comes before a low battery', () {
      final s = status(lightOn: true, lowBattery: true);
      expect(s.mode, HomeMode.light);
      expect(s.scene, const HaloScene.light());
      expect(s.message, 'Front light on, steady');
      // The battery still reads low in the halo and the header.
      expect(s.caption, 'Battery low');
      expect(s.captionWarning, isTrue);
      expect(s.connection, HomeConnection.lowBattery);
    });
  });
}
