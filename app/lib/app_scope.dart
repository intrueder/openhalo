import 'package:flutter/widgets.dart';

import 'halo_controller.dart';
import 'halo_scan.dart';
import 'permissions.dart';
import 'settings.dart';

/// Gives every screen the app's long-lived objects. Read it with `AppScope.of(context)`.
class AppScope extends InheritedWidget {
  const AppScope({
    super.key,
    required this.halo,
    required this.settings,
    required this.scanner,
    required this.permissions,
    this.extras = const {},
    this.links = const {},
    required super.child,
  });

  final HaloController halo;
  final AppSettings settings;
  final HaloScanner scanner;
  final PermissionGate permissions;

  /// Controllers of features that live in their own folders, by type. Read with [get].
  final Map<Type, Object> extras;

  /// Screens of other features, by name, so that a screen can open one without importing it.
  final Map<String, WidgetBuilder> links;

  static AppScope of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppScope>()!;

  /// The feature controller of type [T]; throws when the app was built without it.
  T get<T extends Object>() => extras[T]! as T;

  /// The feature controller of type [T], or null in a test that left it out.
  T? maybe<T extends Object>() => extras[T] as T?;

  bool hasLink(String name) => links.containsKey(name);

  @override
  bool updateShouldNotify(AppScope oldWidget) =>
      halo != oldWidget.halo || settings != oldWidget.settings || scanner != oldWidget.scanner;
}
