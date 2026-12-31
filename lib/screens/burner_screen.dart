import 'package:flutter/material.dart';
import 'package:null_wallet/widgets/glass_notification.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../models/token.dart';
import '../services/app_state_provider.dart';
import '../config/theme.dart';
import '../widgets/gradient_button.dart';
import '../widgets/custom_text_field.dart';
import '../utils/decimal_formatter.dart';
import '../services/notification_service.dart';

class BurnerScreen extends StatefulWidget {
  final Token? token;

  const BurnerScreen({super.key, this.token});

  @override
  State<BurnerScreen> createState() => _BurnerScreenState();
}

class _BurnerScreenState extends State<BurnerScreen> {
  final _amountController = TextEditingController();
  bool _isLoading = false;
  Token? _selectedToken;

  @override
  void initState() {
    super.initState();
    _selectedToken = widget.token;
  }

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<AppStateProvider>(context);

    // Initial selection logic
    if (_selectedToken == null) {
      final nonSolTokens = provider.tokens
          .where((t) =>
              t.mintAddress != 'So11111111111111111111111111111111111111112')
          .toList();
      if (nonSolTokens.isNotEmpty) {
        _selectedToken = nonSolTokens.first;
      } else if (provider.tokens.isNotEmpty) {
        // Fallback if only SOL exists (though user said non-SOL only)
        // We'll filter in the picker
        _selectedToken = provider.tokens.first;
      }
    }

    final effectiveToken = provider.tokens.firstWhere(
      (t) => t.mintAddress == _selectedToken?.mintAddress,
      orElse: () => _selectedToken ?? provider.tokens.first,
    );
    // Update local reference if strictly needed or just use current
    if (_selectedToken != null &&
        effectiveToken.mintAddress == _selectedToken!.mintAddress) {
      // logic to keep object fresh
      _selectedToken = effectiveToken;
    }

    // Filter tokens for picker: NON-SOL only
    final availableTokens = provider.tokens
        .where((t) =>
            t.mintAddress != 'So11111111111111111111111111111111111111112')
        .toList();

