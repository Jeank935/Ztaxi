import 'dart:math' as math;

// Ztaxi shows no price: in Zamora drivers charge their usual fixed fares,
// agreed with the passenger, not a taximeter or an app estimate.

String formatDistance(int meters) =>
    meters < 1000 ? '$meters m' : '${(meters / 1000).toStringAsFixed(1)} km';

String formatDuration(int seconds) =>
    '${math.max(1, (seconds / 60).round())} min';
