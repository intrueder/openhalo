# OpenHalo

A free, open-source Android app that brings the **SmartHalo 2** back to life. SmartHalo's maker
switched off its servers in 2021, and that made the official app useless. OpenHalo talks to the
device directly over Bluetooth, so it needs no account and no cloud.

<p align="center">
  <img src="media/home.png" width="250" alt="Home screen: battery, light, alarm, horn">
  <img src="media/route.png" width="250" alt="An imported GPX route with its elevation profile">
  <img src="media/ride.png" width="250" alt="Turn-by-turn guidance during a ride">
</p>
<p align="center">
  <img src="media/home-light.png" width="250" alt="Home screen, light theme, front light on">
  <img src="media/route-light.png" width="250" alt="The imported route, light theme">
  <img src="media/ride-light.png" width="250" alt="Ride guidance, light theme">
</p>
<p align="center"><sub>Stage 4 of the 2024 Tour de Suisse, Rüschlikon to the Gotthard Pass, imported as a GPX file and ridden on the simulated device.</sub></p>

## What it does

- Pairs a SmartHalo 2, including one that is **still locked to the official app** (see below).
- Front light, alarm with a tap code, horn, chime, a text on the display, tap shortcuts and ring cards.
- Navigation: place search, bicycle routes, a map, turn guidance on the ring, re-routing, a
  wrong-way warning, compass mode, GPX import, a ride summary and a daily goal.
- Alerts on the ring: incoming calls, notifications from apps you pick, rain ahead, low battery.
- A demo mode with a simulated device, so you can look around without a SmartHalo.

Firmware updates are not possible, because the bootloader only accepts images signed with keys
that were never released. The SmartHalo 1 is not supported.

**Status:** early. Talking to a real SmartHalo 2 works. Navigation and alerts still need testing on
real hardware, so reports are very welcome.

## Install

Download the APK from [Releases](../../releases) and open it on your Android phone.
If Google Play Protect warns about an unknown app, choose to install anyway, or use
`adb install openhalo-<version>-arm64.apk`.

## Recovering a SmartHalo locked to the official app

The official app gave each SmartHalo a random password and kept it on the SmartHalo servers, which
are gone. The firmware has a reset that needs no password, and it takes effect when the device next
restarts:

1. In OpenHalo, search for your SmartHalo and pick it. The app tells you it is paired with another app.
2. Confirm it is yours and erase the old pairing.
3. Restart the SmartHalo: let the battery run empty and charge it again, or unplug the battery
   inside the case for ten seconds.
4. Back in the app, finish pairing.

A SmartHalo whose alarm is in standby does not advertise over Bluetooth, so the app will not find
it. Let the battery run empty and charge it again to bring it back.

## Privacy

Everything between the phone and the SmartHalo stays on the phone. A few features use free public
services: place search ([Photon](https://photon.komoot.io)), routes and elevation
([FOSSGIS Valhalla](https://valhalla1.openstreetmap.de)), map tiles
([OpenStreetMap](https://www.openstreetmap.org)) and the rain forecast
([Open-Meteo](https://open-meteo.com)). They receive the search text, the ends of a route and a
rough position. Notifications relay only the app's name to the device, and calls only
"Incoming call". There is no analytics or tracking.

## Project layout

- [`app/`](app): the Flutter app. See [app/README.md](app/README.md) for building it.
- [`packages/sh2_core/`](packages/sh2_core): the SmartHalo 2 protocol in pure Dart, with a
  simulated device for tests.

Contributions are welcome. See [CONTRIBUTING.md](CONTRIBUTING.md).

## Credits

OpenHalo's protocol code is its own, but it rests on what these projects found and published:

- [cyberlynx33/open-rehalo](https://github.com/cyberlynx33/open-rehalo): SmartHalo 2 protocol
  documentation and the recovery method.
- [smarthalo-community/smarthalo-firmware](https://github.com/smarthalo-community/smarthalo-firmware):
  the released firmware source.

Fonts: [Instrument Sans](https://github.com/Instrument/instrument-sans) and
[Barlow Semi Condensed](https://github.com/jpt/barlow), both under the SIL Open Font License.
Map data © OpenStreetMap contributors.

## License

[MIT](LICENSE). SmartHalo is a trademark of its owner. This project is not affiliated with or
endorsed by SmartHalo or CycleLabs.
