import 'dart:math';

import 'package:flutter/material.dart';
import 'dart:async';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:intl/intl.dart';
import 'package:flutter_animate/flutter_animate.dart';
import '../services/app_state_provider.dart';
import '../models/token.dart';
import '../config/theme.dart';
import '../widgets/gradient_button.dart';
import '../widgets/custom_text_field.dart';
import 'qr_scanner_screen.dart';
import '../utils/decimal_formatter.dart';
import '../utils/app_formatters.dart';
import '../utils/logger.dart';
import '../services/notification_service.dart';
import '../widgets/glass_notification.dart';

class SendScreen extends StatefulWidget {
  final Token? preselectedToken;

  const SendScreen({super.key, this.preselectedToken});

  @override
  State<SendScreen> createState() => _SendScreenState();
}

class _SendScreenState extends State<SendScreen> {
  final _recipientController = TextEditingController();
  final _amountController = TextEditingController();
  bool _isPrivateMode = true;
  bool _isMaxAmount = false;

  Token? _selectedToken;
  bool _isLoading = false;
  final double _estimatedFee = 0.000005;
  String _usdValueDisplay = '\$0.00';

  Future<void> _updateUsdValue() async {
    final amount =
        double.tryParse(_amountController.text.replaceAll(',', '')) ?? 0;

    if (_selectedToken == null) {
      setState(() => _usdValueDisplay = '\$0.00');
      return;
    }

    double price = _selectedToken!.priceUsd;

    // Fetch if missing
    if (price <= 0) {
      final provider = Provider.of<AppStateProvider>(context, listen: false);
      price = await provider.getTokenPrice(_selectedToken!.mintAddress);
    }

    final value = amount * price;
    final formatter = NumberFormat.currency(locale: 'en_US', symbol: '\$');

    double maxPublicAmount = double.parse((max(
            _selectedToken!.publicBalance -
                (_selectedToken!.mintAddress ==
                        'So11111111111111111111111111111111111111112'
                    ? 5000.0 / 1e9
                    : 0),
            0))
        .toStringAsFixed(_selectedToken!.decimals));

    double maxAmount = _selectedToken!.mintAddress ==
            'So11111111111111111111111111111111111111112'
        ? (_isPrivateMode
            ? _selectedToken!.privateBalance +
                (_selectedToken!.publicBalance - 0.01)
            : (_selectedToken!.publicBalance -
                    ((5000.0 / 1e9) +
                        (_selectedToken!.privateBalance > 0
                            ? (7000 / 1e9)
                            : 0))) +
                _selectedToken!.privateBalance)
        : _selectedToken!.privateBalance + _selectedToken!.publicBalance;

    _isMaxAmount = _selectedToken!.mintAddress ==
            'So11111111111111111111111111111111111111112' &&
        ((amount == maxPublicAmount && !_isPrivateMode) || amount == maxAmount);

    // if (mounted) {
    setState(() {
      _usdValueDisplay = formatter.format(value);
    });
    // }
  }

  @override
  void initState() {
    super.initState();
    _selectedToken = widget.preselectedToken;
    _amountController.addListener(_updateUsdValue);
    // Load persisted private mode preference
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final provider = Provider.of<AppStateProvider>(context, listen: false);
      setState(() {
        _isPrivateMode = provider.sendPrivateMode;
      });
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final provider = Provider.of<AppStateProvider>(context);
    if (_selectedToken != null) {
      try {
        final freshToken = provider.tokens.firstWhere(
          (t) => t.mintAddress == _selectedToken!.mintAddress,
        );
        if (freshToken != _selectedToken) {
          _selectedToken = freshToken;
        }
      } catch (_) {}
    }
  }

