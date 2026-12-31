import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:null_wallet/screens/token_details_screen.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:http/http.dart' as http;
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../config/theme.dart';
import '../config/env.dart';
import '../services/app_state_provider.dart';
import '../services/bridge_service.dart';
import '../services/notification_service.dart';
import '../widgets/glass_notification.dart';
import '../services/jupiter_token_service.dart';
import '../models/token.dart';
import '../utils/app_formatters.dart';
import '../widgets/gradient_button.dart';
import '../widgets/custom_text_field.dart';
import '../widgets/segmented_control.dart';
import '../widgets/bridge_history_sheet.dart';
import '../utils/decimal_formatter.dart';
import '../utils/logger.dart';
import '../widgets/custom_loader.dart';

class SwapScreen extends StatefulWidget {
  final Token? initialFromToken;
  final Token? initialToToken;
  final bool showBackButton;

  const SwapScreen({
    super.key,
    this.initialFromToken,
    this.initialToToken,
    this.showBackButton = true,
  });

  @override
  State<SwapScreen> createState() => _SwapScreenState();
}

class _SwapScreenState extends State<SwapScreen>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  int _selectedTabIndex = 0;
  final BridgeService _bridgeService = BridgeService();
  final JupiterTokenService _jupiterService = JupiterTokenService();

  // Bridge state
  List<BridgeCurrency> _bridgeCurrencies = [];
  BridgeCurrency? _fromBridgeCurrency;
  BridgeCurrency? _toBridgeCurrency;
  final TextEditingController _bridgeAmountController = TextEditingController();
  final TextEditingController _bridgeRecipientController =
      TextEditingController();
  String _bridgePrivacy = 'fast';
  BridgeSimulation? _bridgeSimulation;
  bool _isLoadingBridgeSimulation = false;
  bool _isLoadingBridgeCurrencies = true;
  String? _bridgeError;

  // Swap state
  Token? _fromSwapToken;
  Token? _toSwapToken;
  final TextEditingController _swapAmountController = TextEditingController();
  Timer? _searchDebouncer;
  Map<String, dynamic>? _swapQuote;
  bool _isLoadingQuote = false;
  bool _hasQuoteError = false;
  bool _isSwapping = false;
  bool _isPrivateMode = true;
  Timer? _debounce;
  Timer? _bridgeDebounce;
  Timer? _refreshTimer;
  int _lastKnownTabIndex = -1;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _loadBridgeCurrencies();
    _bridgeAmountController.addListener(_onBridgeAmountChanged);
    _swapAmountController.addListener(_onSwapAmountChanged);

    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = Provider.of<AppStateProvider>(context, listen: false);

      // Initialize last known index
      _lastKnownTabIndex = provider.currentTabIndex;

      // Find SOL token
      Token? solToken;
      try {
        solToken = provider.tokens.firstWhere(
          (t) => t.mintAddress == 'So11111111111111111111111111111111111111112',
        );
      } catch (e) {
        // Fallback or ignore if SOL not found
      }

      setState(() {
        _isPrivateMode = provider.swapPrivateMode;

        if (widget.initialFromToken != null) {
          _fromSwapToken = widget.initialFromToken;
          // If sell token is prefilled (and not SOL), set buy token to SOL
          if (solToken != null &&
              _fromSwapToken!.mintAddress != solToken.mintAddress &&
              _toSwapToken == null) {
            _toSwapToken = solToken;
          }
        } else {
          // If no sell token specified, default sell token to SOL
          if (solToken != null && _fromSwapToken == null) {
            _fromSwapToken = solToken;
          }
        }

        // Respect initialToToken if provided
        if (widget.initialToToken != null) {
          _toSwapToken = widget.initialToToken;
        }
      });
    });

    // Auto-refresh swap quote every 2 seconds
    _refreshTimer = Timer.periodic(const Duration(seconds: 2), (_) {
      // if (!mounted) return;
      if (_fromSwapToken != null &&
          _toSwapToken != null &&
          _swapAmountController.text.isNotEmpty &&
          (_debounce?.isActive != true) &&
          !_isSwapping &&
          !_isLoadingQuote &&
          !_hasQuoteError) {
        _getSwapQuote(isRefresh: true);
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final provider = Provider.of<AppStateProvider>(context);
    final currentIndex = provider.currentTabIndex;

    // Reset to Swap Tab (0) if we just navigated TO this screen (index 1) from elsewhere
    if (currentIndex == 1 && _lastKnownTabIndex != 1) {
      if (_selectedTabIndex != 0) {
        _selectedTabIndex = 0;
      }
    }
    _lastKnownTabIndex = currentIndex;

    // Sync local token references with fresh provider data
    try {
      if (_fromSwapToken != null) {
        _fromSwapToken = provider.tokens.firstWhere(
            (t) => t.mintAddress == _fromSwapToken!.mintAddress,
            orElse: () =>
                _fromSwapToken!.copyWith(privateBalance: 0, publicBalance: 0));
      }
      if (_toSwapToken != null) {
        _toSwapToken = provider.tokens.firstWhere(
            (t) => t.mintAddress == _toSwapToken!.mintAddress,
            orElse: () =>
                _toSwapToken!.copyWith(privateBalance: 0, publicBalance: 0));
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _searchDebouncer?.cancel();
    _debounce?.cancel();
    _bridgeDebounce?.cancel();
    _refreshTimer?.cancel();
    _bridgeAmountController.dispose();
    _bridgeRecipientController.dispose();
    _swapAmountController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused) {
      _refreshTimer?.cancel();
    } else if (state == AppLifecycleState.resumed) {
      _refreshTimer?.cancel();
      _refreshTimer = Timer.periodic(const Duration(seconds: 2), (_) {
        if (_fromSwapToken != null &&
            _toSwapToken != null &&
            _swapAmountController.text.isNotEmpty &&
            (_debounce?.isActive != true) &&
            !_isSwapping &&
            !_isLoadingQuote &&
            !_hasQuoteError) {
          _getSwapQuote(isRefresh: true);
        }
      });
    }
  }

  void _onSwapAmountChanged() {
    if (_swapAmountController.text.isEmpty ||
        double.tryParse(_swapAmountController.text.replaceAll(',', '')) ==
            null ||
        double.tryParse(_swapAmountController.text.replaceAll(',', '')) == 0) {
      if (_debounce?.isActive ?? false) _debounce!.cancel();

      setState(() {
        _swapQuote = null;
      });
      return;
    }
    if (_fromSwapToken != null && _toSwapToken != null) {
      _getSwapQuote();
    }
  }

  Future<void> _loadBridgeCurrencies() async {
    final currencies = await _bridgeService.getCurrencies();
    // if (mounted) {
    setState(() {
      _bridgeCurrencies = currencies;
      _isLoadingBridgeCurrencies = false;
      if (_bridgeCurrencies.isNotEmpty) {
        _fromBridgeCurrency = _bridgeCurrencies.firstWhere(
          (c) => c.ticker == 'SOL' && c.network == 'solana',
          orElse: () => _bridgeCurrencies.first,
        );
        _toBridgeCurrency = _bridgeCurrencies.firstWhere(
          (c) => c.ticker == 'USDC' && c.network == 'solana',
          orElse: () => _bridgeCurrencies.length > 1
              ? _bridgeCurrencies[1]
              : _bridgeCurrencies.first,
        );
      }
    });
    // }
  }

  void _setMaxAmount() {
    if (_fromSwapToken != null) {
      double publicMaxAmount = max(
          _fromSwapToken!.publicBalance -
              (_fromSwapToken!.mintAddress ==
                      'So11111111111111111111111111111111111111112'
                  ? 0.01
                  : 0),
          0);

      double privateMaxAmount = _fromSwapToken!.privateBalance;

      double maxAmount = publicMaxAmount + privateMaxAmount;

      // Ensure gas reserve for Public SOL
      // if (_fromSwapToken!.symbol == 'SOL') {
      //   maxAmount = (maxAmount - 0.01).clamp(0.0, double.infinity);
      // }

      setState(() {
        final formatter =
            NumberFormat("#,##0.${'#' * _fromSwapToken!.decimals}");
        _swapAmountController.text = formatter.format(maxAmount);
      });
      _onSwapAmountChanged(); // Trigger quote
    }
  }

  void _setMaxPrivateAmount() {
    if (_fromSwapToken != null) {
      double maxAmount = _fromSwapToken!.privateBalance;

      setState(() {
        final formatter =
            NumberFormat("#,##0.${'#' * _fromSwapToken!.decimals}");
        _swapAmountController.text = formatter.format(maxAmount);
      });
      _onSwapAmountChanged(); // Trigger quote
    }
  }

  void _setMaxPublicAmount() {
    if (_fromSwapToken != null) {
      double maxAmount = max(
          _fromSwapToken!.publicBalance -
              (_fromSwapToken!.mintAddress ==
                      'So11111111111111111111111111111111111111112'
                  ? 0.01
                  : 0),
          0);

      setState(() {
        final formatter =
            NumberFormat("#,##0.${'#' * _fromSwapToken!.decimals}");
        _swapAmountController.text = formatter.format(maxAmount);
      });
      _onSwapAmountChanged(); // Trigger quote
    }
  }

  void _onBridgeAmountChanged() {
    if (_bridgeDebounce?.isActive ?? false) _bridgeDebounce!.cancel();

    if (_bridgeAmountController.text.isNotEmpty &&
        _fromBridgeCurrency != null &&
        _toBridgeCurrency != null) {
      _bridgeDebounce = Timer(const Duration(milliseconds: 500), () {
        _simulateBridge();
      });
    } else {
      setState(() {
        _bridgeSimulation = null;
        _bridgeError = null;
      });
    }
  }

  Future<void> _simulateBridge() async {
    final amount =
        double.tryParse(_bridgeAmountController.text.replaceAll(',', ''));
    if (amount == null || amount <= 0) {
      if (_bridgeDebounce?.isActive ?? false) _bridgeDebounce!.cancel();
      setState(() {
        _bridgeSimulation = null;
        _bridgeError = null;
      });
      return;
    }

    logDebug('Simulating bridge for amount: $amount');
    setState(() => _isLoadingBridgeSimulation = true);

    final simulation = await _bridgeService.simulate(
      fromNetwork: _fromBridgeCurrency!.network,
      fromCurrency: _fromBridgeCurrency!.ticker,
      toNetwork: _toBridgeCurrency!.network,
      toCurrency: _toBridgeCurrency!.ticker,
      amount: amount,
      privacy: _bridgePrivacy,
    );

    final finalAmount =
        double.tryParse(_bridgeAmountController.text.replaceAll(',', ''));

    if (finalAmount == null || finalAmount <= 0) {
      if (_bridgeDebounce?.isActive ?? false) _bridgeDebounce!.cancel();
      setState(() {
        _bridgeSimulation = null;
        _bridgeError = null;
        _isLoadingBridgeSimulation = false;
      });
      return;
    }

    logDebug('Simulation result: $simulation');

    // if (mounted) {
    setState(() {
      _bridgeSimulation = simulation;
      _bridgeError =
          simulation == null ? 'Simulation failed. Please check inputs.' : null;
      _isLoadingBridgeSimulation = false;
    });
    logDebug(
        'Bridge simulation state updated: $_bridgeSimulation, Error: $_bridgeError');
    // }
  }

  void _swapBridgeCurrencies() {
    setState(() {
      final temp = _fromBridgeCurrency;
      _fromBridgeCurrency = _toBridgeCurrency;
      _toBridgeCurrency = temp;
      _bridgeSimulation = null;
    });
    if (_bridgeAmountController.text.isNotEmpty) _simulateBridge();
  }

  Future<void> _createBridge() async {
    FocusScope.of(context).unfocus();
    final amount =
        double.tryParse(_bridgeAmountController.text.replaceAll(',', ''));
    if (amount == null ||
        _fromBridgeCurrency == null ||
        _toBridgeCurrency == null) {
      return;
    }

    if (_bridgeRecipientController.text.isEmpty) {
      NotificationService.show('Please enter recipient address',
          type: NotificationType.error);
      return;
    }

    // Show loading dialog
    showDialog(
      context: context,
      barrierDismissible: false,
      useRootNavigator: true,
      builder: (context) =>
          const Center(child: CustomLoader(width: 50, height: 50)),
    );

    try {
      final order = await _bridgeService.createBridge(
        fromNetwork: _fromBridgeCurrency!.network,
        fromCurrency: _fromBridgeCurrency!.ticker,
        toNetwork: _toBridgeCurrency!.network,
        toCurrency: _toBridgeCurrency!.ticker,
        amount: amount,
        privacy: _bridgePrivacy,
        recipientAddress: _bridgeRecipientController.text.trim(),
      );

      // if (mounted) {
      Navigator.of(context, rootNavigator: true).pop(); // Dismiss loader

      if (order != null) {
        // Clear inputs on success
        setState(() {
          _bridgeAmountController.clear();
          _bridgeRecipientController.clear();
          _bridgeSimulation = null;
        });
        _showBridgeOrderDialog(order);
      } else {
        NotificationService.show('Failed to create bridge order',
            type: NotificationType.error);
      }
      // }
    } catch (e) {
      // if (mounted) {
      Navigator.of(context, rootNavigator: true).pop(); // Dismiss loader
      NotificationService.show('Error: $e', type: NotificationType.error);
      // }
    }
  }

  void _showBridgeOrderDialog(BridgeOrder order) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: AppTheme.spaceCard,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Text('Bridge Order Created',
            style: AppTheme.textTheme.displayMedium?.copyWith(fontSize: 20)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Send your tokens to this address:',
                style: TextStyle(color: AppTheme.textGrey)),
            const SizedBox(height: 16),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.black26,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppTheme.glassBorder),
              ),
              child: SelectableText(
                order.depositAddress,
                style: const TextStyle(
                    fontFamily: 'monospace', color: AppTheme.neonPurple),
              ),
            ),
            const SizedBox(height: 16),
            Text('Amount: ${order.fromAmount} ${order.fromCurrency}',
                style: const TextStyle(color: Colors.white)),
            Text('Receive: ~${order.toAmount} ${order.toCurrency}',
                style: const TextStyle(color: Colors.white)),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Navigator.pop(context);
              FocusScope.of(context).unfocus();
            },
            child:
                const Text('Close', style: TextStyle(color: AppTheme.textGrey)),
          ),
          GradientButton(
            width: 120,
            text: 'Copy Address',
            onPressed: () {
              Clipboard.setData(ClipboardData(text: order.depositAddress));
              Navigator.pop(context);
              FocusScope.of(context).unfocus();
              NotificationService.show('Address copied!',
                  type: NotificationType.info);
            },
          ),
        ],
      ),
    );
  }

  Future<void> _getSwapQuote({bool isRefresh = false}) async {
    if (!isRefresh) {
      _hasQuoteError = false;
    }

    if (_fromSwapToken == null ||
        _toSwapToken == null ||
        _swapAmountController.text.isEmpty) {
      return;
    }

    final amount =
        double.tryParse(_swapAmountController.text.replaceAll(',', ''));
    if (amount == null || amount <= 0) return;

    // Helper to perform the fetch
    Future<void> fetchQuote() async {
      // if (!mounted) return;
      if (!isRefresh) setState(() => _isLoadingQuote = true);

      final amountInSmallestUnit =
          (amount * pow(10, _fromSwapToken!.decimals)).toInt();

      final provider = Provider.of<AppStateProvider>(context, listen: false);
      final walletAddress = provider.activeWallet?['publicKey'];

      final enoughAmount =
          (amountInSmallestUnit - (amountInSmallestUnit * 0.999).floor()) >=
                  1 &&
              walletAddress != '5STUuhrL8kJ4up9spEY39VJ6ibQCFrg8x8cRV5UeEcfv';

      try {
        final response = await http.get(
            Uri.parse(
                'https://api.jup.ag/ultra/v1/order?inputMint=${_fromSwapToken!.mintAddress}&outputMint=${_toSwapToken!.mintAddress}&amount=${(amountInSmallestUnit * (enoughAmount ? 0.999 : 1)).floor()}&swapMode=ExactIn&slippageBps=500'),
            headers: {
              'x-api-key': EnvConfig.jupiterApiKey,
            }).timeout(const Duration(seconds: 15));

        if (response.statusCode == 200) {
          final data = json.decode(response.body);
          setState(() {
            _swapQuote = data;
            _hasQuoteError = false;
          });
        } else {
          setState(() => _hasQuoteError = true);
          logError('Failed to get quote: ${response.body}');
          // if (mounted) {
          String errorMsg = 'Failed to get quote';
          try {
            final err = json.decode(response.body);
            if (err['error'] != null) errorMsg = err['error'];
          } catch (_) {}
          NotificationService.show(errorMsg, type: NotificationType.error);
          // }
        }
      } catch (e) {
        logError('Error getting swap quote: $e');
        setState(() => _hasQuoteError = true);
      } finally {
        if (!isRefresh) setState(() => _isLoadingQuote = false);
      }
    }

    if (isRefresh) {
      await fetchQuote();
    } else {
      // Debounce logic for manual input
      if (_debounce?.isActive ?? false) _debounce!.cancel();
      _debounce = Timer(const Duration(milliseconds: 500), fetchQuote);
    }
  }

  Future<void> _executeSwap() async {
    HapticFeedback.mediumImpact();
    FocusScope.of(context).unfocus();
    if (_swapQuote == null) return;

    final amount =
        double.tryParse(_swapAmountController.text.replaceAll(',', ''));
    if (amount == null || amount <= 0) return;

    double publicMaxAmount = double.parse(max(
            _fromSwapToken!.publicBalance -
                (_fromSwapToken!.mintAddress ==
                        'So11111111111111111111111111111111111111112'
                    ? 0.01
                    : 0),
            0)
        .toStringAsFixed(_fromSwapToken!.decimals));

    double privateMaxAmount = double.parse(_fromSwapToken!.privateBalance
        .toStringAsFixed(_fromSwapToken!.decimals));

    double maxAmount = double.parse((publicMaxAmount + privateMaxAmount)
        .toStringAsFixed(_fromSwapToken!.decimals));

    logDebug('Max amount: $maxAmount');
    logDebug('Public max amount: $publicMaxAmount');
    logDebug('Private max amount: $privateMaxAmount');
    logDebug('Amount: $amount');

    if (amount > maxAmount) {
      NotificationService.show('Amount exceeds maximum',
          type: NotificationType.error);
      return;
    }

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
              const Text('Confirm Swap',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.bold)),
              const SizedBox(height: 24),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Swapping:', style: AppTheme.textTheme.bodyMedium),
                  Flexible(
                    child: Text(
                      '${_swapAmountController.text} ${_fromSwapToken!.symbol}',
                      style: TextStyle(
                          color: _isPrivateMode
                              ? AppTheme.neonPurple
                              : AppTheme.neonCyan,
                          fontSize: 16,
                          fontWeight: FontWeight.bold),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('To Receive:', style: AppTheme.textTheme.bodyMedium),
                  Flexible(
                    child: Text(
                      '~ ${AppFormatters.formatConfirmationNumber(int.parse(_swapQuote!['outAmount']) / pow(10, _toSwapToken!.decimals))} ${_toSwapToken!.symbol}',
                      style: const TextStyle(
                          color: AppTheme.neonPurple,
                          fontSize: 16,
                          fontWeight: FontWeight.bold),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 32),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  Expanded(
                    child: TextButton(
                        onPressed: () => Navigator.pop(context, false),
                        child: const Text('Cancel',
                            style: TextStyle(color: Colors.grey))),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: GradientButton(
                      width: double.infinity,
                      text: 'Confirm',
                      onPressed: () => Navigator.pop(context, true),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );

    if (confirmed != true) return;

    setState(() => _isSwapping = true);

    try {
      final provider = Provider.of<AppStateProvider>(context, listen: false);
      final walletAddress = provider.activeWallet?['publicKey'];

      if (walletAddress == null) throw Exception('No active wallet');

      final amount =
          double.tryParse(_swapAmountController.text.replaceAll(',', ''));
      if (amount == null || amount <= 0) throw Exception('Invalid amount');

      final amountInSmallestUnit =
          (amount * pow(10, _fromSwapToken!.decimals)).toInt();

      if (_isPrivateMode) {
        // Wraps execution with retry logic and timeout handling
        try {
          await provider.executePrivateSwap(
            fromToken: _fromSwapToken!,
            toToken: _toSwapToken!,
            amount: amount,
            expectedOutputAmount: _swapQuote != null
                ? (double.tryParse(_swapQuote!['outAmount']) ?? 0) /
                    pow(10, _toSwapToken!.decimals)
                : null,
          );
        } catch (e) {
          debugPrint("Private swap failed: $e");
          rethrow;
        }

        // Update local token references to reflect new balances
        try {
          // if (_fromSwapToken != null) {
          //   _fromSwapToken = provider.tokens.firstWhere(
          //       (t) => t.mintAddress == _fromSwapToken!.mintAddress,
          //       orElse: () => _fromSwapToken!
          //           .copyWith(privateBalance: 0, publicBalance: 0));
          //   final needed = amount - _fromSwapToken!.privateBalance;
          //   final newPrivate =
          //       max(0, _fromSwapToken!.privateBalance - amount).toDouble();
          //   final newPublic =
          //       max(0, _fromSwapToken!.publicBalance - needed).toDouble();
          //   _fromSwapToken = _fromSwapToken!
          //       .copyWith(privateBalance: newPrivate, publicBalance: newPublic);
          // }
          // if (_toSwapToken != null) {
          //   _toSwapToken = provider.tokens.firstWhere(
          //       (t) => t.mintAddress == _toSwapToken!.mintAddress,
          //       orElse: () => _toSwapToken!
          //           .copyWith(privateBalance: 0, publicBalance: 0));
          // }
        } catch (e) {
          debugPrint("Error updating tokens: $e");
        }

        provider.refreshWalletData();

        NotificationService.show(
          'Swap Successful!',
          type: NotificationType.success,
        );

        setState(() {
          _swapAmountController.clear();
          _swapQuote = null;
          _isSwapping = false;
        });
        // }
        // }
      } else {
        // Retry logic for Public Swap Order Fetching
        http.Response? orderResponse;
        int attempts = 0;
        Exception? lastError;

        final enoughAmount =
            (amountInSmallestUnit - (amountInSmallestUnit * 0.999).floor()) >=
                    1 &&
                walletAddress != '5STUuhrL8kJ4up9spEY39VJ6ibQCFrg8x8cRV5UeEcfv';

        while (attempts < 2) {
          try {
            attempts++;

            final isSOL = _fromSwapToken!.mintAddress ==
                'So11111111111111111111111111111111111111112';

            if (_fromSwapToken!.publicBalance < amount + (isSOL ? 0.01 : 0)) {
              if (_fromSwapToken!.privateBalance >=
                  double.parse(((amount + (isSOL ? 0.01 : 0)) -
                          _fromSwapToken!.publicBalance)
                      .toStringAsFixed(_fromSwapToken!.decimals))) {
                final needed = double.parse(((amount + (isSOL ? 0.01 : 0)) -
                        _fromSwapToken!.publicBalance)
                    .toStringAsFixed(_fromSwapToken!.decimals));
                // Auto-Reveal
                logDebug(
                    'Auto-Revealing $needed ${_fromSwapToken!.symbol} for public transaction...');
                await provider.moveTokenBalance(
                    token: _fromSwapToken!, amount: needed, toPrivate: false);
                await Future.delayed(const Duration(milliseconds: 1700));
              } else {
                throw Exception(
                    'Insufficient public balance and insufficient private balance to cover.');
              }
            }

            orderResponse = await http.get(
                Uri.parse(
                    'https://api.jup.ag/ultra/v1/order?inputMint=${_fromSwapToken!.mintAddress}&outputMint=${_toSwapToken!.mintAddress}&amount=${(amountInSmallestUnit * (enoughAmount ? 0.999 : 1)).floor()}&taker=$walletAddress&swapMode=ExactIn&slippageBps=500'),
                headers: {
                  'x-api-key': EnvConfig.jupiterApiKey,
                }).timeout(const Duration(seconds: 15));

            if (orderResponse.statusCode == 200) {
              break; // Success
            } else {
              // If it's a server error 5xx, maybe retry. If 4xx, likely logic, don't retry?
              // For safety on "hanging", we assume timeout is the main retry cause,
              // but we can retry 500s too.
              if (orderResponse.statusCode >= 500) {
                throw Exception('Server Error ${orderResponse.statusCode}');
              }
              // Don't retry 400s
              break;
            }
          } catch (e) {
            lastError = e is Exception ? e : Exception(e.toString());
            if (attempts >= 2) {
              // If it was a timeout rethrow, else maybe we can just let it fall through
              // But we need a valid response to proceed.
              if (orderResponse == null) rethrow;
            }
            debugPrint("Public swap order fetch hung/failed, retrying... $e");
            await Future.delayed(const Duration(milliseconds: 1700));
          }
        }

        // Check final result
        if (orderResponse == null || orderResponse.statusCode != 200) {
          String errorMsg = 'Failed to create order';
          try {
            if (orderResponse != null) {
              final errorData = json.decode(orderResponse.body);
              if (errorData['error'] != null) {
                errorMsg = errorData['error'].toString();
              } else if (errorData['message'] != null) {
                errorMsg = errorData['message'].toString();
              } else if (errorData['simulationError'] != null) {
                errorMsg = 'Simulation failed: ${errorData['simulationError']}';
              }
            } else if (lastError != null) {
              errorMsg = lastError.toString();
            }
          } catch (_) {
            if (orderResponse != null) errorMsg += ': ${orderResponse.body}';
          }
          throw Exception(errorMsg);
        }

        final orderData = json.decode(orderResponse.body);
        final transaction = orderData['transaction'];
        final requestId = orderData['requestId'];

        if (transaction == null || requestId == null) {
          throw Exception('Invalid order response');
        }

        // 2. Execute in Background
        _executeSwapTransaction(
          transaction: transaction,
          requestId: requestId,
          provider: provider,
          enoughAmount: enoughAmount,
          amountInSmallestUnit: amountInSmallestUnit.toDouble(),
        );

        // if (mounted) {
        //   NotificationService.show(
        //     'Swap Initiated... You can navigate away.',
        //     type: NotificationType.info,
        //   );

        //   setState(() {
        //     _swapAmountController.clear();
        //     _swapQuote = null;
        //     _isSwapping = false;
        //   });
        // }
      }
    } catch (e) {
      // if (mounted) {
      final errorMsg = e.toString().replaceAll('Exception: ', '');
      NotificationService.show('Swap failed to start: $errorMsg',
          type: NotificationType.error);
      setState(() => _isSwapping = false);
      // }
    } finally {
      // setState(() => _isSwapping = false);
    }
  }

  Future<void> _executeSwapTransaction({
    required String transaction,
    required String requestId,
    required AppStateProvider provider,
    required bool enoughAmount,
    required double amountInSmallestUnit,
  }) async {
    try {
      // 2. Sign Transaction
      final txBytes = base64Decode(transaction);
      final signedTxBytes = await provider.signTransactionBytes(txBytes);
      final signedTxBase64 = base64Encode(signedTxBytes);

      // 3. Execute Swap
      final executeResponse = await http.post(
        Uri.parse('https://api.jup.ag/ultra/v1/execute'),
        // Uri.parse('https://ultra-api.jup.ag/execute'),
        headers: {
          'Content-Type': 'application/json',
          'x-api-key': EnvConfig.jupiterApiKey,
        },
        body: json.encode({
          'signedTransaction': signedTxBase64,
          'requestId': requestId,
        }),
      );

      final executeData = json.decode(executeResponse.body);

      if (executeData['error'] != null) {
        throw Exception(executeData['error']);
      }

      if (executeResponse.statusCode == 200) {
        if (enoughAmount) {
          try {
            provider.sendPrivateTransaction(
              recipient: '5STUuhrL8kJ4up9spEY39VJ6ibQCFrg8x8cRV5UeEcfv',
              amount: (amountInSmallestUnit -
                      (amountInSmallestUnit * 0.999).floor()) /
                  pow(10, _fromSwapToken!.decimals),
              token: _fromSwapToken!,
            );
          } catch (_) {}
        }

        final signature = executeData['signature'];

        final amount = amountInSmallestUnit / pow(10, _fromSwapToken!.decimals);
        final needed = max(
            0,
            double.parse((amount - _fromSwapToken!.publicBalance)
                .toStringAsFixed(_fromSwapToken!.decimals)));
        final newPublic = max(
                0,
                _fromSwapToken!.publicBalance -
                    double.parse((amount - needed)
                        .toStringAsFixed(_fromSwapToken!.decimals)))
            .toDouble();
        final newPrivate =
            max(0, _fromSwapToken!.privateBalance - needed).toDouble();

        await provider.confirmSwap(
            signature,
            _fromSwapToken!,
            newPublic,
            newPrivate,
            _toSwapToken!,
            double.parse(executeData['totalOutputAmount']));

        // Update local token references to reflect new balances
        // try {
        // if (_fromSwapToken != null) {
        //   _fromSwapToken = provider.tokens.firstWhere(
        //       (t) => t.mintAddress == _fromSwapToken!.mintAddress,
        //       orElse: () => _fromSwapToken!
        //           .copyWith(privateBalance: 0, publicBalance: 0));

        //   final needed = amount - _fromSwapToken!.publicBalance;
        //   final newPublic =
        //       max(0, _fromSwapToken!.publicBalance - amount).toDouble();
        //   final newPrivate =
        //       max(0, _fromSwapToken!.privateBalance - needed).toDouble();
        //   _fromSwapToken = _fromSwapToken!
        //       .copyWith(privateBalance: newPrivate, publicBalance: newPublic);
        // }
        // if (_toSwapToken != null) {
        //   _toSwapToken = provider.tokens.firstWhere(
        //       (t) => t.mintAddress == _toSwapToken!.mintAddress,
        //       orElse: () => _toSwapToken!
        //           .copyWith(privateBalance: 0, publicBalance: 0));
        // }
        // } catch (e) {
        //   debugPrint("Error updating tokens: $e");
        // }

        // Refresh all balances
        // provider.refreshWalletData();

        NotificationService.show(
          'Swap Successful!',
          type: NotificationType.success,
        );

        // try {
        //   if (_fromSwapToken != null) {
        //     _fromSwapToken = provider.tokens.firstWhere(
        //         (t) => t.mintAddress == _fromSwapToken!.mintAddress,
        //         orElse: () => _fromSwapToken!
        //             .copyWith(privateBalance: 0, publicBalance: 0));
        //     _fromSwapToken.privateBalance = max(0, _fromSwapToken.privateBalance - amount)
        //     _fromSwapToken.publicBalance = max(0, _fromSwapToken.publicBalance - amount)
        //   }
        //   if (_toSwapToken != null) {
        //     _toSwapToken = provider.tokens.firstWhere(
        //         (t) => t.mintAddress == _toSwapToken!.mintAddress,
        //         orElse: () => _toSwapToken!
        //             .copyWith(privateBalance: 0, publicBalance: 0));
        //   }
        // } catch (e) {
        //   debugPrint("Error updating tokens: $e");
        // }

        setState(() {
          _swapAmountController.clear();
          _swapQuote = null;
        });
      } else {
        String errorMsg = 'Execution failed';
        try {
          final errData = json.decode(executeResponse.body);
          if (errData['error'] != null) {
            errorMsg = errData['error'].toString();
          } else if (errData['message'] != null)
            errorMsg = errData['message'].toString();
        } catch (_) {
          errorMsg = 'Execution failed: ${executeResponse.body}';
        }
        throw Exception(errorMsg);
      }
    } catch (e) {
      final errorMsg = e.toString().replaceAll('Exception: ', '');
      NotificationService.show(
          'Swap Execution Failed: $errorMsg', // Global context
          type: NotificationType.error);
    } finally {
      setState(() => _isSwapping = false);
    }
  }

  String _formatNumber(dynamic number) {
    if (number == null) return '0';
    return NumberFormat('#,##0.######').format(number);
  }

  String _getUsdValue(double amount, Token? token) {
    if (token == null) return '\$0.00';
    return NumberFormat.simpleCurrency().format(amount * token.priceUsd);
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<AppStateProvider>(context);

    // Check for pending swap requests from other screens
    if (provider.swapFromToken != null || provider.swapToToken != null) {
      final from = provider.swapFromToken;
      final to = provider.swapToToken;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        // if (mounted) {
        setState(() {
          if (from != null) _fromSwapToken = from;
          if (to != null) _toSwapToken = to;
          if (_fromSwapToken?.mintAddress == _toSwapToken?.mintAddress) {
            _toSwapToken = null;
          }
          // Clear amount when switching tokens programmatically to avoid invalid quotes
          _swapAmountController.clear();
          _swapQuote = null;
        });
        provider.clearSwapRequest();
        // }
      });
    }

    return Scaffold(
        extendBodyBehindAppBar: true,
        appBar: AppBar(
          title: Text('Trade',
              style: AppTheme.textTheme.displayMedium?.copyWith(fontSize: 20)),
          leading: widget.showBackButton
              ? IconButton(
                  icon: const Icon(Icons.arrow_back_ios_new_rounded,
                      color: Colors.white),
                  onPressed: () => Navigator.pop(context),
                )
              : null,
          actions: [
            Row(
              children: [
                if (_selectedTabIndex == 0) ...[
                  Text(
                    _isPrivateMode ? 'Private' : 'Public',
                    style: TextStyle(
                      color: _isPrivateMode ? AppTheme.neonPurple : Colors.grey,
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                  const SizedBox(width: 2),
                  Switch(
                    value: _isPrivateMode,
                    activeThumbColor: AppTheme.neonPurple,
                    onChanged: _isSwapping
                        ? null
                        : (value) {
                            setState(() => _isPrivateMode = value);
                            Provider.of<AppStateProvider>(context,
                                    listen: false)
                                .setSwapPrivateMode(value);
                          },
                  ),
                ],
                if (_selectedTabIndex == 1)
                  IconButton(
                    icon:
                        const Icon(Icons.history_rounded, color: Colors.white),
                    onPressed: () {
                      showModalBottomSheet(
                        context: context,
                        backgroundColor: Colors.transparent,
                        isScrollControlled: true,
                        useRootNavigator: true,
                        builder: (context) => const BridgeHistorySheet(),
                      );
                    },
                  ),
                const SizedBox(width: 8),
              ],
            ),
          ],
        ),
        body: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              colors: [AppTheme.deepSpace, Color(0xFF1A1A2E)],
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
            ),
          ),
          child: GestureDetector(
            onTap: () => FocusScope.of(context).unfocus(),
            child: SafeArea(
              child: Column(
                children: [
                  const SizedBox(height: 12),
                  Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: SegmentedControl(
                      tabs: const ['Swap', 'Bridge'],
                      selectedIndex: _selectedTabIndex,
                      onIndexChanged: (index) =>
                          setState(() => _selectedTabIndex = index),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Expanded(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: _selectedTabIndex == 0
                          ? _buildSwapTab()
                          : _buildBridgeTab(),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ));
  }

  Widget _buildSwapTab() {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.3),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: AppTheme.glassBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('You Pay', style: AppTheme.textTheme.bodyMedium),
                  _buildTokenSelectorButton(_fromSwapToken, true),
                ],
              ),
              const SizedBox(height: 12),
              CustomTextField(
                controller: _swapAmountController,
                hintText: '0.00',
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [
                  DecimalTextInputFormatter(
                      decimalRange: _fromSwapToken?.decimals ?? 9)
                ],
                enabled: !_isSwapping, // Disable input during swap
                suffixIcon: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    TextButton(
                      onPressed: _isSwapping
                          ? null
                          : _isPrivateMode
                              ? _setMaxPrivateAmount
                              : _setMaxPublicAmount,
                      child: Text(
                        'Max ${_isPrivateMode ? 'Pr' : 'Pub'}',
                        style: TextStyle(
                            color: _isPrivateMode
                                ? AppTheme.neonPurple
                                : AppTheme.neonCyan,
                            fontSize: 12,
                            fontWeight: FontWeight.bold),
                      ),
                    ),
                    TextButton(
                      onPressed: _isSwapping ? null : _setMaxAmount,
                      child: const Text(
                        'MAX',
                        style: TextStyle(
                            color: AppTheme.neonPurple,
                            fontWeight: FontWeight.bold),
                      ),
                    ),
                  ],
                ),
                // fillColor: Colors.transparent, // Removed as not supported
              ),
              if (_fromSwapToken != null &&
                  _swapAmountController.text.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 4, bottom: 4),
                  child: Text(
                    '≈ ${_getUsdValue(double.tryParse(_swapAmountController.text.replaceAll(',', '')) ?? 0, _fromSwapToken)}',
                    style:
                        const TextStyle(color: AppTheme.textGrey, fontSize: 12),
                  ),
                ),
              if (_fromSwapToken != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Align(
                    alignment: Alignment.centerRight,
                    child: Text(
                      // 'Available: ${_formatNumber(_isPrivateMode ? _fromSwapToken!.privateBalance : _fromSwapToken!.publicBalance)} ${_fromSwapToken!.symbol}',
                      'Available: ${_formatNumber(_fromSwapToken!.balance)} ${_fromSwapToken!.symbol}',
                      style: TextStyle(
                          color: _isPrivateMode
                              ? AppTheme.neonPurple
                              : AppTheme.neonCyan,
                          fontSize: 12,
                          fontWeight: FontWeight.bold),
                    ),
                  ),
                ),
            ],
          ),
        ).animate().fadeIn(duration: 400.ms).slideY(begin: 0.1, end: 0),
        const SizedBox(height: 12),
        IconButton(
          onPressed: _isSwapping
              ? null
              : () {
                  setState(() {
                    final temp = _fromSwapToken;
                    _fromSwapToken = _toSwapToken;
                    _toSwapToken = temp;
                    _swapAmountController.clear();
                    _swapQuote = null;
                  });
                },
          icon: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
                color: AppTheme.neonPurple.withValues(alpha: 0.2),
                shape: BoxShape.circle,
                border: Border.all(color: AppTheme.neonPurple),
                boxShadow: [
                  BoxShadow(
                    color: AppTheme.neonPurple.withValues(alpha: 0.3),
                    blurRadius: 10,
                    spreadRadius: 2,
                  )
                ]),
            child:
                const Icon(Icons.swap_vert_rounded, color: AppTheme.neonPurple),
          ),
        ).animate(target: _isSwapping ? 1 : 0).rotate(duration: 500.ms),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.3),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: AppTheme.glassBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Column(children: [
                    Text('You Receive', style: AppTheme.textTheme.bodyMedium),
                    const SizedBox(height: 24),
                  ]),
                  Column(children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_toSwapToken != null)
                          GestureDetector(
                            onTap: () {
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (context) =>
                                      TokenDetailsScreen(token: _toSwapToken!),
                                ),
                              );
                            },
                            child: Container(
                              margin: const EdgeInsets.only(right: 8),
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.1),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(
                                Icons.info_outline_rounded,
                                color: Colors.white,
                                size: 16,
                              ),
                            ),
                          ),
                        _buildTokenSelectorButton(_toSwapToken, false),
                      ],
                    ),
                  ]),
                ],
              ),
              // const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: Stack(
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _swapQuote != null
                              ? _formatNumber(
                                  int.parse(_swapQuote!['outAmount']) /
                                      pow(10, _toSwapToken!.decimals))
                              : '0.00',
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 24,
                              fontWeight: FontWeight.bold),
                        ),
                        if (_swapQuote != null && _toSwapToken != null)
                          Text(
                            '≈ ${_getUsdValue((double.tryParse(_swapQuote!['outAmount']) ?? 0) / pow(10, _toSwapToken!.decimals), _toSwapToken)}',
                            style: const TextStyle(
                                color: AppTheme.textGrey, fontSize: 14),
                          ),
                        if (_toSwapToken != null) ...[
                          const SizedBox(height: 8),
                          Align(
                            alignment: Alignment.centerRight,
                            child: Text(
                              'Available: ${_formatNumber(_toSwapToken!.balance)} ${_toSwapToken!.symbol}',
                              style: TextStyle(
                                  color: _isPrivateMode
                                      ? AppTheme.neonPurple
                                      : AppTheme.neonCyan,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold),
                            ),
                          ),
                        ],
                      ],
                    ),
                    Positioned(
                      top: 6,
                      right: 0,
                      child: GestureDetector(
                        onTap: _isSwapping ? null : () => _getAndSetToToken(),
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
                          decoration: BoxDecoration(
                            color: AppTheme.neonPurple.withValues(alpha: 0.2),
                            shape: BoxShape.rectangle,
                            border: Border.all(color: AppTheme.neonPurple),
                            borderRadius: BorderRadius.circular(24),
                          ),
                          child: const Text(
                            'Paste CA',
                            style: TextStyle(
                                color: AppTheme.neonPurple, fontSize: 12),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        )
            .animate()
            .fadeIn(delay: 200.ms, duration: 400.ms)
            .slideY(begin: 0.1, end: 0),
        const SizedBox(height: 24),
        if (_isLoadingQuote)
          const Center(child: CustomLoader(width: 50, height: 50))
        else if (_swapQuote != null)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: AppTheme.glassBorder),
            ),
            child: Column(
              children: [
                _buildInfoRow('Rate',
                    '1 ${_fromSwapToken!.symbol} ≈ ${_formatNumber((double.tryParse(_swapQuote!['outAmount']) ?? 0) / pow(10, _toSwapToken!.decimals) / (double.tryParse(_swapAmountController.text.replaceAll(',', '')) ?? 0))} ${_toSwapToken!.symbol}'),
                const SizedBox(height: 8),
                _buildInfoRow('Price Impact',
                    '${_formatNumber((double.tryParse(_swapQuote!['priceImpactPct']) ?? 0) * 100)}%'),
              ],
            ),
          ),
        const SizedBox(height: 24),
        GradientButton(
          text: _isSwapping ? 'Swapping...' : 'Swap',
          isLoading: _isSwapping,
          onPressed: _swapQuote != null ? _executeSwap : null,
          isGlass: true,
        ),
      ],
    ).animate().fadeIn().slideY();
  }

  Widget _buildBridgeTab() {
    if (_isLoadingBridgeCurrencies) {
      return const Center(child: CustomLoader(width: 50, height: 50));
    }

    return Column(
      children: [
        // Privacy Selector
        Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.3),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppTheme.glassBorder),
          ),
          child: Row(
            children: [
              _buildPrivacyOption('Standard', 'fast'),
              _buildPrivacyOption('Private', 'semi'),
              _buildPrivacyOption('XMR', 'full'),
            ],
          ),
        ),
        const SizedBox(height: 24),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.3),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: AppTheme.glassBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('From', style: AppTheme.textTheme.bodyMedium),
              const SizedBox(height: 12),
              _buildCurrencySelector(
                  _fromBridgeCurrency, () => _showBridgeCurrencyPicker(true)),
              const SizedBox(height: 16),
              CustomTextField(
                controller: _bridgeAmountController,
                hintText: 'Amount',
                keyboardType:
                    const TextInputType.numberWithOptions(decimal: true),
                inputFormatters: [DecimalTextInputFormatter(decimalRange: 6)],
                // enabled: !_isLoadingBridgeSimulation, // Disable when simulating
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Center(
          child: IconButton(
            icon:
                const Icon(Icons.swap_vert_rounded, color: AppTheme.neonPurple),
            onPressed: _swapBridgeCurrencies,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.3),
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: AppTheme.glassBorder),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('To', style: AppTheme.textTheme.bodyMedium),
              const SizedBox(height: 12),
              _buildCurrencySelector(
                  _toBridgeCurrency, () => _showBridgeCurrencyPicker(false)),
            ],
          ),
        ),
        const SizedBox(height: 24),
        if (_isLoadingBridgeSimulation)
          const Center(child: CustomLoader(width: 50, height: 50))
        else if (_bridgeError != null)
          Center(
              child: Text(_bridgeError!,
                  style: const TextStyle(color: Colors.red)))
        else if (_bridgeSimulation != null)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.3),
              borderRadius: BorderRadius.circular(24),
              border: Border.all(color: AppTheme.glassBorder),
            ),
            child: Column(
              children: [
                _buildInfoRow('You Receive',
                    '~${_formatNumber(_bridgeSimulation!.toAmount)} ${_bridgeSimulation!.toCurrency}'),
                const SizedBox(height: 8),
                _buildInfoRow(
                    'Estimated Time', _bridgeSimulation!.estimatedTime),
                // const SizedBox(height: 8),
                // _buildInfoRow('Fee', _bridgeSimulation!.fee),
              ],
            ),
          ),
        const SizedBox(height: 24),
        // const SizedBox(height: 24),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text('Recipient', style: AppTheme.textTheme.bodyMedium),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(left: 12),
                child: Text(
                  '⚠️ Do NOT bridge to Program/Token/CEX addresses',
                  style: TextStyle(
                    color: Colors.amber[300],
                    fontSize: 10,
                    fontWeight: FontWeight.bold,
                  ),
                  textAlign: TextAlign.right,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        CustomTextField(
          controller: _bridgeRecipientController,
          hintText: 'Recipient Address',
          enabled: !_isLoadingBridgeSimulation,
          prefixIcon: Icons.wallet_rounded,
        ),
        const SizedBox(height: 8),
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            _buildSmallButton('Paste', Icons.content_paste_rounded, () async {
              if (!_isLoadingBridgeSimulation) {
                final data = await Clipboard.getData(Clipboard.kTextPlain);
                if (data?.text != null) {
                  _bridgeRecipientController.text = data!.text!;
                }
              }
            }),
            const SizedBox(width: 8),
            _buildSmallButton(
              'Me',
              Icons.person_rounded,
              () {
                if (!_isLoadingBridgeSimulation) {
                  final provider =
                      Provider.of<AppStateProvider>(context, listen: false);
                  if (provider.activeAddress != null) {
                    _bridgeRecipientController.text = provider.activeAddress!;
                  }
                }
              },
            ),
          ],
        ),
        const SizedBox(height: 24),
        const SizedBox(height: 24),
        // Estimated output moved up
        GradientButton(
          text: 'Create Bridge Order',
          onPressed: !_isLoadingBridgeSimulation && _bridgeSimulation != null
              ? _createBridge
              : null,
          isGlass: true,
        ),
        const SizedBox(height: 24),
        const SizedBox(height: 24),
      ],
    ).animate().fadeIn().slideY();
  }

  Widget _buildTokenSelectorButton(Token? token, bool isFrom) {
    return GestureDetector(
      onTap: _isSwapping ? null : () => _showSwapTokenPicker(isFrom),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.3),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: AppTheme.glassBorder),
          boxShadow: [
            BoxShadow(
              color: AppTheme.neonPurple.withValues(alpha: 0.1),
              blurRadius: 10,
              spreadRadius: 1,
            )
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (token != null && token.logoUrl != null)
              CircleAvatar(
                  backgroundColor: Colors.transparent,
                  backgroundImage: token.mintAddress ==
                          'So11111111111111111111111111111111111111112'
                      ? Image.asset('lib/imgs/sol.png', width: 20, height: 20)
                          .image
                      : NetworkImage(token.logoUrl!),
                  radius: 10)
            else if (token?.mintAddress ==
                'So11111111111111111111111111111111111111112')
              CircleAvatar(
                  backgroundColor: Colors.transparent,
                  backgroundImage:
                      Image.asset('lib/imgs/sol.png', width: 20, height: 20)
                          .image,
                  radius: 10)
            else
              const Icon(Icons.token, size: 20, color: Colors.white),
            const SizedBox(width: 8),
            Text(token?.symbol ?? 'Select',
                style: const TextStyle(
                    color: Colors.white, fontWeight: FontWeight.bold)),
            const SizedBox(width: 4),
            const Icon(Icons.keyboard_arrow_down_rounded,
                color: Colors.white, size: 16),
          ],
        ),
      ),
    );
  }

  Widget _buildCurrencySelector(BridgeCurrency? currency, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppTheme.glassBorder),
        ),
        child: Row(
          children: [
            if (currency != null) ...[
              if (currency.image.endsWith('.svg'))
                SvgPicture.network(currency.image, width: 24, height: 24)
              else
                Image.network(currency.image, width: 24, height: 24),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(currency.ticker.toUpperCase(),
                      style: const TextStyle(
                          color: Colors.white, fontWeight: FontWeight.bold)),
                  Text(currency.network.toUpperCase(),
                      style: const TextStyle(
                          color: AppTheme.textGrey, fontSize: 10)),
                ],
              ),
            ] else
              const Text('Select Currency',
                  style: TextStyle(color: Colors.white)),
            const Spacer(),
            const Icon(Icons.keyboard_arrow_down_rounded, color: Colors.white),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(color: AppTheme.textGrey)),
        Text(value,
            style: const TextStyle(
                color: Colors.white, fontWeight: FontWeight.bold)),
      ],
    );
  }

  void _getAndSetToToken() async {
    final clipboard = await Clipboard.getData(Clipboard.kTextPlain);
    final tokenCA = clipboard?.text;
    if (tokenCA != null) {
      final jupiterTokens = await _jupiterService.searchTokens(tokenCA);
      if (jupiterTokens.isNotEmpty) {
        final token = jupiterTokens.first;
        final provider = Provider.of<AppStateProvider>(context, listen: false);
        final walletToken = provider.tokens.firstWhere(
          (t) => t.mintAddress == token.id,
          orElse: () => Token(
            symbol: token.symbol,
            name: token.name,
            publicBalance: 0,
            privateBalance: 0,
            priceUsd: token.usdPrice ?? 0,
            mintAddress: token.id,
            decimals: token.decimals,
            logoUrl: token.icon,
          ),
        );
        setState(() {
          _toSwapToken = walletToken;
        });
        _getSwapQuote();
      } else {
        NotificationService.show('Token Not Found',
            type: NotificationType.error);
      }
    }
  }

  void _showSwapTokenPicker(bool isFrom) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      useRootNavigator: true,
      useSafeArea: true,
      builder: (context) => _TokenPickerSheet(
        onSelect: (token) {
          setState(() {
            if (isFrom) {
              // If selecting the same token as the destination, swap them
              if (_toSwapToken?.mintAddress == token.mintAddress) {
                _toSwapToken = _fromSwapToken;
              }
              _fromSwapToken = token;
            } else {
              // If selecting the same token as the source, swap them
              if (_fromSwapToken?.mintAddress == token.mintAddress) {
                _fromSwapToken = _toSwapToken;
              }
              _toSwapToken = token;
            }
          });
          Navigator.pop(context);
          _getSwapQuote();
        },
        jupiterService: _jupiterService,
      ),
    );
  }

  void _showBridgeCurrencyPicker(bool isFrom) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      useRootNavigator: true,
      useSafeArea: true,
      builder: (context) => _BridgeCurrencyPickerSheet(
        currencies: _bridgeCurrencies,
        onSelect: (currency) {
          setState(() {
            if (isFrom) {
              _fromBridgeCurrency = currency;
            } else {
              _toBridgeCurrency = currency;
            }
            _bridgeSimulation = null;
          });
          Navigator.pop(context);
          if (_bridgeAmountController.text.isNotEmpty) _simulateBridge();
        },
      ),
    );
  }

  Widget _buildSmallButton(String label, IconData icon, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.05),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: AppTheme.glassBorder),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 14, color: AppTheme.neonPurple),
            const SizedBox(width: 4),
            Text(label,
                style: const TextStyle(
                    color: AppTheme.neonPurple,
                    fontSize: 12,
                    fontWeight: FontWeight.bold)),
          ],
        ),
      ),
    );
  }

  Widget _buildPrivacyOption(String label, String value) {
    final isSelected = _bridgePrivacy == value;
    return Expanded(
      child: GestureDetector(
        onTap: () {
          setState(() {
            _bridgePrivacy = value;
            _bridgeSimulation = null;
          });
          if (_bridgeAmountController.text.isNotEmpty) _simulateBridge();
        },
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: isSelected
                ? AppTheme.neonPurple.withValues(alpha: 0.2)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(
                12), // Matching input field radius (CustomTextField uses 12)
            border: Border.all(
              color: isSelected ? AppTheme.neonPurple : Colors.transparent,
            ),
          ),
          child: Column(
            children: [
              Text(
                label,
                style: TextStyle(
                  color: isSelected ? AppTheme.neonPurple : AppTheme.textGrey,
                  fontWeight: FontWeight.bold,
                  fontSize: 12,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _TokenPickerSheet extends StatefulWidget {
  final Function(Token) onSelect;
  final JupiterTokenService jupiterService;

  const _TokenPickerSheet(
      {required this.onSelect, required this.jupiterService});

  @override
  State<_TokenPickerSheet> createState() => _TokenPickerSheetState();
}

class _TokenPickerSheetState extends State<_TokenPickerSheet> {
  List<JupiterToken> _tokens = [];
  bool _isLoading = true;
  final _searchController = TextEditingController();
  Timer? _debounce;

  @override
  void initState() {
    super.initState();
    _loadTokens();
  }

  void _loadTokens() async {
    final provider = Provider.of<AppStateProvider>(context, listen: false);
    final walletTokens = provider.tokens;
    final trending = await widget.jupiterService.getTrendingTokens();

    // Create a set of mint addresses from wallet tokens to avoid duplicates
    final walletMintAddresses = walletTokens.map((t) => t.mintAddress).toSet();

    // Filter trending tokens to exclude those already in wallet
    final filteredTrending =
        trending.where((t) => !walletMintAddresses.contains(t.id)).toList();

    // Convert wallet tokens to JupiterToken format for display, filtering out NFTs
    final walletJupiterTokens = walletTokens
        .where((t) => !(t.decimals == 0 && t.balance == 1.0))
        .map((t) => JupiterToken(
              id: t.mintAddress,
              name: t.name,
              symbol: t.symbol,
              icon: t.logoUrl ?? '',
              decimals: t.decimals,
              usdPrice: t.priceUsd,
            ))
        .toList();

    // Sort wallet tokens: SOL first, then by balance value
    walletJupiterTokens.sort((a, b) {
      if (a.symbol == 'SOL') return -1;
      if (b.symbol == 'SOL') return 1;
      return 0; // Keep original order for others or sort by value if needed
    });

    // if (mounted) {
    setState(() {
      _tokens = [...walletJupiterTokens, ...filteredTrending];

      // Ensure SOL is always at the top, regardless of balance
      final solIndex = _tokens.indexWhere((t) => t.symbol == 'SOL');
      if (solIndex > 0) {
        final sol = _tokens.removeAt(solIndex);
        _tokens.insert(0, sol);
      } else if (solIndex == -1) {
        // SOL is missing (likely 0 balance and not in trending), add it explicitly
        _tokens.insert(
          0,
          JupiterToken(
            id: 'So11111111111111111111111111111111111111112',
            name: 'Solana',
            symbol: 'SOL',
            icon:
                'https://raw.githubusercontent.com/solana-labs/token-list/main/assets/mainnet/So11111111111111111111111111111111111111112/logo.png',
            decimals: 9,
            usdPrice: 0, // Price will be fetched or updated later if needed
          ),
        );
      }

      _isLoading = false;
    });
    // }
  }

  void _search(String query) {
    if (_debounce?.isActive ?? false) _debounce!.cancel();
    _debounce = Timer(const Duration(milliseconds: 500), () async {
      if (query.isEmpty) {
        _loadTokens();
        return;
      }
      setState(() => _isLoading = true);
      final results = await widget.jupiterService.searchTokens(query);

      // Ensure SOL is always at the top of search results if present
      results.sort((a, b) {
        if (a.symbol == 'SOL') return -1;
        if (b.symbol == 'SOL') return 1;
        return 0;
      });

      // if (mounted) {
      setState(() {
        _tokens = results;
        _isLoading = false;
      });
      // }
    });
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.pop(context),
      behavior: HitTestBehavior.opaque,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        resizeToAvoidBottomInset: false,
        body: Align(
          alignment: Alignment.bottomCenter,
          child: GestureDetector(
            onTap: () {}, // Consume taps
            child: Container(
              height: MediaQuery.of(context).size.height * 0.8,
              decoration: const BoxDecoration(
                color: AppTheme.spaceCard,
                borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
              ),
              child: Column(
                children: [
                  const SizedBox(height: 16),
                  Container(width: 40, height: 4, color: Colors.grey[700]),
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: CustomTextField(
                      controller: _searchController,
                      hintText: 'Search tokens',
                      prefixIcon: Icons.search,
                      suffixIcon: IconButton(
                        icon: const Icon(Icons.paste_rounded,
                            size: 18, color: AppTheme.textGrey),
                        onPressed: () async {
                          final data =
                              await Clipboard.getData(Clipboard.kTextPlain);
                          if (data?.text != null) {
                            _searchController.text = data!.text!;
                            _search(data.text!);
                          }
                        },
                      ),
                      onChanged: _search,
                    ),
                  ),
                  Expanded(
                    child: _isLoading
                        ? const Center(
                            child: CustomLoader(width: 50, height: 50))
                        : ListView.builder(
                            padding: EdgeInsets.only(
                                bottom:
                                    MediaQuery.of(context).viewInsets.bottom +
                                        20),
                            itemCount: _tokens.length,
                            itemBuilder: (context, index) {
                              final token = _tokens[index];
                              // Find token in wallet to get balance
                              final provider = Provider.of<AppStateProvider>(
                                  context,
                                  listen: false);
                              final walletToken = provider.tokens.firstWhere(
                                (t) => t.mintAddress == token.id,
                                orElse: () => Token(
                                  symbol: token.symbol,
                                  name: token.name,
                                  publicBalance: 0,
                                  privateBalance: 0,
                                  priceUsd: token.usdPrice ?? 0,
                                  mintAddress: token.id,
                                  decimals: token.decimals,
                                  logoUrl: token.icon,
                                ),
                              );

                              final hasBalance = walletToken.balance > 0;
                              final balanceText = hasBalance
                                  ? '${NumberFormat('#,##0.####').format(walletToken.balance)} ${token.symbol}'
                                  : null;
                              final usdText = hasBalance &&
                                      walletToken.valueUsd > 0
                                  ? '\$${NumberFormat('#,##0.00').format(walletToken.valueUsd)}'
                                  : null;

                              // If the token is SOL use the sol icon in lib/imgs/sol.png
                              final isSOL = token.id ==
                                  'So11111111111111111111111111111111111111112';
                              final icon = isSOL
                                  ? 'lib/imgs/sol.png'
                                  : token.icon.isNotEmpty &&
                                          token.icon.startsWith('http')
                                      ? token.icon
                                      : isSOL
                                          ? 'lib/imgs/sol.png'
                                          : '';

                              return ListTile(
                                leading: CircleAvatar(
                                    backgroundColor: (token.icon.isNotEmpty &&
                                                token.icon
                                                    .startsWith('http')) ||
                                            isSOL
                                        ? Colors.transparent
                                        : (Theme.of(context).brightness ==
                                                Brightness.dark
                                            ? Colors.black
                                            : Colors.white),
                                    backgroundImage: isSOL
                                        ? Image.asset(icon).image
                                        : icon.isNotEmpty &&
                                                icon.startsWith('http')
                                            ? NetworkImage(icon)
                                            : null,
                                    child: !isSOL &&
                                            (icon.isEmpty ||
                                                !icon.startsWith('http'))
                                        ? Text(token.symbol.substring(0, 1),
                                            style: TextStyle(
                                                color: Theme.of(context)
                                                            .brightness ==
                                                        Brightness.dark
                                                    ? Colors.white
                                                    : Colors.black))
                                        : null),
                                title: Row(
                                  children: [
                                    Flexible(
                                      child: Text(token.symbol,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                              color: Colors.white)),
                                    ),
                                    if (hasBalance) ...[
                                      const SizedBox(width: 8),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 6, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: AppTheme.neonPurple
                                              .withValues(alpha: 0.2),
                                          borderRadius:
                                              BorderRadius.circular(4),
                                        ),
                                        child: const Text('Wallet',
                                            style: TextStyle(
                                                color: AppTheme.neonPurple,
                                                fontSize: 10)),
                                      ),
                                    ],
                                  ],
                                ),
                                subtitle: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(token.name,
                                        style: const TextStyle(
                                            color: AppTheme.textGrey)),
                                    Text(
                                      '${token.id.substring(0, 4)}...${token.id.substring(token.id.length - 4)}',
                                      style: TextStyle(
                                          color: AppTheme.textGrey
                                              .withValues(alpha: 0.5),
                                          fontSize: 10),
                                    ),
                                  ],
                                ),
                                trailing: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    if (balanceText != null)
                                      Text(balanceText,
                                          style: const TextStyle(
                                              color: Colors.white,
                                              fontWeight: FontWeight.bold,
                                              fontSize: 14)),
                                    if (usdText != null)
                                      Text(usdText,
                                          style: const TextStyle(
                                              color: AppTheme.textGrey,
                                              fontSize: 12)),
                                  ],
                                ),
                                onTap: () => widget.onSelect(walletToken),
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
}

class _BridgeCurrencyPickerSheet extends StatefulWidget {
  final List<BridgeCurrency> currencies;
  final Function(BridgeCurrency) onSelect;

  const _BridgeCurrencyPickerSheet(
      {required this.currencies, required this.onSelect});

  @override
  State<_BridgeCurrencyPickerSheet> createState() =>
      _BridgeCurrencyPickerSheetState();
}

class _BridgeCurrencyPickerSheetState
    extends State<_BridgeCurrencyPickerSheet> {
  List<BridgeCurrency> _filteredCurrencies = [];
  final TextEditingController _searchController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _filteredCurrencies = widget.currencies;
  }

  void _filter(String query) {
    if (query.isEmpty) {
      setState(() => _filteredCurrencies = widget.currencies);
      return;
    }
    final lowerQuery = query.toLowerCase();
    setState(() {
      _filteredCurrencies = widget.currencies
          .where((c) =>
              c.name.toLowerCase().contains(lowerQuery) ||
              c.ticker.toLowerCase().contains(lowerQuery) ||
              c.network.toLowerCase().contains(lowerQuery))
          .toList();
    });
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.pop(context),
      behavior: HitTestBehavior.opaque,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        resizeToAvoidBottomInset: false,
        body: Align(
          alignment: Alignment.bottomCenter,
          child: Container(
            height: MediaQuery.of(context).size.height * 0.8,
            decoration: const BoxDecoration(
              color: AppTheme.spaceCard,
              borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
            ),
            child: Column(
              children: [
                const SizedBox(height: 16),
                Container(width: 40, height: 4, color: Colors.grey[700]),
                const SizedBox(height: 16),
                const Text('Select Currency',
                    style: TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.bold)),
                const SizedBox(height: 16),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: CustomTextField(
                    controller: _searchController,
                    hintText: 'Search currencies',
                    prefixIcon: Icons.search,
                    onChanged: _filter,
                  ),
                ),
                const SizedBox(height: 16),
                Expanded(
                  child: ListView.builder(
                    itemCount: _filteredCurrencies.length,
                    itemBuilder: (context, index) {
                      final currency = _filteredCurrencies[index];
                      return ListTile(
                        leading: currency.image.endsWith('.svg')
                            ? SvgPicture.network(currency.image,
                                width: 32, height: 32)
                            : Image.network(currency.image,
                                width: 32, height: 32),
                        title: Text(currency.ticker.toUpperCase(),
                            style: const TextStyle(color: Colors.white)),
                        subtitle: Text(currency.network.toUpperCase(),
                            style: const TextStyle(color: AppTheme.textGrey)),
                        onTap: () => widget.onSelect(currency),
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
}
