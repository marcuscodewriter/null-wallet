import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:null_wallet/models/token.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../services/app_state_provider.dart';
import '../services/solana_service.dart';
import '../config/theme.dart';
import '../widgets/glass_container.dart';
import '../widgets/gradient_button.dart';
import '../services/notification_service.dart';
import '../widgets/glass_notification.dart';
import '../widgets/custom_loader.dart';
import 'package:cached_network_image/cached_network_image.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  final ScrollController _scrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = Provider.of<AppStateProvider>(context, listen: false);
      if (provider.hasWallet) {
        provider.loadTransactionHistory();
      }
    });
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (_scrollController.position.pixels >=
        _scrollController.position.maxScrollExtent * 0.9) {
      final provider = Provider.of<AppStateProvider>(context, listen: false);
      if (!provider.isLoadingTransactions && provider.hasMoreTransactions) {
        provider.loadMoreTransactions();
      }
    }
  }

  Map<String, List<TransactionInfo>> _groupTransactions(
      List<TransactionInfo> transactions) {
    final grouped = <String, List<TransactionInfo>>{};
    final dateFormat = DateFormat('MMMM d, yyyy');

    for (var tx in transactions) {
      if (tx.timestamp == null) continue;
      final date = dateFormat.format(tx.timestamp!);
      if (!grouped.containsKey(date)) {
        grouped[date] = [];
      }
      grouped[date]!.add(tx);
    }
    return grouped;
  }

  // Helper struct for analyzed data
  _ParsedTx _analyzeTransaction(TransactionInfo tx, String myAddress,
      List<Token> tokens, AppStateProvider provider) {
    if (tx.status != 'Success') {
      return _ParsedTx(
          type: 'Failed',
          status: 'Failed',
          description: tx.description,
          mainAmount: 0,
          mainSymbol: '',
          isPositive: false,
          color: Colors.red);
    }

    final data = tx.rawData;
    if (data == null) {
      // Fallback
      return _ParsedTx(
        type: tx.type,
        status: tx.status,
        description: tx.description,
        mainAmount: tx.amount ?? 0,
        mainSymbol: tx.tokenSymbol ?? '',
        isPositive: tx.type == 'received' || tx.type == 'mint',
        color: Colors.grey,
      );
    }

    // Calculate net changes
    final changes = <String, double>{}; // Mint (or 'SOL') -> Amount
    String? logoUrl;

    // Prefer Wallet API balanceChanges (clean, pre-computed)
    if (tx.balanceChanges != null && tx.balanceChanges!.isNotEmpty) {
      for (var change in tx.balanceChanges!) {
        final mint = change['mint']?.toString() ?? '';
        final amount = (change['amount'] as num?)?.toDouble() ?? 0.0;
        if (mint == 'SOL' ||
            mint == 'So11111111111111111111111111111111111111112') {
          changes['SOL'] = (changes['SOL'] ?? 0) + amount;
        } else if (mint.isNotEmpty) {
          changes[mint] = (changes[mint] ?? 0) + amount;
        }
      }
    } else {
      // Fallback: Legacy Enhanced API format (nativeTransfers + tokenTransfers)
      if (data['nativeTransfers'] != null) {
        for (var t in data['nativeTransfers']) {
          final amt = (t['amount'] as num).toDouble() / 1000000000.0;
          if (t['fromUserAccount'] == myAddress) {
            changes['SOL'] = (changes['SOL'] ?? 0) - amt;
          }
          if (t['toUserAccount'] == myAddress) {
            changes['SOL'] = (changes['SOL'] ?? 0) + amt;
          }
        }
      }

      if (data['tokenTransfers'] != null) {
        for (var t in data['tokenTransfers']) {
          final amt = (t['tokenAmount'] as num).toDouble();
          final mint = t['mint'];
          if (t['fromUserAccount'] == myAddress) {
            changes[mint] = (changes[mint] ?? 0) - amt;
          }
          if (t['toUserAccount'] == myAddress) {
            changes[mint] = (changes[mint] ?? 0) + amt;
          }
        }
      }
    }

    // Filter out zero changes (or very small dust)
    changes.removeWhere((key, value) => value.abs() < 0.000001);

    // Hide transactions that are just tiny SOL dust (rent, fees, empty)
    bool isHidden = false;
    if (changes.isEmpty) {
      isHidden = true;
    } else if (changes.length == 1 && changes.containsKey('SOL')) {
      if (changes['SOL']!.abs() <= 0.00001) {
        isHidden = true;
      }
    }

    // Deduce Type
    String type = 'Unknown';
    Color color = Colors.grey;
    double mainAmount = 0;
    String mainSymbol = '';
    bool isPositive = false;

    if (changes.isEmpty) {
      type = tx.type; // Fallback
    } else {
      final keys = changes.keys.toList();
      if (keys.length == 1) {
        final key = keys.first;
        final val = changes[key]!;
        mainAmount = val.abs();
        isPositive = val > 0;
        type = isPositive ? 'Received' : 'Sent';
        color = isPositive ? AppTheme.neonCyan : Colors.orange;

        if (key == 'SOL') {
          mainSymbol = 'SOL';
          // logoUrl stays null -> Use SOL icon
        } else {
          // Find token
          try {
            final token = tokens.firstWhere((t) => t.mintAddress == key,
                orElse: () => Token(
                    mintAddress: key,
                    name: 'Unknown',
                    symbol: 'TOKEN',
                    decimals: 0,
                    logoUrl: '',
                    priceUsd: 0,
                    publicBalance: 0));

            if (token.symbol != 'TOKEN') {
              mainSymbol = token.symbol;
              logoUrl = token.logoUrl;
            } else {
              // Check Metdata Cache
              final cached = provider.solanaService.getCachedMetadata(key);
              if (cached != null) {
                mainSymbol = cached['symbol'] ?? 'TOKEN';
                logoUrl = cached['logoURI'];
              } else {
                mainSymbol = 'TOKEN';
              }
            }
          } catch (_) {
            mainSymbol = 'TOKEN';
          }
        }

        // Check for Mint
        if (isPositive && tx.type == 'MINT') {
          // Trust Helius 'type' hint for Mint
          type = 'Mint';
          color = Colors.green;
        }
      } else {
        // Multiple changes -> Likely Swap or Defi
        // Simple heuristic: If one pos and one neg
        // Or many.
        type = 'Swap';
        color = AppTheme.neonPurple;

        // Show the POSITIVE change as main amount? Or distinct?
        // Usually history shows "+Received" or "Swap to X".
        // Let's find the positive change (Received) to display
        final receivedEntry = changes.entries.firstWhere((e) => e.value > 0,
            orElse: () => const MapEntry('', 0));

        if (receivedEntry.key.isNotEmpty) {
          mainAmount = receivedEntry.value;
          isPositive = true;
          if (receivedEntry.key == 'SOL') {
            mainSymbol = 'SOL';
          } else {
            final token = tokens.firstWhere(
                (t) => t.mintAddress == receivedEntry.key,
                orElse: () => Token(
                    symbol: 'TOKEN',
                    name: 'Unknown',
                    priceUsd: 0,
                    publicBalance: 0)); // handling empty

            if (token.symbol != 'TOKEN') {
              mainSymbol = token.symbol;
              logoUrl = token.logoUrl;
            } else {
              final cached =
                  provider.solanaService.getCachedMetadata(receivedEntry.key);
              if (cached != null) {
                mainSymbol = cached['symbol'] ?? 'TOKEN';
                logoUrl = cached['logoURI'];
              } else {
                mainSymbol = 'TOKEN';
              }
            }
          }
        } else {
          // Only outgoing? Sent multiple?
          type = 'Sent';
          color = Colors.orange;
          final randomKey = keys.first;
          mainAmount = changes[randomKey]!.abs();
          isPositive = false;
          // Resolve symbol...
        }
      }
    }

    return _ParsedTx(
      type: type,
      status: tx.status,
      description: tx.description,
      mainAmount: mainAmount,
      mainSymbol: mainSymbol,
      isPositive: isPositive,
      color: color,
      logoUrl: logoUrl,
      changes: changes,
      isHidden: isHidden,
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [AppTheme.deepSpace, Color(0xFF1A1A2E)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: Consumer<AppStateProvider>(
          builder: (context, provider, child) {
            if (!provider.hasWallet) {
              return _buildNoWalletView(context);
            }

            if (provider.isLoadingTransactions &&
                provider.transactions.isEmpty) {
              return const Center(child: CustomLoader(width: 50, height: 50));
            }

            if (provider.transactions.isEmpty) {
              return _buildEmptyView(context);
            }

            final groupedTransactions =
                _groupTransactions(provider.transactions);

            return CustomScrollView(
              controller: _scrollController,
              physics: const BouncingScrollPhysics(
                  parent: AlwaysScrollableScrollPhysics()),
              slivers: [
                CupertinoSliverRefreshControl(
                  onRefresh: () => provider.loadTransactionHistory(),
                  builder: (context, refreshState, pulledExtent,
                      refreshTriggerPullDistance, refreshIndicatorExtent) {
                    return Stack(
                      alignment: Alignment.center,
                      children: [
                        if (refreshState == RefreshIndicatorMode.drag ||
                            refreshState == RefreshIndicatorMode.armed ||
                            refreshState == RefreshIndicatorMode.refresh ||
                            refreshState == RefreshIndicatorMode.done)
                          Positioned(
                              top: (pulledExtent - 40) /
                                  2, // Centering vertically
                              child: const CustomLoader(width: 40, height: 40)),
                      ],
                    );
                  },
                ),
                _buildAppBar(context),
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 10, 20, 20),
                  sliver: SliverList(
                    delegate: SliverChildBuilderDelegate(
                      (context, index) {
                        final date = groupedTransactions.keys.elementAt(index);
                        final transactions = groupedTransactions[date]!;
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child: Text(
                                date,
                                style: const TextStyle(
                                  color: AppTheme.textGrey,
                                  fontSize: 14,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                            ...transactions.asMap().entries.map((entry) =>
                                _buildTransactionItem(
                                    context, entry.value, provider,
                                    delay: (entry.key * 50).ms)),
                          ],
                        );
                      },
                      childCount: groupedTransactions.length,
                    ),
                  ),
                ),
                if (provider.isLoadingTransactions &&
                    provider.transactions.isNotEmpty)
                  const SliverToBoxAdapter(
                    child: Padding(
                      padding: EdgeInsets.all(20),
                      child: Center(
                        child: CustomLoader(width: 50, height: 50),
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildAppBar(BuildContext context) {
    return SliverAppBar(
      expandedHeight: 100,
      pinned: true,
      backgroundColor: AppTheme.deepSpace,
      leading: Padding(
        padding: const EdgeInsets.only(left: 8),
        child: IconButton(
          onPressed: () => Navigator.pop(context),
          icon: const Icon(Icons.arrow_back_rounded,
              color: Colors.white, size: 24),
        ),
      ),
      actions: [
        GestureDetector(
          onTap: () async {
            final provider =
                Provider.of<AppStateProvider>(context, listen: false);
            if (provider.activeWallet != null) {
              final address = provider.activeWallet!['publicKey'];
              final url = 'https://solscan.io/account/$address';

              // Pop everything (Sheet, HistoryScreen) until we reach the root (HomeScreen)
              Navigator.of(context).popUntil((route) => route.isFirst);

              // Proceed to browser
              provider.navigateToBrowser(url);
            }
          },
          child: Container(
            margin: const EdgeInsets.only(right: 16),
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(12),
              // border: Border.all(color: AppTheme.glassBorder),
            ),
            child: SvgPicture.asset(
              'lib/imgs/solscan_logo.svg',
              width: 24,
              height: 24,
              // colorFilter:
              //     const ColorFilter.mode(Colors.white, BlendMode.srcIn),
            ),
          ),
        ),
      ],
      flexibleSpace: FlexibleSpaceBar(
        title: const Text(
          'History',
          style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold),
        ),
        background: Container(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                AppTheme.neonPurple.withValues(alpha: 0.2),
                AppTheme.deepSpace
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTransactionItem(BuildContext context,
      TransactionInfo transaction, AppStateProvider provider,
      {Duration delay = Duration.zero}) {
    final dateFormat = DateFormat('HH:mm');
    final parsed = _analyzeTransaction(
        transaction, provider.activeAddress ?? '', provider.tokens, provider);

    if (parsed.isHidden) return const SizedBox.shrink();

    final amountFormatter = NumberFormat('#,##0.####');

    IconData statusIcon;
    if (parsed.type == 'Failed') {
      statusIcon = Icons.error_outline_rounded;
    } else if (parsed.type == 'Sent') {
      statusIcon = Icons.arrow_outward_rounded;
    } else if (parsed.type == 'Received') {
      statusIcon = Icons.arrow_downward_rounded;
    } else if (parsed.type == 'Swap') {
      statusIcon = Icons.swap_horiz_rounded;
    } else if (parsed.type == 'Mint') {
      statusIcon = Icons.add_circle_outline_rounded;
    } else {
      statusIcon = Icons.help_outline_rounded;
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GestureDetector(
        onTap: () => _showTransactionDetails(context, transaction, parsed),
        child: Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppTheme.spaceCard,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppTheme.glassBorder),
          ),
          child: Row(
            children: [
              // Icon Container
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: parsed.color.withValues(alpha: 0.2),
                  shape: BoxShape.circle,
                  border:
                      Border.all(color: parsed.color.withValues(alpha: 0.5)),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.2),
                      blurRadius: 8,
                    ),
                  ],
                ),
                child: ClipOval(
                  child: parsed.logoUrl != null
                      ? CachedNetworkImage(
                          imageUrl: parsed.logoUrl!,
                          fit: BoxFit.cover,
                          placeholder: (_, __) => Center(
                              child: Icon(statusIcon,
                                  color: parsed.color.withValues(alpha: 0.3),
                                  size: 24)),
                          errorWidget: (_, __, ___) => Center(
                              child: Icon(statusIcon,
                                  color: parsed.color, size: 24)))
                      : parsed.mainSymbol == 'SOL'
                          ? Image.asset('lib/imgs/sol.png', fit: BoxFit.cover)
                          : Center(
                              child: Icon(statusIcon,
                                  color: parsed.color, size: 24)),
                ),
              ),
              const SizedBox(width: 16),
              // Left Column: Type & Date
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      parsed.type, // Display Type as Main Title
                      style: AppTheme.textTheme.bodyLarge?.copyWith(
                        fontWeight: FontWeight.bold,
                        color: Colors.white,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      transaction.timestamp != null
                          ? dateFormat.format(transaction.timestamp!)
                          : 'Unknown',
                      style: AppTheme.textTheme.bodyMedium?.copyWith(
                        color: AppTheme.textGrey,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              // Right Column: Amount & Status
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${parsed.isPositive ? '+' : '-'}${amountFormatter.format(parsed.mainAmount)} ${parsed.mainSymbol}',
                    style: AppTheme.textTheme.bodyLarge?.copyWith(
                      fontWeight: FontWeight.bold,
                      // Use TokenListItem logic: White for value generally, or Green/Red for change?
                      // In history, Color is usually important to indicate In/Out.
                      // TokenListItem uses White for 'Value USD' and Green/Red for '24h Change'.
                      // Here 'Amount' is kind of the 'Change'. So using Color is appropriate.
                      color: parsed.isPositive
                          ? const Color(0xFF00C853) // Success Green
                          : parsed.type == 'Sent'
                              ? Colors
                                  .white // Sent is usually just white or maybe red? User prefers consistent style.
                              : Colors.white,
                    ),
                  ),
                  const SizedBox(height: 4),
                  // For Status, use a small colored text like the "24h change" or "NFT" badge
                  Text(
                    parsed.status,
                    style: TextStyle(
                      color: parsed.status == 'Success'
                          ? const Color(0xFF00C853)
                          : const Color(0xFFD32F2F),
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    ).animate().fadeIn(delay: delay).slideX();
  }

  Widget _buildEmptyView(BuildContext context) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppTheme.neonPurple.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.history_rounded,
                size: 64, color: AppTheme.neonPurple),
          ),
          const SizedBox(height: 24),
          const Text(
            'No Transactions Yet',
            style: TextStyle(
                color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
          ),
          const SizedBox(height: 8),
          const Text(
            'Your transaction history will appear here',
            style: TextStyle(color: AppTheme.textGrey),
          ),
          const SizedBox(height: 32),
          GradientButton(
            width: 160,
            text: 'Refresh',
            icon: Icons.refresh_rounded,
            onPressed: () {
              final provider =
                  Provider.of<AppStateProvider>(context, listen: false);
              provider.loadTransactionHistory();
            },
          ),
        ],
      ),
    );
  }

  Widget _buildNoWalletView(BuildContext context) {
    return const Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.wallet_rounded, size: 80, color: AppTheme.textGrey),
          SizedBox(height: 24),
          Text(
            'No Wallet Found',
            style: TextStyle(
                color: Colors.white, fontSize: 20, fontWeight: FontWeight.bold),
          ),
          SizedBox(height: 8),
          Text(
            'Create a wallet to view transactions',
            style: TextStyle(color: AppTheme.textGrey),
          ),
        ],
      ),
    );
  }

  void _showTransactionDetails(
      BuildContext context, TransactionInfo transaction, _ParsedTx parsed) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      useRootNavigator: true,
      useSafeArea: true,
      builder: (context) =>
          _TransactionDetailsSheet(transaction: transaction, parsed: parsed),
    );
  }
}

