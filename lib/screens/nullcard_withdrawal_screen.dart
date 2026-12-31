import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../services/nullcard_service.dart';
import '../widgets/gradient_button.dart';

const _kBorder = Color(0x12FFFFFF);
const _kPurple = Color(0xFFAA7BF7);
const _kGreen = Color(0xFF34D399);

class _WCurrency {
  final String symbol;
  final String name;
  final List<_WNetwork> networks;
  const _WCurrency(
      {required this.symbol, required this.name, required this.networks});
}

class _WNetwork {
  final String name;
  final String label;
  const _WNetwork({required this.name, required this.label});
}

const _currencies = [
  _WCurrency(symbol: 'USDT', name: 'Tether', networks: [
    _WNetwork(name: 'Ethereum', label: 'Ethereum (ERC-20)'),
    _WNetwork(name: 'Solana', label: 'Solana'),
    _WNetwork(name: 'Tron', label: 'Tron (TRC-20)'),
    _WNetwork(name: 'BSC', label: 'BNB Smart Chain'),
    _WNetwork(name: 'Polygon', label: 'Polygon'),
    _WNetwork(name: 'The Open Network', label: 'TON'),
  ]),
  _WCurrency(symbol: 'USDC', name: 'USD Coin', networks: [
    _WNetwork(name: 'Ethereum', label: 'Ethereum (ERC-20)'),
    _WNetwork(name: 'Solana', label: 'Solana'),
    _WNetwork(name: 'BSC', label: 'BNB Smart Chain'),
    _WNetwork(name: 'Polygon', label: 'Polygon'),
    _WNetwork(name: 'Base', label: 'Base'),
  ]),
  _WCurrency(
      symbol: 'BTC',
      name: 'Bitcoin',
      networks: [_WNetwork(name: 'Bitcoin', label: 'Bitcoin')]),
  _WCurrency(symbol: 'ETH', name: 'Ethereum', networks: [
    _WNetwork(name: 'Ethereum', label: 'Ethereum'),
    _WNetwork(name: 'Base', label: 'Base'),
  ]),
  _WCurrency(
      symbol: 'SOL',
      name: 'Solana',
      networks: [_WNetwork(name: 'Solana', label: 'Solana')]),
  _WCurrency(
      symbol: 'LTC',
      name: 'Litecoin',
      networks: [_WNetwork(name: 'Litecoin', label: 'Litecoin')]),
  _WCurrency(
      symbol: 'TRX',
      name: 'TRON',
      networks: [_WNetwork(name: 'Tron', label: 'Tron')]),
  _WCurrency(
      symbol: 'DOGE',
      name: 'Dogecoin',
      networks: [_WNetwork(name: 'Dogecoin', label: 'Dogecoin')]),
  _WCurrency(
      symbol: 'XRP',
      name: 'XRP',
      networks: [_WNetwork(name: 'Ripple', label: 'Ripple')]),
];

class NullCardWithdrawalModal extends StatefulWidget {
  const NullCardWithdrawalModal({super.key});
  @override
  State<NullCardWithdrawalModal> createState() =>
      _NullCardWithdrawalModalState();
}

enum _Step { pickCurrency, pickNetwork, form }

class _NullCardWithdrawalModalState extends State<NullCardWithdrawalModal> {
  _Step _step = _Step.pickCurrency;
  _WCurrency? _currency;
  _WNetwork? _network;
  final _amountCtrl = TextEditingController();
  final _addressCtrl = TextEditingController();
  final _memoCtrl = TextEditingController();
  Map<String, dynamic>? _quote;
  bool _loadingQuote = false;
  bool _submitting = false;
  String? _error;
  String? _successMsg;

  @override
  void dispose() {
    _amountCtrl.dispose();
    _addressCtrl.dispose();
    _memoCtrl.dispose();
    super.dispose();
  }

  Future<void> _fetchQuote() async {
    final amt = double.tryParse(_amountCtrl.text);
    if (amt == null || amt <= 0 || _currency == null || _network == null) {
      return;
    }
    setState(() => _loadingQuote = true);
    final svc = Provider.of<NullCardService>(context, listen: false);
    final quote = await svc.getWithdrawalQuote(
        _currency!.symbol, _network!.name, (amt * 100).round());
    if (mounted) {
      setState(() {
        _quote = quote;
        _loadingQuote = false;
      });
    }
  }

