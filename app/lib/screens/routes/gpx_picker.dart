import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';

import '../../nav/gpx.dart';

/// A file the rider picked: its name and what is in it.
class PickedGpx {
  const PickedGpx(this.name, this.text);
  final String name;
  final String text;
}

/// Lets the rider pick a file; null when they changed their mind. Tests put a fake in its place.
typedef PickGpx = Future<PickedGpx?> Function();

/// Opens the phone's file browser. Any file can be picked: Android knows no type for GPX, and
/// the library says so when the file is not one.
Future<PickedGpx?> pickGpxFile() async {
  final result = await FilePicker.platform.pickFiles(withData: true);
  final file = result?.files.firstOrNull;
  if (file == null) return null;
  final path = file.path;
  final bytes = file.bytes ?? (path == null ? null : await File(path).readAsBytes());
  if (bytes == null) throw GpxException('This file could not be read.');
  return PickedGpx(file.name, utf8.decode(bytes, allowMalformed: true));
}
