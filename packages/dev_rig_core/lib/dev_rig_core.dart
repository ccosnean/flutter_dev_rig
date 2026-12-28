/// Pure Dart base shared by the Dev Rig packages.
///
/// Sessions apply the selected capture policy before retention. Structural model constructors are
/// also available for trusted data and portable wire decoding.
library;

export 'src/capture/capture_sanitizer.dart';
export 'src/export/formatters.dart';
export 'src/model/body_preview.dart';
export 'src/model/network_event.dart';
export 'src/model/network_recording.dart';
export 'src/model/snapshots.dart';
export 'src/product.dart';
export 'src/store/network_session.dart';
