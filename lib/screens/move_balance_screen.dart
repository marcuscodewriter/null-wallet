import 'package:flutter/material.dart';
import 'dart:async';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../models/token.dart';
import '../services/app_state_provider.dart';
import '../config/theme.dart';
import '../widgets/gradient_button.dart';
import '../widgets/custom_text_field.dart';
import '../utils/decimal_formatter.dart';
import '../utils/app_formatters.dart';
import '../services/notification_service.dart';
import '../widgets/glass_notification.dart';

class MoveBalanceScreen extends StatefulWidget {
  final Token? token;

  const MoveBalanceScreen({super.key, this.token});

  @override
  State<MoveBalanceScreen> createState() => _MoveBalanceScreenState();
}

class _MoveBalanceScreenState extends State<MoveBalanceScreen> {
  final _amountController = TextEditingController();
  bool _toPrivate = true; // Default: Public to Private
  final bool _isGasless = true; // Default to true for better UX
  bool _isLoading = false;
  Token? _selectedToken;

  @override
  void initState() {
    super.initState();
    _selectedToken = widget.token;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    // Move dependency logic to build or purely for initial setup if needed.
    // Provider access here is fine for initialization but listener updates come via build.
  }

  @override
  Widget build(BuildContext context) {
    // Reactive: Fetch latest token details from provider to ensure balance is up to date
    final provider = Provider.of<AppStateProvider>(context, listen: true);

    // Check for navigation request
    if (provider.vaultSelectedToken != null) {
      final requestedToken = provider.vaultSelectedToken!;
      // Use addPostFrameCallback to avoid setState during build and potential loops
      // checks if different to avoid redundant updates if provider doesn't clear immediately
      if (_selectedToken?.mintAddress != requestedToken.mintAddress) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          setState(() {
            _selectedToken = requestedToken;
          });
          provider.clearVaultRequest();
        });
      }
    }

    if (_selectedToken == null) {
      if (provider.tokens.isNotEmpty) {
        try {
          _selectedToken = provider.tokens.firstWhere(
            (t) =>
                t.mintAddress == 'So11111111111111111111111111111111111111112',
          );
        } catch (_) {
          _selectedToken = provider.tokens.first;
        }
      } else {
        return Scaffold(
          extendBodyBehindAppBar: true,
          body: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [AppTheme.deepSpace, Color(0xFF1A1A2E)],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
            child: const Center(
              child: CircularProgressIndicator(color: AppTheme.neonPurple),
            ),
          ),
        );
      }
    }

    final effectiveToken = provider.tokens.firstWhere(
      (t) => t.mintAddress == _selectedToken?.mintAddress,
      orElse: () => _selectedToken!,
    );

    // Update local state to keep it in sync (optional but good for consistency if we use _selectedToken elsewhere)
    if (_selectedToken != effectiveToken) {
      _selectedToken = effectiveToken;
    }

    final isSOL = effectiveToken.mintAddress ==
        'So11111111111111111111111111111111111111112';

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: GestureDetector(
          onTap: _isLoading ? null : () => _showTokenSelector(provider),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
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
                if (effectiveToken.logoUrl != null || isSOL)
                  ClipOval(
                    child: isSOL
                        ? Image.asset('lib/imgs/sol.png', width: 24, height: 24)
                        : Image.network(effectiveToken.logoUrl!,
                            width: 24, height: 24),
                  ),
                const SizedBox(width: 8),
                Text(
                  '${effectiveToken.symbol} Vault',
                  style:
                      AppTheme.textTheme.displayMedium?.copyWith(fontSize: 18),
                ),
                const SizedBox(width: 4),
                const Icon(Icons.keyboard_arrow_down_rounded,
                    color: Colors.white, size: 20),
              ],
            ),
          ),
        ),
        centerTitle: true,
        // leading: IconButton(
        //   icon:
        //       const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white),
        //   onPressed: () => Navigator.pop(context),
        // ),
      ),
      body: Container(
        height: MediaQuery.of(context).size.height,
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
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _buildDirectionCard(),
                  const SizedBox(height: 24),
                  _buildAmountSection(effectiveToken),
                  const SizedBox(height: 40),
                  _buildInfoSection(),
                  const SizedBox(height: 40),
                  _buildActionButton(effectiveToken),
                ],
              ).animate().fadeIn().slideY(),
            ),
          ),
        ),
      ),
    );
  }

  void _showTokenSelector(AppStateProvider provider) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      useRootNavigator: true,
      useSafeArea: true,
      builder: (context) => _MoveBalanceTokenPickerSheet(
        tokens: provider.tokens,
        onSelect: (token) {
          setState(() {
            _selectedToken = token;
            _amountController.clear();
          });
          Navigator.pop(context);
        },
      ),
    );
  }

  Widget _buildDirectionCard() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.3),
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
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              children: [
                Text('From',
                    style: TextStyle(color: Colors.grey[400], fontSize: 12)),
                const SizedBox(height: 8),
                Text(
                  _toPrivate ? 'Public' : 'Private',
                  style: TextStyle(
                    color: _toPrivate ? AppTheme.neonCyan : AppTheme.neonPurple,
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Balance',
                  style: TextStyle(color: Colors.grey[600], fontSize: 10),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: _isLoading
                ? null
                : () {
                    setState(() {
                      _toPrivate = !_toPrivate;
                      // _amountController.clear();
                    });
                  },
            icon: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: Colors.white.withValues(alpha: 0.1),
                border: Border.all(
                    color: AppTheme.neonPurple.withValues(alpha: 0.5)),
                boxShadow: [
                  BoxShadow(
                    color: AppTheme.neonPurple.withValues(alpha: 0.2),
                    blurRadius: 8,
                    spreadRadius: 1,
                  )
                ],
              ),
              child: const Icon(Icons.swap_horiz_rounded, color: Colors.white),
            ),
          ),
          Expanded(
            child: Column(
              children: [
                Text('To',
                    style: TextStyle(color: Colors.grey[400], fontSize: 12)),
                const SizedBox(height: 8),
                Text(
                  _toPrivate ? 'Private' : 'Public',
                  style: TextStyle(
                    color: _toPrivate ? AppTheme.neonPurple : AppTheme.neonCyan,
                    fontWeight: FontWeight.bold,
                    fontSize: 18,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _toPrivate ? 'Nullified' : 'Revealed',
                  style: TextStyle(color: Colors.grey[600], fontSize: 10),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAmountSection(Token token) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Amount',
          style: AppTheme.textTheme.bodyMedium,
        ),
        const SizedBox(height: 8),
        CustomTextField(
          controller: _amountController,
          hintText: '0.00',
          enabled: !_isLoading,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          inputFormatters: [
            DecimalTextInputFormatter(decimalRange: token.decimals)
          ],
          prefixIcon: Icons.attach_money_rounded,
          suffixIcon: TextButton(
            onPressed: _isLoading
                ? null
                : () {
                    setState(() {
                      // Determine source balance based on direction
                      // If _toPrivate is true, we are moving FROM Public
                      double maxAmount = _toPrivate
                          ? token.publicBalance
                          : token.privateBalance;

                      // Reserve 0.01 SOL for fees when moving FROM Public SOL
                      if (token.symbol == 'SOL' && _toPrivate) {
                        maxAmount =
                            (maxAmount - 0.01).clamp(0.0, double.infinity);
                      }

                      // Use full precision
                      final formatter =
                          NumberFormat("#,##0.${'#' * token.decimals}");
                      _amountController.text = formatter.format(maxAmount);
                    });
                  },
            child: const Text(
              'MAX',
              style: TextStyle(
                  color: AppTheme.neonPurple, fontWeight: FontWeight.bold),
            ),
          ),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerRight,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                'Public: ${NumberFormat('#,##0.#########').format(token.publicBalance)} ${token.symbol}',
                style: TextStyle(
                    color: _toPrivate ? AppTheme.neonCyan : AppTheme.textGrey,
                    fontSize: 12,
                    fontWeight:
                        _toPrivate ? FontWeight.bold : FontWeight.normal),
              ),
              Text(
                'Private: ${NumberFormat('#,##0.#########').format(token.privateBalance)} ${token.symbol}',
                style: TextStyle(
                    color:
                        !_toPrivate ? AppTheme.neonPurple : AppTheme.textGrey,
                    fontSize: 12,
                    fontWeight:
                        !_toPrivate ? FontWeight.bold : FontWeight.normal),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildInfoSection() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppTheme.glassBorder),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Icon(
                _toPrivate ? Icons.security_rounded : Icons.lock_open_rounded,
                color: _toPrivate ? AppTheme.neonPurple : AppTheme.neonCyan,
                size: 20,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  _toPrivate
                      ? 'Moving assets to your private balance makes them invisible on the public ledger.'
                      : 'Moving assets to your public balance makes them visible and tradable on standard DEXs.',
                  style: const TextStyle(
                      color: Colors.white70, fontSize: 13, height: 1.5),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildActionButton(Token token) {
    return GradientButton(
      text:
          '${_toPrivate ? 'Nullify' : 'Reveal'} ${token.mintAddress == 'So11111111111111111111111111111111111111112' ? 'SOL' : token.symbol}',
      icon: _toPrivate ? Icons.shield_rounded : Icons.lock_open_rounded,
      isLoading: _isLoading,
      onPressed: () => _confirmAndMove(token), // Pass token
      isGlass: true,
    );
  }

  void _confirmAndMove(Token currentToken) async {
    FocusScope.of(context).unfocus();

    if (_amountController.text.isEmpty) {
      NotificationService.show('Please enter an amount',
          type: NotificationType.error);
      return;
    }

    final amount = double.tryParse(_amountController.text.replaceAll(',', ''));
    if (amount == null || amount <= 0) {
      NotificationService.show('Invalid amount', type: NotificationType.error);
      return;
    }

    final availableBalance =
        _toPrivate ? currentToken.publicBalance : currentToken.privateBalance;

    if (amount > availableBalance) {
      NotificationService.show('Insufficient balance',
          type: NotificationType.error);
      return;
    }

    final confirmed = await showGeneralDialog<bool>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Dismiss',
      pageBuilder: (context, animation, secondaryAnimation) => const SizedBox(),
      transitionBuilder: (context, animation, secondaryAnimation, child) {
        return ScaleTransition(
          scale: CurvedAnimation(parent: animation, curve: Curves.easeOutBack),
          child: Dialog(
            backgroundColor: Colors.transparent,
            insetPadding: const EdgeInsets.all(20),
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
                  Icon(
                    _toPrivate ? Icons.shield_rounded : Icons.lock_open_rounded,
                    size: 48,
                    color: _toPrivate ? AppTheme.neonPurple : AppTheme.neonCyan,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    '${_toPrivate ? 'Nullify' : 'Reveal'} ${currentToken.mintAddress == 'So11111111111111111111111111111111111111112' ? 'SOL' : currentToken.symbol}',
                    style: const TextStyle(
                        color: Colors.white,
                        fontSize: 20,
                        fontWeight: FontWeight.bold),
                  ),
                  const SizedBox(height: 24),
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppTheme.glassBorder),
                    ),
                    child: Column(
                      children: [
                        Text('Amount',
                            style: TextStyle(
                                color: Colors.grey[400], fontSize: 12)),
                        const SizedBox(height: 4),
                        Text(
                          '${AppFormatters.formatConfirmationNumber(amount)} ${currentToken.symbol}',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 18,
                              fontWeight: FontWeight.bold),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text(
                    _toPrivate
                        ? 'This will move assets to your private balance.'
                        : 'This will make assets visible on the public ledger.',
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.grey, fontSize: 13),
                  ),
                  const SizedBox(height: 32),
                  Row(
                    children: [
                      Expanded(
                        child: TextButton(
                          onPressed: () => Navigator.pop(context, false),
                          child: const Text('Cancel',
                              style: TextStyle(color: Colors.grey)),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: GradientButton(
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
      },
    );

    if (confirmed != true) return;

    setState(() => _isLoading = true);

    final provider = Provider.of<AppStateProvider>(context, listen: false);

    // Execute in background
    _moveBalanceInBackground(provider, currentToken, amount);

    // if (mounted) {
    //   // Navigator.pop(context, true); // Don't Pop, just reset
    //   setState(() {
    //     _amountController.clear();
    //     _isLoading = false;
    //   });
    //   // NotificationService.show(
    //   //   context,
    //   //   '${_toPrivate ? "Nullify" : "Reveal"} Initiated...',
    //   //   type: NotificationType.info,
    //   // );
    // }
  }

  Future<void> _moveBalanceInBackground(
      AppStateProvider provider, Token currentToken, double amount) async {
    try {
      final wasPrivate = _toPrivate;
      await provider.moveTokenBalance(
        token: currentToken,
        amount: amount,
        toPrivate: _toPrivate,
        isGasless: !_toPrivate && _isGasless,
      );

      setState(() {
        _amountController.clear();
        _isLoading = false;
      });
      NotificationService.show(
        '${wasPrivate ? "Nullified" : "Revealed"} Successfully!',
        type: NotificationType.success,
      );
      // }
    } catch (e) {
      final errorMsg = e.toString().replaceAll('Exception: ', '');
      NotificationService.show('Error: $errorMsg',
          type: NotificationType.error);
    } finally {
      setState(() => _isLoading = false);
    }
  }
}

class _MoveBalanceTokenPickerSheet extends StatelessWidget {
  final List<Token> tokens;
  final Function(Token) onSelect;

  const _MoveBalanceTokenPickerSheet(
      {required this.tokens, required this.onSelect});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: () => Navigator.pop(context),
      behavior: HitTestBehavior.opaque,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        body: Align(
          alignment: Alignment.bottomCenter,
          child: GestureDetector(
            onTap: () {}, // Consume taps
            child: Container(
              height: MediaQuery.of(context).size.height * 0.7,
              decoration: const BoxDecoration(
                color: AppTheme.spaceCard,
                borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
              ),
              child: Column(
                children: [
                  const SizedBox(height: 16),
                  Container(width: 40, height: 4, color: Colors.grey[700]),
                  const SizedBox(height: 16),
                  Text('Select Asset',
                      style: AppTheme.textTheme.displayMedium
                          ?.copyWith(fontSize: 20)),
                  const SizedBox(height: 16),
                  Expanded(
                    child: ListView.builder(
                      itemCount: tokens.length,
                      itemBuilder: (context, index) {
                        final token = tokens[index];
                        final isSOL = token.mintAddress ==
                            'So11111111111111111111111111111111111111112';

                        return ListTile(
                          leading: token.logoUrl != null
                              ? CircleAvatar(
                                  backgroundColor: Colors.transparent,
                                  backgroundImage: NetworkImage(token.logoUrl!))
                              : isSOL
                                  ? CircleAvatar(
                                      backgroundColor: Colors.transparent,
                                      backgroundImage: Image.asset(
                                              'lib/imgs/sol.png',
                                              width: 32,
                                              height: 32)
                                          .image)
                                  : CircleAvatar(
                                      backgroundColor: AppTheme.neonPurple
                                          .withValues(alpha: 0.2),
                                      child: Text(token.symbol[0],
                                          style: const TextStyle(
                                              color: Colors.white)),
                                    ),
                          title: Text(token.symbol,
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold)),
                          subtitle: Text(token.name,
                              style: const TextStyle(color: AppTheme.textGrey)),
                          trailing: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                NumberFormat('#,##0.####')
                                    .format(token.balance),
                                style: const TextStyle(color: Colors.white),
                              ),
                              Text(
                                NumberFormat.currency(
                                        locale: 'en_US', symbol: '\$')
                                    .format(token.balance * token.priceUsd),
                                style: TextStyle(
                                    color: Colors.grey[400], fontSize: 12),
                              ),
                            ],
                          ),
                          onTap: () => onSelect(token),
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
