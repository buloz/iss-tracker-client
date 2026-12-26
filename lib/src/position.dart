import 'gen/iss/v1/position.pb.dart' as pb;

class Position {
  const Position({
    required this.latitude,
    required this.longitude,
    required this.altitudeKm,
    required this.velocityKph,
    required this.visibility,
    required this.timestamp,
  });

  /// Convert protobuf message received from server.
  ///
  /// Throws [FormatException] if timestamp is missing.
  factory Position.fromProto(pb.Position msg) {
    if (!msg.hasTimestamp()) {
      throw const FormatException('missing timestamp');
    }
    return Position(
      latitude: msg.latitude,
      longitude: msg.longitude,
      altitudeKm: msg.altitudeKm,
      velocityKph: msg.velocityKph,
      visibility: msg.visibility,
      timestamp: msg.timestamp.toDateTime(),
    );
  }

  final double latitude;
  final double longitude;
  final double altitudeKm;
  final double velocityKph;
  final String visibility;
  final DateTime timestamp;

  @override
  String toString() =>
      'lat=${latitude.toStringAsFixed(4)} lon=${longitude.toStringAsFixed(4)} '
      'alt=${altitudeKm.toStringAsFixed(1)}km '
      'speed=${velocityKph.toStringAsFixed(0)}km/h '
      'visibility=$visibility at=${timestamp.toUtc().toIso8601String()}';
}
