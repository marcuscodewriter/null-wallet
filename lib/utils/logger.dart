import 'package:flutter/foundation.dart';

void logDebug(String message) {
  if (kDebugMode) {
    debugPrint(message);
  }
}

void logError(String message, [Object? error, StackTrace? stack]) {
  if (kDebugMode) {
    debugPrint('[ERROR] $message');
    if (error != null) debugPrint('  $error');
    if (stack != null) debugPrint('  $stack');
  }
}
