import 'dart:io';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:null_wallet/screens/move_balance_screen.dart';
import 'package:null_wallet/screens/token_watchlist_screen.dart';
import 'package:null_wallet/widgets/glass_notification.dart';
import '../widgets/custom_loader.dart';

import 'package:provider/provider.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../services/app_state_provider.dart';
import '../services/app_update_service.dart';
import '../config/theme.dart';
import '../widgets/custom_bottom_nav.dart';
import '../widgets/portfolio_card.dart';
import '../widgets/token_list_item.dart';
import 'browser_screen.dart';
import 'nullcard_screen.dart';
import 'wallet_setup_screen.dart';
import 'settings_screen.dart';
import 'wallet_management_screen.dart';
import 'history_screen.dart';
import 'send_screen.dart';
import 'swap_screen.dart';
import '../widgets/receive_modal.dart';
import '../widgets/animated_scale_button.dart';
import 'package:flutter/services.dart';
import 'qr_scanner_screen.dart';
import '../services/wallet_connect_service.dart';
import '../services/notification_service.dart';
import '../widgets/connections_sheet.dart';
import 'package:reown_walletkit/reown_walletkit.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final GlobalKey<NavigatorState> _walletNavKey = GlobalKey<NavigatorState>();
  final GlobalKey<NavigatorState> _swapNavKey = GlobalKey<NavigatorState>();

  @override
  void initState() {
    super.initState();
    if (Platform.isAndroid) {
      _checkForUpdate();
    }
  }

  Future<void> _checkForUpdate() async {
    final update = await AppUpdateService.checkForUpdate();
    if (update != null && mounted) {
      _showUpdateDialog(update);
    }
  }

  void _showUpdateDialog(Map<String, dynamic> update) {
    showDialog(
      context: context,
      barrierDismissible: true,
      builder: (ctx) => _UpdateDialog(
        changelog:
            update['changelog'] as String? ?? 'Bug fixes and improvements',
        downloadUrl: update['downloadUrl'] as String,
        expectedBytes: update['size'] as int? ?? 0,
      ),
    );
  }

  void _showWalletQuickSwitch(BuildContext context, AppStateProvider provider) {
    final wallets = provider.walletsList;
    if (wallets.length <= 1) return;

    HapticFeedback.mediumImpact();

    showDialog(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.6),
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 32, vertical: 80),
        child: Container(
          constraints: const BoxConstraints(maxWidth: 360, maxHeight: 400),
          decoration: BoxDecoration(
            color: const Color(0xFF0F0F1F),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: AppTheme.glassBorder),
            boxShadow: [
              BoxShadow(
                color: AppTheme.neonPurple.withValues(alpha: 0.12),
                blurRadius: 30,
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: BackdropFilter(
              filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(20, 18, 12, 0),
                    child: Row(children: [
                      Icon(Icons.account_balance_wallet_rounded,
                          color: AppTheme.neonPurple.withValues(alpha: 0.7),
                          size: 18),
                      const SizedBox(width: 8),
                      const Expanded(
                        child: Text('Switch Wallet',
                            style: TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.bold)),
                      ),
                      IconButton(
                        onPressed: () => Navigator.of(ctx).pop(),
                        icon: Icon(Icons.close_rounded,
                            color: Colors.white.withValues(alpha: 0.3),
                            size: 20),
                      ),
                    ]),
                  ),
                  const SizedBox(height: 8),
                  Flexible(
                    child: ListView.builder(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                      shrinkWrap: true,
                      itemCount: wallets.length,
                      itemBuilder: (_, i) {
                        final w = wallets[i];
                        final isActive =
                            w['id'] == provider.activeWallet?['id'];
                        final name = w['name'] as String? ?? 'Wallet ${i + 1}';
                        final pubKey = w['publicKey'] as String? ?? '';
                        final shortAddr = pubKey.length > 8
                            ? '${pubKey.substring(0, 4)}...${pubKey.substring(pubKey.length - 4)}'
                            : pubKey;

                        return Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Material(
                            color: Colors.transparent,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: isActive
                                  ? null
                                  : () {
                                      Navigator.of(ctx).pop();
                                      provider.switchWallet(i);
                                    },
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                padding: const EdgeInsets.symmetric(
                                    horizontal: 14, vertical: 12),
                                decoration: BoxDecoration(
                                  color: isActive
                                      ? AppTheme.neonPurple
                                          .withValues(alpha: 0.12)
                                      : Colors.white.withValues(alpha: 0.02),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: isActive
                                        ? AppTheme.neonPurple
                                            .withValues(alpha: 0.4)
                                        : Colors.white.withValues(alpha: 0.04),
                                  ),
                                ),
                                child: Row(children: [
                                  Container(
                                    width: 36,
                                    height: 36,
                                    decoration: BoxDecoration(
                                      gradient: LinearGradient(
                                        colors: isActive
                                            ? [
                                                AppTheme.neonPurple
                                                    .withValues(alpha: 0.6),
                                                AppTheme.neonPurple
                                                    .withValues(alpha: 0.3)
                                              ]
                                            : [
                                                Colors.white
                                                    .withValues(alpha: 0.06),
                                                Colors.white
                                                    .withValues(alpha: 0.02)
                                              ],
                                      ),
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    alignment: Alignment.center,
                                    child: Text(
                                      '${i + 1}',
                                      style: TextStyle(
                                        color: isActive
                                            ? Colors.white
                                            : Colors.white
                                                .withValues(alpha: 0.4),
                                        fontSize: 13,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(name,
                                            style: TextStyle(
                                              color: isActive
                                                  ? Colors.white
                                                  : Colors.white
                                                      .withValues(alpha: 0.7),
                                              fontSize: 14,
                                              fontWeight: FontWeight.w600,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis),
                                        const SizedBox(height: 2),
                                        Text(shortAddr,
                                            style: TextStyle(
                                              color: Colors.white
                                                  .withValues(alpha: 0.25),
                                              fontSize: 11,
                                              fontFamily: 'monospace',
                                            )),
                                      ],
                                    ),
                                  ),
                                  if (isActive)
                                    Icon(Icons.check_circle_rounded,
                                        color: AppTheme.neonPurple
                                            .withValues(alpha: 0.8),
                                        size: 20),
                                ]),
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentIndex =
        context.select<AppStateProvider, int>((p) => p.currentTabIndex);
    final provider = Provider.of<AppStateProvider>(context, listen: false);

    final List<Widget> screens = [
      Navigator(
        key: _walletNavKey,
        onGenerateInitialRoutes: (_, initialRoute) {
          return [
            MaterialPageRoute(
              builder: (context) => const _WalletTab(),
            ),
          ];
        },
      ),
      const MoveBalanceScreen(token: null), // Vault (Index 1) - Default to SOL
      Navigator(
        key: _swapNavKey,
        onGenerateInitialRoutes: (_, initialRoute) {
          return [
            MaterialPageRoute(
              builder: (context) => const SwapScreen(showBackButton: false),
            ),
          ];
        },
      ),
      NullCardScreen(isVisible: currentIndex == 3),
      BrowserScreen(isVisible: currentIndex == 4),
    ];

    return Scaffold(
      extendBody: true,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [AppTheme.deepSpace, Color(0xFF1A1A2E)],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
          ),
        ),
        child: IndexedStack(
          index: currentIndex,
          children: screens,
        ),
      ),
      bottomNavigationBar: provider.hasWallet
          ? CustomBottomNav(
              currentIndex: currentIndex,
              onTap: (index) {
                if (currentIndex == index) {
                  if (index == 0) {
                    if (_walletNavKey.currentState?.canPop() == true) {
                      _walletNavKey.currentState
                          ?.popUntil((route) => route.isFirst);
                    } else {
                      provider.triggerWalletScroll();
                    }
                    provider.refreshWalletData(quickLoad: true);
                  } else if (index == 2) {
                    _swapNavKey.currentState
                        ?.popUntil((route) => route.isFirst);
                  }
                } else {
                  if (index == 0) {
                    provider.refreshWalletData(quickLoad: true);
                  }
                  provider.setTabIndex(index);
                }
              },
              onWalletLongPress: () =>
                  _showWalletQuickSwitch(context, provider),
            )
          : null,
    );
  }
}

class _WalletTab extends StatefulWidget {
  const _WalletTab();

  @override
  State<_WalletTab> createState() => _WalletTabState();
}

class _WalletTabState extends State<_WalletTab> {
  final ScrollController _scrollController = ScrollController();
  int _lastScrollVersion = 0;
  int _selectedAssetTab = 0; // 0: Assets, 1: Watchlist

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  void _scrollToTop() {
    if (_scrollController.hasClients) {
      _scrollController.animateTo(
        0,
        duration: const Duration(milliseconds: 500),
        curve: Curves.easeOutQuint,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Consumer<AppStateProvider>(
      builder: (context, provider, child) {
        // Handle scroll trigger
        if (provider.walletScrollVersion != _lastScrollVersion) {
          _lastScrollVersion = provider.walletScrollVersion;
          // Schedule the scroll for the end of the frame to ensure widget tree is stable
          WidgetsBinding.instance.addPostFrameCallback((_) => _scrollToTop());
        }

        if (!provider.hasWallet) {
          return const WalletSetupScreen();
        }

        return SafeArea(
          bottom: false,
          child: CustomScrollView(
            controller: _scrollController,
            physics: const BouncingScrollPhysics(
                parent: AlwaysScrollableScrollPhysics()),
            slivers: [
              CupertinoSliverRefreshControl(
                onRefresh: () => provider.refreshWalletData(force: true),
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
                            top:
                                (pulledExtent - 40) / 2, // Centering vertically
                            child: const CustomLoader(width: 40, height: 40)),
                    ],
                  );
                },
              ),
              if (provider.isLoading)
                const SliverToBoxAdapter(
                  child: LinearProgressIndicator(
                    backgroundColor: Colors.transparent,
                    color: AppTheme.neonPurple,
                    minHeight: 2,
                  ),
                ),
              // Header
              SliverPadding(
                padding: const EdgeInsets.all(20),
                sliver: SliverToBoxAdapter(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Flexible(
                        child: GestureDetector(
                            onTap: _scrollToTop,
                            child: ShaderMask(
                              shaderCallback: (bounds) => const LinearGradient(
                                colors: [Colors.purple, Colors.deepPurple],
                              ).createShader(bounds),
                              child: Text(
                                'NullTrace',
                                style:
                                    AppTheme.textTheme.displayMedium?.copyWith(
                                  fontSize: 28,
                                  fontWeight: FontWeight.bold,
                                  color: Colors.white,
                                ),
                              ),
                            )),
                      ),
                      Row(
                        children: [
                          // Active Connections Indicator
                          ValueListenableBuilder<List<SessionData>>(
                            valueListenable:
                                WalletConnectService().activeSessions,
                            builder: (context, allSessions, _) {
                              final activeAddress = provider.activeAddress;
                              if (activeAddress == null) {
                                return const SizedBox.shrink();
                              }

                              final sessions = allSessions
                                  .where((s) => WalletConnectService()
                                      .isSessionForAddress(s, activeAddress))
                                  .toList();

                              if (sessions.isEmpty) {
                                return const SizedBox.shrink();
                              }
                              return Padding(
                                padding: const EdgeInsets.only(right: 12),
                                child: GestureDetector(
                                  onTap: () {
                                    showModalBottomSheet(
                                      context: context,
                                      backgroundColor: Colors.transparent,
                                      isScrollControlled: true,
                                      useRootNavigator: true,
                                      builder: (context) =>
                                          const ConnectionsSheet(),
                                    );
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 12, vertical: 8),
                                    decoration: BoxDecoration(
                                      color: AppTheme.neonCyan
                                          .withValues(alpha: 0.2),
                                      borderRadius: BorderRadius.circular(20),
                                      border: Border.all(
                                          color: AppTheme.neonCyan
                                              .withValues(alpha: 0.5)),
                                    ),
                                    child: Row(
                                      children: [
                                        const Icon(Icons.link_rounded,
                                            color: AppTheme.neonCyan, size: 16),
                                        const SizedBox(width: 6),
                                        Text(
                                          '${sessions.length}',
                                          style: const TextStyle(
                                            color: AppTheme.neonCyan,
                                            fontWeight: FontWeight.bold,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              );
                            },
                          ),
                          _HeaderButton(
                            icon: Icons.qr_code_scanner_rounded,
                            onTap: () async {
                              final result = await Navigator.of(context,
                                      rootNavigator: true)
                                  .push(
                                MaterialPageRoute(
                                    builder: (context) =>
                                        const QRScannerScreen()),
                              );

                              if (result != null && result is String) {
                                if (result.startsWith('wc:')) {
                                  // WalletConnect URI
                                  try {
                                    NotificationService.show(
                                        'Pairing with DApp...',
                                        type: NotificationType.info);
                                    await WalletConnectService()
                                        .pair(Uri.parse(result));
                                  } catch (e) {
                                    NotificationService.show(
                                        'Failed to pair: $e',
                                        type: NotificationType.error);
                                  }
                                } else {
                                  // Likely a Solana Address
                                  Clipboard.setData(
                                      ClipboardData(text: result));
                                  NotificationService.show(
                                      'Address copied to clipboard',
                                      type: NotificationType.success);
                                }
                              }
                            },
                          ),
                          const SizedBox(width: 8),
                          _HeaderButton(
                            icon: Icons.settings_rounded,
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                    builder: (context) =>
                                        const SettingsScreen()),
                              ).then((_) => provider.refreshWalletData(
                                  quickLoad: true)); // Silent refresh
                            },
                          ),
                        ],
                      ),
                    ],
                  ).animate().fadeIn().slideY(),
                ),
              ),

              // Portfolio Card
              SliverToBoxAdapter(
                child: PortfolioCard(provider: provider)
                    .animate()
                    .fadeIn(delay: 200.ms)
                    .slideY(begin: 0.1),
              ),

              // Quick Actions
              SliverPadding(
                padding: const EdgeInsets.all(20),
                sliver: SliverToBoxAdapter(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceAround,
                    children: [
                      _QuickActionButton(
                        icon: Icons.call_received_rounded,
                        label: 'Receive',
                        onTap: () {
                          showModalBottomSheet(
                            context: context,
                            backgroundColor: Colors.transparent,
                            isScrollControlled: true,
                            useRootNavigator: true,
                            builder: (context) =>
                                ReceiveModal(provider: provider),
                          );
                        },
                      ),
                      _QuickActionButton(
                        icon: Icons.call_made_rounded,
                        label: 'Send',
                        // gradient removed to use default glass style
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (context) => const SendScreen()),
                          ).then((_) => provider.refreshWalletData(
                              quickLoad: true)); // Silent refresh
                        },
                      ),
                      _QuickActionButton(
                        icon: Icons.history_rounded,
                        label: 'History',
                        onTap: () {
                          Navigator.of(context, rootNavigator: true)
                              .push(
                                MaterialPageRoute(
                                    builder: (context) =>
                                        const HistoryScreen()),
                              )
                              .then((_) => provider.refreshWalletData(
                                  quickLoad: true)); // Silent refresh
                        },
                      ),
                      _QuickActionButton(
                        icon: Icons.swap_horiz_rounded,
                        label: 'Manage',
                        onTap: () {
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                                builder: (context) =>
                                    const WalletManagementScreen()),
                          ).then((_) => provider.refreshWalletData(
                              quickLoad: true)); // Silent refresh
                        },
                      ),
                    ],
                  ).animate().fadeIn(delay: 400.ms).slideY(begin: 0.1),
                ),
              ),

              // Tokens List Header
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                sliver: SliverToBoxAdapter(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          _TabButton(
                            text: 'Assets',
                            isSelected: _selectedAssetTab == 0,
                            onTap: () => setState(() => _selectedAssetTab = 0),
                          ),
                          const SizedBox(width: 16),
                          _TabButton(
                            text: 'Watchlist',
                            isSelected: _selectedAssetTab == 1,
                            onTap: () => setState(() => _selectedAssetTab = 1),
                          ),
                        ],
                      ),
                      if (_selectedAssetTab == 0)
                        _FilterToggle(
                          currentFilter: provider.tokenFilter,
                          onChanged: (filter) =>
                              provider.setTokenFilter(filter),
                        )
                      else
                        GestureDetector(
                          onTap: () {
                            Navigator.of(context, rootNavigator: true)
                                .push(
                                  MaterialPageRoute(
                                      builder: (context) =>
                                          const TokenSearchScreen()),
                                )
                                .then((_) => provider
                                    .loadWatchlist()); // Refresh on return
                          },
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 12, vertical: 6),
                            decoration: BoxDecoration(
                              color: AppTheme.neonPurple.withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                  color: AppTheme.neonPurple
                                      .withValues(alpha: 0.3)),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.add_rounded,
                                    color: AppTheme.neonPurple, size: 16),
                                const SizedBox(width: 4),
                                Text(
                                  'Add Token',
                                  style:
                                      AppTheme.textTheme.bodyMedium?.copyWith(
                                    color: AppTheme.neonPurple,
                                    fontWeight: FontWeight.bold,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ).animate().fadeIn(delay: 500.ms),
                ),
              ),

              const SliverToBoxAdapter(child: SizedBox(height: 16)),

              // Tokens List
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                sliver: SliverList(
                  delegate: SliverChildBuilderDelegate(
                    (context, index) {
                      final isWatchlist = _selectedAssetTab == 1;
                      final tokens = isWatchlist
                          ? provider.watchlistTokens
                          : provider.filteredTokens;
                      final token = tokens[index];
                      // Cap delay to first few items to prevent "blank screen" on fast scroll
                      final int delayMs = index > 8 ? 0 : index * 50;

                      return TokenListItem(
                        token: token,
                        isWatchlist: isWatchlist,
                      )
                          .animate(delay: delayMs.ms)
                          .fadeIn(duration: 400.ms)
                          .slideY(
                              begin: 0.1, end: 0, curve: Curves.easeOutQuad);
                    },
                    childCount: _selectedAssetTab == 1
                        ? provider.watchlistTokens.length
                        : provider.filteredTokens.length,
                  ),
                ),
              ),

              const SliverToBoxAdapter(child: SizedBox(height: 100)),
            ],
          ),
        );
      },
    );
  }
}

