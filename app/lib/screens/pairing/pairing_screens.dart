part of 'pairing_flow.dart';

/// First launch: what the app is, and the two ways in.
class _Welcome extends StatelessWidget {
  const _Welcome({required this.onFind, required this.onDemo, this.alert});

  final VoidCallback onFind;
  final VoidCallback onDemo;
  final Widget? alert;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return _FlowPage(
      alert: alert,
      actions: [
        OhButton('Find my halo', height: 64, onTap: onFind),
        const SizedBox(height: 6),
        OhButton('Look around in demo mode', kind: OhButtonKind.quiet, onTap: onDemo),
        const SizedBox(height: 8),
        Text('A free community app for SmartHalo 2.', style: oh.fine, textAlign: TextAlign.center),
      ],
      children: const [
        _HaloBlock(size: 300, top: 72, scene: HaloScene.off()),
        _Words(
          'Your halo\nstill works.',
          'Its maker switched the servers off in 2021. OpenHalo talks to it directly over Bluetooth. '
              'No account, no cloud.',
        ),
      ],
    );
  }
}

/// What one step of the permissions walkthrough says.
class _PermissionCopy {
  const _PermissionCopy(this.icon, this.title, this.reason, this.without, this.allow);

  final String icon;
  final String title;
  final String reason;
  final String without;
  final String allow;

  static _PermissionCopy of(AppPermission permission) => switch (permission) {
    AppPermission.bluetooth => const _PermissionCopy(
      _iconBluetooth,
      'Nearby devices',
      'OpenHalo finds and talks to your halo over Bluetooth.',
      'Without it you can still look around in demo mode.',
      'Allow nearby devices',
    ),
    AppPermission.location => const _PermissionCopy(
      OhIcons.pin,
      'Your location',
      'Navigation needs your position to show the next turn on the ring.',
      'Choose "all the time" to keep turns coming with the phone in your pocket. Without it, compass and '
          'navigation stay off.',
      'Allow location',
    ),
    AppPermission.notifications => const _PermissionCopy(
      OhIcons.bell,
      'Notifications',
      'Shows the next turn on your lock screen, and tells you if the alarm went off.',
      'Without it, open the app to see.',
      'Allow notifications',
    ),
    AppPermission.phone => const _PermissionCopy(
      OhIcons.phone,
      'Phone calls',
      'The ring can glow when someone calls you.',
      'Without it calls stay on the phone only.',
      'Allow phone state',
    ),
  };
}

/// One permission, with its reason, before Android's own dialog.
class _PermissionStep extends StatelessWidget {
  const _PermissionStep({
    required this.permission,
    required this.caption,
    required this.progress,
    required this.onAllow,
    required this.skipLabel,
    required this.onSkip,
    this.allowLabel,
    this.extraNote,
    this.alert,
  });

  final AppPermission permission;
  final String caption;
  final double progress;
  final VoidCallback onAllow;
  final String skipLabel;
  final VoidCallback onSkip;

  /// Replaces the step's own label, for "Open Android settings".
  final String? allowLabel;

  /// Replaces the "without it" sentence.
  final String? extraNote;
  final Widget? alert;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    final copy = _PermissionCopy.of(permission);
    return _FlowPage(
      alert: alert,
      actions: [
        OhButton(allowLabel ?? copy.allow, height: 64, onTap: onAllow),
        const SizedBox(height: 6),
        OhButton(skipLabel, kind: OhButtonKind.quiet, onTap: onSkip),
      ],
      children: [
        OhCaps(caption),
        _HaloBlock(
          size: 240,
          top: 56,
          scene: HaloScene.progress(progress, hue: HaloHue.beam),
          child: OhIcon(copy.icon, size: 64, stroke: 1.5, color: oh.text),
        ),
        _Words(copy.title, copy.reason, top: 48, note: extraNote ?? copy.without),
      ],
    );
  }
}

/// Bluetooth is switched off, or this phone has none.
class _BluetoothOff extends StatelessWidget {
  const _BluetoothOff({
    required this.unsupported,
    required this.onTurnOn,
    required this.onDemo,
    this.alert,
  });

