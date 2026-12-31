import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../services/app_state_provider.dart';
import '../config/theme.dart';
import '../services/notification_service.dart';
import '../widgets/glass_notification.dart';
import '../widgets/gradient_button.dart';
import '../services/biometric_service.dart';
import 'wallet_management_screen.dart';

class SettingsScreen extends StatelessWidget {
  const SettingsScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: GestureDetector(
        onTap: () => FocusScope.of(context).unfocus(),
        child: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [AppTheme.deepSpace, Color(0xFF1A1A2E)],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
          ),
          child: SafeArea(
            child: Column(
              children: [
                _buildAppBar(context),
                Expanded(
                  child: Consumer<AppStateProvider>(
                    builder: (context, provider, child) {
                      return ListView(
                        padding: const EdgeInsets.all(20),
                        children: [
                          if (provider.hasWallet) ...[
                            _buildSectionHeader('Wallet'),
                            _buildWalletSection(context, provider),
                            const SizedBox(height: 24),
                            const SizedBox(height: 24),
                          ],
                          // _buildSectionHeader('Analytics'),
                          // _buildAnalyticsSection(context),
                          // const SizedBox(height: 24),
                          _buildSectionHeader('Security'),
                          _buildSecuritySection(context, provider),
                          const SizedBox(height: 24),
                          // _buildSectionHeader('Network'),
                          // _buildNetworkSection(context, provider),
                          // Add Theme section to alter app theme
                          const SizedBox(height: 24),
                          _buildSectionHeader('About'),
                          _buildAboutSection(context),
                          const SizedBox(height: 24),
                          const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 16.0),
                            child: Text(
                              'There is real risk interacting with Decentralized Finance Applications and nothing in this application is financial advise and always exercise caution with your funds',
                              style: TextStyle(
                                color: AppTheme.textGrey,
                                fontSize: 12,
                                fontStyle: FontStyle.italic,
                              ),
                              textAlign: TextAlign.center,
                            ),
                          ),
                          const SizedBox(height: 16),
                          const Center(
                            child: Text(
                              'v1.0.7',
                              style: TextStyle(
                                  color: AppTheme.textGrey, fontSize: 12),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildAppBar(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      child: Row(
        children: [
          IconButton(
            onPressed: () => Navigator.pop(context),
            icon: Container(
              padding: const EdgeInsets.all(8),
              // decoration: BoxDecoration(
              //   color: Colors.white.withValues(alpha: 0.1),
              //   shape: BoxShape.circle,
              //   border: Border.all(color: AppTheme.glassBorder),
              // ),
              child: const Icon(Icons.arrow_back_rounded,
                  color: Colors.white, size: 20),
            ),
          ),
          const SizedBox(width: 16),
          const Text(
            'Settings',
            style: TextStyle(
                color: Colors.white, fontSize: 24, fontWeight: FontWeight.bold),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12, left: 4),
      child: Text(
        title.toUpperCase(),
        style: const TextStyle(
          color: AppTheme.neonPurple,
          fontSize: 12,
          fontWeight: FontWeight.bold,
          letterSpacing: 1.2,
        ),
      ),
    );
  }

  Widget _buildWalletSection(BuildContext context, AppStateProvider provider) {
    final wallet = provider.activeWallet;
    if (wallet == null) return const SizedBox.shrink();

    return Container(
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppTheme.glassBorder),
      ),
      child: Column(
        children: [
          ListTile(
            contentPadding: const EdgeInsets.all(16),
            leading: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                gradient: AppTheme.primaryGradient,
                shape: BoxShape.circle,
                boxShadow: [
                  BoxShadow(
                      color: AppTheme.neonPurple.withValues(alpha: 0.4),
                      blurRadius: 8)
                ],
              ),
              child: const Icon(Icons.account_balance_wallet_rounded,
                  color: Colors.white, size: 24),
            ),
            title: Text(
              wallet['name'] ?? 'Wallet',
              style: const TextStyle(
                  color: Colors.white, fontWeight: FontWeight.bold),
            ),
            subtitle: Text(
              _shortenAddress(wallet['publicKey'] ?? ''),
              style: const TextStyle(
                  color: AppTheme.textGrey, fontFamily: 'monospace'),
            ),
            trailing: IconButton(
              icon: const Icon(Icons.copy_rounded, color: AppTheme.neonPurple),
              onPressed: () {
                Clipboard.setData(
                    ClipboardData(text: wallet['publicKey'] ?? ''));
                NotificationService.show('Address copied!',
                    type: NotificationType.info);
              },
            ),
          ),
          const Divider(height: 1, color: AppTheme.glassBorder),
          _buildSettingsTile(
            icon: Icons.grid_view_rounded,
            title: 'Manage Wallets',
            onTap: () => Navigator.push(
                context,
                MaterialPageRoute(
                    builder: (_) => const WalletManagementScreen())),
          ),
          const Divider(height: 1, color: AppTheme.glassBorder),
          _buildSettingsTile(
            icon: Icons.visibility_off_rounded,
            title: 'Hidden Tokens',
            onTap: () => _showHiddenTokensDialog(context, provider),
          ),
        ],
      ),
    ).animate().fadeIn().slideY();
  }

  Widget _buildSecuritySection(
      BuildContext context, AppStateProvider provider) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppTheme.glassBorder),
      ),
      child: Column(
        children: [
          _buildSettingsTile(
            icon: Icons.password_rounded,
            title: 'Export Private Key',
            isDestructive: true,
            onTap: () => _exportPrivateKey(context, provider),
          ),
          const Divider(height: 1, color: AppTheme.glassBorder),
          const _BiometricSwitch(),
        ],
      ),
    ).animate().fadeIn().slideY(delay: const Duration(milliseconds: 100));
  }

  Widget _buildAboutSection(BuildContext context) {
    final provider = Provider.of<AppStateProvider>(context);
    return Container(
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppTheme.glassBorder),
      ),
      child: Column(
        children: [
          _buildSettingsTile(
            icon: Icons.info_rounded,
            title: 'NullTrace',
            onTap: () {
              provider.navigateToBrowser('https://nulltrace.app');
              Navigator.pop(context);
            },
            trailing:
                const Icon(Icons.open_in_new_rounded, color: AppTheme.textGrey),
          ),
          const Divider(height: 1, color: AppTheme.glassBorder),
          _buildSettingsTile(
            icon: Icons.policy_rounded,
            title: 'Privacy Policy',
            onTap: () => _showPrivacyPolicy(context),
          ),
        ],
      ),
    ).animate().fadeIn().slideY(delay: const Duration(milliseconds: 300));
  }

  void _showPrivacyPolicy(BuildContext context) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        child: Container(
          width: double.maxFinite,
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 1),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: AppTheme.glassBorder),
            boxShadow: [
              BoxShadow(
                color: AppTheme.neonPurple.withValues(alpha: 0.1),
                blurRadius: 10,
                spreadRadius: 1,
              )
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Privacy Policy',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.bold)),
              const SizedBox(height: 16),
              const Flexible(
                child: SingleChildScrollView(
                  child: Text(
                    '''
Null Wallet Privacy Policy

1. Data Collection
We do not collect any personal identifiable information (PII). Null Wallet is a self-custodial wallet application.

2. Private Keys
Your private keys and seed phrases are encrypted and stored locally on your device. We do not have access to your funds or private keys.

3. Blockchain Interactions
Transactions made on the Solana blockchain are public. While Null Wallet provides tools for privacy, on-chain data is immutable and publicly accessible.

4. Third-Party Services
We use Helius for RPC connection and NullTrace for analytics. Please verify their respective privacy policies.

5. Security
You are responsible for securing your device and private keys. We cannot recover lost funds if you lose your private key.
                    ''',
                    style: TextStyle(color: AppTheme.textGrey, height: 1.5),
                  ),
                ),
              ),
              const SizedBox(height: 24),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Close',
                    style: TextStyle(color: AppTheme.neonPurple)),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSettingsTile({
    required IconData icon,
    required String title,
    required VoidCallback onTap,
    bool isDestructive = false,
    Widget? trailing,
  }) {
    return ListTile(
      onTap: onTap,
      leading:
          Icon(icon, color: isDestructive ? Colors.redAccent : Colors.white),
      title: Text(
        title,
        style: TextStyle(
            color: isDestructive ? Colors.redAccent : Colors.white,
            fontSize: 16),
      ),
      trailing: trailing ??
          const Icon(Icons.chevron_right_rounded, color: AppTheme.textGrey),
    );
  }

  void _exportPrivateKey(
      BuildContext context, AppStateProvider provider) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 1),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: AppTheme.glassBorder),
            boxShadow: [
              BoxShadow(
                color: AppTheme.neonPurple.withValues(alpha: 0.1),
                blurRadius: 10,
                spreadRadius: 1,
              )
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.warning_amber_rounded, color: Colors.redAccent),
                  SizedBox(width: 8),
                  Text('Warning',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.bold))
                ],
              ),
              const SizedBox(height: 16),
              const Text(
                'Never share your private key! Anyone with it can access your funds.',
                style: TextStyle(color: AppTheme.textGrey),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  Expanded(
                    child: TextButton(
                      onPressed: () => Navigator.pop(context, false),
                      child: const Text('Cancel',
                          style: TextStyle(color: AppTheme.textGrey)),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: GradientButton(
                      width: double.infinity,
                      text: 'Reveal',
                      onPressed: () => Navigator.pop(context, true),
                      gradient: const LinearGradient(
                          colors: [Colors.red, Colors.orange]),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    if (confirmed == true && context.mounted) {
      bool isAuthenticated = false;
      try {
        final isSupported = await BiometricService().canCheckBiometrics();

        if (isSupported) {
          isAuthenticated = await BiometricService().authenticate(
              localizedReason: 'Authenticate to view your private key');
        } else {
          // Fallback if no biometrics available (or simulator)
          isAuthenticated = true;
        }
      } catch (e) {
        debugPrint('Biometric auth error: $e');
        NotificationService.show('Authentication failed: $e',
            type: NotificationType.error);
        return;
      }

      if (isAuthenticated && context.mounted) {
        final privateKey =
            await provider.exportWalletPrivateKey(provider.activeWallet!['id']);
        if (privateKey != null && context.mounted) {
          _showSecretDialog(context, 'Private Key', privateKey);
        }
      }
    }
  }

  void _showSecretDialog(BuildContext context, String title, String secret) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 1),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: AppTheme.glassBorder),
            boxShadow: [
              BoxShadow(
                color: AppTheme.neonPurple.withValues(alpha: 0.1),
                blurRadius: 10,
                spreadRadius: 1,
              )
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(title,
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.bold)),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.black26,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.glassBorder),
                ),
                child: SelectableText(secret,
                    style: const TextStyle(
                        color: AppTheme.textWhite, fontFamily: 'monospace')),
              ),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  Expanded(
                    child: TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Close',
                          style: TextStyle(color: AppTheme.textGrey)),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: GradientButton(
                      width: double.infinity,
                      text: 'Copy',
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: secret));
                        Navigator.pop(context);
                        NotificationService.show('Copied to clipboard!',
                            type: NotificationType.info);
                      },
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _shortenAddress(String address) {
    if (address.length <= 16) return address;
    return '${address.substring(0, 6)}...${address.substring(address.length - 6)}';
  }

  void _showHiddenTokensDialog(
      BuildContext context, AppStateProvider provider) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        child: Container(
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 1),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: AppTheme.glassBorder),
            boxShadow: [
              BoxShadow(
                color: AppTheme.neonPurple.withValues(alpha: 0.1),
                blurRadius: 10,
                spreadRadius: 1,
              )
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Hidden Tokens',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.bold)),
              const SizedBox(height: 16),
              SizedBox(
                width: double.maxFinite,
                child: Consumer<AppStateProvider>(
                  builder: (context, provider, child) {
                    final hiddenTokens = provider.hiddenTokens;
                    if (hiddenTokens.isEmpty) {
                      return const Padding(
                        padding: EdgeInsets.all(20),
                        child: Text(
                          'No hidden tokens.',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: AppTheme.textGrey),
                        ),
                      );
                    }

                    return ListView.separated(
                      shrinkWrap: true,
                      itemCount: hiddenTokens.length,
                      separatorBuilder: (context, index) =>
                          const Divider(height: 1, color: AppTheme.glassBorder),
                      itemBuilder: (context, index) {
                        final token = hiddenTokens[index];
                        return ListTile(
                          contentPadding: EdgeInsets.zero,
                          leading: CircleAvatar(
                            backgroundColor: Colors.transparent,
                            backgroundImage: token.logoUrl != null
                                ? NetworkImage(token.logoUrl!)
                                : null,
                            child: token.logoUrl == null
                                ? const Icon(Icons.token, color: Colors.white)
                                : null,
                          ),
                          title: Text(token.symbol,
                              style: const TextStyle(color: Colors.white)),
                          subtitle: Text(token.name,
                              style: const TextStyle(color: AppTheme.textGrey)),
                          trailing: IconButton(
                            icon: const Icon(Icons.visibility_rounded,
                                color: AppTheme.neonPurple),
                            onPressed: () {
                              provider.unhideToken(token.mintAddress);
                              NotificationService.show(
                                  '${token.symbol} unhidden',
                                  type: NotificationType.success);
                            },
                          ),
                        );
                      },
                    );
                  },
                ),
              ),
              const SizedBox(height: 16),
              TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('Close',
                      style: TextStyle(color: Colors.grey))),
            ],
          ),
        ),
      ),
    );
  }
}

