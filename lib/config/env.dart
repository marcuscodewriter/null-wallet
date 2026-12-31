import 'package:flutter/foundation.dart';

class EnvConfig {
  static const String heliusApiKey = String.fromEnvironment(
    'HELIUS_API_KEY',
    defaultValue: '',
  );

  static const String jupiterApiKey = String.fromEnvironment(
    'JUPITER_API_KEY',
    defaultValue: '',
  );

  static const String bitqueryApiKey = String.fromEnvironment(
    'BITQUERY_API_KEY',
    defaultValue: '',
  );

  static const String analyticsURL = String.fromEnvironment(
    'ANALYTICS_URL',
    defaultValue: '',
  );

  /// Backend for private balances, Jito bundles and private swaps.
  static const String privacyApiUrl = String.fromEnvironment(
    'PRIVACY_API_URL',
    defaultValue: '',
  );

  static const String bridgeApiUrl = String.fromEnvironment(
    'BRIDGE_API_URL',
    defaultValue: 'https://nulltrace.app/api',
  );

  static const String nullcardApiUrl = String.fromEnvironment(
    'NULLCARD_API_URL',
    defaultValue: 'https://www.nulltrace.app/card',
  );

  static bool get hasKeys => heliusApiKey.isNotEmpty;

  /// Call once at startup to surface missing-key errors early.
  static void validate() {
    if (heliusApiKey.isEmpty) {
      debugPrint(
        '\n╔══════════════════════════════════════════════════════════╗\n'
        '║  HELIUS_API_KEY is empty!                               ║\n'
        '║  Run with:  flutter run --dart-define-from-file=.env    ║\n'
        '╚══════════════════════════════════════════════════════════╝\n',
      );
    }
  }

  static String get heliusRpc =>
      'https://mainnet.helius-rpc.com/?api-key=$heliusApiKey';

  static String get heliusDevnetRpc =>
      'https://devnet.helius-rpc.com/?api-key=$heliusApiKey';

  static String get heliusRestBase => 'https://api.helius.xyz/v0/addresses';

  static String get heliusWalletApi => 'https://api.helius.xyz/v1/wallet';
}
