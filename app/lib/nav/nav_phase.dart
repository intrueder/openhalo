enum NavPhase {
  /// Nothing chosen: search, recents, the map.
  idle,

  /// Waiting for the network or for a first position.
  working,

  /// The search or the route did not get through. [NavController.retry] tries again, and so
  /// does a timer; with a [NavController.destination], compass mode works meanwhile.
  offline,

  /// A pin was dropped on the map: route there, or compass there.
  pinned,

  /// Routes to the destination are on show.
  preview,
  riding,

  /// At the destination; the ride is over and counted.
  arrived,

  /// The numbers of the ride that just ended.
  summary,
}

/// Where a ride on a saved route begins.
enum GpxStart {
  /// Lead to the first point of the route, then follow it.
  rideToStart,

  /// Follow the route from the nearest point of it.
  fromHere,
}