  final bool unsupported;
  final VoidCallback onTurnOn;
  final VoidCallback onDemo;
  final Widget? alert;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return _FlowPage(
      alert: alert,
      actions: [
        if (!unsupported) ...[
          OhButton('Turn on Bluetooth', height: 64, onTap: onTurnOn),
          const SizedBox(height: 6),
        ],
        OhButton('Look around in demo mode', kind: OhButtonKind.quiet, onTap: onDemo),
      ],
      children: [
        _HaloBlock(
          size: 300,
          top: 72,
          scene: const HaloScene.off(),
          child: OhIcon(_iconBluetoothOff, size: 72, stroke: 1.5, color: oh.text2),
        ),
        _Words(
          unsupported ? 'No Bluetooth on this phone' : 'Bluetooth is off',
          'It is the only way the app reaches the device. Nothing is sent anywhere else.',
        ),
      ],
    );
  }
}

class _Searching extends StatelessWidget {
  const _Searching({required this.onHelp, this.alert});

  final VoidCallback onHelp;
  final Widget? alert;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return _FlowPage(
      alert: alert,
      actions: [
        Semantics(
          liveRegion: true,
          child: Container(
            constraints: const BoxConstraints(minHeight: 64),
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
            decoration: BoxDecoration(color: oh.raised, borderRadius: BorderRadius.circular(32)),
            child: Text('Searching…', style: oh.bodyMuted),
          ),
        ),
        const SizedBox(height: 6),
        OhButton("It isn't showing up", kind: OhButtonKind.quiet, onTap: onHelp),
      ],
      children: const [
        _HaloBlock(size: 300, top: 72, scene: HaloScene.searching()),
        _Words(
          'Looking for\nyour halo',
          'Keep it within a couple of metres. If it has been stored a while, plug it in first.',
        ),
      ],
    );
  }
}

/// Nothing answered: the two reasons a halo stays invisible.
class _NotFound extends StatelessWidget {
  const _NotFound({required this.onRetry, required this.searching, this.alert});

  final VoidCallback onRetry;

  /// A quiet search is running right now.
  final bool searching;
  final Widget? alert;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    Widget number(String n) => Container(
      width: 36,
      height: 36,
      alignment: Alignment.center,
      decoration: BoxDecoration(color: oh.raised, shape: BoxShape.circle),
      child: Text(n, style: oh.num(18), textScaler: TextScaler.noScaling),
    );
    return _FlowPage(
      alert: alert,
      actions: [
        OhButton('Search again', height: 64, onTap: onRetry),
        const SizedBox(height: 6),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 52),
          child: Center(
            child: Text(
              searching
                  ? 'Still searching quietly in the background'
                  : 'Searching again quietly in a moment',
              style: oh.note.copyWith(color: oh.text3),
              textAlign: TextAlign.center,
            ),
          ),
        ),
      ],
      children: [
        const _HaloBlock(size: 200, top: 44, scene: HaloScene.off()),
        const _Words(
          'Nothing nearby yet',
          'That is normal after years in a drawer. A halo stays invisible in two situations:',
          top: 40,
          gap: 12,
        ),
        const SizedBox(height: 28),
        _Point(
          mark: number('1'),
          title: 'The battery is empty',
          text: 'Plug it into USB. It appears here by itself once it has a little charge.',
        ),
        const SizedBox(height: 22),
        _Point(
          mark: number('2'),
          title: 'The alarm is on standby',
          text:
              'An armed halo keeps quiet over Bluetooth. Give it a tap to wake it, then search again.',
        ),
      ],
    );
  }
}

/// The devices in range, closest first.
class _Found extends StatelessWidget {
  const _Found({
    required this.found,
    required this.searching,
    required this.onPick,
    required this.onRetry,
    this.alert,
  });

  final List<FoundHalo> found;
  final bool searching;
  final ValueChanged<FoundHalo> onPick;
  final VoidCallback onRetry;
  final Widget? alert;

