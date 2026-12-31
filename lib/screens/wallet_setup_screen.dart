import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../services/app_state_provider.dart';
import '../config/theme.dart';
import '../widgets/glass_container.dart';
import '../widgets/gradient_button.dart';
import '../widgets/custom_text_field.dart';
import '../services/notification_service.dart';
import '../widgets/glass_notification.dart';
import '../widgets/custom_loader.dart';
import '../services/biometric_service.dart';

class WalletSetupScreen extends StatelessWidget {
  const WalletSetupScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Stack(
        children: [
          // Animated Background
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [AppTheme.deepSpace, Color(0xFF2D0045)],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
            ),
          ),
          Positioned(
            top: -100,
            right: -100,
            child: Container(
              width: 300,
              height: 300,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppTheme.neonPurple.withValues(alpha: 0.2),
                boxShadow: [
                  BoxShadow(
                    color: AppTheme.neonPurple.withValues(alpha: 0.4),
                    blurRadius: 100,
                    spreadRadius: 20,
                  ),
                ],
              ),
            )
                .animate(
                    onPlay: (controller) => controller.repeat(reverse: true))
                .scale(
                    duration: 3.seconds,
                    begin: const Offset(1, 1),
                    end: const Offset(1.2, 1.2)),
          ),

          // Content
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Spacer(),

                  // Logo & Title
                  GlassContainer(
                    padding: const EdgeInsets.all(20),
                    child: Image.network(
                      'https://cdn.dexscreener.com/cms/images/4c6a29dcbee0894c60a640c6877bf0733426f61f49e82acdf0d772e5154d8b73?width=800&height=800&quality=90',
                      width: 120,
                      height: 120,
                    ),
                  ).animate().fadeIn().scale(),

                  const SizedBox(height: 40),

                  Text(
                    'Null Wallet',
                    style: AppTheme.textTheme.displayLarge?.copyWith(
                      fontSize: 42,
                      color: Colors.white,
                      shadows: [
                        Shadow(
                          color: AppTheme.neonPurple.withValues(alpha: 0.8),
                          blurRadius: 20,
                        ),
                      ],
                    ),
                  ).animate().fadeIn(delay: 300.ms).slideY(begin: 0.2),

                  const SizedBox(height: 16),

                  Text(
                    'Your gateway to the Solana ecosystem.\nSecure, Fast, Private.',
                    textAlign: TextAlign.center,
                    style: AppTheme.textTheme.bodyLarge?.copyWith(
                      color: AppTheme.textGrey,
                      height: 1.5,
                    ),
                  ).animate().fadeIn(delay: 500.ms),

                  const Spacer(),

                  // Buttons
                  Column(
                    children: [
                      GradientButton(
                        text: 'Create New Wallet',
                        icon: Icons.add_circle_outline_rounded,
                        onPressed: () => _createNewWallet(context),
                      ).animate().fadeIn(delay: 700.ms).slideY(begin: 0.2),
                      const SizedBox(height: 16),
                      TextButton(
                        onPressed: () => _importWallet(context),
                        style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 16),
                          minimumSize: const Size(double.infinity, 0),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                            side: const BorderSide(color: AppTheme.glassBorder),
                          ),
                        ),
                        child: const Text(
                          'I already have a wallet',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ).animate().fadeIn(delay: 900.ms).slideY(begin: 0.2),
                    ],
                  ),
                  const SizedBox(height: 20),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _createNewWallet(BuildContext context) async {
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => const Center(
        child: CustomLoader(width: 50, height: 50),
      ),
    );

    final navigator = Navigator.of(context, rootNavigator: true);
    final provider = Provider.of<AppStateProvider>(context, listen: false);

    try {
      await provider.createWallet();
    } finally {
      navigator.pop();
    }

    // if (context.mounted) {
    if (provider.error == null) {
      // Create a wrapper to handle the flow: Seed Phrase -> Biometric Prompt
      _showSeedPhrase(context, provider);
    } else {
      NotificationService.show(provider.error!, type: NotificationType.error);
    }
    // }
  }

  void _importWallet(BuildContext context) async {
    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => const _ImportWalletSheet(),
    );

    if (result == true && context.mounted) {
      _promptForBiometrics(context);
    }
  }

  Future<void> _promptForBiometrics(BuildContext context) async {
    final service = BiometricService();
    if (await service.canCheckBiometrics()) {
      showDialog(
        context: context,
        barrierDismissible: false,
        builder: (context) => AlertDialog(
          backgroundColor: AppTheme.spaceCard,
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
          title: const Row(
            children: [
              Icon(Icons.fingerprint_rounded, color: AppTheme.neonPurple),
              SizedBox(width: 12),
              Text('Secure Wallet', style: TextStyle(color: Colors.white)),
            ],
          ),
          content: const Text(
            'Would you like to enable biometric authentication for faster and more secure access?',
            style: TextStyle(color: AppTheme.textGrey),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child:
                  const Text('No Thanks', style: TextStyle(color: Colors.grey)),
            ),
            GradientButton(
              text: 'Enable',
              width: 100,
              height: 40,
              onPressed: () async {
                await service.setEnabled(true);
                if (context.mounted) Navigator.pop(context);
                NotificationService.show('Biometrics Enabled!',
                    type: NotificationType.success);
              },
            ),
          ],
        ),
      );
    }
  }

  void _showSeedPhrase(BuildContext context, AppStateProvider provider) async {
    final mnemonic = await provider.exportWalletMnemonic();
    if (mnemonic == null || !context.mounted) return;

    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => AlertDialog(
        backgroundColor: AppTheme.spaceCard,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Row(
          children: [
            const Icon(Icons.security_rounded, color: AppTheme.neonPurple),
            const SizedBox(width: 12),
            Text('Secret Recovery Phrase',
                style:
                    AppTheme.textTheme.displayMedium?.copyWith(fontSize: 18)),
          ],
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Write down these 12 words in order and keep them safe. This is the ONLY way to recover your wallet.',
              style: TextStyle(color: Colors.red[300], fontSize: 14),
            ),
            const SizedBox(height: 20),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.black26,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppTheme.glassBorder),
              ),
              child: SelectableText(
                mnemonic,
                style: const TextStyle(
                  fontFamily: 'monospace',
                  color: AppTheme.neonPurple,
                  fontSize: 16,
                  height: 1.5,
                ),
                textAlign: TextAlign.center,
              ),
            ),
          ],
        ),
        actions: [
          GradientButton(
            text: 'I have saved it',
            onPressed: () {
              Navigator.pop(context);
              _promptForBiometrics(context);
            },
          ),
        ],
      ),
    );
  }
}