class _TransactionDetailsSheet extends StatelessWidget {
  final TransactionInfo transaction;
  final _ParsedTx parsed;

  const _TransactionDetailsSheet(
      {required this.transaction, required this.parsed});

  @override
  Widget build(BuildContext context) {
    final dateFormat = DateFormat('MMMM d, yyyy • HH:mm:ss');
    final isSuccess = transaction.status == 'Success';

    return Container(
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 1),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(30)),
        border: Border.all(color: AppTheme.glassBorder),
        boxShadow: [
          BoxShadow(
            color: AppTheme.neonPurple.withValues(alpha: 0.1),
            blurRadius: 10,
            spreadRadius: 1,
          )
        ],
      ),
      padding: const EdgeInsets.all(24),
      child: SafeArea(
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
            const Text(
              'Transaction Details',
              style: TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.bold),
            ),
            const SizedBox(height: 24),
            GlassContainer(
              padding: const EdgeInsets.all(16),
              child: Column(
                children: [
                  _buildDetailRow('Status', transaction.status,
                      color: isSuccess ? Colors.greenAccent : Colors.redAccent),
                  const Divider(color: AppTheme.glassBorder, height: 24),
                  _buildDetailRow(
                      'Time',
                      transaction.timestamp != null
                          ? dateFormat.format(transaction.timestamp!)
                          : 'Unknown'),
                  const Divider(color: AppTheme.glassBorder, height: 24),
                  _buildDetailRow('Slot', transaction.slot.toString()),
                  if (transaction.fee != null) ...[
                    const Divider(color: AppTheme.glassBorder, height: 24),
                    _buildDetailRow('Fee',
                        '${(transaction.fee! / 1e9).toStringAsFixed(6)} SOL'),
                  ],
                  if (parsed.changes != null && parsed.changes!.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    const Text('Balance Changes',
                        style:
                            TextStyle(color: AppTheme.textGrey, fontSize: 12)),
                    const SizedBox(height: 8),
                    GlassContainer(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        children:
                            _buildAggregatedChanges(context, parsed.changes!),
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  const Text('Signature',
                      style: TextStyle(color: AppTheme.textGrey, fontSize: 12)),
                  const SizedBox(height: 8),
                  GestureDetector(
                    onTap: () {
                      Clipboard.setData(
                          ClipboardData(text: transaction.signature));
                      NotificationService.show('Signature copied!',
                          type: NotificationType.info);
                    },
                    child: GlassContainer(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          Expanded(
                            child: Text(
                              transaction.signature,
                              style: const TextStyle(
                                  color: AppTheme.textWhite,
                                  fontFamily: 'monospace',
                                  fontSize: 12),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Icon(Icons.copy_rounded,
                              color: AppTheme.textGrey, size: 16),
                        ],
                      ),
                    ),
                  ),
                  if (transaction.description.isNotEmpty) ...[
                    const SizedBox(height: 24),
                    const Text('Description',
                        style:
                            TextStyle(color: AppTheme.textGrey, fontSize: 12)),
                    const SizedBox(height: 8),
                    GlassContainer(
                      padding: const EdgeInsets.all(12),
                      child: Text(
                        transaction.description,
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                        textAlign: TextAlign.left,
                      ),
                    )
                  ],
                  const SizedBox(height: 32),
                  GradientButton(
                    text: 'View on Explorer',
                    icon: Icons.open_in_new_rounded,
                    isGlass: true,
                    onPressed: () {
                      if (transaction.signature.isNotEmpty) {
                        final url =
                            'https://solscan.io/tx/${transaction.signature}';

                        // Capture provider before popping to avoid context issues
                        final provider = Provider.of<AppStateProvider>(context,
                            listen: false);

                        // Pop everything (Sheet, HistoryScreen) until we reach the root (HomeScreen)
                        Navigator.of(context)
                            .popUntil((route) => route.isFirst);

                        // Proceed to browser
                        provider.navigateToBrowser(url);
                      }
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDetailRow(String label, String value, {Color? color}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(color: AppTheme.textGrey)),
        Text(value,
            style: TextStyle(
                color: color ?? Colors.white, fontWeight: FontWeight.bold)),
      ],
    );
  }

  List<Widget> _buildAggregatedChanges(
      BuildContext context, Map<String, double> changes) {
    final aggregated = <String, double>{};
    final items = changes.entries.toList();
    final provider = Provider.of<AppStateProvider>(context, listen: false);

    for (var item in items) {
      String symbol;
      if (item.key == 'SOL' ||
          item.key == 'So11111111111111111111111111111111111111112') {
        symbol = 'SOL';
      } else {
        symbol = provider.tokens
            .firstWhere((t) => t.mintAddress == item.key,
                orElse: () => Token(
                    mintAddress: item.key,
                    name: 'Unknown',
                    symbol: 'TOKEN',
                    decimals: 0,
                    logoUrl: '',
                    priceUsd: 0,
                    publicBalance: 0))
            .symbol;
      }
      aggregated[symbol] = (aggregated[symbol] ?? 0) + item.value;
    }

    // Filter out effectively zero aggregated changes (precision errors)
    aggregated.removeWhere((key, value) => value.abs() < 0.000001);

    return aggregated.entries.map((e) {
      final isPos = e.value > 0;
      final fmt = NumberFormat('#,##0.#########');
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(e.key, style: const TextStyle(color: Colors.white)),
            Text(
              '${isPos ? '+' : ''}${fmt.format(e.value)}',
              style: TextStyle(
                  color: isPos ? const Color(0xFF00C853) : Colors.redAccent,
                  fontWeight: FontWeight.bold),
            ),
          ],
        ),
      );
    }).toList();
  }
}

class _ParsedTx {
  final String type;
  final String status;
  final String description;
  final double mainAmount;
  final String mainSymbol;
  final bool isPositive;
  final Color color;
  final String? logoUrl;
  final Map<String, double>? changes;
  final bool isHidden;

  _ParsedTx({
    required this.type,
    required this.status,
    required this.description,
    required this.mainAmount,
    required this.mainSymbol,
    required this.isPositive,
    required this.color,
    this.logoUrl,
    this.changes,
    this.isHidden = false,
  });
}
