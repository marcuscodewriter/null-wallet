import 'package:intl/intl.dart';

class AppFormatters {
  static String formatConfirmationNumber(double value) {
    if (value >= 1) {
      // For large numbers: 2 decimal places max, comma separated
      final formatter = NumberFormat("#,##0.##", "en_US");
      return formatter.format(value);
    } else {
      // For small numbers: 3 decimal places max
      final formatter = NumberFormat("0.###", "en_US");
      return formatter.format(value);
    }
  }

  static String formatBridgeAmount(String value) {
    // Keep existing logic if needed, or use generic
    return value;
  }
}
