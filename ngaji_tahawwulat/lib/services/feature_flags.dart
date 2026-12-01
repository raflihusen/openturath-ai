class FeatureFlags {
  static bool get enablePayments => true;
  static bool get enableOfflineVault => true;
  static bool get enableCrossBookSearch => true;
  static Future<void> refresh() async {}
}
