import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../config/theme.dart';
import '../services/app_state_provider.dart';
import '../widgets/animated_counter.dart';
import '../services/notification_service.dart';
import 'glass_notification.dart';

class PortfolioCard extends StatelessWidget {
  final AppStateProvider provider;

  const PortfolioCard({super.key, required this.provider});

  @override
  Widget build(BuildContext context) {
    final formatter = NumberFormat.currency(symbol: '\$', decimalDigits: 2);

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 20),
      height: 220,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF2D0045), Color(0xFF0F0F1F)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: AppTheme.glassBorder),
        boxShadow: [
          BoxShadow(
            color: AppTheme.neonPurple.withValues(alpha: 0.3),
            blurRadius: 30,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Stack(
        children: [
          // Holographic Effect (Simplified)
          Positioned(
            top: -50,
            right: -50,
            child: Container(
              width: 200,
              height: 200,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    AppTheme.neonPurple.withValues(alpha: 0.2),
                    Colors.transparent,
                  ],
                ),
              ),
            ),
          ),

          Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Wallet Name & Network
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Flexible(
                      child: Row(
                        children: [
                          const Icon(Icons.account_balance_wallet_rounded,
                              color: Colors.white70, size: 20),
                          const SizedBox(width: 8),
                          Flexible(
                            child: Text(
                              provider.activeWallet?['name'] ?? 'Wallet',
                              style: AppTheme.textTheme.bodyLarge
                                  ?.copyWith(color: Colors.white70),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: Colors.black26,
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(
                            color: Colors.purpleAccent.withValues(alpha: 0.3)),
                      ),
                      child: Text(
                        provider.networkType.toUpperCase(),
                        style: const TextStyle(
                          color: Colors.purpleAccent,
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),

                const Spacer(),
                const Text(
                  'Total Balance',
                  style: TextStyle(color: AppTheme.textGrey, fontSize: 14),
                ),
                const SizedBox(height: 8),
                // Balance
                Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: provider.isBalanceHidden
                            ? Text(
                                '****',
                                style:
                                    AppTheme.textTheme.displayLarge?.copyWith(
                                  fontSize: 36,
                                  height: 1.0,
                                  color: Colors.white,
                                ),
                              )
                            : FittedBox(
                                fit: BoxFit.scaleDown,
                                alignment: Alignment.centerLeft,
                                child: AnimatedCounter(
                                  value: provider.totalBalance,
                                  duration: const Duration(milliseconds: 666),
                                  formatter: formatter,
                                  style:
                                      AppTheme.textTheme.displayLarge?.copyWith(
                                    fontSize: 36,
                                    height: 1.0,
                                  ),
                                ),
                              ),
                      ),
                      const SizedBox(width: 8),
                      GestureDetector(
                        onTap: () => provider.toggleBalanceVisibility(),
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.1),
                            shape: BoxShape.circle,
                          ),
                          child: Icon(
                            provider.isBalanceHidden
                                ? Icons.visibility_off_rounded
                                : Icons.visibility_rounded,
                            color: Colors.white70,
                            size: 24,
                          ),
                        ),
                      ),
                    ]),

                const Spacer(),

                // Address
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    GestureDetector(
                      onTap: () {
                        Clipboard.setData(
                            ClipboardData(text: provider.activeAddress ?? ''));
                        NotificationService.show('Address copied to clipboard',
                            type: NotificationType.success);
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.05),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              _shortenAddress(provider.activeAddress ?? ''),
                              style: const TextStyle(
                                color: Colors.white70,
                                fontFamily: 'monospace',
                                fontSize: 12,
                              ),
                            ),
                            const SizedBox(width: 8),
                            const Icon(Icons.copy_rounded,
                                color: Colors.white54, size: 14),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    GestureDetector(
                      onTap: () async {
                        if (provider.activeAddress != null) {
                          final url =
                              'https://solscan.io/account/${provider.activeAddress}';
                          Navigator.popUntil(context, (route) => route.isFirst);
                          provider.navigateToBrowser(url);
                        }
                      },
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: AppTheme.neonPurple.withValues(alpha: 0.15),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                              color:
                                  AppTheme.neonPurple.withValues(alpha: 0.3)),
                        ),
                        child: const Icon(Icons.open_in_new_rounded,
                            color: AppTheme.neonPurple, size: 16),
                      ),
                    ),
                    // const Expanded(child: SizedBox(width: 8)),
                    // GestureDetector(
                    //   onTap: () async {
                    //     provider.setTabIndex(
                    //         1); // Switch to Vault (Move Balance) tab
                    //   },
                    //   child: Container(
                    //     padding: const EdgeInsets.symmetric(
                    //         horizontal: 12, vertical: 8),
                    //     decoration: BoxDecoration(
                    //       color: Colors.white.withValues(alpha: 0.05),
                    //       borderRadius: BorderRadius.circular(12),
                    //     ),
                    //     child: Row(
                    //       mainAxisSize: MainAxisSize.min,
                    //       children: [
                    //         Text(
                    //           'Vault',
                    //           style: AppTheme.textTheme.bodyMedium
                    //               ?.copyWith(color: Colors.white70),
                    //         ),
                    //         const SizedBox(width: 8),
                    //         const Icon(Icons.shield_sharp,
                    //             color: Colors.white54, size: 14),
                    //       ],
                    //     ),
                    //   ),
                    // ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  String _shortenAddress(String address) {
    if (address.length <= 12) return address;
    return '${address.substring(0, 6)}...${address.substring(address.length - 6)}';
  }
}
