import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import '../config/theme.dart';
import '../services/app_state_provider.dart';
import '../services/x402_service.dart';
import 'gradient_button.dart';
import 'glass_container.dart';
import '../services/notification_service.dart';
import 'glass_notification.dart';

class X402PaymentSheet extends StatefulWidget {
  final PaymentRequest request;
  final String origin;

  const X402PaymentSheet({
    super.key,
    required this.request,
    required this.origin,
  });

  @override
  State<X402PaymentSheet> createState() => _X402PaymentSheetState();
}

class _X402PaymentSheetState extends State<X402PaymentSheet> {
  bool _isLoading = false;

  @override
  Widget build(BuildContext context) {
    final isSol = widget.request.token == 'SOL';
    final symbol = isSol ? 'SOL' : 'USDC'; // Simplified for now

    return Container(
      decoration: const BoxDecoration(
        color: AppTheme.spaceCard,
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        border: Border(top: BorderSide(color: AppTheme.glassBorder)),
      ),
      padding: const EdgeInsets.all(24),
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
          const SizedBox(height: 20),

          // Header
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.neonCyan.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(Icons.lock_open_rounded,
                    color: AppTheme.neonCyan, size: 24),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Payment Required',
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 18,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      widget.origin,
                      style: const TextStyle(
                        color: AppTheme.textGrey,
                        fontSize: 14,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 24),

          // Amount
          GlassContainer(
            padding: const EdgeInsets.all(20),
            child: Column(
              children: [
                const Text(
                  'Amount to Pay',
                  style: TextStyle(color: AppTheme.textGrey, fontSize: 14),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '${widget.request.amount}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 32,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Text(
                        symbol,
                        style: const TextStyle(
                          color: AppTheme.neonCyan,
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 24),

          // Recipient
          const Text(
            'Recipient',
            style: TextStyle(color: AppTheme.textGrey, fontSize: 14),
          ),
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.black26,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppTheme.glassBorder),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    widget.request.recipient,
                    style: const TextStyle(
                      color: Colors.white,
                      fontFamily: 'monospace',
                      fontSize: 12,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 32),

          // Action
          GradientButton(
            text: 'Pay & Access',
            isLoading: _isLoading,
            onPressed: _processPayment,
          ),
          const SizedBox(height: 16),
          Center(
            child: TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text(
                'Cancel',
                style: TextStyle(color: AppTheme.textGrey),
              ),
            ),
          ),
          SizedBox(height: MediaQuery.of(context).padding.bottom),
        ],
      ),
    );
  }

  Future<void> _processPayment() async {
    setState(() => _isLoading = true);

    try {
      final provider = Provider.of<AppStateProvider>(context, listen: false);

      // Check balance
      final balance = widget.request.token == 'SOL'
          ? (provider.tokens.firstWhere((t) => t.symbol == 'SOL').publicBalance)
          : 0.0; // TODO: Handle USDC balance check

      if (balance < widget.request.amount) {
        throw Exception('Insufficient balance');
      }

      // Send transaction
      final token = provider.tokens.firstWhere(
        (t) =>
            t.symbol ==
            (widget.request.token == 'SOL' ? 'SOL' : widget.request.token),
        orElse: () => throw Exception('Token not found'),
      );

      final signature = await provider.sendTransaction(
        recipientAddress: widget.request.recipient,
        amount: widget.request.amount,
        token: token,
        memo: widget.request.reference, // Use reference as memo if available
      );

      if (mounted) {
        Navigator.pop(context, signature);
      }
    } catch (e) {
      // if (mounted) {
      setState(() => _isLoading = false);
      NotificationService.show('Payment failed: $e',
          type: NotificationType.error);
      // }
    }
  }
}
