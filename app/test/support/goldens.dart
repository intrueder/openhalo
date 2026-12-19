import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The folder of golden images, from the environment variable `OPENHALO_GOLDENS`. When it is not
/// set, every screen is still built and pumped, but not compared with a picture.
String? get goldensDir {
  final dir = Platform.environment['OPENHALO_GOLDENS'];
  return dir == null || dir.isEmpty ? null : dir;
}

/// Compares the app on screen with `[goldensDir]/[name].png`, or writes it with
/// `flutter test --update-goldens`. Does nothing without a goldens folder.
Future<void> shootScreen(WidgetTester tester, String name) async {
  final dir = goldensDir;
  if (dir == null) return;
  await expectLater(find.byType(MaterialApp), matchesGoldenFile('$dir/$name.png'));
}
