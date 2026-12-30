import 'snapshots.dart';

enum TrafficProtocol { http }

enum TrafficStatus { pending, succeeded, failed, cancelled }

/// Where an outcome came from: a server, or a mock that replaced it.
enum OutcomeOrigin { network, mock }

DateTime _utc(DateTime value) => value.toUtc();

/// One concrete transport attempt, separate from the logical operation.
final class AttemptSnapshot {
  AttemptSnapshot({
    required this.id,
    required this.operationId,
    required DateTime startedAtUtc,
    this.elapsed,
    this.origin = OutcomeOrigin.network,
    this.statusCode,
    this.failureCategory,
  }) : startedAtUtc = _utc(startedAtUtc) {
    if (id.isEmpty || operationId.isEmpty) {
      throw ArgumentError('Attempt and operation IDs cannot be empty.');
    }
    if (elapsed != null && elapsed!.isNegative) {
      throw ArgumentError('Elapsed duration cannot be negative.');
    }
    if (statusCode != null && (statusCode! < 100 || statusCode! > 599)) {
      throw ArgumentError('Invalid attempt HTTP status.');
    }
  }

  final String id;
  final String operationId;
  final DateTime startedAtUtc;
  final Duration? elapsed;
  final OutcomeOrigin origin;
  final int? statusCode;
  final FailureCategory? failureCategory;

  Map<String, Object?> toJson() => {
    'attemptId': id,
    'operationId': operationId,
    'startedAt': startedAtUtc.toIso8601String(),
    if (elapsed != null) 'elapsedUs': elapsed!.inMicroseconds,
    'origin': origin.name,
    if (statusCode != null) 'statusCode': statusCode,
    if (failureCategory != null) 'failureCategory': failureCategory!.name,
  };

  factory AttemptSnapshot.fromJson(Map<String, Object?> json) =>
      AttemptSnapshot(
        id: json['attemptId'] as String,
        operationId: json['operationId'] as String,
        startedAtUtc: DateTime.parse(json['startedAt'] as String),
        elapsed: json['elapsedUs'] == null
            ? null
            : Duration(microseconds: json['elapsedUs'] as int),
        origin: OutcomeOrigin.values.byName(json['origin'] as String),
        statusCode: json['statusCode'] as int?,
        failureCategory: json['failureCategory'] == null
            ? null
            : FailureCategory.values.byName(json['failureCategory'] as String),
      );
}

/// A single logical operation. All nested collections are immutable copies.
final class CapturedOperation {
  CapturedOperation({
    required this.id,
    required this.sessionId,
    required this.sequence,
    required this.status,
    required this.request,
    required DateTime startedAtUtc,
    required List<AttemptSnapshot> attempts,
    this.protocol = TrafficProtocol.http,
    this.deliveredResponse,
    this.failure,
    DateTime? endedAtUtc,
    this.elapsed,
    this.captureSource = 'manual',
  }) : startedAtUtc = _utc(startedAtUtc),
       endedAtUtc = endedAtUtc?.toUtc(),
       attempts = List.unmodifiable(attempts) {
    if (id.isEmpty || sessionId.isEmpty || sequence < 1) {
      throw ArgumentError('Nonempty IDs and a positive sequence are required.');
    }
    if (attempts.isEmpty ||
        attempts.any((attempt) => attempt.operationId != id) ||
        attempts.map((attempt) => attempt.id).toSet().length !=
            attempts.length) {
      throw ArgumentError(
        'Attempts must be unique and belong to the operation.',
      );
    }
    if (elapsed != null && elapsed!.isNegative) {
      throw ArgumentError('Elapsed duration cannot be negative.');
    }
    if (status == TrafficStatus.pending) {
      if (endedAtUtc != null ||
          elapsed != null ||
          deliveredResponse != null ||
          failure != null) {
        throw ArgumentError(
          'Pending operations cannot have terminal outcomes.',
        );
      }
    } else {
      if (endedAtUtc == null || elapsed == null) {
        throw ArgumentError(
          'Completed operations need an end time and duration.',
        );
      }
      if (status == TrafficStatus.succeeded &&
          (deliveredResponse == null || failure != null)) {
        throw ArgumentError('Success requires a response and no failure.');
      }
      if ((status == TrafficStatus.failed ||
              status == TrafficStatus.cancelled) &&
          failure == null) {
        throw ArgumentError('Failed or cancelled operations need a failure.');
      }
      if ((status == TrafficStatus.cancelled) !=
          (failure?.category == FailureCategory.cancelled)) {
        throw ArgumentError('Cancellation state and failure must agree.');
      }
      if (failure?.category == FailureCategory.response &&
          deliveredResponse == null) {
        throw ArgumentError('Response failures must preserve the response.');
      }
    }
  }

  final String id;
  final String sessionId;
  final int sequence;
  final TrafficProtocol protocol;
  final TrafficStatus status;
  final RequestSnapshot request;
  final ResponseSnapshot? deliveredResponse;
  final FailureSnapshot? failure;
  final DateTime startedAtUtc;
  final DateTime? endedAtUtc;
  final Duration? elapsed;
  final List<AttemptSnapshot> attempts;
  final String captureSource;

  /// Whether a mock answered it, so that nothing was sent.
  bool get isMocked => attempts.last.origin == OutcomeOrigin.mock;

  Map<String, Object?> toJson() => {
    'operationId': id,
    'sessionId': sessionId,
    'sequence': sequence,
    'protocol': protocol.name,
    'state': status.name,
    'request': request.toJson(),
    if (deliveredResponse != null) 'delivered': deliveredResponse!.toJson(),
    if (failure != null) 'failure': failure!.toJson(),
    'startedAt': startedAtUtc.toIso8601String(),
    if (endedAtUtc != null) 'endedAt': endedAtUtc!.toIso8601String(),
    if (elapsed != null) 'elapsedUs': elapsed!.inMicroseconds,
    'attempts': [for (final attempt in attempts) attempt.toJson()],
    'captureSource': captureSource,
  };

  factory CapturedOperation.fromJson(
    Map<String, Object?> json,
  ) => CapturedOperation(
    id: json['operationId'] as String,
    sessionId: json['sessionId'] as String,
    sequence: json['sequence'] as int,
    protocol: TrafficProtocol.values.byName(json['protocol'] as String),
    status: TrafficStatus.values.byName(json['state'] as String),
    request: RequestSnapshot.fromJson(json['request'] as Map<String, Object?>),
    deliveredResponse: json['delivered'] == null
        ? null
        : ResponseSnapshot.fromJson(json['delivered'] as Map<String, Object?>),
    failure: json['failure'] == null
        ? null
        : FailureSnapshot.fromJson(json['failure'] as Map<String, Object?>),
    startedAtUtc: DateTime.parse(json['startedAt'] as String),
    endedAtUtc: json['endedAt'] == null
        ? null
        : DateTime.parse(json['endedAt'] as String),
    elapsed: json['elapsedUs'] == null
        ? null
        : Duration(microseconds: json['elapsedUs'] as int),
    attempts: [
      for (final attempt in json['attempts'] as List<Object?>)
        AttemptSnapshot.fromJson(attempt as Map<String, Object?>),
    ],
    captureSource: json['captureSource'] as String,
  );
}
