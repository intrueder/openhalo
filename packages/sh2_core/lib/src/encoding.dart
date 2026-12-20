/// Byte encodings shared by the command builders.
library;

/// An angle in degrees as 2 bytes big-endian, two's complement.
List<int> encodeAngle(int degrees) {
  final v = degrees.clamp(-32768, 32767) & 0xffff;
  return [v >> 8, v & 0xff];
}

/// A distance as 4 bytes big-endian. With [metric] false the value is in feet and bit 31 is set.
/// A negative distance is sent as 0.
List<int> encodeDistance(int metres, {required bool metric}) {
  final positive = metres < 0 ? 0 : metres;
  final v = (metric ? positive : (positive * 3.2808399).round()) & 0x7fffffff;
  return [(v >> 24) | (metric ? 0 : 0x80), (v >> 16) & 0xff, (v >> 8) & 0xff, v & 0xff];
}

/// A 16-bit value as 2 bytes big-endian, clamped to 0..65535.
List<int> encodeUint16(int value) {
  final v = value.clamp(0, 0xffff);
  return [v >> 8, v & 0xff];
}

/// Encodes [text] as ISO-8859-1, at most [max] characters, followed by a 0 when [terminated].
/// Characters outside that set become a question mark.
List<int> encodeText(String text, {int max = 29, bool terminated = true}) {
  final units = text.runes
      .map((rune) => _plainPunctuation[rune] ?? rune)
      .take(max)
      .map((rune) => rune > 0 && rune <= 0xff ? rune : 0x3f);
  return [...units, if (terminated) 0];
}

/// Typographic punctuation, common in street and place names, as its ISO-8859-1 equivalent.
const _plainPunctuation = {
  0x2018: 0x27, 0x2019: 0x27, 0x201c: 0x22, 0x201d: 0x22, // quotes
  0x2010: 0x2d, 0x2013: 0x2d, 0x2014: 0x2d, // hyphen and dashes
  0x2026: 0x2e, 0x00a0: 0x20, 0x202f: 0x20, // ellipsis, non-breaking spaces
};

/// A sound track from (frequency Hz, duration ms) pairs, each note 4 bytes big-endian.
/// Frequency 0 is silence.
List<int> encodeTrack(List<(int, int)> notes) => List.unmodifiable([
  for (final (frequency, duration) in notes) ...[
    ...encodeUint16(frequency),
    ...encodeUint16(duration),
  ],
]);