    // Safety check if user somehow navigates here with only SOL
    final isSOL = effectiveToken.mintAddress ==
        'So11111111111111111111111111111111111111112';

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: GestureDetector(
          onTap: _isLoading ? null : () => _showTokenSelector(availableTokens),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 1),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: AppTheme.glassBorder),
              boxShadow: [
                BoxShadow(
                  color: Colors.redAccent.withValues(alpha: 0.1),
                  blurRadius: 10,
                  spreadRadius: 1,
                )
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (effectiveToken.logoUrl != null && !isSOL)
                  ClipOval(
                    child: Image.network(effectiveToken.logoUrl!,
                        width: 24, height: 24),
                  ),
                if (isSOL)
                  Image.asset('lib/imgs/sol.png', width: 24, height: 24),
                const SizedBox(width: 8),
                Text(
                  isSOL
                      ? 'SOL (Cannot Burn)'
                      : '${effectiveToken.symbol} Burner',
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
        leading: IconButton(
          icon:
              const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Container(
        height: MediaQuery.of(context).size.height,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            colors: [
              Color(0xFF2E0000),
              Color(0xFF1A1A2E)
            ], // Reddish for danger? Or keep standardized. User said "identical".
            // Let's stick to standard deep space but maybe a red hint.
            // colors: [AppTheme.deepSpace, Color(0xFF1A1A2E)],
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
                  // No direction card needed, just "Burn Amount"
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

  void _showTokenSelector(List<Token> tokens) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      useRootNavigator: true,
      useSafeArea: true,
      builder: (context) => _BurnerTokenPickerSheet(
        tokens: tokens,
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

  Widget _buildAmountSection(Token token) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Burn Amount',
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
          prefixIcon: Icons.local_fire_department_rounded,
          suffixIcon: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextButton(
                onPressed: _isLoading
                    ? null
                    : () {
                        setState(() {
                          double maxAmount = token.privateBalance;
                          final formatter =
                              NumberFormat("#,##0.${'#' * token.decimals}");
                          _amountController.text = formatter.format(maxAmount);
                        });
                      },
                child: const Text(
                  'Max Pr',
                  style: TextStyle(
                      color: AppTheme.neonPurple,
                      fontSize: 12,
                      fontWeight: FontWeight.bold),
                ),
              ),
              TextButton(
                onPressed: _isLoading
                    ? null
                    : () {
                        setState(() {
                          double maxAmount = token.publicBalance +
                              token.privateBalance; // Use total balance
                          final formatter =
                              NumberFormat("#,##0.${'#' * token.decimals}");
                          _amountController.text = formatter.format(maxAmount);
                        });
                      },
                child: const Text(
                  'MAX',
                  style: TextStyle(
                      color: Colors.redAccent, fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerRight,
          child: Text(
            'Balance: ${NumberFormat('#,##0.#########').format(token.publicBalance + token.privateBalance)} ${token.symbol}',
            style: const TextStyle(color: AppTheme.textGrey, fontSize: 12),
          ),
        ),
      ],
    );
  }

  Widget _buildInfoSection() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.red.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.red.withValues(alpha: 0.3)),
      ),
      child: const Row(
        children: [
          Icon(Icons.warning_amber_rounded, color: Colors.redAccent, size: 24),
          SizedBox(width: 12),
          Expanded(
            child: Text(
              'Burning tokens is irreversible. Once confirmed, these assets will be permanently removed from your wallet and cannot be recovered.',
              style:
                  TextStyle(color: Colors.white70, fontSize: 13, height: 1.5),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildActionButton(Token token) {
    final isSOL =
        token.mintAddress == 'So11111111111111111111111111111111111111112';

    return GradientButton(
      text: 'Burn ${token.symbol}',
      icon: Icons.local_fire_department_rounded,
      isLoading: _isLoading,
      onPressed: isSOL ? null : () => _confirmAndBurn(token),
      isGlass: false,
      gradient: const LinearGradient(colors: [Colors.red, Colors.deepOrange]),
    );
  }

  void _confirmAndBurn(Token currentToken) async {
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

    if (amount > (currentToken.publicBalance + currentToken.privateBalance)) {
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
                border: Border.all(color: Colors.red.withValues(alpha: 0.5)),
                boxShadow: [
                  BoxShadow(
                    color: Colors.red.withValues(alpha: 0.2),
                    blurRadius: 20,
                    spreadRadius: 2,
                  )
                ],
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.local_fire_department_rounded,
                      size: 48, color: Colors.redAccent),
                  const SizedBox(height: 16),
                  Text(
                    'Burn ${currentToken.symbol}',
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
                        Text('Amount to Burn',
                            style: TextStyle(
                                color: Colors.grey[400], fontSize: 12)),
                        const SizedBox(height: 4),
                        Text(
                          '${_amountController.text} ${currentToken.symbol}',
                          style: const TextStyle(
                              color: Colors.redAccent,
                              fontSize: 18,
                              fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  const Text(
                    'This action is PERMANENT. You cannot undo this.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                        color: Colors.red,
                        fontSize: 13,
                        fontWeight: FontWeight.bold),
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
                          text: 'Confirm Burn',
                          onPressed: () => Navigator.pop(context, true),
                          gradient: const LinearGradient(
                              colors: [Colors.red, Colors.deepOrange]),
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

    _burnBackground(provider, currentToken, amount);
  }

  void _burnBackground(
      AppStateProvider provider, Token currentToken, double amount) async {
    try {
      // Implementation of burn logic in AppStateProvider/SolanaService
      await provider.burnToken(token: currentToken, amount: amount);

      // if (mounted) {
      setState(() {
        _amountController.clear();
        _isLoading = false;
      });
      NotificationService.show(
        'Burned Successfully!',
        type: NotificationType.success,
      );
      // Navigator.pop(context); // Go back after burn
      // }
    } catch (e) {
      // if (mounted) {
      final errorMsg = e.toString().replaceAll('Exception: ', '');
      NotificationService.show('Error: $errorMsg',
          type: NotificationType.error);
      // }
    } finally {
      setState(() => _isLoading = false);
    }
  }
}

class _BurnerTokenPickerSheet extends StatelessWidget {
  final List<Token> tokens;
  final Function(Token) onSelect;

  const _BurnerTokenPickerSheet({required this.tokens, required this.onSelect});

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
                  Text('Select Asset to Burn',
                      style: AppTheme.textTheme.displayMedium
                          ?.copyWith(fontSize: 20)),
                  const SizedBox(height: 16),
                  Expanded(
                    child: ListView.builder(
                      itemCount: tokens.length,
                      itemBuilder: (context, index) {
                        final token = tokens[index];

                        return ListTile(
                          leading: token.logoUrl != null
                              ? CircleAvatar(
                                  backgroundColor: Colors.transparent,
                                  backgroundImage: NetworkImage(token.logoUrl!))
                              : CircleAvatar(
                                  backgroundColor:
                                      Colors.redAccent.withValues(alpha: 0.2),
                                  child: Text(token.symbol[0],
                                      style:
                                          const TextStyle(color: Colors.white)),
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
                                NumberFormat('#,##0.####').format(
                                    token.publicBalance + token.privateBalance),
                                style: const TextStyle(
                                    color: Colors.white,
                                    fontWeight: FontWeight.bold),
                              ),
                              Text(
                                NumberFormat.currency(symbol: '\$').format(
                                    (token.publicBalance +
                                            token.privateBalance) *
                                        token.priceUsd),
                                style: const TextStyle(
                                    color: AppTheme.textGrey, fontSize: 12),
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