class _ImportWalletSheet extends StatefulWidget {
  const _ImportWalletSheet();

  @override
  State<_ImportWalletSheet> createState() => _ImportWalletSheetState();
}

class _ImportWalletSheetState extends State<_ImportWalletSheet> {
  final _controller = TextEditingController();
  bool _isLoading = false;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: AppTheme.spaceCard,
        borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
      ),
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom + 24,
        left: 24,
        right: 24,
        top: 24,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Center(
            child: Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: Colors.grey[700],
                borderRadius: BorderRadius.circular(2),
              ),
            ),
          ),
          const SizedBox(height: 24),
          Text(
            'Import Wallet',
            style: AppTheme.textTheme.displayMedium?.copyWith(fontSize: 24),
          ),
          const SizedBox(height: 8),
          const Text(
            'Enter your private key to import an existing wallet.',
            style: TextStyle(color: AppTheme.textGrey),
          ),
          const SizedBox(height: 24),
          CustomTextField(
            controller: _controller,
            hintText: 'Base58 Private Key',
            prefixIcon: Icons.vpn_key_rounded,
          ),
          const SizedBox(height: 24),
          GradientButton(
            text: 'Import Wallet',
            isLoading: _isLoading,
            onPressed: _import,
          ),
        ],
      ),
    );
  }

  void _import() async {
    final privateKey = _controller.text.trim();
    if (privateKey.isEmpty) return;

    setState(() => _isLoading = true);

    final provider = Provider.of<AppStateProvider>(context, listen: false);
    await provider.importWallet(privateKey);

    if (mounted) {
      Navigator.pop(context, true);
    }
    setState(() => _isLoading = false);

    if (provider.error == null) {
      NotificationService.show('Wallet imported successfully!',
          type: NotificationType.success);
    } else {
      NotificationService.show(provider.error!, type: NotificationType.error);
    }
    // }
  }
}
