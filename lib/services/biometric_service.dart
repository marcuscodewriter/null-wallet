import 'package:local_auth/local_auth.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../utils/logger.dart';

class BiometricService {
  static final BiometricService _instance = BiometricService._internal();
  factory BiometricService() => _instance;
  BiometricService._internal();

  final LocalAuthentication _auth = LocalAuthentication();
  static const String _authEnabledKey = 'biometric_auth_enabled';
  static const String _authTimeoutKey = 'biometric_auth_timeout_minutes';

  DateTime? _lastAuthenticatedTime;
  DateTime? get lastAuthenticatedTime => _lastAuthenticatedTime;

  bool _isAuthenticating = false;
  bool get isAuthenticating => _isAuthenticating;

  /// Authenticate the user.
  /// Returns `true` if authentication is successful, `false` otherwise.
  Future<bool> authenticate({
    String localizedReason = 'Unlock wallet',
  }) async {
    if (_isAuthenticating) return false; // Prevent overlapping requests
    _isAuthenticating = true;
    try {
      final isAvailable = await _auth.isDeviceSupported();

      if (isAvailable) {
        final authenticated = await _auth.authenticate(
          localizedReason: localizedReason,
          options: const AuthenticationOptions(
            stickyAuth: true,
            biometricOnly: false,
          ),
        );

        if (authenticated) {
          _lastAuthenticatedTime = DateTime.now();
        }

        _isAuthenticating = false;
        return authenticated;
      } else {
        _isAuthenticating = false;
        return false;
      }
    } catch (e) {
      logError('Biometric authentication error: $e');
      _isAuthenticating = false;
      return false;
    }
  }

  /// Check if biometric hardware is available and configured
  Future<bool> canCheckBiometrics() async {
    try {
      return await _auth.isDeviceSupported();
    } catch (e) {
      logError('Error checking biometrics: $e');
      return false;
    }
  }

  /// Check if biometric authentication is enabled in user settings
  Future<bool> getEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_authEnabledKey) ?? false;
  }

  /// Set the biometric authentication preference
  Future<void> setEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_authEnabledKey, enabled);
  }

  bool _isAuthScreenVisible = false;
  bool get isAuthScreenVisible => _isAuthScreenVisible;
  set isAuthScreenVisible(bool value) => _isAuthScreenVisible = value;

  /// Get the configured timeout in minutes (default 0)
  Future<int> getTimeout() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_authTimeoutKey) ?? 0;
  }

  /// Set the timeout in minutes
  Future<void> setTimeout(int minutes) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_authTimeoutKey, minutes);
    logDebug('Biometric timeout set to $minutes minutes');
  }

  /// Check if the session is valid based on the timeout
  Future<bool> isSessionValid() async {
    // If not enabled, session is always valid (no auth needed)
    if (!(await getEnabled())) return true;

    // If never authenticated, invalid
    if (_lastAuthenticatedTime == null) return false;

    final timeoutMinutes = await getTimeout();
    // If timeout is 0, always require auth (unless we want a tiny grace period for glitches, but that's handled in main.dart)
    if (timeoutMinutes == 0) return false;

    final diff = DateTime.now().difference(_lastAuthenticatedTime!);
    return diff.inMinutes < timeoutMinutes;
  }
}
