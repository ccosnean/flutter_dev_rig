import 'package:flutter/material.dart';
import 'package:flutter_dev_rig/src/core/core.dart';

import '../analysis/analysis.dart';

String elapsedLabel(Duration? elapsed) => elapsed == null
    ? 'In flight'
    : elapsed.inMilliseconds >= 1000
    ? '${(elapsed.inMicroseconds / 1000000).toStringAsFixed(2)} s'
    : '${elapsed.inMilliseconds} ms';
String statusLabel(CapturedOperation record) =>
    record.status == TrafficStatus.pending
    ? 'Pending'
    : record.status == TrafficStatus.cancelled
    ? 'Cancelled'
    : switch (record.deliveredResponse?.statusCode) {
        final code? => record.isMocked ? 'Mock $code' : '$code',
        null => 'No response',
      };
Color statusColor(BuildContext context, CapturedOperation record) {
  if (record.status == TrafficStatus.failed ||
      (record.deliveredResponse?.statusCode ?? 0) >= 400) {
    return Theme.of(context).colorScheme.error;
  }
  if (record.status == TrafficStatus.pending ||
      record.status == TrafficStatus.cancelled) {
    return Theme.of(context).colorScheme.tertiary;
  }
  return Theme.of(context).brightness == Brightness.dark
      ? const Color(0xff78dcc0)
      : const Color(0xff08765c);
}

String statusFilterLabel(StatusFilter status) => switch (status) {
  StatusFilter.success => '2xx',
  StatusFilter.redirect => '3xx',
  StatusFilter.clientError => '4xx',
  StatusFilter.serverError => '5xx',
  StatusFilter.pending => 'Pending',
  StatusFilter.transportError => 'No response',
  StatusFilter.cancelled => 'Cancelled',
};

String durationLabel(Duration duration) => duration.inMilliseconds < 1000
    ? '${duration.inMilliseconds} ms'
    : '${duration.inSeconds} s';

String viewLabel(TrafficView view) => switch (view) {
  TrafficView.timeline => 'Timeline',
  TrafficView.endpoints => 'Endpoints',
  TrafficView.paths => 'Paths',
};

IconData viewIcon(TrafficView view) => switch (view) {
  TrafficView.timeline => Icons.schedule,
  TrafficView.endpoints => Icons.view_agenda_outlined,
  TrafficView.paths => Icons.account_tree_outlined,
};