  @override
  Widget build(BuildContext context) {
    Provider.of<AppStateProvider>(context);

    return Scaffold(
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: Text('Send Assets',
            style: AppTheme.textTheme.displayMedium?.copyWith(fontSize: 20)),
        leading: IconButton(
          icon:
              const Icon(Icons.arrow_back_ios_new_rounded, color: Colors.white),
          onPressed: () => Navigator.pop(context),
        ),
        actions: [
          Row(
            children: [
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
                onChanged: _isLoading
                    ? null
                    : (value) {
                        setState(() => _isPrivateMode = value);
                        Provider.of<AppStateProvider>(context, listen: false)
                            .setSendPrivateMode(value);
                      },
              ),
              const SizedBox(width: 8),
            ],
          ),
        ],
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
                  // Token Selector
                  Text('Asset', style: AppTheme.textTheme.bodyMedium),
                  const SizedBox(height: 8),
                  _buildTokenSelector(),

                  const SizedBox(height: 24),

                  // Recipient
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('To', style: AppTheme.textTheme.bodyMedium),
                      if (_isPrivateMode)
                        Expanded(
                          child: Padding(
                            padding: const EdgeInsets.only(left: 12),
                            child: Text(
                              '⚠️ Private transfers to Program/Token/CEX addresses = LOSS OF FUNDS',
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
                    controller: _recipientController,
                    hintText: 'Solana Address',
                    enabled: !_isLoading,
                    prefixIcon: Icons.wallet_rounded,
                    suffixIcon: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          icon: const Icon(Icons.content_paste_rounded,
                              color: AppTheme.neonPurple),
                          onPressed: _isLoading ? null : _pasteFromClipboard,
                        ),
                        IconButton(
                          icon: const Icon(Icons.qr_code_scanner_rounded,
                              color: AppTheme.neonPurple),
                          onPressed: _isLoading ? null : _scanQRCode,
                        ),
                      ],
                    ),
                  ),

                  const SizedBox(height: 24),

