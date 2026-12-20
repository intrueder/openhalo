import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../app_scope.dart';
import '../../halo_controller.dart';
import '../../ui/tokens.dart';
import '../../ui/widgets.dart';
import '../home/home_parts.dart';

String _two(int n) => n.toString().padLeft(2, '0');

String _time(DateTime t) => '${_two(t.hour)}:${_two(t.minute)}:${_two(t.second)}';

/// The text of a log entry as it may be shown or copied. The two commands that carry the
/// device's password (authenticate, 00 03, and set password, 00 04) lose their payload.
String logText(LogEntry entry) {
  final carriesPassword =
      entry.kind == LogKind.command &&
      (entry.text.startsWith('00 03') || entry.text.startsWith('00 04'));
  return carriesPassword ? '${entry.text.substring(0, 5)} (password hidden)' : entry.text;
}

/// One line of the log as plain text, for the clipboard.
String logLine(LogEntry entry) => '${_time(entry.time)} ${entry.kind.tag} ${logText(entry)}';

bool _isProblem(LogEntry entry) =>
    entry.kind == LogKind.app && (entry.text.contains('failed') || entry.text.contains('refused'));

/// What the app and the device say to each other, as it happens.
class LiveLogScreen extends StatefulWidget {
  const LiveLogScreen({super.key});

  @override
  State<LiveLogScreen> createState() => _LiveLogScreenState();
}

class _LiveLogScreenState extends State<LiveLogScreen> {
  static const _arrowIn = '<path d="M13 8H4M7 4L3 8l4 4"/>';
  static const _arrowOut = '<path d="M3 8h9M9 4l4 4-4 4"/>';
  static const _dot = '<circle cx="8" cy="8" r="2.5"/>';

  final _scroll = ScrollController();
  HaloController? _halo;

  /// The lines on screen while paused; null while the log runs.
  List<LogEntry>? _frozen;
  bool _problemsOnly = false;
  bool _copied = false;

  /// Follow the newest line, until the user scrolls up to read.
  bool _follow = true;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final halo = AppScope.of(context).halo;
    if (identical(halo, _halo)) return;
    _halo?.logTick.removeListener(_onLine);
    _halo = halo..logTick.addListener(_onLine);
    _toEnd();
  }

  @override
  void dispose() {
    _halo?.logTick.removeListener(_onLine);
    _scroll.dispose();
    super.dispose();
  }

  void _onLine() {
    if (_frozen != null || !mounted) return;
    setState(() => _copied = false);
    _toEnd();
  }

  void _toEnd() {
    if (!_follow) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _scroll.hasClients) _scroll.jumpTo(_scroll.position.maxScrollExtent);
    });
  }

  bool _onScroll(ScrollNotification notification) {
    if (notification is ScrollUpdateNotification && notification.dragDetails != null) {
      _follow = notification.metrics.pixels >= notification.metrics.maxScrollExtent - 24;
    }
    return false;
  }

  List<LogEntry> get _lines {
    final all = _frozen ?? _halo!.log;
    return _problemsOnly ? all.where(_isProblem).toList() : all;
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: _lines.map(logLine).join('\n')));
    if (mounted) setState(() => _copied = true);
  }

  @override
  Widget build(BuildContext context) {
    final oh = Oh.of(context);
    final lines = _lines;
    final mono = TextStyle(
      fontFamily: 'monospace',
      fontFamilyFallback: const ['Roboto'],
      fontSize: 12.5,
      height: 1.35,
      color: oh.soft,
    );
    return OhPage(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const OhBar(title: 'Live log'),
          const SizedBox(height: 8),
          Text(
            'Traffic with the halo, newest last. The password is never shown.',
            style: oh.bodyMuted.copyWith(fontSize: 14, height: 1.5),
          ),
          const SizedBox(height: 16),
          OhSegments<bool>(
            options: const {false: 'Everything', true: 'Problems only'},
            value: _problemsOnly,
            onChanged: (value) {
              setState(() => _problemsOnly = value);
              _toEnd();
            },
          ),
          const SizedBox(height: 14),
          Expanded(
            child: Container(
              decoration: BoxDecoration(color: oh.surface, borderRadius: BorderRadius.circular(20)),
              clipBehavior: Clip.antiAlias,
              child: lines.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Text(
                          _problemsOnly ? 'No problems so far.' : 'Nothing yet.',
                          style: oh.small,
                        ),
                      ),
                    )
                  : NotificationListener<ScrollNotification>(
                      onNotification: _onScroll,
                      child: ListView.builder(
                        controller: _scroll,
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        itemCount: lines.length,
                        itemBuilder: (context, i) {
                          final entry = lines[i];
                          final (icon, label) = switch (entry.kind) {
                            LogKind.command => (_arrowOut, 'sent'),
                            LogKind.reply => (_arrowIn, 'received'),
                            LogKind.event => (_arrowIn, 'event'),
                            LogKind.app => (_dot, 'app'),
                          };
                          final color = _isProblem(entry) ? oh.stop : oh.soft;
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 4.5),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(_time(entry.time), style: mono.copyWith(color: oh.text3)),
                                const SizedBox(width: 10),
                                OhIcon(
                                  icon,
                                  size: 16,
                                  grid: 16,
                                  stroke: 1.5,
                                  color: color,
                                  label: label,
                                ),
                                const SizedBox(width: 10),
                                Expanded(
                                  child: Text(logText(entry), style: mono.copyWith(color: color)),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
            ),
          ),
          const SizedBox(height: 16),
          ButtonPair(
            OhButton(
              _frozen == null ? 'Pause' : 'Resume',
              kind: OhButtonKind.secondary,
              onTap: () {
                setState(() => _frozen = _frozen == null ? List.of(_halo!.log) : null);
                _toEnd();
              },
            ),
            OhButton(
              _copied ? 'Copied' : 'Copy log',
              icon: OhIcons.copy,
              onTap: lines.isEmpty ? null : _copy,
            ),
          ),
        ],
      ),
    );
  }
}