  static const _counts = [
    'No',
    'One',
    'Two',
    'Three',
    'Four',
    'Five',
    'Six',
    'Seven',
    'Eight',
    'Nine',
  ];

  /// The name with the end of the address, which tells two halos apart: "SmartHalo 2 · A4:1F".
  static String label(FoundHalo halo) {
    final parts = halo.id.split(':');
    return parts.length < 6 ? halo.name : '${halo.name} · ${parts[4]}:${parts[5]}';
  }

  static String _distance(int rssi) => rssi >= -60
      ? 'Very close · strong signal'
      : rssi >= -72
      ? 'Close · good signal'
      : rssi >= -84
      ? 'A few metres away · weaker signal'
      : 'Far away · faint signal';

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    final count = found.length;
    final words = count < _counts.length ? _counts[count] : '$count';
    return _FlowPage(
      alert: alert,
      actions: [
        if (searching && count > 1)
          Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Text(
              'The closest one is listed first.',
              style: oh.note.copyWith(color: oh.text3, height: 1.45),
              textAlign: TextAlign.center,
            ),
          )
        else
          OhButton('Search again', kind: OhButtonKind.quiet, onTap: onRetry),
      ],
      children: [
        _HaloBlock(
          size: 200,
          top: 44,
          scene: const HaloScene.idle(),
          child: Text('$count', style: oh.num(72), textScaler: TextScaler.noScaling),
        ),
        _Words(
          'There you are',
          count == 1
              ? 'One device is in range.'
              : '$words devices are in range. The closest is first.',
          top: 40,
          gap: 12,
        ),
        const SizedBox(height: 28),
        for (final (i, halo) in found.indexed) ...[
          if (i > 0) const SizedBox(height: 12),
          _FoundRow(
            name: label(halo),
            detail: _distance(halo.rssi),
            rssi: halo.rssi,
            first: i == 0,
            onTap: () => onPick(halo),
          ),
        ],
      ],
    );
  }
}

class _FoundRow extends StatelessWidget {
  const _FoundRow({
    required this.name,
    required this.detail,
    required this.rssi,
    required this.first,
    required this.onTap,
  });

