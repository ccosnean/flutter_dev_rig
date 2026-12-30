import 'dart:async';
import 'dart:convert';
import 'dart:math';

import '../capture/capture_sanitizer.dart';
import '../mock/response_mock.dart';
import '../model/body_preview.dart';
import '../model/network_event.dart';
import '../model/network_recording.dart';
import '../model/snapshots.dart';

/// Retention bounds. Byte accounting is an estimate, not a Dart heap limit.
final class SessionLimits {
  SessionLimits({
    this.maxRecords = 500,
    this.maxBodyPreviewBytes = 256 * 1024,
    this.maxRetainedBytes = 16 * 1024 * 1024,
  }) {
    if (maxRecords < 1 || maxRetainedBytes < 1) {
      throw ArgumentError('Record and byte budgets must be positive.');
    }
    if (maxBodyPreviewBytes < 0 ||
        maxBodyPreviewBytes > BodyPreview.hardLimitBytes) {
      throw ArgumentError('Body preview limit must be between 0 and 1 MiB.');
    }
  }

  final int maxRecords;
  final int maxBodyPreviewBytes;
  final int maxRetainedBytes;
}

/// Read-only session contract for presentations and derived views.
abstract interface class NetworkSessionView {
  NetworkSessionInfo get info;
  List<CapturedOperation> get records;
  bool get captureEnabled;
  bool get isClosed;
  int get retainedBytes;

  /// Coalesced invalidations. Read [records] to get the current state.
  Stream<void> get changes;
}

/// Bounded in-memory store with a configurable capture policy. No I/O or framework.
///
/// Recording is opt-in. Pausing stops new records; accepted pending records can
/// complete. Model constructors themselves remain structural value objects.
final class NetworkSession implements NetworkSessionView {
  NetworkSession({
    this._captureEnabled = false,
    SessionLimits? limits,
    String? sessionId,
    DateTime Function()? clock,
    RedactionPolicy? redactionPolicy,
  }) : limits = limits ?? SessionLimits(),
       _clock = clock ?? DateTime.now {
    final startedAt = _clock().toUtc();
    sanitizer = CaptureSanitizer(
      policy: redactionPolicy,
      maxBodyBytes: this.limits.maxBodyPreviewBytes,
    );
    info = NetworkSessionInfo(
      id: sessionId ?? _newSessionId(startedAt),
      startedAtUtc: startedAt,
    );
  }

  static String _newSessionId(DateTime now) {
    final random = Random.secure();
    final suffix = List.generate(
      4,
      (_) => random.nextInt(0x100000000).toRadixString(16).padLeft(8, '0'),
    ).join();
    return 'session-${now.microsecondsSinceEpoch}-$suffix';
  }

  @override
  late final NetworkSessionInfo info;
  final SessionLimits limits;
  late final CaptureSanitizer sanitizer;

  /// Responses to give instead of sending requests. Clearing the records keeps
  /// them, and changes to them are part of [changes].
  late final mocks = ResponseMocks(onChanged: _notify);
  final DateTime Function() _clock;
  final _entries = <String, _StoredOperation>{};
  final _changes = StreamController<void>.broadcast();
  bool _captureEnabled;
  var _closed = false;
  var _notificationScheduled = false;
  var _sequence = 0;
  var _retainedBytes = 0;

  @override
  List<CapturedOperation> get records =>
      List.unmodifiable(_entries.values.map((entry) => entry.operation));

  @override
  bool get captureEnabled => _captureEnabled && !_closed;

  @override
  bool get isClosed => _closed;

  @override
  int get retainedBytes => _retainedBytes;

  @override
  Stream<void> get changes => _changes.stream;

  /// Starts a record and returns its stable ID, or null if disabled/too large.
  /// Evicted or cleared IDs are never reused during this session.
  String? startRequest(
    RequestSnapshot request, {
    String captureSource = 'manual',
    OutcomeOrigin origin = OutcomeOrigin.network,
  }) {
    if (!captureEnabled) return null;
    final sequence = ++_sequence;
    final id = '${info.id}/op-$sequence';
    final startedAt = _clock().toUtc();
    final operation = CapturedOperation(
      id: id,
      sessionId: info.id,
      sequence: sequence,
      status: TrafficStatus.pending,
      request: sanitizer.request(request),
      startedAtUtc: startedAt,
      attempts: [
        AttemptSnapshot(
          id: '$id/attempt-1',
          operationId: id,
          startedAtUtc: startedAt,
          origin: origin,
        ),
      ],
      captureSource: sanitizer.text(captureSource),
    );
    final entry = _StoredOperation(operation, Stopwatch()..start());
    if (entry.bytes > limits.maxRetainedBytes) return null;
    _entries[id] = entry;
    _retainedBytes += entry.bytes;
    _enforceLimits();
    _notify();
    return id;
  }

