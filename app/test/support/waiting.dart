// Waiting for an observable state rather than for a time, so that a slow machine only waits
// longer.

/// Waits, for at most five seconds, until [done] holds.
Future<void> until(bool Function() done) async {
  for (var i = 0; i < 500 && !done(); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}