  Future<void> _submit() async {
    final amt = double.tryParse(_amountCtrl.text);
    if (amt == null ||
        amt <= 0 ||
        _addressCtrl.text.trim().isEmpty ||
        _currency == null ||
        _network == null) {
      return;
    }
    setState(() {
      _submitting = true;
      _error = null;
    });
    final svc = Provider.of<NullCardService>(context, listen: false);
    final err = await svc.createWithdrawal(
      currency: _currency!.symbol,
      network: _network!.name,
      address: _addressCtrl.text.trim(),
      amountCents: (amt * 100).round(),
      memo: _memoCtrl.text.isNotEmpty ? _memoCtrl.text : null,
    );
    if (mounted) {
      setState(() {
        _submitting = false;
        if (err != null) {
          _error = err;
        } else {
          _successMsg = 'Withdrawal submitted';
        }
      });
    }
  }

  void _goBack() {
    setState(() {
      if (_successMsg != null) {
        Navigator.of(context).pop();
        return;
      }
      switch (_step) {
        case _Step.form:
          _step = _network != null && _currency!.networks.length > 1
              ? _Step.pickNetwork
              : _Step.pickCurrency;
          _quote = null;
          break;
        case _Step.pickNetwork:
          _step = _Step.pickCurrency;
          _currency = null;
          _network = null;
          break;
        case _Step.pickCurrency:
          Navigator.of(context).pop();
          break;
      }
    });
  }

  String get _title {
    switch (_step) {
      case _Step.pickCurrency:
        return 'Withdraw Crypto';
      case _Step.pickNetwork:
        return 'Select Network';
      case _Step.form:
        return 'Withdraw ${_currency?.symbol ?? ""}';
    }
  }

