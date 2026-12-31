import 'dart:async';
import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'services/app_state_provider.dart';
import 'services/app_update_service.dart';
import 'services/js_service.dart';
import 'services/nullcard_service.dart';
import 'screens/home_screen.dart';
import 'screens/splash_screen.dart';
import 'screens/disclaimer_screen.dart';
import 'config/theme.dart';
import 'config/env.dart';
import 'services/biometric_service.dart';
import 'screens/bio_auth_screen.dart';
import 'services/wallet_connect_service.dart';

final GlobalKey<NavigatorState> navigatorKey = GlobalKey<NavigatorState>();
final GlobalKey<ScaffoldMessengerState> scaffoldMessengerKey =
    GlobalKey<ScaffoldMessengerState>();

// ── Screenshot staging mode ──
// Set to true, hot-restart on simulator, take your App Store screenshots,
// then set back to false before building a release.
const bool kScreenshotMode = false;

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  EnvConfig.validate();

  AppStateProvider.screenshotMode = kScreenshotMode;

  if (kReleaseMode) {
    debugPrint = (String? message, {int? wrapWidth}) {};
  }

  FlutterError.onError = (details) {
    if (kDebugMode) {
      FlutterError.presentError(details);
    }
  };

  if (Platform.isAndroid) {
    SystemChrome.setSystemUIOverlayStyle(const SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: Brightness.light,
      systemNavigationBarColor: Colors.black,
      systemNavigationBarIconBrightness: Brightness.light,
    ));
  }

  if (kReleaseMode) {
    runZonedGuarded(
      () => runApp(const MyApp()),
      (error, stack) {},
    );
  } else {
    runApp(const MyApp());
  }
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MultiProvider(
      providers: [
        ChangeNotifierProvider(create: (_) => AppStateProvider()),
        ChangeNotifierProvider(create: (_) => NullCardService()),
      ],
      child: Selector<AppStateProvider, ThemeMode>(
        selector: (context, provider) => provider.themeMode,
        builder: (context, themeMode, child) {
          return MaterialApp(
            navigatorKey: navigatorKey,
            scaffoldMessengerKey: scaffoldMessengerKey,
            title: 'Null Wallet',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.darkTheme, // Cyber/Space theme is dark only for now
            darkTheme: AppTheme.darkTheme,
            themeMode: themeMode,
            home: const AppInitializer(),
            builder: (context, child) {
              return LifecycleWatcher(child: JsBridgeWidget(child: child!));
            },
          );
        },
      ),
    );
  }
}

class AppInitializer extends StatefulWidget {
  const AppInitializer({super.key});

  @override
  State<AppInitializer> createState() => _AppInitializerState();
}

class _AppInitializerState extends State<AppInitializer> {
  bool _initialized = false;
  bool _disclaimerAccepted = false;
  bool _requireAuth = false;

  @override
  void initState() {
    super.initState();
    if (kScreenshotMode) {
      _initialized = true;
      _disclaimerAccepted = true;
      _requireAuth = false;
    }
  }

  void _onInitializationComplete() async {
    final prefs = await SharedPreferences.getInstance();
    final accepted = prefs.getBool('disclaimer_accepted') ?? false;
    final bioEnabled = await BiometricService().getEnabled();

    // Initialize WalletConnect
    try {
      await WalletConnectService().initialize();
    } catch (e) {
      debugPrint("Error initializing WalletConnect: $e");
    }

    // if (mounted) {
    setState(() {
      _disclaimerAccepted = accepted;
      _requireAuth = bioEnabled;
      _initialized = true;
    });
    // }
  }

  void _onDisclaimerAccepted() {
    setState(() {
      _disclaimerAccepted = true;
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_initialized) {
      return SplashScreen(
        onInitializationComplete: _onInitializationComplete,
      );
    }

    if (!_disclaimerAccepted) {
      return DisclaimerScreen(onAccepted: _onDisclaimerAccepted);
    }

    if (_requireAuth) {
      // If auth is required, show the BioAuthScreen.
      // It handles authentication and navigation to HomeScreen on success.
      return const BioAuthScreen();
    }

    return const HomeScreen();
  }
}

class LifecycleWatcher extends StatefulWidget {
  final Widget child;
  const LifecycleWatcher({super.key, required this.child});

  @override
  State<LifecycleWatcher> createState() => _LifecycleWatcherState();
}

class _LifecycleWatcherState extends State<LifecycleWatcher>
    with WidgetsBindingObserver {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (kScreenshotMode) return;
    if (state == AppLifecycleState.resumed) {
      _checkSecurity();
    } else if (state == AppLifecycleState.inactive) {
      _showPrivacyCover();
    }
  }

  Future<void> _showPrivacyCover() async {
    if (AppUpdateService.isInstalling) return;
    if (BiometricService().isAuthScreenVisible ||
        BiometricService().isAuthenticating) {
      return;
    }

    navigatorKey.currentState?.push(
      PageRouteBuilder(
        pageBuilder: (context, animation, secondaryAnimation) =>
            const BioAuthScreen(isCover: true),
        transitionDuration: Duration.zero,
        reverseTransitionDuration: Duration.zero,
      ),
    );
  }

  Future<void> _checkSecurity() async {
    if (AppUpdateService.isInstalling) return;
    if (BiometricService().isAuthScreenVisible ||
        BiometricService().isAuthenticating) {
      return;
    }

    // Check for valid session (includes timeout and enabled check)
    if (await BiometricService().isSessionValid()) return;

    // Grace period check: if we just authenticated recently (e.g. < 2s), don't show specific prompt again.
    // This prevents loops where the system auth dialog dismissal triggers a 'resumed' event.
    final lastAuth = BiometricService().lastAuthenticatedTime;
    if (lastAuth != null &&
        DateTime.now().difference(lastAuth) < const Duration(seconds: 5)) {
      return;
    }

    // Double check enabled state explicitly before pushing (though isSessionValid handles it,
    // we want to be sure we are pushing because it's REQUIRED)
    final enabled = await BiometricService().getEnabled();
    if (enabled) {
      // Important to use the global navigator key since we are in the builder
      navigatorKey.currentState?.push(
        MaterialPageRoute(
          builder: (_) => const BioAuthScreen(isResume: true),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return widget.child;
  }
}