  /// Completes once, retaining received HTTP responses even on failure.
  ///
  /// A 500 response can succeed at the transport level or be classified as a
  /// response failure by the caller. Status is never inferred from the code.
  /// [elapsed] can supply a transport-measured duration. Otherwise a monotonic
  /// stopwatch is used; wall-clock changes do not alter elapsed time.
  /// Returns false for missing/terminal/closed records or oversized outcomes.
  bool completeRequest(
    String id, {
    ResponseSnapshot? response,
    FailureSnapshot? failure,
    Duration? elapsed,
  }) {
    if (_closed) return false;
    final previous = _entries[id];
    if (previous == null ||
        previous.operation.status != TrafficStatus.pending) {
      return false;
    }
    if (response == null && failure == null) {
      throw ArgumentError('Completion requires a response or failure.');
    }
    final old = previous.operation;
    final duration = elapsed ?? previous.timer!.elapsed;
    final operation = CapturedOperation(
      id: old.id,
      sessionId: old.sessionId,
      sequence: old.sequence,
      status: failure == null
          ? TrafficStatus.succeeded
          : failure.category == FailureCategory.cancelled
          ? TrafficStatus.cancelled
          : TrafficStatus.failed,
      request: old.request,
      deliveredResponse: response == null ? null : sanitizer.response(response),
      failure: failure == null ? null : sanitizer.failure(failure),
      startedAtUtc: old.startedAtUtc,
      endedAtUtc: _clock().toUtc(),
      elapsed: duration,
      attempts: [
        AttemptSnapshot(
          id: old.attempts.single.id,
          operationId: id,
          startedAtUtc: old.startedAtUtc,
          elapsed: duration,
          origin: old.attempts.single.origin,
          statusCode: response?.statusCode,
          failureCategory: failure?.category,
        ),
      ],
      captureSource: old.captureSource,
    );
    final entry = _StoredOperation(operation, null);
    previous.timer?.stop();
    _retainedBytes -= previous.bytes;
    if (entry.bytes > limits.maxRetainedBytes) {
      _entries.remove(id);
      _notify();
      return false;
    }
    _entries[id] = entry;
    _retainedBytes += entry.bytes;
    _enforceLimits();
    _notify();
    return _entries.containsKey(id);
  }

  void _enforceLimits() {
    while (_entries.length > limits.maxRecords ||
        _retainedBytes > limits.maxRetainedBytes) {
      final entry = _entries.remove(_entries.keys.first)!;
      entry.timer?.stop();
      _retainedBytes -= entry.bytes;
    }
  }

  void pauseCapture() {
    if (_closed || !_captureEnabled) return;
    _captureEnabled = false;
    _notify();
  }

  void resumeCapture() {
    if (_closed || _captureEnabled) return;
    _captureEnabled = true;
    _notify();
  }

  void clear() {
    if (_closed || _entries.isEmpty) return;
    _clearEntries();
    _notify();
  }

  void _clearEntries() {
    for (final entry in _entries.values) {
      entry.timer?.stop();
    }
    _entries.clear();
    _retainedBytes = 0;
  }

  NetworkRecording snapshot() =>
      NetworkRecording(session: info, records: records);

  /// Clears retained data and closes notifications. Safe to call repeatedly.
  /// Already returned immutable snapshots remain owned by their readers.
  void close() {
    if (_closed) return;
    _closed = true;
    _captureEnabled = false;
    _clearEntries();
    mocks.close();
    unawaited(_changes.close());
  }

  void _notify() {
    if (_closed || _notificationScheduled) return;
    _notificationScheduled = true;
    scheduleMicrotask(() {
      _notificationScheduled = false;
      if (!_closed) _changes.add(null);
    });
  }
}

final class _StoredOperation {
  _StoredOperation(this.operation, this.timer)
    : bytes = 1024 + 2 * utf8.encode(jsonEncode(operation.toJson())).length;

  final CapturedOperation operation;
  final Stopwatch? timer;
  final int bytes;
}
