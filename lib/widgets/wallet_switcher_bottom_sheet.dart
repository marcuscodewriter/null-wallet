import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../services/app_state_provider.dart';
import '../config/theme.dart';
import '../screens/wallet_management_screen.dart';
import 'custom_modal.dart';
import '../services/notification_service.dart';
import 'glass_notification.dart';

class WalletSwitcherBottomSheet extends StatelessWidget {
  const WalletSwitcherBottomSheet({super.key});

  static void show(BuildContext context) {
    CustomModal.show(
      context: context,
      child: const WalletSwitcherBottomSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AppStateProvider>(
      builder: (context, provider, child) {
        final wallets = provider.walletsList;
        final activeWallet = provider.activeWallet;

        return CustomModalContainer(
          maxHeight: MediaQuery.of(context).size.height * 0.75,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Header
              CustomModalHeader(
                icon: Icons.account_balance_wallet_rounded,
                title: 'Switch Wallet',
                onClose: () => Navigator.pop(context),
                trailing: TextButton.icon(
                  onPressed: () {
                    Navigator.pop(context);
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => const WalletManagementScreen(),
                      ),
                    );
                  },
                  icon: const Icon(Icons.settings_rounded, size: 18),
                  label: const Text('Manage'),
                  style: TextButton.styleFrom(
                    foregroundColor: AppTheme.neonCyan,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                  ),
                ),
              ),
              const CustomModalDivider(),
              // Wallets list
              Flexible(
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: wallets.length,
                  padding:
                      const EdgeInsets.symmetric(vertical: 12, horizontal: 16),
                  itemBuilder: (context, index) {
                    final wallet = wallets[index];
                    final isActive = activeWallet?['id'] == wallet['id'];

                    return _WalletItem(
                      wallet: wallet,
                      isActive: isActive,
                      onTap: () async {
                        if (!isActive) {
                          await provider.switchWallet(index);
                          if (context.mounted) {
                            Navigator.pop(context);
                          }
                          NotificationService.show(
                              'Switched to ${wallet['name']}',
                              type: NotificationType.success);
                          // }
                        }
                      },
                    );
                  },
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  }
}

class _WalletItem extends StatelessWidget {
  final Map<String, dynamic> wallet;
  final bool isActive;
  final VoidCallback onTap;

  const _WalletItem({
    required this.wallet,
    required this.isActive,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      decoration: BoxDecoration(
        color: isActive
            ? AppTheme.neonCyan.withValues(alpha: 0.1)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isActive
              ? AppTheme.neonCyan
              : (isDark
                  ? AppTheme.glassBorder
                  : Colors.grey.withValues(alpha: 0.2)),
          width: isActive ? 2 : 1,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          onTap: isActive ? null : onTap,
          borderRadius: BorderRadius.circular(20),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                // Wallet icon
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    gradient: isActive
                        ? LinearGradient(
                            colors: AppTheme.primaryGradient.colors,
                          )
                        : null,
                    color: isActive
                        ? null
                        : (isDark
                            ? AppTheme.spaceCard
                            : Colors.grey.withValues(alpha: 0.1)),
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    Icons.account_balance_wallet_rounded,
                    color: isActive
                        ? Colors.white
                        : (isDark ? Colors.grey[400] : Colors.grey[600]),
                    size: 26,
                  ),
                ),
                const SizedBox(width: 16),
                // Wallet info
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        wallet['name'] ?? 'Wallet',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight:
                              isActive ? FontWeight.bold : FontWeight.w600,
                          color: isActive
                              ? AppTheme.neonCyan
                              : (isDark ? Colors.white : Colors.black87),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        _formatAddress(wallet['publicKey'] ?? ''),
                        style: TextStyle(
                          fontSize: 13,
                          color: Colors.grey[600],
                          fontFamily: 'monospace',
                        ),
                      ),
                    ],
                  ),
                ),
                // Active badge or chevron
                if (isActive)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        colors: AppTheme.primaryGradient.colors,
                      ),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Text(
                      'ACTIVE',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                        letterSpacing: 0.5,
                      ),
                    ),
                  )
                else
                  Icon(
                    Icons.chevron_right_rounded,
                    color: Colors.grey[400],
                    size: 24,
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _formatAddress(String address) {
    if (address.length <= 12) return address;
    return '${address.substring(0, 8)}...${address.substring(address.length - 8)}';
  }
}
