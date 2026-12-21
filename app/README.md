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
  main.dart               starts the app
  app/                    the app root, the composition root, AppScope and the routes between features
  core/                   settings, haptics, permissions, version and other app-wide helpers
  halo/                   the device: connect, pair, recover, light, alarm, taps, demo, log
    data/                 the Bluetooth link, the scan and the stored pairing
  nav/                    search, routing, the ride and its cues, GPX, ring cards
    models/ data/         places and routes; Photon, Valhalla, location, stored rides, routes and goals
  alerts/                 calls, app notifications, rain, low battery
  ui/core/                design system: theme tokens, the animated halo, widgets
  ui/features/<area>/     one folder per area: views/, view_models/, widgets/
android/.../kotlin/       phone state and notification listener for alerts
test/                     one test file per area; support/harness.dart renders screens
```

Rules the code follows:

- No Material widgets or `Icons.*` in screens; use what `lib/ui/core/` provides.
- Never `pumpAndSettle` in tests, because the halo animates for ever. Use `Harness.settle`.
- A notification relays only the app's name to the device, and a call only "Incoming call". The
  pairing password never reaches the live log.

## Golden images

The widget tests render every screen. They compare it with a golden image only when the
environment variable `OPENHALO_GOLDENS` names a folder of them; otherwise they check behaviour
only. Goldens are pixel-exact and depend on the platform, so the repository does not ship them.
