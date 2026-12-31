import 'package:flutter/material.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:provider/provider.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import '../services/app_state_provider.dart';
import '../services/notification_service.dart';
import 'glass_notification.dart';
import 'package:intl/intl.dart';
import '../models/token.dart';
import '../config/theme.dart';
import '../screens/token_details_screen.dart';
import '../screens/send_screen.dart';
import '../screens/burner_screen.dart';
// import 'glass_container.dart'; // Removed unused import

class TokenListItem extends StatelessWidget {
  final Token token;
  final bool isWatchlist;

  const TokenListItem({
    super.key,
    required this.token,
    this.isWatchlist = false,
  });

  String _formatBalance(double balance) {
    if (balance == 0) return '0';

    if (balance >= 1000) {
      return NumberFormat('#,##0', 'en_US').format(balance);
    } else if (balance >= 1) {
      return NumberFormat('#,##0.####', 'en_US').format(balance);
    } else if (balance >= 0.01) {
      return NumberFormat('#,##0.#######', 'en_US').format(balance);
    } else {
      return NumberFormat('#,##0.#########', 'en_US').format(balance);
    }
  }

  String _formatMarketCap(double? marketCap) {
    if (marketCap == null) return '--';
    if (marketCap >= 1000000000) {
      return '\$${(marketCap / 1000000000).toStringAsFixed(1)}B';
    } else if (marketCap >= 1000000) {
      return '\$${(marketCap / 1000000).toStringAsFixed(1)}M';
    } else if (marketCap >= 1000) {
      return '\$${(marketCap / 1000).toStringAsFixed(1)}K';
    }
    return NumberFormat.currency(symbol: '\$', decimalDigits: 0)
        .format(marketCap);
  }