  @override
  Widget build(BuildContext context) {
    return Column(children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 12, 0),
        child: Row(children: [
          GestureDetector(
            onTap: _goBack,
            child: Padding(
                padding: const EdgeInsets.only(right: 10),
                child: Icon(Icons.arrow_back_rounded,
                    color: Colors.white.withValues(alpha: 0.5), size: 20)),
          ),
          Text(_title,
              style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.9),
                  fontSize: 18,
                  fontWeight: FontWeight.bold)),
          const Spacer(),
          IconButton(
              onPressed: () => Navigator.of(context).pop(),
              icon: Icon(Icons.close_rounded,
                  color: Colors.white.withValues(alpha: 0.3), size: 22)),
        ]),
      ),
      Expanded(child: _buildContent()),
    ]);
  }

  Widget _buildContent() {
    if (_successMsg != null) {
      return Center(
          child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: _kGreen.withValues(alpha: 0.12)),
                    child: Icon(Icons.check_rounded,
                        color: _kGreen.withValues(alpha: 0.8), size: 32)),
                const SizedBox(height: 16),
                Text(_successMsg!,
                    style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.8),
                        fontSize: 16,
                        fontWeight: FontWeight.w600)),
                const SizedBox(height: 24),
                GradientButton(
                    text: 'Done', onPressed: () => Navigator.of(context).pop()),
              ])));
    }
    switch (_step) {
      case _Step.pickCurrency:
        return _buildCurrencyList();
      case _Step.pickNetwork:
        return _buildNetworkList();
      case _Step.form:
        return _buildForm();
    }
  }

  Widget _buildCurrencyList() {
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      physics: const BouncingScrollPhysics(),
      itemCount: _currencies.length,
      itemBuilder: (ctx, i) {
        final c = _currencies[i];
        return Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: GestureDetector(
              onTap: () => setState(() {
                _currency = c;
                if (c.networks.length == 1) {
                  _network = c.networks.first;
                  _step = _Step.form;
                } else {
                  _step = _Step.pickNetwork;
                }
              }),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.02),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _kBorder)),
                child: Row(children: [
                  Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                          color: _kPurple.withValues(alpha: 0.08),
                          borderRadius: BorderRadius.circular(10)),
                      child: Center(
                          child: Text(c.symbol[0],
                              style: TextStyle(
                                  color: _kPurple.withValues(alpha: 0.8),
                                  fontSize: 16,
                                  fontWeight: FontWeight.bold)))),
                  const SizedBox(width: 12),
                  Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        Text('${c.name} (${c.symbol})',
                            style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.8),
                                fontSize: 14,
                                fontWeight: FontWeight.w600)),
                        Text(
                            '${c.networks.length} network${c.networks.length > 1 ? "s" : ""}',
                            style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.25),
                                fontSize: 12)),
                      ])),
                  Icon(Icons.chevron_right_rounded,
                      color: Colors.white.withValues(alpha: 0.15), size: 20),
                ]),
              ),
            ));
      },
    );
  }

  Widget _buildNetworkList() {
    if (_currency == null) return const SizedBox();
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      physics: const BouncingScrollPhysics(),
      itemCount: _currency!.networks.length,
      itemBuilder: (ctx, i) {
        final n = _currency!.networks[i];
        return Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: GestureDetector(
              onTap: () => setState(() {
                _network = n;
                _step = _Step.form;
              }),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.02),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _kBorder)),
                child: Row(children: [
                  Expanded(
                      child: Text(n.label,
                          style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.8),
                              fontSize: 14,
                              fontWeight: FontWeight.w500))),
                  Icon(Icons.chevron_right_rounded,
                      color: Colors.white.withValues(alpha: 0.15), size: 20),
                ]),
              ),
            ));
      },
    );
  }

  Widget _buildForm() {
    final svc = context.watch<NullCardService>();
    final balance = svc.user?.fiatBalanceCents ?? 0;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      physics: const BouncingScrollPhysics(),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text('Available: \$${(balance / 100).toStringAsFixed(2)}',
            style: TextStyle(
                color: Colors.white.withValues(alpha: 0.35), fontSize: 12)),
        const SizedBox(height: 14),
        _buildInput('Amount (USD)', _amountCtrl,
            keyboardType: TextInputType.number, hint: '0.00'),
        const SizedBox(height: 12),
        _buildInput('Destination Address', _addressCtrl,
            hint: 'Paste ${_currency?.symbol ?? ""} address', showPaste: true),
        if (_currency?.symbol == 'XRP' || _currency?.symbol == 'TON') ...[
          const SizedBox(height: 12),
          _buildInput('Memo (optional)', _memoCtrl, hint: 'Memo/Tag'),
        ],
        const SizedBox(height: 16),
        if (_quote != null) ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.02),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _kBorder)),
            child: Column(children: [
              _quoteRow('Amount',
                  '\$${(_quote!['amountCents'] / 100).toStringAsFixed(2)}'),
              _quoteRow('Fee',
                  '\$${(_quote!['platformFeeCents'] / 100).toStringAsFixed(2)}'),
              _quoteRow('You Receive', '\$${_quote!['cryptoSendUsd']}'),
            ]),
          ),
          const SizedBox(height: 16),
        ],
        Row(children: [
          Expanded(
              child: GradientButton(
                  text: 'Get Quote',
                  isGlass: true,
                  isLoading: _loadingQuote,
                  onPressed: _fetchQuote)),
          const SizedBox(width: 12),
          Expanded(
              child: GradientButton(
                  text: 'Withdraw',
                  isLoading: _submitting,
                  onPressed: _addressCtrl.text.trim().isNotEmpty &&
                          _amountCtrl.text.isNotEmpty
                      ? _submit
                      : null)),
        ]),
        if (_error != null)
          Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(_error!,
                  style: TextStyle(
                      color: Colors.red.withValues(alpha: 0.8), fontSize: 12))),
        const SizedBox(height: 20),
        _buildWithdrawalHistory(),
      ]),
    );
  }

  Widget _buildInput(String label, TextEditingController controller,
      {TextInputType? keyboardType, String? hint, bool showPaste = false}) {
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

  Widget _quoteRow(String label, String value) {
    return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(label,
                style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.35), fontSize: 13)),
            Text(value,
                style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.65),
                    fontSize: 13,
                    fontWeight: FontWeight.w600)),
          ],
        ));
  }

  Widget _buildWithdrawalHistory() {
    final svc = context.watch<NullCardService>();
    if (svc.withdrawals.isEmpty) return const SizedBox();

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Recent Withdrawals',
          style: TextStyle(
              color: Colors.white.withValues(alpha: 0.45),
              fontSize: 13,
              fontWeight: FontWeight.w600)),
      const SizedBox(height: 8),
      ...svc.withdrawals.take(10).map((w) {
        Color sc;
        switch (w.status) {
          case 'COMPLETED':
            sc = _kGreen;
            break;
          case 'PROCESSING':
            sc = _kPurple;
            break;
          case 'FAILED':
            sc = Colors.red;
            break;
          default:
            sc = Colors.orange;
        }
        return Container(
          margin: const EdgeInsets.only(bottom: 6),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.015),
              borderRadius: BorderRadius.circular(10)),
          child: Row(children: [
            Container(
                width: 8,
                height: 8,
                decoration: BoxDecoration(
                    shape: BoxShape.circle, color: sc.withValues(alpha: 0.7))),
            const SizedBox(width: 10),
            Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                  Text(
                      '\$${(w.amountCents / 100).toStringAsFixed(2)} → ${w.currency}',
                      style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.65),
                          fontSize: 13,
                          fontWeight: FontWeight.w500)),
                  Text(w.status,
                      style: TextStyle(
                          color: sc.withValues(alpha: 0.6), fontSize: 11)),
                ])),
            Text('-\$${(w.amountCents / 100).toStringAsFixed(2)}',
                style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.35),
                    fontSize: 13,
                    fontWeight: FontWeight.w500)),
          ]),
        );
      }),
    ]);
  }
}
