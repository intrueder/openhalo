/// How the rider likes to ride; it shapes the route.
enum RidingStyle {
  /// Bike lanes and quiet streets, on any bike.
  city('Hybrid', useRoads: 0.2, useHills: 0.3, avoidBadSurfaces: 0.5),

  /// The direct way on paved roads, hills included.
  road('Road', useRoads: 0.8, useHills: 0.6, avoidBadSurfaces: 0.9),

  /// Paths and tracks, away from traffic, whatever the surface.
  trails('Mountain', useRoads: 0.1, useHills: 0.8, avoidBadSurfaces: 0);

  const RidingStyle(
    this.bicycleType, {
    required this.useRoads,
    required this.useHills,
    required this.avoidBadSurfaces,
  });

  final String bicycleType;
  final double useRoads;
  final double useHills;
  final double avoidBadSurfaces;

  /// Valhalla's `costing_options.bicycle`.
  Map<String, dynamic> get costing => {
    'bicycle_type': bicycleType,
    'use_roads': useRoads,
    'use_hills': useHills,
    'avoid_bad_surfaces': avoidBadSurfaces,
  };
}
