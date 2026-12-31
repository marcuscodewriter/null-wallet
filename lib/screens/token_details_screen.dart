import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../models/token.dart';
import '../config/theme.dart';
import '../services/token_details_service.dart';
import 'send_screen.dart';
import '../widgets/gradient_button.dart';
import 'package:provider/provider.dart';
import '../services/app_state_provider.dart';
import '../services/notification_service.dart';
import '../widgets/glass_notification.dart';
import '../widgets/custom_loader.dart';
import '../widgets/skeleton_loader.dart';
import 'burner_screen.dart';
import '../widgets/token_price_chart.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:share_plus/share_plus.dart';
import 'package:cached_network_image/cached_network_image.dart';

class TokenDetailsScreen extends StatefulWidget {
  final Token token;

  const TokenDetailsScreen({super.key, required this.token});

  @override
  State<TokenDetailsScreen> createState() => _TokenDetailsScreenState();
}

class _TokenDetailsScreenState extends State<TokenDetailsScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  final TokenDetailsService _detailsService = TokenDetailsService();
  bool _isLoading = true;
  bool _isChartLoading = false;
  String? _loadError;
  late TabController _tabController;
  late Token _token;
  Timer? _refreshTimer;

  // Chart state
  final List<Map<String, dynamic>> _chartData = [];
  String _selectedTimeframe = '1d';
  Map<String, dynamic>? _dexData;
  final bool _showDexChart = false;
  bool _isTokenAddressPressed = false;

  static const String _kMobileUA =
      "Mozilla/5.0 (iPhone; CPU iPhone OS 17_2 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.2 Mobile/15E148 Safari/604.1";

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _token = widget.token;
    _tabController = TabController(length: 2, vsync: this);

    _refreshTimer?.cancel();
    _loadTokenDetails();
    _refreshTimer = Timer.periodic(const Duration(seconds: 6), (timer) {
      _loadTokenDetails();
    });

    _loadChartData();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _tabController.dispose();
    _refreshTimer?.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _refreshTimer?.cancel();
    } else if (state == AppLifecycleState.resumed) {
      _refreshTimer?.cancel();
      _refreshTimer = Timer.periodic(const Duration(seconds: 6), (timer) {
        _loadTokenDetails();
      });
    }
  }

  Future<void> _loadTokenDetails() async {
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final details =
          await _detailsService.getDexScreenerData(_token.mintAddress);
      if (!mounted) return;
      setState(() {
        _dexData = details;
        _isLoading = false;
      });
      if (_dexData != null &&
          (_dexData!['pairAddress'] != null || _dexData!['url'] != null)) {
        _loadChartData();
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _loadError = 'Failed to load token details';
      });
    }
  }

  Future<void> _loadChartData() async {
    if (_dexData == null ||
        (_dexData!['pairAddress'] == null && _dexData!['url'] == null)) {
      return;
    }

    setState(() => _isChartLoading = true);

    setState(() {
      // Sort by time just in case
      _chartData.sort((a, b) => (a['time'] as int).compareTo(b['time'] as int));

      _isChartLoading = false;
    });
    // }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final provider = Provider.of<AppStateProvider>(context);
    try {
      _token = provider.tokens.firstWhere(
        (t) => t.mintAddress == widget.token.mintAddress,
        orElse: () => _token,
      );
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    Provider.of<AppStateProvider>(context);

    final currencyFormatter =
        NumberFormat.currency(symbol: '\$', decimalDigits: 2);

    return Scaffold(
      body: Container(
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
                child: CustomScrollView(
                  physics: const BouncingScrollPhysics(
                      parent: AlwaysScrollableScrollPhysics()),
                  slivers: [
                    CupertinoSliverRefreshControl(
                      onRefresh: () async {
                        await _loadTokenDetails();
                        // if (mounted) {
                        await Provider.of<AppStateProvider>(context,
                                listen: false)
                            .updateSpecificToken(_token.mintAddress);
                        // }
                      },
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
                                  child: const CustomLoader(
                                      width: 40, height: 40)),
                          ],
                        );
                      },
                    ),
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: const EdgeInsets.all(20),
                        child: Column(
                          children: [
                            _buildHeader(currencyFormatter),
                            // const SizedBox(height: 24),
                            const SizedBox(height: 32),
                            _buildActionButtons(context),
                            const SizedBox(height: 16),
                            _buildWatchlistButton(context),
                            const SizedBox(height: 32),
                            if (!_token.isNft) ...[
                              const Row(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceBetween,
                                children: [
                                  // Text(
                                  //   'Price Chart',
                                  //   style: TextStyle(
                                  //     color: Colors.white,
                                  //     fontSize: 18,
                                  //     fontWeight: FontWeight.bold,
                                  //   ),
                                  // ),
                                  // Row(
                                  //   children: [
                                  //     Text(
                                  //       "DexScreener",
                                  //       style: TextStyle(
                                  //           color: _showDexChart
                                  //               ? Colors.white
                                  //               : Colors.grey,
                                  //           fontSize: 12),
                                  //     ),
                                  //     const SizedBox(width: 8),
                                  //     Switch(
                                  //       value: _showDexChart,
                                  //       onChanged: (val) =>
                                  //           setState(() => _showDexChart = val),
                                  //       activeColor: AppTheme.neonPurple,
                                  //       activeTrackColor: AppTheme.neonPurple
                                  //           .withValues(alpha: 0.3),
                                  //       inactiveThumbColor: Colors.white,
                                  //       inactiveTrackColor:
                                  //           Colors.grey.withValues(alpha: 0.3),
                                  //     ),
                                  //     const SizedBox(width: 8),
                                  //     Text(
                                  //       "Native",
                                  //       style: TextStyle(
                                  //           color: !_showDexChart
                                  //               ? Colors.white
                                  //               : Colors.grey,
                                  //           fontSize: 12),
                                  //     ),
                                  //   ],
                                  // ),
                                ],
                              ),
                              // const SizedBox(height: 16),
                              IndexedStack(
                                index: _showDexChart ? 0 : 1,
                                children: [
                                  GestureDetector(
                                    onVerticalDragStart: (_) {},
                                    child: RepaintBoundary(
                                      child: TokenPriceChart(
                                        priceData: _chartData,
                                        timeframe: _selectedTimeframe,
                                        isLoading: _isChartLoading,
                                        onTimeframeChanged: (tf) {
                                          setState(
                                              () => _selectedTimeframe = tf);
                                          _loadChartData();
                                        },
                                      ),
                                    ),
                                  ),
                                  _buildDexEmbed(),
                                ],
                              ),
                              // const SizedBox(height: 24),
                            ],
                            _buildMergedDetails(currencyFormatter),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAppBar(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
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
          Flexible(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                _buildSmallIcon(28),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    _token.name,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      letterSpacing: 0.5,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: () {
              final String content =
                  "${_token.mintAddress}\n${_dexData?['url'] ?? 'https://dexscreener.com/solana/${_dexData?['pairAddress'] ?? _token.mintAddress}'}";
              Share.share(content);
            },
            icon: const Icon(Icons.ios_share, color: Colors.white, size: 20),
          ),
        ],
      ),
    );
  }

  Widget _buildSmallIcon(double size) {
    final isSOL =
        _token.mintAddress == 'So11111111111111111111111111111111111111112';

    Widget image;
    if (isSOL) {
      image = Image.asset('lib/imgs/sol.png',
          fit: BoxFit.cover, width: size, height: size);
      // } else if (isNULL) {
      //   image = Image.asset('lib/imgs/animated_nobg.gif',
      //       gaplessPlayback: true, fit: BoxFit.cover, width: size, height: size);
    } else if (_token.logoUrl != null && _token.logoUrl!.isNotEmpty) {
      image = CachedNetworkImage(
        imageUrl: _token.logoUrl!,
        fit: BoxFit.cover,
        width: size,
        height: size,
        placeholder: (context, url) => SizedBox(
          width: size,
          height: size,
          child: const Center(
            child:
                CircularProgressIndicator(strokeWidth: 2, color: Colors.grey),
          ),
        ),
        errorWidget: (context, url, error) => _buildFallbackIcon(size: size),
      );
    } else {
      return _buildFallbackIcon(size: size);
    }

    return ClipOval(child: image);
  }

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

  Widget _buildHeader(NumberFormat currencyFormatter) {
    // Custom formatter for price
    String formatPrice(double price) {
      if (price == 0) return '\$0.00';
      if (price < 0.01) {
        return '\$${price.toStringAsFixed(_token.decimals).replaceAll(RegExp(r'0*$'), '').replaceAll(RegExp(r'\.$'), '')}';
      }
      return currencyFormatter.format(price);
    }

    // New Left Side Stats
    final price =
        double.tryParse(_dexData?['priceUsd'] ?? '0') ?? _token.priceUsd;
    final mcap = double.tryParse(_dexData?['fdv']?.toString() ?? '0') ?? 0.0;
    final change24h =
        double.tryParse(_dexData?['priceChange']?['h24']?.toString() ?? '0') ??
            0.0;
    final isPositive = change24h >= 0;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // LEFT: Market Stats
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildStatLabel("Price"),
              Text(
                formatPrice(price),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                ),
              ),
              Text(
                "${isPositive ? '+' : ''}${change24h.toStringAsFixed(2)}%",
                style: TextStyle(
                  color: isPositive ? Colors.greenAccent : Colors.redAccent,
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),
              _buildStatLabel("Market Cap"),
              Text(
                NumberFormat.compactSimpleCurrency(locale: 'en_US')
                    .format(mcap),
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              // const SizedBox(height: 12),
              // _buildStatLabel("24h Change"),
              // Container(
              //   padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              //   decoration: BoxDecoration(
              //     color: (isPositive ? AppTheme.neonCyan : Colors.redAccent)
              //         .withValues(alpha: 0.1),
              //     borderRadius: BorderRadius.circular(4),
              //   ),
              //   child: Text(
              //     "${isPositive ? '+' : ''}${change24h.toStringAsFixed(2)}%",
              //     style: TextStyle(
              //       color: isPositive ? AppTheme.neonCyan : Colors.redAccent,
              //       fontSize: 14,
              //       fontWeight: FontWeight.bold,
              //     ),
              //   ),
              // ),
            ],
          ),
        ),

        // RIGHT: User Balance
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              _buildStatLabel("Balance", alignRight: true),
              if (_token.publicBalance > 0)
                Text(
                  _formatBalance(_token.publicBalance),
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    color: AppTheme.neonCyan,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              if (_token.privateBalance > 0)
                Text(
                  _formatBalance(_token.privateBalance),
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    color: Colors.purpleAccent,
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              Text(
                currencyFormatter.format(_token.valueUsd),
                textAlign: TextAlign.right,
                style: const TextStyle(
                  color: AppTheme.textGrey,
                  fontSize: 14,
                ),
              ),
              const SizedBox(height: 16),
              _buildStatLabel("Token Address", alignRight: true),
              GestureDetector(
                onTapDown: (_) => setState(() => _isTokenAddressPressed = true),
                onTapUp: (_) => setState(() => _isTokenAddressPressed = false),
                onTapCancel: () =>
                    setState(() => _isTokenAddressPressed = false),
                onTap: () {
                  setState(() => _isTokenAddressPressed = true);
                  Clipboard.setData(ClipboardData(text: _token.mintAddress));
                  NotificationService.show('Copied!',
                      type: NotificationType.info);
                  Future.delayed(const Duration(milliseconds: 100), () {
                    setState(() => _isTokenAddressPressed = false);
                  });
                },
                child: Text(
                  "${_token.mintAddress.substring(0, 6)}...${_token.mintAddress.substring(_token.mintAddress.length - 6)}",
                  style: TextStyle(
                    color: _isTokenAddressPressed
                        ? Colors.white.withValues(alpha: 0.5)
                        : Colors.white,
                    fontSize: 15,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildStatLabel(String text, {bool alignRight = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Text(
        text,
        textAlign: alignRight ? TextAlign.right : TextAlign.left,
        style: TextStyle(
          color: Colors.grey[400],
          fontSize: 12,
          fontWeight: FontWeight.w500,
        ),
      ),
    );
  }

  Widget _buildActionButtons(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: GradientButton(
            text: 'Send',
            icon: Icons.send_rounded,
            isGlass: true,
            height: 42,
            fontSize: 13,
            onPressed: () {
              HapticFeedback.mediumImpact();
              Navigator.push(
                context,
                MaterialPageRoute(
                  builder: (context) => SendScreen(
                    preselectedToken: _token,
                  ),
                ),
              );
            },
          ),
        ),
        const SizedBox(width: 8),
        if (!_token.isNft) ...[
          Expanded(
            child: GradientButton(
              text: 'Swap',
              icon: Icons.swap_horiz_rounded,
              isGlass: true,
              height: 42,
              fontSize: 13,
              onPressed: () {
                HapticFeedback.mediumImpact();
                Provider.of<AppStateProvider>(context, listen: false)
                    .navigateToSwap(from: _token);
              },
            ),
          ),
          const SizedBox(width: 8),
        ],
        Expanded(
          child: GradientButton(
            text: 'Nullify',
            icon: Icons.shield_rounded,
            isGlass: true,
            height: 42,
            fontSize: 13,
            onPressed: () {
              Provider.of<AppStateProvider>(context, listen: false)
                  .navigateToVault(token: _token);
            },
          ),
        ),
        if (!_token.isNft &&
            _token.mintAddress !=
                'So11111111111111111111111111111111111111112') ...[
          const SizedBox(width: 8),
          Expanded(
            child: GradientButton(
              text: 'Burn',
              icon: Icons.local_fire_department_rounded,
              isGlass: true,
              height: 42,
              fontSize: 13,
              onPressed: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (context) => BurnerScreen(token: _token),
                  ),
                );
              },
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildWatchlistButton(BuildContext context) {
    final provider = Provider.of<AppStateProvider>(context);
    final isWatched = provider.isWatched(_token.mintAddress);

    return GradientButton(
      text: isWatched ? '- Watchlist' : '+ Watchlist',
      icon: isWatched ? Icons.visibility_off_rounded : Icons.visibility_rounded,
      isGlass: true,
      height: 42,
      fontSize: 13,
      onPressed: () async {
        if (isWatched) {
          await provider.removeFromWatchlist(_token.mintAddress);
          if (mounted) {
            NotificationService.show('Removed from Watchlist',
                type: NotificationType.info);
          }
        } else {
          await provider.addToWatchlist(_token);
          if (mounted) {
            NotificationService.show('Added to Watchlist',
                type: NotificationType.success);
          }
        }
      },
    );
  }

  Widget _buildInfoRow(String label, String value, {bool copyable = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(color: Colors.grey[400], fontSize: 14),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              Flexible(
                child: Text(
                  value,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              if (copyable) ...[
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: () {
                    Clipboard.setData(ClipboardData(text: value));
                    NotificationService.show('Copied!',
                        type: NotificationType.info);
                  },
                  child: const Icon(Icons.copy_rounded,
                      color: AppTheme.neonPurple, size: 16),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  // _buildTokenIcon removed as it is now used in _buildSmallIcon and AppBar

  Widget _buildFallbackIcon({double size = 80.0}) {
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: Colors.grey[800],
        border: Border.all(color: Colors.white10),
      ),
      child: Center(
        child: Text(
          _token.symbol.isNotEmpty ? _token.symbol[0] : '?',
          style: TextStyle(
            color: Colors.white,
            fontSize: size * 0.4,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  Widget _buildDexEmbed() {
    final url =
        '${_dexData?['url'] ?? 'https://dexscreener.com/solana/${_dexData?['pairAddress'] ?? _token.mintAddress}'}?embed=1&theme=dark&trades=0&info=0';
    return Container(
      height: 400,
      decoration: BoxDecoration(
        color: AppTheme.spaceCard,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.glassBorder),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: RepaintBoundary(
          child: InAppWebView(
            key: ValueKey(url), // Force rebuild when URL changes
            gestureRecognizers: {
              Factory<VerticalDragGestureRecognizer>(
                  () => VerticalDragGestureRecognizer()),
              Factory<HorizontalDragGestureRecognizer>(
                  () => HorizontalDragGestureRecognizer()),
              Factory<ScaleGestureRecognizer>(() => ScaleGestureRecognizer()),
            },
            initialSettings: InAppWebViewSettings(
              userAgent: _kMobileUA, // Mobile UA for Cloudflare
              isInspectable: kDebugMode,
              javaScriptEnabled: true,
              domStorageEnabled: true,
              transparentBackground: true,
              supportZoom: false,
            ),
            initialUrlRequest: URLRequest(url: WebUri(url)),
          ),
        ),
      ),
    );
  }

  Widget _buildMergedDetails(NumberFormat currencyFormatter) {
    if (_isLoading) {
      return Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            SkeletonLoader(
                width: double.infinity,
                height: 24,
                borderRadius: BorderRadius.circular(8)),
            const SizedBox(height: 12),
            SkeletonLoader(
                width: double.infinity,
                height: 24,
                borderRadius: BorderRadius.circular(8)),
            const SizedBox(height: 12),
            SkeletonLoader(
                width: double.infinity,
                height: 24,
                borderRadius: BorderRadius.circular(8)),
            const SizedBox(height: 12),
            SkeletonLoader(
                width: 200, height: 24, borderRadius: BorderRadius.circular(8)),
          ],
        ),
      );
    }

    if (_loadError != null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.error_outline, color: Colors.grey[600], size: 48),
              const SizedBox(height: 16),
              Text(_loadError!, style: TextStyle(color: Colors.grey[500])),
              const SizedBox(height: 16),
              TextButton.icon(
                onPressed: _loadTokenDetails,
                icon: const Icon(Icons.refresh, color: AppTheme.neonPurple),
                label: const Text('Retry',
                    style: TextStyle(color: AppTheme.neonPurple)),
              ),
            ],
          ),
        ),
      );
    }

    // Dex Data
    final priceChange =
        _dexData != null ? (_dexData!['priceChange'] ?? {}) : {};
    final liquidity = _dexData != null ? (_dexData!['liquidity'] ?? {}) : {};
    final info = _dexData != null ? (_dexData!['info'] ?? {}) : {};

    // Stats
    final priceUsd =
        double.tryParse(_dexData?['priceUsd'] ?? '0') ?? _token.priceUsd;
    final volume24h =
        double.tryParse(_dexData?['volume']?['h24']?.toString() ?? '0') ?? 0;
    final marketCap =
        double.tryParse(_dexData?['marketCap']?.toString() ?? '0') ?? 0;

    Widget buildChangeItem(String label, dynamic value) {
      final val = double.tryParse(value?.toString() ?? '0') ?? 0;
      final color =
          val >= 0 ? const Color(0xFF00C853) : const Color(0xFFD32F2F);
      return Column(
        children: [
          Text(label, style: TextStyle(color: Colors.grey[400], fontSize: 12)),
          const SizedBox(height: 4),
          Text(
            '${val >= 0 ? '+' : ''}$val%',
            style: TextStyle(color: color, fontWeight: FontWeight.bold),
          ),
        ],
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          '${_token.isNft ? 'NFT' : 'Token'} Details',
          style: const TextStyle(
              color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold),
        ),
        const SizedBox(height: 16),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppTheme.spaceCard,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppTheme.glassBorder),
          ),
          child: Column(
            children: [
              // 1. Performance
              if (!_token.isNft && _dexData != null) ...[
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: [
                    buildChangeItem('1H', priceChange['h1']),
                    buildChangeItem('6H', priceChange['h6']),
                    buildChangeItem('24H', priceChange['h24']),
                  ],
                ),
                const Divider(color: AppTheme.glassBorder, height: 32),
              ],

              // 2. Liquidity (First, as requested)
              if (!_token.isNft) ...[
                _buildInfoRow('Liquidity',
                    '\$${NumberFormat.compact().format(double.tryParse(liquidity['usd']?.toString() ?? '0') ?? 0)}'),
                const Divider(color: AppTheme.glassBorder, height: 32),
              ],

              // 3. Market Stats (Price, Volume, Cap)
              if (!_token.isNft) ...[
                _buildInfoRow(
                  'Price',
                  () {
                    if (priceUsd < 0.01) {
                      String formatted = priceUsd.toStringAsFixed(9);
                      formatted = formatted
                          .replaceAll(RegExp(r'0*$'), '')
                          .replaceAll(RegExp(r'\.$'), '');
                      return '\$$formatted';
                    }
                    return currencyFormatter.format(priceUsd);
                  }(),
                ),
                const Divider(color: AppTheme.glassBorder, height: 32),
                _buildInfoRow(
                  '24h Volume',
                  '\$${NumberFormat.compact().format(volume24h)}',
                ),
                const Divider(color: AppTheme.glassBorder, height: 32),
                _buildInfoRow(
                  'Market Cap',
                  '\$${NumberFormat.compact().format(marketCap)}',
                ),
                const Divider(color: AppTheme.glassBorder, height: 32),
              ],

              // 4. Token Info
              _buildInfoRow('Mint Address', _token.mintAddress, copyable: true),

              if (!_token.isNft) ...[
                const Divider(color: AppTheme.glassBorder, height: 32),
                _buildInfoRow('Decimals', _token.decimals.toString()),
              ],

              const Divider(color: AppTheme.glassBorder, height: 32),

              // 5. Links & Socials
              Wrap(
                spacing: 12,
                runSpacing: 12,
                alignment: WrapAlignment.center,
                children: [
                  // Solscan
                  _buildLinkButton(
                      'Solscan',
                      'https://solscan.io/token/${_token.mintAddress}',
                      Icons.open_in_new_rounded),

                  // Dexscreener
                  if (!_token.isNft)
                    _buildLinkButton(
                        'Dexscreener',
                        _dexData?['url'] ??
                            'https://dexscreener.com/solana/${_dexData?['pairAddress'] ?? _token.mintAddress}',
                        Icons.show_chart_rounded),

                  if (info['websites'] != null)
                    for (var site in info['websites'])
                      _buildLinkButton(site['label'] ?? 'Website', site['url'],
                          Icons.language),

                  if (info['socials'] != null)
                    for (var social in info['socials'])
                      _buildLinkButton(
                          social['type'] == 'twitter' ||
                                  social['type'] == 'telegram'
                              ? ''
                              : (social['type'] ?? 'Social'),
                          social['url'],
                          social['type'] == 'twitter'
                              ? 'lib/imgs/x.png'
                              : 'lib/imgs/telegram.png'),
                ],
              )
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildLinkButton(String label, String url, dynamic iconSource) {
    return InkWell(
      onTap: () async {
        final lowerLabel = label.toLowerCase();
        // Check for common social apps that should open externally
        bool openExternally = lowerLabel == '' ||
            lowerLabel == 'x' ||
            lowerLabel.contains('twitter') ||
            lowerLabel.contains('telegram') ||
            lowerLabel.contains('discord') ||
            (iconSource is String && iconSource.contains('telegram'));

        if (openExternally) {
          final uri = Uri.parse(url);
          if (await canLaunchUrl(uri)) {
            await launchUrl(uri, mode: LaunchMode.externalApplication);
          } else {
            // Fallback to internal if external fails
            Provider.of<AppStateProvider>(context, listen: false)
                .navigateToBrowser(url);
          }
        } else {
          Provider.of<AppStateProvider>(context, listen: false)
              .navigateToBrowser(url);
        }
      },
      borderRadius: BorderRadius.circular(8),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: AppTheme.glassBorder),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (iconSource is IconData)
              Icon(iconSource, size: 16, color: AppTheme.neonPurple)
            else if (iconSource is String)
              Image.asset(iconSource, width: 16, height: 16),
            if (label.isNotEmpty) const SizedBox(width: 8),
            if (label.isNotEmpty)
              Text(label.substring(0, 1).toUpperCase() + label.substring(1),
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w500)),
          ],
        ),
      ),
    );
  }
}
