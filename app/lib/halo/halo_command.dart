/// A command of the controller to the device, as named in the live log and on a refusal.
enum HaloCommand {
  /// Turns the front light on or off.
  light('light'),

  /// Changes how the front light shines.
  lightSettings('light settings'),

  /// Arms, disarms or sets up the alarm.
  alarm('alarm'),

  /// Plays a state of the alarm.
  alarmDemo('alarm demo'),

  /// Sounds the horn.
  horn('horn'),

  /// Plays a sound.
  sound('sound'),

  /// Shows a short text.
  message('message'),

  /// Shows or sets the clock.
  clock('clock'),

  /// Shows the logo.
  logo('logo'),

  /// Shows the battery level on the ring.
  battery('battery'),

  /// Fills the ring to a percentage.
  progress('progress'),

  /// Plays the touch tutorial.
  tutorial('tutorial'),

  /// Turns the touch sounds on or off.
  touchSounds('touch sounds'),

  /// Renames the device.
  rename('rename'),

  /// Sets the device up after connecting.
  setup('setup'),

  /// Reads battery, light and temperature.
  state('state'),

  /// Turns the device off.
  shutdown('shutdown'),

  /// Clears the device password.
  unpair('unpair');

  const HaloCommand(this.label);

  /// How the live log names it.
  final String label;
}
