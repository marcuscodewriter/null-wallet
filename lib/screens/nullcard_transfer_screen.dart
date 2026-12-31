import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../services/nullcard_service.dart';
import '../widgets/gradient_button.dart';

const _kBorder = Color(0x12FFFFFF);
const _kPurple = Color(0xFFAA7BF7);
const _kGreen = Color(0xFF34D399);

class NullCardTransferModal extends StatefulWidget {
  const NullCardTransferModal({super.key});
  @override
  State<NullCardTransferModal> createState() => _NullCardTransferModalState();
}

class _NullCardTransferModalState extends State<NullCardTransferModal> {
  final _recipientCtrl = TextEditingController();
  final _amountCtrl = TextEditingController();
  bool _sending = false;
  String? _error;
  String? _success;

  @override
  void dispose() {
    _recipientCtrl.dispose();
    _amountCtrl.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final recipient = _recipientCtrl.text.trim().toUpperCase();
    final amount = double.tryParse(_amountCtrl.text);
    if (recipient.isEmpty || amount == null || amount <= 0) {
      setState(() => _error = 'Enter a valid recipient and amount');
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
      _success = null;
    });
    final svc = Provider.of<NullCardService>(context, listen: false);
    final err = await svc.transfer(recipient, (amount * 100).round());
    if (mounted) {
      setState(() {
        _sending = false;
        if (err != null) {
          _error = err;
        } else {
          _success = 'Sent \$${amount.toStringAsFixed(2)} to $recipient';
          _recipientCtrl.clear();
          _amountCtrl.clear();
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final svc = context.watch<NullCardService>();
    final balance = svc.user?.fiatBalanceCents ?? 0;

    return Padding(
      padding:
          EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Text('Transfer Balance',
                    style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.9),
                        fontSize: 18,
                        fontWeight: FontWeight.bold)),
                const Spacer(),
                GestureDetector(
                  onTap: () => Navigator.of(context).pop(),
                  child: Icon(Icons.close_rounded,
                      color: Colors.white.withValues(alpha: 0.3), size: 22),
                ),
              ]),
              const SizedBox(height: 4),
              Text('Available: \$${(balance / 100).toStringAsFixed(2)}',
                  style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.25),
                      fontSize: 12)),
              const SizedBox(height: 20),
              _buildField('Recipient Display ID', _recipientCtrl,
                  hint: 'NC-XXXXXX', showPaste: true),
              const SizedBox(height: 12),
              _buildField('Amount (USD)', _amountCtrl,
                  hint: '0.00', keyboardType: TextInputType.number),
              const SizedBox(height: 20),
              if (_success != null) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: _kGreen.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: _kGreen.withValues(alpha: 0.15)),
                  ),
                  child: Row(children: [
                    Icon(Icons.check_circle_rounded,
                        color: _kGreen.withValues(alpha: 0.7), size: 16),
                    const SizedBox(width: 8),
                    Expanded(
                        child: Text(_success!,
                            style: TextStyle(
                                color: _kGreen.withValues(alpha: 0.8),
                                fontSize: 13,
                                fontWeight: FontWeight.w500))),
                  ]),
                ),
                const SizedBox(height: 12),
              ],
              if (_error != null) ...[
                Text(_error!,
                    style: TextStyle(
                        color: Colors.red.withValues(alpha: 0.8),
                        fontSize: 12)),
                const SizedBox(height: 12),
              ],
              GradientButton(
                text: 'Send',
                icon: Icons.send_rounded,
                isLoading: _sending,
                onPressed: _recipientCtrl.text.trim().isNotEmpty &&
                        _amountCtrl.text.isNotEmpty
                    ? _send
                    : null,
              ),
            ]),
      ),
    );
  }

  Widget _buildField(String label, TextEditingController controller,
      {String? hint, TextInputType? keyboardType, bool showPaste = false}) {
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(label,
          style: TextStyle(
              color: Colors.white.withValues(alpha: 0.35),
              fontSize: 12,
              fontWeight: FontWeight.w500)),
      const SizedBox(height: 6),
      TextField(
        controller: controller,
        keyboardType: keyboardType,
        textCapitalization: TextCapitalization.characters,
        style:
            TextStyle(color: Colors.white.withValues(alpha: 0.8), fontSize: 14),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: TextStyle(
              color: Colors.white.withValues(alpha: 0.15), fontSize: 14),
          filled: true,
          fillColor: Colors.white.withValues(alpha: 0.03),
          border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: _kBorder)),
          enabledBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: _kBorder)),
          focusedBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: BorderSide(color: _kPurple.withValues(alpha: 0.4))),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
          suffixIcon: showPaste
              ? GestureDetector(
                  onTap: () async {
                    final data = await Clipboard.getData(Clipboard.kTextPlain);
                    if (data?.text != null) {
                      controller.text = data!.text!;
                      setState(() {});
                    }
                  },
                  child: Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Icon(Icons.paste_rounded,
                        color: _kPurple.withValues(alpha: 0.5), size: 18),
                  ),
                )
              : null,
          suffixIconConstraints:
              const BoxConstraints(minWidth: 36, minHeight: 36),
        ),
        onChanged: (_) => setState(() {}),
      ),
    ]);
  }
}