  final String name;
  final String detail;
  final int rssi;
  final bool first;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return Semantics(
      button: true,
      container: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(Radii.card),
          boxShadow: first && !oh.light
              ? [BoxShadow(color: oh.beam.withValues(alpha: 0.10), blurRadius: 40)]
              : const [],
        ),
        child: OhPanel(
          radius: 28,
          color: first ? oh.raised : oh.surface,
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 12),
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 60),
            child: Row(
              children: [
                SignalBars(rssi),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(name, style: oh.strong),
                      const SizedBox(height: 3),
                      Text(detail, style: oh.note.copyWith(height: 1.3)),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                OhIcon(OhIcons.chevron, size: 20, stroke: 2, color: oh.text2),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The link is being set up; the ring fills as it gets further.
class _Connecting extends StatelessWidget {
  const _Connecting({
    required this.title,
    required this.text,
    required this.progress,
    this.onCancel,
  });

  final String title;
  final String text;
  final double progress;

  /// Null where stopping half-way would lose something.
  final VoidCallback? onCancel;

  @override
  Widget build(BuildContext context) {
    return _FlowPage(
      actions: [
        if (onCancel != null)
          OhButton('Cancel', kind: OhButtonKind.quiet, onTap: onCancel)
        else
          const SizedBox(height: 52),
      ],
      children: [
        _HaloBlock(size: 300, top: 72, scene: HaloScene.connecting(progress)),
        _Words(title, text),
      ],
    );
  }
}

/// The device holds a password nobody has any more: explain, and ask before erasing it.
class _Recover1 extends StatefulWidget {
  const _Recover1({
    required this.onErase,
    required this.onPassword,
    required this.onLeave,
    this.alert,
  });

  final VoidCallback onErase;
  final VoidCallback onPassword;
  final VoidCallback onLeave;
  final Widget? alert;

  @override
  State<_Recover1> createState() => _Recover1State();
}

class _Recover1State extends State<_Recover1> {
  bool _mine = false;

  Widget _step(Oh oh, String n, String what, String howLong, {bool now = false}) {
    final color = now ? oh.text : oh.text2;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 14),
          child: Text(n, style: oh.strong.copyWith(color: color)),
        ),
        const SizedBox(width: 14),
        Expanded(child: Text(what, style: now ? oh.button.copyWith(fontSize: 15) : oh.explain)),
        const SizedBox(width: 8),
        Text(howLong, style: oh.explain),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return _FlowPage(
      alert: widget.alert,
      actions: [
        _Confirm(
          'This is my own SmartHalo',
          value: _mine,
          onChanged: (value) => setState(() => _mine = value),
        ),
        const SizedBox(height: 14),
        _DangerPill('Erase the old pairing', onTap: _mine ? widget.onErase : null),
        const SizedBox(height: 14),
        Text(
          "This can't be undone, and it is the only way forward.",
          style: oh.fine,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            Expanded(
              child: OhButton(
                'I have the password',
                kind: OhButtonKind.quiet,
                onTap: widget.onPassword,
              ),
            ),
            Expanded(
              child: OhButton('Not now', kind: OhButtonKind.quiet, onTap: widget.onLeave),
            ),
          ],
        ),
      ],
      children: [
        const OhCaps('Recovery · step 1 of 3'),
        _HaloBlock(
          size: 160,
          top: 24,
          scene: const HaloScene.off(),
          child: OhIcon(_iconLock, size: 44, stroke: 1.5, color: oh.text2),
        ),
        const _Words(
          'Connected, but still locked to the old app',
          'The password that unlocks it lived on servers that no longer exist. The way back in is to erase the old '
              'pairing and start fresh. Lights, alarm and navigation are untouched.',
          top: 28,
          size: 30,
          gap: 12,
        ),
        const SizedBox(height: 24),
        _step(oh, '1', 'Erase the old pairing', 'a second', now: true),
        const SizedBox(height: 12),
        _step(oh, '2', 'Restart the device by hand', 'up to a day'),
        const SizedBox(height: 12),
        _step(oh, '3', 'Come back and finish', 'a few seconds'),
      ],
    );
  }
}

/// The reset is sent; the device applies it when it restarts, which only the user can cause.
class _Recover2 extends StatelessWidget {
  const _Recover2({required this.watching, required this.onStuck, this.alert});

  /// The app looks for the device by itself.
  final bool watching;
  final VoidCallback onStuck;
  final Widget? alert;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    Widget icon(String markup) => Padding(
      padding: const EdgeInsets.only(top: 2),
      child: OhIcon(markup, size: 28, color: oh.text),
    );
    return _FlowPage(
      alert: alert,
      actions: [
        if (watching)
          const _StatusPanel(
            title: 'Watching for it',
            detail: 'You can close the app. Step 3 opens by itself.',
          )
        else
          const _StatusPanel(
            title: 'Waiting for the restart',
            detail: 'Come back here once the device is on again.',
            hollow: true,
          ),
        const SizedBox(height: 6),
        OhButton(
          watching ? 'I restarted it and nothing happened' : 'I restarted it',
          kind: OhButtonKind.quiet,
          onTap: onStuck,
        ),
      ],
      children: [
        const OhCaps('Recovery · step 2 of 3'),
        const _HaloBlock(
          size: 160,
          top: 24,
          scene: HaloScene.progress(1 / 3, hue: HaloHue.beam),
          child: _Fraction(1, size: 44),
        ),
        const _Words(
          'Now it needs a restart',
          "This can't be done over Bluetooth, so it happens on the device. Either way works. Take your time; this "
              'screen will be here.',
          top: 28,
          size: 30,
          gap: 12,
        ),
        const SizedBox(height: 24),
        _Point(
          mark: icon(OhIcons.battery),
          title: 'Slow, no tools',
          text: 'Leave it unplugged until the battery runs empty, then charge it again.',
        ),
        const SizedBox(height: 20),
        _Point(
          mark: icon(OhIcons.plug),
          title: 'Fast, needs a screwdriver',
          text: 'Open the case, unplug the battery, count to ten, plug it back in.',
        ),
      ],
    );
  }
}