                  // Amount
                  Text('Amount', style: AppTheme.textTheme.bodyMedium),
                  const SizedBox(height: 8),
                  CustomTextField(
                    controller: _amountController,
                    hintText: '0.00',
                    enabled: !_isLoading,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    inputFormatters: [
                      DecimalTextInputFormatter(
                          decimalRange: _selectedToken?.decimals ?? 9)
                    ],
                    prefixIcon: Icons.attach_money_rounded,
                    suffixIcon: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TextButton(
                          onPressed: _isLoading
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
                          onPressed: _isLoading ? null : _setMaxAmount,
                          child: const Text(
                            'MAX',
                            style: TextStyle(
                                color: AppTheme.neonPurple,
                                fontWeight: FontWeight.bold),
                          ),
                        ),
                      ],
                    ),
                  ),

                  if (_selectedToken != null) ...[
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          _usdValueDisplay == '\$0.00'
                              ? ''
                              : '≈ $_usdValueDisplay',
                          style: TextStyle(
                            color: Colors.grey[400],
                            fontSize: 12,
                          ),
                        ),
                        Text(
                          'Available: ${NumberFormat('#,##0.#########').format(_selectedToken!.balance)} ${_selectedToken!.symbol}',
                          style: TextStyle(
                              color: _isPrivateMode
                                  ? AppTheme.neonPurple
                                  : AppTheme.neonCyan,
                              fontSize: 12,
                              fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ],

                  const SizedBox(height: 40),

                  // Fee Info
                  // GlassContainer(
                  //   padding: const EdgeInsets.all(16),
                  //   child: Row(
                  //     mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  //     children: [
                  //       Text('Network Fee',
                  //           style: AppTheme.textTheme.bodyMedium),
                  //       Text(
                  //         '~ $_estimatedFee SOL',
                  //         style: const TextStyle(
                  //             color: AppTheme.neonCyan,
                  //             fontWeight: FontWeight.bold),
                  //       ),
                  //     ],
                  //   ),
                  // ),

                  // const SizedBox(height: 24),

                  GradientButton(
                    text: 'Review & Send',
                    isLoading: _isLoading,
                    onPressed: _confirmAndSend,
                    isGlass: true,
                  ),
                ],
              ).animate().fadeIn().slideY(),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildTokenSelector() {
    final isSOL = _selectedToken?.mintAddress ==
        'So11111111111111111111111111111111111111112';
    return GestureDetector(
      onTap: _isLoading ? null : _showTokenSelectionSheet,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.3),
          borderRadius: BorderRadius.circular(16),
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
          children: [
            if (_selectedToken != null) ...[
              if (_selectedToken!.logoUrl != null)
                CircleAvatar(
                    backgroundColor: Colors.transparent,
                    backgroundImage: isSOL
                        ? Image.asset('lib/imgs/sol.png').image
                        : NetworkImage(_selectedToken!.logoUrl!))
              else if (isSOL)
                CircleAvatar(
                    backgroundColor: Colors.transparent,
                    backgroundImage: Image.asset('lib/imgs/sol.png').image)
              else
                CircleAvatar(
                    backgroundColor: AppTheme.neonPurple.withValues(alpha: 0.2),
                    child: Text(_selectedToken!.symbol.substring(0, 1),
                        style: TextStyle(
                            color:
                                Theme.of(context).brightness == Brightness.dark
                                    ? Colors.white
                                    : Colors.black))),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    _selectedToken!.symbol,
                    style: const TextStyle(
                        color: Colors.white,
                        fontWeight: FontWeight.bold,
                        fontSize: 16),
                  ),
                  Text(
                    _selectedToken!.name,
                    style:
                        const TextStyle(color: AppTheme.textGrey, fontSize: 12),
                  ),
                ],
              ),
            ] else ...[
              const CircleAvatar(
                backgroundColor: Colors.transparent,
                child: Icon(Icons.token, color: AppTheme.textGrey),
              ),
              const SizedBox(width: 12),
              Text('Select Asset', style: AppTheme.textTheme.bodyLarge),
            ],
            const Spacer(),
            const Icon(Icons.keyboard_arrow_down_rounded,
                color: AppTheme.textGrey),
          ],
        ),
      ),
    );
  }

  void _showTokenSelectionSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => _TokenSelectionSheet(
        onSelect: (token) {
          setState(() {
            _selectedToken = token;
            _updateUsdValue();
          });
          Navigator.pop(context);
        },
      ),
    );
  }

  void _pasteFromClipboard() async {
    final data = await Clipboard.getData('text/plain');
    if (data?.text != null) {
      setState(() => _recipientController.text = data!.text!);
    }
  }

  void _scanQRCode() async {
    final result = await Navigator.of(context, rootNavigator: true).push(
      MaterialPageRoute(builder: (context) => const QRScannerScreen()),
    );
    if (result != null && result is String) {
      setState(() => _recipientController.text = result);
    }
  }

  void _setMaxAmount() {
    if (_selectedToken != null) {
      double maxAmount = _selectedToken!.mintAddress ==
              'So11111111111111111111111111111111111111112'
          ? (_isPrivateMode
              ? _selectedToken!.privateBalance +
                  (_selectedToken!.publicBalance - 0.01)
              : (_selectedToken!.publicBalance -
                      ((5000.0 / 1e9) +
                          (_selectedToken!.privateBalance > 0
                              ? (7000 / 1e9)
                              : 0))) +
                  _selectedToken!.privateBalance)
          : _selectedToken!.privateBalance + _selectedToken!.publicBalance;

      _isMaxAmount = !_isPrivateMode &&
          _selectedToken!.mintAddress ==
              'So11111111111111111111111111111111111111112';

      // Ensure gas reserve for Public SOL
      // if (_selectedToken!.symbol == 'SOL') {
      //   maxAmount = maxAmount.clamp(0.0, double.infinity);
      // }

      setState(() {
        // Use NumberFormat to avoid scientific notation for small numbers, allow up to 9 decimals (or token decimals)
        final formatter =
            NumberFormat("#,##0.${'#' * _selectedToken!.decimals}");
        _amountController.text = formatter.format(maxAmount);
      });
    }
  }

  void _setMaxPrivateAmount() {
    if (_selectedToken != null) {
      double maxAmount = _selectedToken!.privateBalance;

      setState(() {
        final formatter =
            NumberFormat("#,##0.${'#' * _selectedToken!.decimals}");
        _amountController.text = formatter.format(maxAmount);
      });
    }
  }

  void _setMaxPublicAmount() {
    if (_selectedToken != null) {
      double maxAmount = max(
          _selectedToken!.publicBalance -
              (_selectedToken!.mintAddress ==
                      'So11111111111111111111111111111111111111112'
                  ? 5000.0 / 1e9
                  : 0),
          0);

      _isMaxAmount = _selectedToken!.mintAddress ==
          'So11111111111111111111111111111111111111112';

      setState(() {
        final formatter =
            NumberFormat("#,##0.${'#' * _selectedToken!.decimals}");
        _amountController.text = formatter.format(maxAmount);
      });
    }
  }

  void _confirmAndSend() async {
    HapticFeedback.mediumImpact();
    FocusScope.of(context).unfocus();
    final amount = double.tryParse(_amountController.text.replaceAll(',', ''));
    if (amount == null || amount <= 0) return;

    if (_selectedToken == null ||
        _recipientController.text.isEmpty ||
        _amountController.text.isEmpty) {
      NotificationService.show('Please fill all fields',
          type: NotificationType.error);
      return;
    }

    double maxAmount = _selectedToken!.mintAddress ==
            'So11111111111111111111111111111111111111112'
        ? (_isPrivateMode
            ? _selectedToken!.privateBalance +
                (_selectedToken!.publicBalance - 0.01)
            : (_selectedToken!.publicBalance -
                    ((5000.0 / 1e9) +
                        (_selectedToken!.privateBalance > 0
                            ? (7000 / 1e9)
                            : 0))) +
                _selectedToken!.privateBalance)
        : _selectedToken!.privateBalance + _selectedToken!.publicBalance;

    if (amount > maxAmount) {
      NotificationService.show('Amount exceeds maximum',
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
                  Icon(Icons.send_rounded,
                      size: 48,
                      color: _isPrivateMode
                          ? AppTheme.neonPurple
                          : AppTheme.neonCyan),
                  const SizedBox(height: 16),
                  const Text('Confirm Transaction',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 20,
                          fontWeight: FontWeight.bold)),
                  const SizedBox(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Sending', style: AppTheme.textTheme.bodyMedium),
                      Flexible(
                        child: Text(
                          '${AppFormatters.formatConfirmationNumber(amount)} ${_selectedToken!.symbol}',
                          style: TextStyle(
                              color: _isPrivateMode
                                  ? AppTheme.neonPurple
                                  : AppTheme.neonCyan,
                              fontWeight: FontWeight.bold),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const Divider(color: AppTheme.glassBorder, height: 24),
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Text('To', style: AppTheme.textTheme.bodyMedium),
                  ),
                  const SizedBox(height: 4),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.3),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      _recipientController.text,
                      style: const TextStyle(
                          color: Colors.white70,
                          fontFamily: 'monospace',
                          fontSize: 12),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('Fee', style: AppTheme.textTheme.bodyMedium),
                      Text(
                        '~ $_estimatedFee SOL',
                        style: const TextStyle(color: AppTheme.textGrey),
                      ),
                    ],
                  ),
                  if (_isMaxAmount && !_isPrivateMode) ...[
                    const SizedBox(height: 32),
                    Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.orange.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                            color: Colors.orange.withValues(alpha: 0.2)),
                      ),
                      child: const Text(
                        'Warning: You are sending all the public SOL balance of this account',
                        style: TextStyle(color: Colors.orange, fontSize: 12),
                        textAlign: TextAlign.center,
                      ),
                    ),
                  ],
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
    _sendTransactionBackground(provider, amount, _isMaxAmount);

    // // Clear UI immediately
    // if (mounted) {
    //   // Navigator.pop(context); // Don't pop
    //   NotificationService.show(
    //       context, 'Transaction Initiated... You can navigate away.',
    //       type: NotificationType.info);

    //   setState(() {
    //     _isLoading = false; // Stop loading UI immediately
    //     _amountController.clear();
    //     _recipientController.clear();
    //   });
    // }
  }

  Future<void> _sendTransactionBackground(
      AppStateProvider provider, double amount, bool isMaxAmount) async {
    try {
      if (_isPrivateMode) {
        await provider.sendPrivateTransaction(
          token: _selectedToken!,
          recipient: _recipientController.text,
          amount: amount,
        );
      } else {
        await provider.sendTransaction(
          recipientAddress: _recipientController.text,
          amount: amount,
          token: _selectedToken!,
          isMaxAmount: isMaxAmount,
        );
      }

      _selectedToken = provider.tokens.firstWhere(
          (token) => token.mintAddress == _selectedToken!.mintAddress,
          orElse: () => _selectedToken!);

      // Refresh specific token balance
      // Refresh specific token balance
      // if (_selectedToken != null) {
      //   await provider.updateSpecificToken(_selectedToken!.mintAddress);
      // }

      // if (mounted) {
      // Navigator.pop(context); // Don't pop
      NotificationService.show('Transaction Sent Successfully!',
          type: NotificationType.success);
      // }

      // Refresh balances before returning/resetting
      // provider.refreshWalletData();

      setState(() {
        _amountController.clear();
        _recipientController.clear();
        _isLoading = false;
      });
    } catch (e) {
      // if (mounted) {
      logError('$e');
      final errorMsg = e.toString().replaceAll('Exception: ', '');
      NotificationService.show('Error: $errorMsg',
          type: NotificationType.error);
      // }
    } finally {
      setState(() => _isLoading = false);
    }
  }
}

