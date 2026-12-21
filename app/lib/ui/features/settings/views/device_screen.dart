import 'package:flutter/material.dart';

import '../../../../app/app_scope.dart';
import '../../../../halo/halo_controller.dart';
import '../../../core/design_system.dart';
import '../../../core/theme/tokens.dart';
import 'password_screen.dart';

/// The firmware keeps a name of at most this many characters.
const deviceNameLength = 19;

/// The device's settings: its name and facts, its clock, and the ways to part
/// from it.
class DeviceScreen extends StatefulWidget {
  const DeviceScreen({super.key});

  @override
  State<DeviceScreen> createState() => _DeviceScreenState();
}

class _DeviceScreenState extends State<DeviceScreen> {
  final _name = TextEditingController();
  bool _filled = false;
  bool? _synced;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_filled) return;
    _filled = true;
    _name.text = AppScope.of(context).halo.saved?.name ?? '';
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _rename(HaloController halo) async {
    FocusScope.of(context).unfocus();
    await halo.rename(_name.text);
    if (mounted) setState(() {});
  }

  Future<void> _sync(HaloController halo) async {
    final ok = await halo.syncClock();
    if (mounted) setState(() => _synced = ok);
  }

  /// Asks before something that ends the connection, then leaves for the first screen: the app
  /// shows there what comes next.
  Future<void> _confirm({
    required String title,
    required String body,
    required List<(String label, OhButtonKind kind, Future<void> Function() action)> choices,
  }) async {
    final navigator = Navigator.of(context);
    final chosen = await showOhSheet<Future<void> Function()>(
      context,
      builder: (sheet) {
        final oh = Oh.of(sheet);
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(title, style: oh.rowTitleStrong),
            const SizedBox(height: 8),
            Text(body, style: oh.lead),
            const SizedBox(height: 20),
            for (final (label, kind, action) in choices) ...[
              OhButton(label, kind: kind, onTap: () => Navigator.of(sheet).pop(action)),
              const SizedBox(height: 8),
            ],
            OhButton('Cancel', kind: OhButtonKind.quiet, onTap: () => Navigator.of(sheet).pop()),
          ],
        );
      },
    );
    if (chosen == null) return;
    navigator.popUntil((route) => route.isFirst);
    await chosen();
  }

  @override
  Widget build(BuildContext context) {
    final halo = AppScope.of(context).halo;
    return ListenableBuilder(
      listenable: halo,
      builder: (context, _) {
        final oh = Oh.of(context);
        final saved = halo.saved;
        final id = saved?.id ?? '';
        final figure = oh.num(
          20,
          weight: 500,
          color: oh.text2,
        ).copyWith(height: 1.1, letterSpacing: 0);
        final typed = _name.text.trim();
        final renamed = typed.isNotEmpty && typed != saved?.name;
        Widget fact(String title, String? value) => OhRow(
          title: title,
          trailing: Text(value == null || value.isEmpty ? 'Unknown' : value, style: figure),
        );
        return OhPage(
          scroll: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const OhBar(title: 'Device'),
              const SizedBox(height: 20),
              Row(
                children: [
                  Expanded(child: Text('Name', style: oh.small)),
                  Text(
                    '${_name.text.length} of $deviceNameLength',
                    style: figure.copyWith(fontSize: 16),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              OhField(
                controller: _name,
                maxLength: deviceNameLength,
                onChanged: (_) => setState(() {}),
                onSubmitted: (_) => _rename(halo),
              ),
              if (renamed) ...[
                const SizedBox(height: 8),
                OhButton(
                  'Save name',
                  kind: OhButtonKind.secondary,
                  height: 52,
                  onTap: () => _rename(halo),
                ),
              ],
              const SizedBox(height: 16),
              fact('Serial number', halo.serial),
              fact('Firmware', halo.firmware),
              fact('Bootloader', halo.bootloader),
              fact('Bluetooth address', id.length > 5 ? '…${id.substring(id.length - 5)}' : id),
              OhRow(
                title: 'Password',
                value: 'Hidden',
                onTap: () => Navigator.of(
                  context,
                ).push(MaterialPageRoute<void>(builder: (_) => const PasswordScreen())),
              ),
              OhRow.toggle(
                title: 'Touch sounds',
                detail: 'A soft click when the device feels a tap.',
                value: saved?.touchSounds ?? true,
                onChanged: halo.setTouchSounds,
              ),
              const SizedBox(height: 16),
              Semantics(
                button: true,
                child: OhPanel(
                  radius: 38,
                  padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
                  onTap: () => _sync(halo),
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: Row(
                      children: [
                        const OhIcon(OhIcons.clock),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text('Sync clock', style: oh.button.copyWith(fontSize: 17)),
                              const SizedBox(height: 2),
                              Text(
                                switch (_synced) {
                                  null => 'Set from this phone on every connect.',
                                  true => 'Synced just now.',
                                  false => halo.error ?? "The clock wasn't set.",
                                },
                                style: oh.small.copyWith(color: _synced == false ? oh.stop : null),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              const Spacer(),
              OhButton(
                'Turn the device off',
                kind: OhButtonKind.secondary,
                icon: OhIcons.power,
                height: 64,
                onTap: () => _confirm(
                  title: 'Turn the device off?',
                  body: 'It stops answering until you plug it in to wake it.',
                  choices: [('Turn it off', OhButtonKind.primary, halo.shutdown)],
                ),
              ),
              const SizedBox(height: 8),
              OhButton(
                'Disconnect',
                kind: OhButtonKind.secondary,
                height: 64,
                onTap: () => _confirm(
                  title: 'Disconnect?',
                  body: 'The pairing stays. The app does not reconnect until you ask.',
                  choices: [('Disconnect', OhButtonKind.primary, halo.disconnect)],
                ),
              ),
              const SizedBox(height: 8),
              OhButton(
                'Forget this device',
                kind: OhButtonKind.danger,
                height: 64,
                onTap: () => _confirm(
                  title: 'Forget this device?',
                  body:
                      'Removes the pairing from this phone only. Without the password, another phone needs a reset '
                      'to connect. Clear the password to let any phone pair right away.',
                  choices: [
                    ('Forget on this phone only', OhButtonKind.danger, halo.forget),
                    (
                      'Forget and clear its password',
                      OhButtonKind.danger,
                      () => halo.forget(unpair: true),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
