// The halos and passwords that the pairing tests of the view model and of the screens share.
import 'package:openhalo/core/settings.dart';
import 'package:openhalo/halo/data/halo_scan.dart';

const nearHalo = FoundHalo(id: 'D4:36:39:AA:A4:1F', name: 'SmartHalo 2', rssi: -48);
const farHalo = FoundHalo(id: 'D4:36:39:AA:09:C2', name: 'SmartHalo 2', rssi: -80);
const nearLabel = 'SmartHalo 2 · A4:1F';
const lockedPassword = 'set-by-the-official-app-long-ago';

/// Settings of someone who has seen Welcome and the permissions before.
Future<AppSettings> onboardedSettings() async {
  final settings = AppSettings(MemoryStore());
  await settings.setBool('onboarded', true);
  return settings;
}
