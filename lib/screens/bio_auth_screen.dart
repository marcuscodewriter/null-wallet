import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../config/theme.dart';
import '../services/biometric_service.dart';
import '../widgets/gradient_button.dart';
import 'home_screen.dart';

class BioAuthScreen extends StatefulWidget {
  final bool isResume;
  final bool isCover;

  const BioAuthScreen({
    super.key,
    this.isResume = false,
    this.isCover = false,
  });

  @override
  State<BioAuthScreen> createState() => _BioAuthScreenState();
}

class _BioAuthScreenState extends State<BioAuthScreen>
    with WidgetsBindingObserver {
  bool _isAuthenticating = false;
  String _status = 'Locked';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    BiometricService().isAuthScreenVisible = true;

    // If it's just a cover, don't auth immediately. Wait for resume.
    if (!widget.isCover) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _authenticate());
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    BiometricService().isAuthScreenVisible = false;
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && widget.isCover) {
      _checkSessionAndAuth();
    }
  }

  Future<void> _checkSessionAndAuth() async {
    final isValid = await BiometricService().isSessionValid();
    if (isValid) {
      if (mounted && Navigator.canPop(context)) {
        Navigator.of(context).pop();
      }
    }
    // Do NOT auto-trigger auth here. If invalid, let the user tap the button.
    // This prevents loops when user cancels the system dialog (which triggers resume).
  }

  Future<void> _authenticate() async {
    if (!(await BiometricService().getEnabled())) {
      if (mounted && Navigator.canPop(context)) {
        Navigator.of(context).pop();
      }
    }

    if (_status == 'Unlocked') return;

    setState(() => _isAuthenticating = true);

    final authenticated = await BiometricService()
        .authenticate(localizedReason: 'Authenticate to view your private key');

    if (authenticated && mounted) {
      setState(() => _status = 'Unlocked');

      setState(() => _status = 'Unlocked');

      if (widget.isResume || widget.isCover) {
        if (Navigator.canPop(context)) {
          Navigator.of(context).pop();
        }
      } else {
        // Navigate to Home
        Navigator.of(context).pushReplacement(
          MaterialPageRoute(builder: (_) => const HomeScreen()),
        );
      }
    } else {
      if (mounted) {
        setState(() {
          _isAuthenticating = false;
          _status = 'Authentication Failed';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    // Prevent back navigation if it's a resume screen
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: AppTheme.deepSpace,
        body: Container(
          width: double.infinity,
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [AppTheme.deepSpace, Color(0xFF1A1A2E)],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(
                Icons.lock_outline_rounded,
                size: 80,
                color: AppTheme.neonPurple,
              )
                  .animate(
                      onPlay: (controller) => controller.repeat(reverse: true))
                  .scale(begin: const Offset(1, 1), end: const Offset(1.1, 1.1))
                  .boxShadow(
                      // color: AppTheme.neonPurple.withValues(alpha: 0.5),
                      // blur: 20,
                      // spread: 5,
                      ),
              const SizedBox(height: 40),
              Text(
                'Null Wallet Locked',
                style: AppTheme.textTheme.displayMedium,
              ),
              const SizedBox(height: 16),
              if (!_isAuthenticating)
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 40),
                  child: GradientButton(
                    text: 'Unlock Wallet',
                    icon: Icons.key_rounded,
                    onPressed: _authenticate,
                  ),
                )
              else
                const CircularProgressIndicator(color: AppTheme.neonPurple),
              const SizedBox(height: 20),
              if (!_isAuthenticating && _status != 'Locked')
                Text(
                  'Tap to try again',
                  style:
                      TextStyle(color: Colors.redAccent.withValues(alpha: 0.8)),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
