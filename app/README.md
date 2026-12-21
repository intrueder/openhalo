# OpenHalo app

The Flutter app. What it does, and how a locked SmartHalo is recovered, is in the
[main README](../README.md). The protocol lives in the pure-Dart package
[`../packages/sh2_core`](../packages/sh2_core).

## Building

Flutter 3.44 or later (Dart 3.12), as `environment` in `pubspec.yaml` says.

```sh
cd packages/sh2_core && dart test      # protocol tests, against a simulated SmartHalo 2
cd app && flutter analyze && flutter test
cd app && flutter build apk --release --target-platform android-arm64
```

A local release build is signed with your machine's debug key. It will not install over an APK from
GitHub Releases (or the other way round) without uninstalling first, and uninstalling loses the
pairing password the app stored. Write the password down first: Settings → (your SmartHalo) → Password.

## Layout

```
lib/
  main.dart               wires the services together; OpenHaloApp
  halo_controller.dart    the device: connect, pair, recover, light, alarm, taps, demo, log
  ui/                     design system: tokens, the animated halo, widgets
  nav/                    routing (Photon, Valhalla), GPX, rides, daily goal, ring cards
  alerts/                 calls, app notifications, rain, low battery
  screens/                one folder per area
android/.../kotlin/       phone state and notification listener for alerts
test/                     one test file per area; support/harness.dart renders screens
```

Rules the code follows:

- No Material widgets or `Icons.*` in screens; use what `lib/ui/` provides.
- Never `pumpAndSettle` in tests, because the halo animates for ever. Use `Harness.settle`.
- A notification relays only the app's name to the device, and a call only "Incoming call". The
  pairing password never reaches the live log.

## Golden images

The widget tests render every screen. They compare it with a golden image only when the
environment variable `OPENHALO_GOLDENS` names a folder of them; otherwise they check behaviour
only. Goldens are pixel-exact and depend on the platform, so the repository does not ship them.
