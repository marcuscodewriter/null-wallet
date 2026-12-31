import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';
import '../services/nullcard_service.dart';
import '../services/notification_service.dart';

const _kBorder = Color(0x12FFFFFF);
const _kPurple = Color(0xFFAA7BF7);
const _kGreen = Color(0xFF34D399);

const Map<String, String> _currencyIcons = {
  'BTC': '\u20BF',
  'ETH': '\u039E',
  'SOL': '\u25CE',
  'BNB': '\u25C6',
  'DOGE': '\u00D0',
  'LTC': '\u0141',
  'XRP': '\u2715',
  'TRX': '\u25C8',
  'TON': '\u25C7',
  'USDC': '\u25C9',
  'USDT': '\u20AE',
  'DAI': '\u25C8',
  'SHIB': 'S',
  'XMR': '\u0271',
};

enum _DepositStep { pickCurrency, pickNetwork, address }

class NullCardDepositModal extends StatefulWidget {
  const NullCardDepositModal({super.key});
  @override
  State<NullCardDepositModal> createState() => _NullCardDepositModalState();
}

class _NullCardDepositModalState extends State<NullCardDepositModal> {
  List<DepositOption> _allOptions = [];
  bool _loadingCurrencies = true;
  _DepositStep _step = _DepositStep.pickCurrency;
  String? _selectedCurrency;
  DepositOption? _selectedOption;
  Map<String, dynamic>? _addressData;
  bool _loadingAddress = false;
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    _loadCurrencies();
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    super.dispose();
  }

  Future<void> _loadCurrencies() async {
    final svc = Provider.of<NullCardService>(context, listen: false);
    final currencies = await svc.fetchDepositCurrencies();
    if (mounted) {
      setState(() {
        _allOptions = currencies;
        _loadingCurrencies = false;
      });
    }
  }

  Map<String, List<DepositOption>> get _grouped {
    final m = <String, List<DepositOption>>{};
    for (final c in _allOptions) {
      m.putIfAbsent(c.currency, () => []).add(c);
    }
    return m;
  }

  List<DepositOption> get _networksForCurrency =>
      _allOptions.where((o) => o.currency == _selectedCurrency).toList();

  Future<void> _selectOption(DepositOption option) async {
    setState(() {
      _selectedOption = option;
      _step = _DepositStep.address;
      _loadingAddress = true;
      _addressData = null;
    });
    final svc = Provider.of<NullCardService>(context, listen: false);
    final data = await svc.createDepositAddress(option.network);
    if (mounted) {
      setState(() {
        _addressData = data;
        _loadingAddress = false;
      });
    }

    _refreshTimer?.cancel();
    _refreshTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (mounted) {
        Provider.of<NullCardService>(context, listen: false).refreshUser();
      }
    });
  }

  void _goBack() {
    setState(() {
      switch (_step) {
        case _DepositStep.address:
          _refreshTimer?.cancel();
          _selectedOption = null;
          _addressData = null;
          final nets = _networksForCurrency;
          _step = nets.length > 1
              ? _DepositStep.pickNetwork
              : _DepositStep.pickCurrency;
          if (nets.length <= 1) _selectedCurrency = null;
          break;
        case _DepositStep.pickNetwork:
          _selectedCurrency = null;
          _step = _DepositStep.pickCurrency;
          break;
        case _DepositStep.pickCurrency:
          Navigator.of(context).pop();
          break;
      }
    });
  }

  String get _title {
    switch (_step) {
      case _DepositStep.pickCurrency:
        return 'Deposit Crypto';
      case _DepositStep.pickNetwork:
        return 'Select Network';
      case _DepositStep.address:
        return 'Deposit ${_selectedOption?.currency ?? ""}';
    }
  }

  @override
  Widget build(BuildContext context) {
    final svc = context.watch<NullCardService>();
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
      Expanded(child: _buildContent(svc)),
    ]);
  }

  Widget _buildContent(NullCardService svc) {
    if (_loadingCurrencies) {
      return Center(
          child: CircularProgressIndicator(
              strokeWidth: 2, color: _kPurple.withValues(alpha: 0.5)));
    }
    switch (_step) {
      case _DepositStep.pickCurrency:
        return _buildCurrencyList();
      case _DepositStep.pickNetwork:
        return _buildNetworkList();
      case _DepositStep.address:
        return _buildAddressView(svc);
    }
  }

  Widget _buildCurrencyList() {
    final entries = _grouped.entries.toList();
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      physics: const BouncingScrollPhysics(),
      itemCount: entries.length,
      itemBuilder: (ctx, i) {
        final currency = entries[i].key;
        final options = entries[i].value;
        final first = options.first;
        return Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: GestureDetector(
              onTap: () {
                if (options.length == 1) {
                  _selectOption(first);
                } else {
                  setState(() {
                    _selectedCurrency = currency;
                    _step = _DepositStep.pickNetwork;
                  });
                }
              },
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
                          child: Text(_currencyIcons[currency] ?? currency[0],
                              style: TextStyle(
                                  color: _kPurple.withValues(alpha: 0.8),
                                  fontSize: 18,
                                  fontWeight: FontWeight.bold)))),
                  const SizedBox(width: 12),
                  Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        Text('${first.currencyName} (${first.currency})',
                            style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.8),
                                fontSize: 14,
                                fontWeight: FontWeight.w600)),
                        Text(
                            '${options.length} network${options.length > 1 ? "s" : ""}',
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
    final nets = _networksForCurrency;
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      physics: const BouncingScrollPhysics(),
      itemCount: nets.length,
      itemBuilder: (ctx, i) {
        final opt = nets[i];
        return Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: GestureDetector(
              onTap: () => _selectOption(opt),
              child: Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.02),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: _kBorder)),
                child: Row(children: [
                  Expanded(
                      child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                        Text(opt.networkName,
                            style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.8),
                                fontSize: 14,
                                fontWeight: FontWeight.w500)),
                        if (opt.depositMin > 0)
                          Text('Min: ${opt.depositMin} ${opt.currency}',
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

  Widget _buildAddressView(NullCardService svc) {
    if (_loadingAddress) {
      return Center(
          child: CircularProgressIndicator(
              strokeWidth: 2, color: _kPurple.withValues(alpha: 0.5)));
    }
    final address = _addressData?['address'] as String?;
    if (address == null) {
      return Center(
          child: Text('Failed to generate address',
              style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.4), fontSize: 13)));
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      physics: const BouncingScrollPhysics(),
      child: Column(children: [
        Container(
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.02),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: _kBorder)),
          child: Column(children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                  color: Colors.white, borderRadius: BorderRadius.circular(12)),
              child: QrImageView(
                  data: address, size: 160, backgroundColor: Colors.white),
            ),
            const SizedBox(height: 16),
            Text('Send ${_selectedOption!.currency} to this address',
                style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.45),
                    fontSize: 13,
                    fontWeight: FontWeight.w500)),
            const SizedBox(height: 10),
            GestureDetector(
              onTap: () {
                Clipboard.setData(ClipboardData(text: address));
                NotificationService.show('Address copied');
              },
              child: Container(
                width: double.infinity,
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.03),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: _kBorder)),
                child: Row(children: [
                  Expanded(
                      child: Text(address,
                          style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.65),
                              fontSize: 11,
                              fontFamily: 'monospace'))),
                  const SizedBox(width: 8),
                  Icon(Icons.copy_rounded,
                      color: _kPurple.withValues(alpha: 0.6), size: 16),
                ]),
              ),
            ),
            const SizedBox(height: 10),
            Text('Network: ${_selectedOption!.networkName}',
                style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.25), fontSize: 11)),
            if (_selectedOption!.depositMin > 0)
              Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                      'Minimum: ${_selectedOption!.depositMin} ${_selectedOption!.currency}',
                      style: TextStyle(
                          color: Colors.orange.withValues(alpha: 0.5),
                          fontSize: 11))),
          ]),
        ),
        const SizedBox(height: 16),
        _buildDepositHistory(svc),
      ]),
    );
  }

  Widget _buildDepositHistory(NullCardService svc) {
    final relevantDeposits = svc.deposits
        .where((d) =>
            _selectedOption == null ||
            d.currency.toUpperCase() ==
                _selectedOption!.currency.toUpperCase() ||
            d.network.toUpperCase() == _selectedOption!.network.toUpperCase())
        .toList();

    if (relevantDeposits.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.015),
            borderRadius: BorderRadius.circular(14)),
        child: Center(
            child: Text('Deposits will appear here',
                style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.2), fontSize: 12))),
      );
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Recent Deposits',
          style: TextStyle(
              color: Colors.white.withValues(alpha: 0.45),
              fontSize: 13,
              fontWeight: FontWeight.w600)),
      const SizedBox(height: 8),
      ...relevantDeposits.take(10).map((d) => Container(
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
                      shape: BoxShape.circle,
                      color: d.status == 'CONFIRMED'
                          ? _kGreen
                          : d.status == 'CONFIRMING'
                              ? _kPurple.withValues(alpha: 0.6)
                              : Colors.red.withValues(alpha: 0.6))),
              const SizedBox(width: 10),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text('${d.sentAmount} ${d.currency}',
                        style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.65),
                            fontSize: 13,
                            fontWeight: FontWeight.w500)),
                    Text(
                        d.status == 'CONFIRMED'
                            ? 'Credited'
                            : d.status == 'CONFIRMING'
                                ? 'Confirming...'
                                : d.status,
                        style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.25),
                            fontSize: 11)),
                  ])),
              if (d.usdValueCents != null)
                Text('+\$${(d.usdValueCents! / 100).toStringAsFixed(2)}',
                    style: TextStyle(
                        color: _kGreen.withValues(alpha: 0.7),
                        fontSize: 13,
                        fontWeight: FontWeight.w600)),
            ]),
          )),
    ]);
  }
}