  @override
  Widget build(BuildContext context) {
    final currencyFormatter =
        NumberFormat.currency(symbol: '\$', decimalDigits: 2);
    final provider = Provider.of<AppStateProvider>(context);

    final bool isNFT = !isWatchlist && (token.decimals == 0);

    return RepaintBoundary(
      child: Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: Slidable(
          key: Key(token.mintAddress),
          // enabled: true, // Enabled for all, controlled by panes
          startActionPane: isWatchlist
              ? null // No start actions for watchlist
              : ActionPane(
                  motion: const ScrollMotion(),
                  extentRatio: isNFT ? 0.4 : 0.6,
                  children: [
                    CustomSlidableAction(
                      padding: const EdgeInsets.symmetric(horizontal: 0),
                      onPressed: (_) {
                        Provider.of<AppStateProvider>(context, listen: false)
                            .navigateToVault(token: token);
                      },
                      backgroundColor: Colors.transparent,
                      foregroundColor: AppTheme.neonPurple,
                      child: _buildCircularAction(
                        icon: Icons.shield_rounded,
                        color: AppTheme.neonPurple,
                        label: 'Nullify',
                      ),
                    ),
                    if (!isNFT)
                      CustomSlidableAction(
                        padding: const EdgeInsets.symmetric(horizontal: 0),
                        onPressed: (_) {
                          Provider.of<AppStateProvider>(context, listen: false)
                              .navigateToSwap(from: token);
                        },
                        backgroundColor: Colors.transparent,
                        foregroundColor: AppTheme.neonCyan,
                        child: _buildCircularAction(
                          icon: Icons.swap_horiz_rounded,
                          color: AppTheme.neonCyan,
                          label: 'Swap',
                        ),
                      ),
                    CustomSlidableAction(
                      padding: const EdgeInsets.symmetric(horizontal: 0),
                      onPressed: (_) {
                        Navigator.push(
                          context,
                          MaterialPageRoute(
                            builder: (context) =>
                                SendScreen(preselectedToken: token),
                          ),
                        );
                      },
                      backgroundColor: Colors.transparent,
                      foregroundColor: const Color(0xFF00C853),
                      child: _buildCircularAction(
                        icon: Icons.send_rounded,
                        color: const Color(0xFF00C853),
                        label: 'Send',
                      ),
                    ),
                  ],
                ),
          endActionPane: ActionPane(
            motion: const ScrollMotion(),
            extentRatio: isWatchlist ? 0.25 : 0.7,
            children: [
              if (!isWatchlist)
                CustomSlidableAction(
                  padding: const EdgeInsets.symmetric(horizontal: 0),
                  onPressed: (_) {
                    if (provider.isWatched(token.mintAddress)) {
                      provider.removeFromWatchlist(token.mintAddress);
                      NotificationService.show('Removed from Watchlist',
                          type: NotificationType.info);
                    } else {
                      provider.addToWatchlist(token);
                      NotificationService.show('Added to Watchlist',
                          type: NotificationType.success);
                    }
                  },
                  backgroundColor: Colors.transparent,
                  foregroundColor: provider.isWatched(token.mintAddress)
                      ? Colors.redAccent
                      : AppTheme.neonCyan,
                  child: _buildCircularAction(
                    icon: provider.isWatched(token.mintAddress)
                        ? Icons.bookmark_remove_rounded
                        : Icons.bookmark_add_rounded,
                    color: provider.isWatched(token.mintAddress)
                        ? Colors.deepOrangeAccent
                        : Colors.orangeAccent,
                    label: provider.isWatched(token.mintAddress)
                        ? '- Watchlist'
                        : '+ Watchlist',
                  ),
                ),
              if (!isWatchlist &&
                  token.mintAddress !=
                      'So11111111111111111111111111111111111111112')
                CustomSlidableAction(
                  padding: const EdgeInsets.symmetric(horizontal: 0),
                  onPressed: (_) {
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (context) => BurnerScreen(token: token),
                      ),
                    );
                  },
                  backgroundColor: Colors.transparent,
                  foregroundColor: Colors.deepOrange,
                  child: _buildCircularAction(
                    icon: Icons.local_fire_department_rounded,
                    color: Colors.deepOrange,
                    label: 'Burn',
                  ),
                ),
              CustomSlidableAction(
                padding: const EdgeInsets.symmetric(horizontal: 0),
                onPressed: (_) {
                  if (isWatchlist) {
                    Provider.of<AppStateProvider>(context, listen: false)
                        .removeFromWatchlist(token.mintAddress);
                  } else {
                    Provider.of<AppStateProvider>(context, listen: false)
                        .hideToken(token.mintAddress);
                  }
                },
                backgroundColor: Colors.transparent,
                foregroundColor: Colors.red,
                child: _buildCircularAction(
                  icon: isWatchlist
                      ? Icons.delete_outline_rounded
                      : Icons.visibility_off_rounded,
                  color: Colors.red,
                  label: isWatchlist ? 'Remove' : 'Hide',
                ),
              ),
            ],
          ),
          child: InkWell(
            onTap: () {
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => TokenDetailsScreen(token: token),
                ),
              );
            },
            borderRadius: BorderRadius.circular(16),
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppTheme.spaceCard,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppTheme.glassBorder),
              ),
              child: Row(
                children: [
                  _buildTokenIcon(),
                  const SizedBox(width: 16),
                  // Left Column: Name & Balance info
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          token.mintAddress ==
                                  'So11111111111111111111111111111111111111112'
                              ? 'SOL'
                              : token.name,
                          style: AppTheme.textTheme.bodyLarge?.copyWith(
                            fontWeight: FontWeight.bold,
                            color: Colors.white,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 4),
                        if (isNFT)
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 6, vertical: 2),
                            decoration: BoxDecoration(
                              color: AppTheme.neonPurple.withValues(alpha: 0.2),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: const Text(
                              'NFT',
                              style: TextStyle(
                                color: AppTheme.neonPurple,
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          )
                        else if (isWatchlist)
                          Text(
                            token.symbol,
                            style: AppTheme.textTheme.bodyMedium?.copyWith(
                              color: AppTheme.textGrey,
                              fontSize: 13,
                            ),
                          )
                        else
                          _buildBalanceContent(
                              provider.tokenFilter, provider.isBalanceHidden),
                      ],
                    ),
                  ),
                  // Right Column: Value & Change
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        provider.isBalanceHidden
                            ? '***'
                            : isWatchlist
                                ? _formatMarketCap(token.marketCap)
                                : currencyFormatter.format(token.valueUsd),
                        style: AppTheme.textTheme.bodyLarge?.copyWith(
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                        ),
                      ),
                      // if (token.priceUsd != null)
                      // const SizedBox(height: 4),
                      // Text(
                      //   token.priceUsd < 0.01
                      //       ? "\$${token.priceUsd.toStringAsFixed(9).replaceAll(RegExp(r'0*$'), '').replaceAll(RegExp(r'\.$'), '')}"
                      //       : NumberFormat.currency(
                      //               symbol: '\$', decimalDigits: 2)
                      //           .format(token.priceUsd),
                      //   style: const TextStyle(
                      //     color: Colors.grey,
                      //     fontSize: 12,
                      //     fontWeight: FontWeight.w600,
                      //   ),
                      // ),
                      const SizedBox(height: 4),
                      if (token.priceChange24h != null)
                        Text(
                          '${token.priceChange24h! >= 0 ? '+' : ''}${token.priceChange24h!.toStringAsFixed(2)}%',
                          style: TextStyle(
                            color: token.priceChange24h! >= 0
                                ? const Color(0xFF00C853)
                                : const Color(0xFFD32F2F),
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        )
                      else
                        const Text(
                          '--',
                          style: TextStyle(
                            color: AppTheme.textGrey,
                            fontSize: 12,
                          ),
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

  Widget _buildBalanceContent(TokenFilter filter, bool isHidden) {
    if (filter == TokenFilter.all) {
      final hasPublic = token.publicBalance > 0;
      final hasPrivate = token.privateBalance > 0;

      // Special handling for SOL: if both are 0, still show Public Badge (default)
      // or if it's the only token, maybe we want to see it.
      // But based on logic, if hasPublic is false && hasPrivate is false, it goes to 'else' -> Public.

      if (hasPublic && hasPrivate) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _buildBadgeRow('Public', token.publicBalance,
                const Color(0xFF00F0FF), isHidden),
            const SizedBox(height: 4),
            _buildBadgeRow(
                'Private', token.privateBalance, AppTheme.neonPurple, isHidden),
          ],
        );
      } else if (hasPrivate) {
        return _buildBadgeRow(
            'Private', token.privateBalance, AppTheme.neonPurple, isHidden);
      } else {
        return _buildBadgeRow(
            'Public', token.publicBalance, const Color(0xFF00F0FF), isHidden);
      }
    } else if (filter == TokenFilter.public) {
      return _buildBadgeRow(
          'Public', token.publicBalance, const Color(0xFF00F0FF), isHidden);
    } else {
      return _buildBadgeRow(
          'Private', token.privateBalance, AppTheme.neonPurple, isHidden);
    }
  }

  Widget _buildBadgeRow(
      String badge, double amount, Color color, bool isHidden) {
    return Row(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.2),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Text(
            badge,
            style: TextStyle(
              color: color,
              fontSize: 10,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          child: Text(
            isHidden ? '***' : '${_formatBalance(amount)} ${token.symbol}',
            style: AppTheme.textTheme.bodyMedium?.copyWith(
              color: AppTheme.textGrey,
              fontSize: 13,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  Widget _buildTokenIcon() {
    final isSOL =
        token.mintAddress == 'So11111111111111111111111111111111111111112';
    // final isNULL =
    //     token.mintAddress == '48eKhwwadm7LJ57msuDYdq36CXx23Ratdbu74Pa1NULL';
    // Re-calculate isNFT locally as we are in a method
    final isNFT = !isWatchlist && (token.decimals == 0);

    if ((token.logoUrl != null && token.logoUrl!.isNotEmpty) || isSOL) {
      return Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.2),
              blurRadius: 8,
            ),
          ],
        ),
        child: ClipOval(
          child: isSOL
              ? Image.asset('lib/imgs/sol.png', fit: BoxFit.cover)
              : CachedNetworkImage(
                  imageUrl: token.logoUrl!,
                  fit: BoxFit.cover,
                  placeholder: (_, __) => Container(
                    color: AppTheme.spaceCard,
                    child: const Center(
                      child: CircularProgressIndicator(
                          strokeWidth: 2, color: Colors.grey),
                    ),
                  ),
                  errorWidget: (_, __, ___) {
                    if (isNFT) {
                      return Container(
                        color: AppTheme.spaceCard,
                        child: const Icon(Icons.image_outlined,
                            color: AppTheme.neonPurple, size: 24),
                      );
                    }
                    return _buildFallbackIcon();
                  },
                ),
        ),
      );
    } else if (isNFT) {
      return Container(
        width: 48,
        height: 48,
        decoration: BoxDecoration(
          color: AppTheme.spaceCard,
          shape: BoxShape.circle,
          border: Border.all(color: AppTheme.glassBorder),
        ),
        child: const Icon(Icons.image_outlined,
            color: AppTheme.neonPurple, size: 24),
      );
    }
    return _buildFallbackIcon();
  }

  Widget _buildFallbackIcon() {
    return Container(
      width: 48,
      height: 48,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        gradient: AppTheme.primaryGradient,
        boxShadow: [
          BoxShadow(
            color: AppTheme.neonPurple.withValues(alpha: 0.3),
            blurRadius: 8,
          ),
        ],
      ),
      child: Center(
        child: Text(
          token.symbol.isNotEmpty ? token.symbol[0] : '?',
          style: const TextStyle(
            color: Colors.white,
            fontWeight: FontWeight.bold,
            fontSize: 20,
          ),
        ),
      ),
    );
  }

  Widget _buildCircularAction({
    required IconData icon,
    required Color color,
    required String label,
  }) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.2),
            shape: BoxShape.circle,
            border: Border.all(color: color.withValues(alpha: 0.5), width: 1.5),
            boxShadow: [
              BoxShadow(
                color: color.withValues(alpha: 0.3),
                blurRadius: 8,
                spreadRadius: 1,
              )
            ],
          ),
          child: Icon(icon, color: color, size: 24),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: TextStyle(
            color: color,
            fontSize: 10,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }
}
