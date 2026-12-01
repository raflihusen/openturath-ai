import 'package:flutter/foundation.dart';

class DiagnosticReportService {
  static Future<bool> sendReport({String? note}) async {
    debugPrint('[Diagnostics] Report queued locally: $note');
    return true;
  }
}
