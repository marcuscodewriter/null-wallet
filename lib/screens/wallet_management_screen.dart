import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:null_wallet/services/biometric_service.dart';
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
import 'package:local_auth/local_auth.dart';

class WalletManagementScreen extends StatefulWidget {
  const WalletManagementScreen({super.key});

  @override
  State<WalletManagementScreen> createState() => _WalletManagementScreenState();
}

class _WalletManagementScreenState extends State<WalletManagementScreen> {
  final LocalAuthentication auth = LocalAuthentication();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: Text('Manage Wallets',
            style: AppTheme.textTheme.displayMedium?.copyWith(fontSize: 20)),
        leading: IconButton(
          icon:
              const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [AppTheme.deepSpace, Color(0xFF1A1A2E)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: SafeArea(
          child: Consumer<AppStateProvider>(
            builder: (context, provider, child) {
              final wallets = provider.walletsList;
              final activeWallet = provider.activeWallet;

              return Column(
                children: [
                  // Action Buttons
                  Padding(
                    padding: const EdgeInsets.all(20),
                    child: Row(
                      children: [
                        Expanded(
                          child: GradientButton(
                            text: 'Create New',
                            isGlass: true,
                            icon: Icons.add_circle_outline_rounded,
                            onPressed: () => _showCreateWalletDialog(context),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: GradientButton(
                            text: 'Import',
                            icon: Icons.download_rounded,
                            isGlass: true,
                            onPressed: () => _showImportWalletDialog(context),
                          ),
                        ),
                      ],
                    ),
                  ),

                  // Wallets List
                  Expanded(
                    child: wallets.isEmpty
                        ? _buildEmptyState()
                        : ReorderableListView.builder(
                            padding: const EdgeInsets.symmetric(horizontal: 20),
                            itemCount: wallets.length,
                            proxyDecorator: (child, index, animation) {
                              return AnimatedBuilder(
                                key: ValueKey(wallets[index]['id']),
                                animation: animation,
                                builder: (BuildContext context, Widget? child) {
                                  return Material(
                                    color: Colors.transparent,
                                    child: child,
                                  );
                                },
                                child: child,
                              );
                            },
                            onReorder: (oldIndex, newIndex) {
                              provider.reorderWallets(oldIndex, newIndex);
                            },
                            itemBuilder: (context, index) {
                              final wallet = wallets[index];
                              final isActive =
                                  activeWallet?['id'] == wallet['id'];
                              return Container(
                                margin: const EdgeInsets.only(bottom: 12),
                                decoration: BoxDecoration(
                                  color: AppTheme.spaceCard,
                                  borderRadius: BorderRadius.circular(16),
                                  border: Border.all(
                                      color: isActive
                                          ? AppTheme.neonPurple
                                          : AppTheme.glassBorder),
                                  boxShadow: isActive
                                      ? [
                                          BoxShadow(
                                            color: AppTheme.neonPurple
                                                .withValues(alpha: 0.3),
                                            blurRadius: 8,
                                            spreadRadius: 1,
                                          ),
                                        ]
                                      : null,
                                ),
                                child: ListTile(
                                  key: ValueKey('${wallet['id']}-tile'),
                                  contentPadding: const EdgeInsets.all(12),
                                  leading: Container(
                                    padding: const EdgeInsets.all(10),
                                    decoration: BoxDecoration(
                                      shape: BoxShape.circle,
                                      gradient: AppTheme.primaryGradient,
                                      boxShadow: [
                                        BoxShadow(
                                          color: AppTheme.neonPurple
                                              .withValues(alpha: 0.3),
                                          blurRadius: 8,
                                        ),
                                      ],
                                    ),
                                    child: const Icon(
                                      Icons.account_balance_wallet_rounded,
                                      color: Colors.white,
                                      size: 24,
                                    ),
                                  ),
                                  title: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Expanded(
                                            child: Text(
                                              wallet['name'] ?? 'Wallet',
                                              style: AppTheme
                                                  .textTheme.bodyLarge
                                                  ?.copyWith(
                                                fontWeight: FontWeight.bold,
                                                color: Colors.white,
                                              ),
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 4),
                                      const SizedBox(height: 4),
                                      GestureDetector(
                                        onTap: () {
                                          if (wallet['publicKey'] != null) {
                                            Clipboard.setData(ClipboardData(
                                                text: wallet['publicKey']));
                                            NotificationService.show(
                                                'Address copied to clipboard',
                                                type: NotificationType.info);
                                          }
                                        },
                                        child: Text(
                                          _formatAddress(
                                              wallet['publicKey'] ?? ''),
                                          style: const TextStyle(
                                            color: AppTheme.textGrey,
                                            fontFamily: 'monospace',
                                            fontSize: 12,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  trailing: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                        icon: const Icon(Icons.vpn_key_rounded,
                                            color: AppTheme.textGrey, size: 20),
                                        onPressed: () =>
                                            _exportPrivateKey(context, wallet),
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.edit_rounded,
                                            color: AppTheme.textGrey, size: 20),
                                        onPressed: () =>
                                            _showRenameDialog(context, wallet),
                                      ),
                                      IconButton(
                                        icon: const Icon(Icons.delete_rounded,
                                            color: Colors.red, size: 20),
                                        onPressed: () => _confirmDelete(
                                            context, wallet, index),
                                      ),
                                      ReorderableDragStartListener(
                                        index: index,
                                        child: const Padding(
                                          padding: EdgeInsets.only(left: 8),
                                          child: Icon(Icons.drag_handle_rounded,
                                              color: AppTheme.textGrey),
                                        ),
                                      ),
                                    ],
                                  ),
                                  onTap: isActive
                                      ? null
                                      : () => _switchWallet(context, index),
                                ),
                              )
                                  .animate(key: ValueKey(wallet['id']))
                                  .animate(key: ValueKey(wallet['id']));
                              // Removed fadeIn/slideX to prevent re-animation on reorder
                            },
                          ),
                  ),
                ],
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            Icons.account_balance_wallet_outlined,
            size: 80,
            color: AppTheme.textGrey.withValues(alpha: 0.3),
          ),
          const SizedBox(height: 24),
          Text(
            'No wallets found',
            style: AppTheme.textTheme.displayMedium
                ?.copyWith(color: AppTheme.textGrey),
          ),
          const SizedBox(height: 8),
          Text(
            'Create or import a wallet to get started',
            style: AppTheme.textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }

  void _showCreateWalletDialog(BuildContext context) {
    final nameController = TextEditingController();
    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss',
      pageBuilder: (context, animation, secondaryAnimation) => Center(
        child: ScaleTransition(
          scale: CurvedAnimation(parent: animation, curve: Curves.easeOutBack),
          child: Dialog(
            backgroundColor: Colors.transparent,
            child: GlassContainer(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Create New Wallet',
                      style: AppTheme.textTheme.displayMedium
                          ?.copyWith(fontSize: 20)),
                  const SizedBox(height: 24),
                  CustomTextField(
                    controller: nameController,
                    hintText: 'Wallet Name (optional)',
                    prefixIcon: Icons.edit_rounded,
                  ),
                  const SizedBox(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Cancel',
                            style: TextStyle(color: AppTheme.textGrey)),
                      ),
                      const SizedBox(width: 16),
                      GradientButton(
                        width: 100,
                        text: 'Create',
                        onPressed: () async {
                          Navigator.pop(context);
                          final provider = Provider.of<AppStateProvider>(
                              context,
                              listen: false);

                          // Show loading
                          showDialog(
                            context: context,
                            barrierDismissible: false,
                            builder: (context) => const Center(
                              child: CustomLoader(width: 50, height: 50),
                            ),
                          );

                          final navigator =
                              Navigator.of(context, rootNavigator: true);

                          try {
                            await provider.createWallet(
                              name: nameController.text.trim().isEmpty
                                  ? null
                                  : nameController.text.trim(),
                            );
                          } finally {
                            navigator.pop();
                          }

                          if (provider.error == null) {
                            NotificationService.show(
                                'Wallet created successfully!',
                                type: NotificationType.success);
                          }
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _showImportWalletDialog(BuildContext context) {
    final keyController = TextEditingController();
    final nameController =
        TextEditingController(); // Define nameController here

    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss',
      pageBuilder: (context, animation, secondaryAnimation) => Center(
        child: ScaleTransition(
          scale: CurvedAnimation(parent: animation, curve: Curves.easeOutBack),
          child: Dialog(
            backgroundColor: Colors.transparent,
            child: GlassContainer(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text('Import Wallet',
                      style: AppTheme.textTheme.displayMedium
                          ?.copyWith(fontSize: 20)),
                  const SizedBox(height: 24),
                  CustomTextField(
                    controller: keyController,
                    hintText: 'Base58 Private Key',
                    prefixIcon: Icons.vpn_key_rounded,
                  ),
                  const SizedBox(height: 16),
                  CustomTextField(
                    controller: nameController,
                    hintText: 'Wallet Name (optional)',
                    prefixIcon: Icons.edit_rounded,
                  ),
                  const SizedBox(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      TextButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Cancel',
                            style: TextStyle(color: AppTheme.textGrey)),
                      ),
                      const SizedBox(width: 16),
                      GradientButton(
                        width: 100,
                        text: 'Import',
                        isGlass: true,
                        onPressed: () async {
                          if (keyController.text.trim().isEmpty) return;

                          Navigator.pop(context);
                          final provider = Provider.of<AppStateProvider>(
                              context,
                              listen: false);

                          showDialog(
                            context: context,
                            barrierDismissible: false,
                            builder: (context) => const Center(
                              child: CustomLoader(width: 50, height: 50),
                            ),
                          );

                          try {
                            await provider.importWallet(
                              keyController.text.trim(),
                              name: nameController.text.trim().isEmpty
                                  ? null
                                  : nameController.text.trim(),
                            );
                          } finally {
                            if (context.mounted) Navigator.pop(context);
                          }
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  void _switchWallet(BuildContext context, int index) async {
    final provider = Provider.of<AppStateProvider>(context, listen: false);
    await provider.switchWallet(index);
  }

  void _showRenameDialog(BuildContext context, Map<String, dynamic> wallet) {
    final nameController = TextEditingController(text: wallet['name']);

    showDialog(
      context: context,
      builder: (context) => Dialog(
        backgroundColor:
            Colors.transparent, // Use transparent for GlassContainer
        child: GlassContainer(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Manage Wallet',
                  style:
                      AppTheme.textTheme.displayMedium?.copyWith(fontSize: 20)),
              const SizedBox(height: 24),
              CustomTextField(
                controller: nameController,
                hintText: 'Wallet Name',
                prefixIcon: Icons.edit_rounded,
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  Expanded(
                    child: TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancel',
                          style: TextStyle(color: AppTheme.textGrey)),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: GradientButton(
                      text: 'Save',
                      onPressed: () async {
                        if (nameController.text.trim().isEmpty) return;
                        Navigator.pop(context);
                        final provider = Provider.of<AppStateProvider>(context,
                            listen: false);
                        await provider.renameWallet(
                            wallet['id'], nameController.text.trim());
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

  void _confirmDelete(
      BuildContext context, Map<String, dynamic> wallet, int index) {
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
              const Icon(Icons.warning_amber_rounded,
                  color: Colors.red, size: 48),
              const SizedBox(height: 16),
              Text('Delete Wallet',
                  style:
                      AppTheme.textTheme.displayMedium?.copyWith(fontSize: 20)),
              const SizedBox(height: 12),
              Text(
                'Are you sure you want to delete "${wallet['name']}"?',
                textAlign: TextAlign.center,
                style: AppTheme.textTheme.bodyMedium,
              ),
              const SizedBox(height: 8),
              const Text(
                'This action cannot be undone. Make sure you have backed up your Private Key!',
                textAlign: TextAlign.center,
                style:
                    TextStyle(color: Colors.red, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 24),
              GradientButton(
                text: 'Export Private Key',
                icon: Icons.vpn_key_rounded,
                isGlass: true,
                onPressed: () {
                  // Navigator.pop(context);
                  _exportPrivateKey(context, wallet);
                },
              ),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  Expanded(
                    child: TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancel',
                          style: TextStyle(color: AppTheme.textGrey)),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: TextButton(
                      onPressed: () async {
                        // Biometric Check
                        // final authenticated = await _authenticate();
                        // if (!authenticated) return;
                        bool authenticated = false;
                        try {
                          final isSupported =
                              await BiometricService().canCheckBiometrics();

                          if (isSupported) {
                            authenticated = await BiometricService()
                                .authenticate(
                                    localizedReason:
                                        'Authenticate to view your private key');
                          } else {
                            // Fallback if no biometrics available (or simulator)
                            authenticated = true;
                          }
                        } catch (e) {
                          debugPrint('Biometric auth error: $e');
                          NotificationService.show('Authentication failed: $e',
                              type: NotificationType.error);
                          return;
                        }

                        if (!authenticated || !context.mounted) return;

                        if (context.mounted) {
                          Navigator.pop(context);
                        }
                        final provider = Provider.of<AppStateProvider>(context,
                            listen: false);
                        await provider.deleteWallet(index);
                        // }
                      },
                      child: const Text('Delete',
                          style: TextStyle(color: Colors.red)),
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

  void _exportPrivateKey(
      BuildContext context, Map<String, dynamic> wallet) async {
    // Biometric Check
    // final authenticated = await _authenticate();
    bool authenticated = false;
    try {
      final isSupported = await BiometricService().canCheckBiometrics();

      if (isSupported) {
        authenticated = await BiometricService().authenticate(
            localizedReason: 'Authenticate to view your private key');
      } else {
        // Fallback if no biometrics available (or simulator)
        authenticated = true;
      }
    } catch (e) {
      debugPrint('Biometric auth error: $e');
      NotificationService.show('Authentication failed: $e',
          type: NotificationType.error);
      return;
    }

    if (!authenticated || !context.mounted) return;

    final provider = Provider.of<AppStateProvider>(context, listen: false);
    final privateKey = await provider.exportWalletPrivateKey(wallet['id']);

    if (privateKey == null || !context.mounted) return;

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
              Row(
                children: [
                  const Icon(Icons.vpn_key_rounded, color: AppTheme.neonPurple),
                  const SizedBox(width: 12),
                  Text('Private Key',
                      style: AppTheme.textTheme.displayMedium
                          ?.copyWith(fontSize: 20)),
                ],
              ),
              const SizedBox(height: 16),
              Text(
                'Never share your private key with anyone!',
                style: TextStyle(
                    color: Colors.red[400], fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppTheme.glassBorder),
                ),
                child: SelectableText(
                  privateKey,
                  style: const TextStyle(
                    fontFamily: 'monospace',
                    color: Colors.white,
                    fontSize: 14,
                  ),
                ),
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
                      icon: Icons.copy_rounded,
                      onPressed: () {
                        Clipboard.setData(ClipboardData(text: privateKey));
                        Navigator.pop(context);
                        NotificationService.show('Copied to clipboard',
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

  // Widget _buildEmptyState() {
  //   return Center(
  //     child: Column(
  //       mainAxisSize: MainAxisSize.min,
  //       children: [
  //         Icon(Icons.account_balance_wallet_outlined,
  //             size: 64, color: AppTheme.textGrey.withValues(alpha: 0.5)),
  //         const SizedBox(height: 16),
  //         Text(
  //           'No wallets found',
  //           style: TextStyle(
  //               color: AppTheme.textGrey.withValues(alpha: 0.5), fontSize: 18),
  //         ),
  //         const SizedBox(height: 8),
  //         Text(
  //           'Create or import a wallet to get started',
  //           style: TextStyle(color: AppTheme.textGrey.withValues(alpha: 0.3)),
  //         ),
  //       ],
  //     ),
  //   );
  // }

  String _formatAddress(String address) {
    if (address.length <= 12) return address;
    return '${address.substring(0, 6)}...${address.substring(address.length - 6)}';
  }
}