class _HeaderButton extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _HeaderButton({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    // Glass Black Theme
    return Container(
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppTheme.glassBorder),
        boxShadow: [
          BoxShadow(
            color: AppTheme.neonPurple.withValues(alpha: 0.1),
            blurRadius: 10,
            spreadRadius: 1,
          )
        ],
      ),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(10),
            child: Icon(icon, color: Colors.white, size: 24),
          ),
        ),
      ),
    );
  }
}

class _QuickActionButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;

  const _QuickActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        AnimatedScaleButton(
          onPressed: onTap,
          child: Container(
            width: 60,
            height: 60,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                colors: [
                  AppTheme.neonPurple.withValues(alpha: 0.2),
                  AppTheme.neonPurple.withValues(alpha: 0.05),
                ],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: AppTheme.neonPurple.withValues(alpha: 0.5),
              ),
              boxShadow: [
                BoxShadow(
                  color: AppTheme.neonPurple.withValues(alpha: 0.2),
                  blurRadius: 12,
                  offset: const Offset(0, 4),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              child: Center(
                child: Icon(
                  icon,
                  color: Colors.white,
                  size: 28,
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Text(
          label,
          style: AppTheme.textTheme.bodyMedium?.copyWith(
            fontSize: 12,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }
}

class _FilterToggle extends StatelessWidget {
  final TokenFilter currentFilter;
  final Function(TokenFilter) onChanged;

  const _FilterToggle({
    required this.currentFilter,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 36,
      decoration: BoxDecoration(
        color: AppTheme.spaceCard,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppTheme.glassBorder),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _buildOption(context, 'All', TokenFilter.all),
          _buildSeparator(),
          _buildOption(context, 'Public', TokenFilter.public),
          _buildSeparator(),
          _buildOption(context, 'Private', TokenFilter.private),
        ],
      ),
    );
  }

  Widget _buildSeparator() {
    return Container(
      width: 1,
      height: 16,
      color: AppTheme.glassBorder,
    );
  }

  Widget _buildOption(BuildContext context, String label, TokenFilter filter) {
    final isSelected = currentFilter == filter;
    return GestureDetector(
      onTap: () => onChanged(filter),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isSelected
              ? (filter == TokenFilter.private
                  ? AppTheme.neonPurple.withValues(alpha: 0.2)
                  : AppTheme.neonCyan.withValues(alpha: 0.2))
              : Colors.transparent,
          borderRadius: BorderRadius.circular(18),
        ),
        child: Text(
          label,
          style: TextStyle(
            color: isSelected
                ? (filter == TokenFilter.private
                    ? AppTheme.neonPurple
                    : AppTheme.neonCyan)
                : AppTheme.textGrey,
            fontSize: 12,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.w500,
          ),
        ),
      ),
    );
  }
}

class _TabButton extends StatelessWidget {
  final String text;
  final bool isSelected;
  final VoidCallback onTap;

  const _TabButton({
    required this.text,
    required this.isSelected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        decoration: BoxDecoration(
          color: isSelected
              ? AppTheme.neonPurple.withValues(alpha: 0.2)
              : Colors.transparent,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isSelected
                ? AppTheme.neonPurple.withValues(alpha: 0.5)
                : Colors.transparent,
          ),
        ),
        child: Text(
          text,
          style: AppTheme.textTheme.displayMedium?.copyWith(
            fontSize: 16,
            color: isSelected ? Colors.white : AppTheme.textGrey,
            fontWeight: isSelected ? FontWeight.bold : FontWeight.normal,
          ),
        ),
      ),
    );
  }
}