/// Finishing by hand, for when the app did not notice the restart by itself.
class _Recover3 extends StatelessWidget {
  const _Recover3({
    required this.name,
    required this.notYet,
    required this.onFinish,
    required this.onBack,
    required this.onLeave,
    this.alert,
  });

  final String name;

  /// The last try found the device still locked: it has not restarted.
  final bool notYet;
  final VoidCallback onFinish;
  final VoidCallback onBack;
  final VoidCallback onLeave;
  final Widget? alert;

  @override
  Widget build(BuildContext context) {
    return _FlowPage(
      alert: alert,
      actions: [
        if (notYet) ...[
          const _StatusPanel(
            title: 'Still locked',
            detail: 'It answered, but it has not restarted yet.',
            hollow: true,
          ),
          const SizedBox(height: 14),
        ],
        OhButton('Finish pairing', height: 64, onTap: onFinish),
        const SizedBox(height: 14),
        const SizedBox(height: 4),
        Row(
          children: [
            Expanded(
              child: OhButton('How to restart it', kind: OhButtonKind.quiet, onTap: onBack),
            ),
            Expanded(
              child: OhButton('Stop the recovery', kind: OhButtonKind.quiet, onTap: onLeave),
            ),
          ],
        ),
      ],
      children: [
        const OhCaps('Recovery · step 3 of 3'),
        const _HaloBlock(
          size: 300,
          top: 44,
          scene: HaloScene.progress(2 / 3, hue: HaloHue.beam),
          child: _Fraction(2, size: 80),
        ),
        _Words(
          'One step left.',
          'If $name has restarted, it is ready for a fresh pairing. Keep the phone next to it.',
          top: 48,
          note:
              'Nothing happens? The restart only counts once the device lost all power: every light dark, then '
              'charged or plugged back in. A tap or a short charge does not restart it.',
        ),
      ],
    );
  }
}

/// The device came back after its restart and paired again by itself.
class _RecoverNoticed extends StatelessWidget {
  const _RecoverNoticed({required this.time, required this.onContinue, this.alert});

  /// When the app saw it, already in words: "07:52".
  final String time;
  final VoidCallback onContinue;
  final Widget? alert;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return _FlowPage(
      alert: alert,
      actions: [
        _StatusPanel(
          title: 'Restart noticed at $time',
          detail: 'Paired again with this phone',
          color: oh.go,
        ),
        const SizedBox(height: 6),
        OhButton('Go there now', kind: OhButtonKind.quiet, onTap: onContinue),
      ],
      children: const [
        OhCaps('Recovery · step 2 of 3 · done'),
        _HaloBlock(
          size: 300,
          top: 44,
          scene: HaloScene.progress(2 / 3, hue: HaloHue.beam),
          child: _Fraction(2, size: 80),
        ),
        _Words('There it is.', 'Your halo restarted and is back in range.', top: 48),
      ],
    );
  }
}

/// The celebration: every light comes on.
class _Paired extends StatelessWidget {
  const _Paired({required this.onDone, this.alert});

  final VoidCallback onDone;
  final Widget? alert;

  @override
  Widget build(BuildContext context) {
    return _FlowPage(
      alert: alert,
      actions: [OhButton('Take a look', height: 64, onTap: onDone)],
      children: const [
        _HaloBlock(size: 340, top: 92, scene: HaloScene.ignite()),
        _Words(
          'Welcome back.',
          'Your halo is paired with this phone.',
          top: 72,
          size: 40,
          centered: true,
        ),
      ],
    );
  }
}

/// For someone who still has the password, from another phone or another app.
class _PasswordEnter extends StatefulWidget {
  const _PasswordEnter({required this.onSubmit, required this.onBack, this.alert});

  /// Gets the password without the spaces a person types to keep their place.
  final ValueChanged<String> onSubmit;
  final VoidCallback onBack;
  final Widget? alert;

  @override
  State<_PasswordEnter> createState() => _PasswordEnterState();
}

class _PasswordEnterState extends State<_PasswordEnter> {
  final _controller = TextEditingController();

