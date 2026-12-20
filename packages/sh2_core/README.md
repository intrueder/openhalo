# sh2_core

The Bluetooth protocol of the SmartHalo 2 in pure Dart: message framing over the vendor GATT
service, the P-256 and AES-128-CBC link encryption, authentication, the password reset, and builders
for the light, sound, alarm, display and device commands.

It has no dependency on a BLE library. An app implements `Sh2Transport` (write a characteristic
with response, and a stream of notifications) and drives an `Sh2Session`:

```dart
final session = Sh2Session(transport);
await session.establishLink();
if (await session.authenticate(savedPassword.codeUnits)) {
  await session.send(Sh2Commands.frontLight(on: true));
}
```

`package:sh2_core/simulator.dart` has `MockDevice`, a simulated SmartHalo 2 for tests.
