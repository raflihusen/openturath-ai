import 'package:flutter/foundation.dart';

class TelemetryService {
  TelemetryService._();
  static final TelemetryService instance = TelemetryService._();

  void init() {}

  Future<void> reportError(
    Object error,
    StackTrace stackTrace, {
    String? context,
    String severity = 'error',
    Map<String, dynamic>? extra,
  }) async {
    debugPrint('[NgajiTahawwulat][$severity][$context] $error $extra');
  }
}