class _BiometricSwitch extends StatefulWidget {
  const _BiometricSwitch();

  @override
  State<_BiometricSwitch> createState() => _BiometricSwitchState();
}

class _BiometricSwitchState extends State<_BiometricSwitch> {
  bool _enabled = false;
  bool _loading = true;
  bool _available = false;
  int _timeout = 0;
  final TextEditingController _timeoutController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _checkBiometrics();
  }

  @override
  void dispose() {
    _timeoutController.dispose();
    super.dispose();
  }

  Future<void> _checkBiometrics() async {
    // Check if hardware is available
    final available = await BiometricService().canCheckBiometrics();
    if (available) {
      final enabled = await BiometricService().getEnabled();
      final timeout = await BiometricService().getTimeout();
      if (mounted) {
        setState(() {
          _available = true;
          _enabled = enabled;
          _timeout = timeout;
          _timeoutController.text = timeout.toString();
          _loading = false;
        });
      }
    } else {
      if (mounted) {
        setState(() {
          _available = false;
          _loading = false;
        });
      }
    }
  }

  Future<void> _toggle(bool value) async {
    setState(() => _loading = true);
    // If turning off, authenticate first to verify ownership
    if (!value) {
      final auth = await BiometricService().authenticate();
      if (!auth) {
        setState(() => _loading = false);
        return;
      }
    }

    await BiometricService().setEnabled(value);
    if (mounted) {
      setState(() {
        _enabled = value;
        _loading = false;
      });
    }
  }

  Future<void> _updateTimeout(String value) async {
    final int? minutes = int.tryParse(value);
    if (minutes != null && minutes >= 0 && minutes <= 999999) {
      await BiometricService().setTimeout(minutes);
      setState(() => _timeout = minutes);
    } else {
      // Revert if invalid
      _timeoutController.text = _timeout.toString();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_available) return const SizedBox.shrink();

    return Column(
      children: [
        SwitchListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: 16),
          activeThumbColor: AppTheme.neonPurple,
          inactiveTrackColor: Colors.black26,
          secondary: const Icon(Icons.phonelink_lock, color: Colors.white),
          title: const Text('Require pin on open',
              style: TextStyle(color: Colors.white, fontSize: 16)),
          value: _enabled,
          onChanged: _loading ? null : _toggle,
        ),
        if (_enabled)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
            child: Row(
              children: [
                const SizedBox(width: 56), // Align with title
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Require after (minutes)',
                        style:
                            TextStyle(color: AppTheme.textGrey, fontSize: 14),
                      ),
                      const SizedBox(height: 8),
                      // Configure CustomTextField-like appearance
                      Container(
                        decoration: BoxDecoration(
                          color: Colors.black26,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: AppTheme.glassBorder),
                        ),
                        child: TextField(
                          controller: _timeoutController,
                          keyboardType: TextInputType.number,
                          style: const TextStyle(color: Colors.white),
                          decoration: const InputDecoration(
                            border: InputBorder.none,
                            contentPadding:
                                EdgeInsets.symmetric(horizontal: 16),
                            hintText: '0 for always',
                            hintStyle: TextStyle(color: Colors.white30),
                          ),
                          onSubmitted: _updateTimeout,
                          onChanged: (text) {
                            if (int.tryParse(text) != null) {
                              _updateTimeout(text);
                            }
                          },
                        ),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        '0 = Always require pin',
                        style: TextStyle(color: Colors.white30, fontSize: 10),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
