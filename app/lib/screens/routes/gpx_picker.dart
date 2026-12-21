import 'dart:convert';
import 'dart:typed_data';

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
  final file = await FilePicker.pickFile();
  if (file == null) return null;
  final Uint8List bytes;
  try {
    bytes = await file.readAsBytes();
  } on Object {
    throw GpxException('This file could not be read.');
  }
  return PickedGpx(file.name, utf8.decode(bytes, allowMalformed: true));
}