class _TokenSelectionSheet extends StatelessWidget {
  final Function(Token) onSelect;

  const _TokenSelectionSheet({required this.onSelect});

  @override
  Widget build(BuildContext context) {
    final provider = Provider.of<AppStateProvider>(context, listen: true);

    return Container(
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
              style: AppTheme.textTheme.displayMedium?.copyWith(fontSize: 20)),
          const SizedBox(height: 16),
          Expanded(
            child: ListView.builder(
              itemCount: provider.tokens.length,
              itemBuilder: (context, index) {
                final token = provider.tokens[index];
                return ListTile(
                  leading: token.logoUrl != null
                      ? CircleAvatar(
                          backgroundColor: Colors.transparent,
                          backgroundImage: NetworkImage(token.logoUrl!))
                      : token.mintAddress ==
                              'So11111111111111111111111111111111111111112'
                          ? CircleAvatar(
                              backgroundColor: Colors.transparent,
                              backgroundImage:
                                  Image.asset('lib/imgs/sol.png').image)
                          : const CircleAvatar(child: Icon(Icons.token)),
                  title: Text(token.symbol,
                      style: const TextStyle(
                          color: Colors.white, fontWeight: FontWeight.bold)),
                  subtitle: Text(token.name,
                      style: const TextStyle(color: AppTheme.textGrey)),
                  trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        NumberFormat('#,##0.####').format(token.balance),
                        style: const TextStyle(
                            color: Colors.white, fontWeight: FontWeight.bold),
                      ),
                      if (token.balance > 0)
                        Text(
                          NumberFormat.currency(locale: 'en_US', symbol: '\$')
                              .format(token.valueUsd),
                          style: TextStyle(
                            color: Colors.grey[400],
                            fontSize: 12,
                          ),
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
    );
  }
}