class _UpdateDialog extends StatefulWidget {
  final String changelog;
  final String downloadUrl;
  final int expectedBytes;

  const _UpdateDialog({
    required this.changelog,
    required this.downloadUrl,
    this.expectedBytes = 0,
  });

  @override
  State<_UpdateDialog> createState() => _UpdateDialogState();
}

class _UpdateDialogState extends State<_UpdateDialog> {
  bool _downloading = false;
  double _progress = 0;
  String? _error;

  Future<void> _startUpdate() async {
    setState(() {
      _downloading = true;
      _progress = 0;
      _error = null;
    });

    final path = await AppUpdateService.downloadApk(
      widget.downloadUrl,
      expectedBytes: widget.expectedBytes,
      onProgress: (p) {
        if (mounted) setState(() => _progress = p);
      },
    );

    if (path == null) {
      if (mounted) {
        setState(() {
          _downloading = false;
          _error = 'Download failed. Please try again.';
        });
      }
      return;
    }

    if (mounted) Navigator.of(context).pop();

    final ok = await AppUpdateService.installApk(path);
    if (!ok) {
      AppUpdateService.isInstalling = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.transparent,
      child: Container(
        padding: const EdgeInsets.all(24),
        decoration: BoxDecoration(
          color: const Color(0xFF0F0F1F),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: AppTheme.glassBorder),
          boxShadow: [
            BoxShadow(
              color: AppTheme.neonPurple.withValues(alpha: 0.15),
              blurRadius: 20,
              spreadRadius: 2,
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.system_update_rounded,
              color: AppTheme.neonCyan,
              size: 48,
            ),
            const SizedBox(height: 16),
            Text(
              'Update Available ${widget.downloadUrl.split('-').last.replaceAll('.apk', '')}',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              widget.changelog,
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppTheme.textGrey, fontSize: 14),
            ),
            const SizedBox(height: 20),
            if (_error != null) ...[
              Text(
                _error!,
                style: const TextStyle(color: Colors.redAccent, fontSize: 13),
              ),
              const SizedBox(height: 12),
            ],
            if (_downloading) ...[
              ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(
                  value: _progress > 0 ? _progress : null,
                  backgroundColor: Colors.white12,
                  color: AppTheme.neonPurple,
                  minHeight: 6,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                _progress > 0
                    ? '${(_progress * 100).toInt()}%'
                    : 'Starting download...',
                style: const TextStyle(color: AppTheme.textGrey, fontSize: 13),
              ),
            ] else ...[
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  onPressed: _startUpdate,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.neonPurple,
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                    ),
                  ),
                  child: const Text(
                    'Update Now',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text(
                  'Later',
                  style: TextStyle(color: AppTheme.textGrey),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
