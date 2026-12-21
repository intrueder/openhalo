import 'dart:collection';

import 'package:flutter/foundation.dart';
import 'package:sh2_core/sh2_core.dart';

/// Who speaks in a line of the live log.
enum LogKind {
  /// A command the app sent to the device.
  command('tx'),

  /// The device's reply to a command.
  reply('rx'),

  /// A message the device sent unasked.
  event('ev'),

  /// A note of the app itself: a change of phase, a failure.
  app('app');

  const LogKind(this.tag);

  /// The short name of the kind in a copied log.
  final String tag;
}

/// One line of the live log.
class LogEntry {
  LogEntry(this.time, this.kind, this.text);
  final DateTime time;
  final LogKind kind;
  final String text;
}

/// The live log of the device: the protocol traffic in hex and the app's own notes.
class HaloLog {
  HaloLog({DateTime Function()? clock}) : _clock = clock ?? DateTime.now;

  /// The most lines kept; older ones are dropped.
  static const limit = 400;

  final DateTime Function() _clock;
  final _entries = <LogEntry>[];
  bool _disposed = false;

  /// The lines, oldest first.
  late final List<LogEntry> entries = UnmodifiableListView(_entries);

  /// Changes with every new line.
  final tick = ValueNotifier<int>(0);

  void note(LogKind kind, String text) {
    if (_disposed) return;
    _entries.add(LogEntry(_clock(), kind, text));
    if (_entries.length > limit) _entries.removeRange(0, _entries.length - limit);
    tick.value++;
  }

  /// Notes a plaintext message of the protocol in hex.
  void traffic(Sh2Traffic kind, Uint8List message) {
    // The card requests arrive every second and would drown everything else.
    if (kind == Sh2Traffic.event && message.isNotEmpty && message[0] == Sh2EventType.cardRequest) {
      return;
    }
    final hex = message.map((b) => b.toRadixString(16).padLeft(2, '0')).join(' ');
    note(switch (kind) {
      Sh2Traffic.command => LogKind.command,
      Sh2Traffic.reply => LogKind.reply,
      Sh2Traffic.event => LogKind.event,
    }, hex);
  }

  void dispose() {
    _disposed = true;
    tick.dispose();
  }
}

String _two(int n) => n.toString().padLeft(2, '0');

/// The time of a log line, `14:03:07`.
String logTime(DateTime t) => '${_two(t.hour)}:${_two(t.minute)}:${_two(t.second)}';

/// The text of a log entry as it may be shown or copied. The two commands that carry the
/// device's password (authenticate, 00 03, and set password, 00 04) lose their payload.
String logText(LogEntry entry) {
  final carriesPassword =
      entry.kind == LogKind.command &&
      (entry.text.startsWith('00 03') || entry.text.startsWith('00 04'));
  return carriesPassword ? '${entry.text.substring(0, 5)} (password hidden)' : entry.text;
}

/// One line of the log as plain text, for the clipboard.
String logLine(LogEntry entry) => '${logTime(entry.time)} ${entry.kind.tag} ${logText(entry)}';
