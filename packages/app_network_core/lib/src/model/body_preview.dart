import 'dart:convert';

/// Describes the original body, even when its content is unavailable.
enum BodyKind { json, text, form, multipart, binary, unknown }

/// A bounded captured body representation, never a transport object.
///
/// JSON is retained as text once, not also as a mutable decoded tree. This type
/// does not redact content; sessions apply their selected capture policy.
final class BodyPreview {
  BodyPreview({
    required this.kind,
    this.text,
    this.originalSizeBytes,
    this.unavailableReason,
    this.isRedacted = false,
    this.isTruncated = false,
  }) {
    if (originalSizeBytes != null && originalSizeBytes! < 0) {
      throw ArgumentError('Body size must be non-negative.');
    }
    if (text != null && unavailableReason != null) {
      throw ArgumentError('An unavailable body cannot also contain text.');
    }
    if (text == null && unavailableReason == null) {
      throw ArgumentError('A body needs text or an unavailable reason.');
    }
    if (text != null && utf8.encode(text!).length > hardLimitBytes) {
      throw ArgumentError('Body preview exceeds the 1 MiB hard limit.');
    }
  }

  static const hardLimitBytes = 1024 * 1024;

  final BodyKind kind;
  final String? text;
  final int? originalSizeBytes;
  final String? unavailableReason;
  final bool isRedacted;
  final bool isTruncated;

  /// Omits an oversized preview instead of retaining partial, invalid JSON.
  BodyPreview limitedTo(int maxBytes) {
    if (maxBytes < 0 || maxBytes > hardLimitBytes) {
      throw ArgumentError('Preview limit must be between 0 and 1 MiB.');
    }
    if (text == null || utf8.encode(text!).length <= maxBytes) return this;
    return BodyPreview(
      kind: kind,
      originalSizeBytes: originalSizeBytes,
      unavailableReason: 'Preview exceeds the configured byte limit.',
      isRedacted: isRedacted,
      isTruncated: true,
    );
  }

  Map<String, Object?> toJson() => {
    'kind': kind.name,
    if (text != null) 'text': text,
    if (originalSizeBytes != null) 'originalSizeBytes': originalSizeBytes,
    if (unavailableReason != null) 'unavailableReason': unavailableReason,
    'isRedacted': isRedacted,
    'isTruncated': isTruncated,
  };

  factory BodyPreview.fromJson(Map<String, Object?> json) => BodyPreview(
    kind: BodyKind.values.byName(json['kind'] as String),
    text: json['text'] as String?,
    originalSizeBytes: json['originalSizeBytes'] as int?,
    unavailableReason: json['unavailableReason'] as String?,
    isRedacted: json['isRedacted'] as bool? ?? false,
    isTruncated: json['isTruncated'] as bool? ?? false,
  );
}