  String get _password => _controller.text.replaceAll(RegExp(r'\s'), '');

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    if (_password.isEmpty) return;
    FocusScope.of(context).unfocus();
    widget.onSubmit(_password);
  }

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    return _FlowPage(
      alert: widget.alert,
      actions: [
        OhButton('Pair with this password', height: 64, onTap: _password.isEmpty ? null : _submit),
        const SizedBox(height: 6),
        OhButton("I don't have it", kind: OhButtonKind.quiet, onTap: widget.onBack),
      ],
      children: [
        OhBar(title: 'Device password', onBack: widget.onBack),
        const _Words(
          'Coming from another phone?',
          'Type the password shown there. Your halo then pairs with this phone as it is, with no reset and nothing '
              'erased.',
          top: 16,
          size: 30,
          gap: 10,
        ),
        const SizedBox(height: 28),
        Text('Password', style: oh.label.copyWith(color: oh.text2)),
        const SizedBox(height: 10),
        Semantics(
          label: 'Password',
          child: Container(
            constraints: const BoxConstraints(minHeight: 72),
            alignment: Alignment.centerLeft,
            padding: const EdgeInsets.symmetric(horizontal: 26),
            decoration: BoxDecoration(
              color: oh.raised,
              borderRadius: BorderRadius.circular(36),
              border: Border.all(color: oh.beam, width: 2),
            ),
            child: TextField(
              controller: _controller,
              autocorrect: false,
              enableSuggestions: false,
              keyboardType: TextInputType.visiblePassword,
              textInputAction: TextInputAction.done,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _submit(),
              style: oh.label.copyWith(fontSize: 26, height: 1.2, letterSpacing: 0.08 * 26),
              cursorColor: oh.text,
              decoration: const InputDecoration(border: InputBorder.none),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Text("Capitals matter; spaces don't. Paste works too.", style: oh.fine),
      ],
    );
  }
}

/// A paired halo that does not answer.
class _OutOfRange extends StatelessWidget {
  const _OutOfRange({
    required this.name,
    required this.battery,
    required this.retrying,
    required this.automatic,
    required this.alarmArmed,
    required this.onRetry,
    required this.onForget,
    this.alert,
  });

  final String name;

  /// The last battery level the device reported, if it was connected since the app started.
  final int? battery;
  final bool retrying;

  /// The app tries again by itself.
  final bool automatic;
  final bool alarmArmed;
  final VoidCallback onRetry;
  final VoidCallback onForget;
  final Widget? alert;

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    final reach = automatic
        ? 'It reconnects by itself once you are within a few metres.'
        : 'Bring the phone within a few metres and look again.';
    final kept = alarmArmed
        ? 'Nothing was lost; the alarm stays armed on the device.'
        : 'Nothing was lost.';
    return _FlowPage(
      alert: alert,
      actions: [
        if (retrying) ...[
          const _StatusPanel(
            title: 'Trying again by itself',
            detail: 'It connects as soon as the halo is in reach.',
          ),
          const SizedBox(height: 6),
        ],
        OhButton('Look for it now', height: 68, onTap: onRetry),
        const SizedBox(height: 6),
        OhButton('Forget this halo', kind: OhButtonKind.quiet, onTap: onForget),
      ],
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(name, style: oh.heading, maxLines: 1, overflow: TextOverflow.ellipsis),
              ),
              const SizedBox(height: 2),
              Row(
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: oh.text2, width: 1.5),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: Text('Out of range', style: oh.small)),
                ],
              ),
            ],
          ),
        ),
        _HaloBlock(
          size: 320,
          top: 36,
          scene: const HaloScene.off(),
          child: battery == null
              ? OhIcon(_iconBluetoothOff, size: 72, stroke: 1.5, color: oh.text3)
              : OhNumeral('$battery', unit: '%', caption: 'Battery, last known', color: oh.text3),
        ),
        _Words(
          'Your halo is out of reach',
          '$reach $kept',
          top: 32,
          size: 24,
          gap: 10,
          centered: true,
        ),
      ],
    );
  }
}
