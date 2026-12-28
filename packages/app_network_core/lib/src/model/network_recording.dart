import '../product.dart';
import 'network_event.dart';

/// Stable identity and wall-clock start time of an in-memory session.
final class NetworkSessionInfo {
  NetworkSessionInfo({required this.id, required DateTime startedAtUtc})
    : startedAtUtc = startedAtUtc.toUtc() {
    if (id.isEmpty) throw ArgumentError('Session ID cannot be empty.');
  }

  final String id;
  final DateTime startedAtUtc;

  Map<String, Object?> toJson() => {
    'sessionId': id,
    'startedAt': startedAtUtc.toIso8601String(),
  };

  factory NetworkSessionInfo.fromJson(Map<String, Object?> json) =>
      NetworkSessionInfo(
        id: json['sessionId'] as String,
        startedAtUtc: DateTime.parse(json['startedAt'] as String),
      );
}

/// A portable, immutable snapshot, not an automatic privacy-safe export.
/// Use exportRecording with the desired policy for clipboard/export output.
final class NetworkRecording {
  NetworkRecording({
    required this.session,
    required List<CapturedOperation> records,
  }) : records = List.unmodifiable(records) {
    final ids = <String>{};
    var lastSequence = 0;
    for (final record in records) {
      if (record.sessionId != session.id ||
          !ids.add(record.id) ||
          record.sequence <= lastSequence) {
        throw ArgumentError(
          'Records must belong to the session and be ordered uniquely.',
        );
      }
      lastSequence = record.sequence;
    }
  }

  final NetworkSessionInfo session;
  final List<CapturedOperation> records;

  Map<String, Object?> toJson() => {
    'schemaVersion': appNetworkSchemaVersion,
    'session': session.toJson(),
    'records': [for (final record in records) record.toJson()],
  };

  /// Ignores additive unknown fields; rejects unknown versions and invalid data.
  /// Failure messages deliberately omit input values.
  factory NetworkRecording.fromJson(Map<String, Object?> json) {
    if (json['schemaVersion'] is! int ||
        json['schemaVersion'] != appNetworkSchemaVersion) {
      throw const FormatException('Unsupported AppNetwork schema version.');
    }
    try {
      return NetworkRecording(
        session: NetworkSessionInfo.fromJson(
          json['session'] as Map<String, Object?>,
        ),
        records: [
          for (final record in json['records'] as List<Object?>)
            CapturedOperation.fromJson(record as Map<String, Object?>),
        ],
      );
    } on FormatException {
      throw const FormatException('Invalid AppNetwork recording.');
    } on ArgumentError {
      throw const FormatException('Invalid AppNetwork recording.');
    } on TypeError {
      throw const FormatException('Invalid AppNetwork recording.');
    }
  }
}
