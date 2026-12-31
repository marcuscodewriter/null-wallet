import 'dart:ui';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import '../services/nullcard_service.dart';
import '../services/app_state_provider.dart';
import '../services/notification_service.dart';
import '../widgets/glass_notification.dart';
import '../widgets/gradient_button.dart';
import '../widgets/nullcard_virtual_card.dart';
import 'nullcard_deposit_screen.dart';
import 'nullcard_withdrawal_screen.dart';
import 'nullcard_transfer_screen.dart';

const _kBg1 = Color(0xFF04040C);
const _kBg2 = Color(0xFF0C0C1A);
const _kCardBg = Color(0xFF0A0A16);
const _kBorder = Color(0x12FFFFFF);
const _kPurple = Color(0xFFAA7BF7);
const _kPurpleDim = Color(0xFF6E4BB7);
const _kGreen = Color(0xFF34D399);

class NullCardScreen extends StatefulWidget {
  final bool isVisible;
  const NullCardScreen({super.key, this.isVisible = false});

  @override
  State<NullCardScreen> createState() => _NullCardScreenState();
}

class _NullCardScreenState extends State<NullCardScreen> {
  final _searchController = TextEditingController();
  bool _searchExpanded = false;
  String _searchQuery = '';
  final Set<String> _activeFilters = {};
  String? _lastAddress;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _autoAuth());
  }

  @override
  void didUpdateWidget(NullCardScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.isVisible && !oldWidget.isVisible) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        final svc = Provider.of<NullCardService>(context, listen: false);
        svc.setVisible(widget.isVisible);
        _autoAuth();
      });
    } else {
      final svc = Provider.of<NullCardService>(context, listen: false);
      svc.setVisible(widget.isVisible);
    }
  }

  void _autoAuth() {
    final svc = Provider.of<NullCardService>(context, listen: false);
    final appState = Provider.of<AppStateProvider>(context, listen: false);
    final address = appState.activeAddress;
    if (address == null || !widget.isVisible) return;
    if (!svc.isAuthenticated || svc.authedAddress != address) {
      svc.authenticate(address, () => appState.getActivePrivateKey());
    }
    svc.setVisible(widget.isVisible);
  }

  void _checkAddressChange(AppStateProvider appState) {
    final address = appState.activeAddress;
    if (address != null && address != _lastAddress) {
      _lastAddress = address;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _autoAuth();
      });
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _fmt(int cents) {
    final d = cents / 100;
    return '\$${d.toStringAsFixed(2)}';
  }

  void _showCenteredModal(Widget child, {double maxHeightFraction = 0.85}) {
    showDialog(
      context: context,
      barrierColor: Colors.black.withValues(alpha: 0.65),
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 32),
        child: Container(
          constraints: BoxConstraints(
            maxWidth: 420,
            maxHeight: MediaQuery.of(ctx).size.height * maxHeightFraction,
          ),
          decoration: BoxDecoration(
            color: _kCardBg,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: _kBorder),
            boxShadow: [
              BoxShadow(
                  color: _kPurple.withValues(alpha: 0.06), blurRadius: 40),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: child,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final svc = context.watch<NullCardService>();
    final appState = context.watch<AppStateProvider>();
    final topPad = MediaQuery.of(context).padding.top;

    _checkAddressChange(appState);

    if (appState.activeAddress == null) {
      return _buildPlaceholder(
          topPad, 'Create or import a wallet to use NullCard');
    }
    if (svc.isAuthenticating) return _buildLoading(topPad);
    if (!svc.isAuthenticated) {
      return _buildPlaceholder(
          topPad, svc.error ?? 'Connecting to NullCard...');
    }

    final user = svc.user!;
    if (user.termsAcceptedAt == null) return _buildTermsGate(topPad, svc);
    if (svc.isLoading && user.fiatBalanceCents == 0 && user.cards.isEmpty) {
      return _buildLoading(topPad);
    }

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [_kBg1, _kBg2],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
      ),
      child: CustomScrollView(
        physics: const BouncingScrollPhysics(
            parent: AlwaysScrollableScrollPhysics()),
        slivers: [
          CupertinoSliverRefreshControl(
            onRefresh: () async => svc.refreshUser(),
          ),
          SliverToBoxAdapter(child: SizedBox(height: topPad + 8)),
          SliverToBoxAdapter(child: _buildHeader(user)),
          SliverToBoxAdapter(child: _buildBalanceCard(user)),
          if (svc.loyalty != null)
            SliverToBoxAdapter(child: _buildLoyaltySection(svc.loyalty!)),
          SliverToBoxAdapter(child: _buildQuickActions(svc)),
          SliverToBoxAdapter(child: _buildCardsSection(user, svc)),
          SliverToBoxAdapter(child: _buildActivitySection(user, svc)),
          const SliverToBoxAdapter(child: SizedBox(height: 120)),
        ],
      ),
    );
  }

  // ── Header ──
  Widget _buildHeader(NullCardUser user) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(10),
              gradient: LinearGradient(
                colors: [_kPurple.withValues(alpha: 0.8), _kPurpleDim],
              ),
            ),
            child: const Icon(Icons.credit_card_rounded,
                color: Colors.white, size: 18),
          ),
          const SizedBox(width: 10),
          const Text('NullCard',
              style: TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.bold)),
          const Spacer(),
          GestureDetector(
            onTap: () => _showCenteredModal(
              const _ScrollableModalContent(
                  title: 'How It Works', child: _HowItWorksContent()),
            ),
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: _kBorder),
              ),
              child: Icon(Icons.help_outline_rounded,
                  color: Colors.white.withValues(alpha: 0.4), size: 16),
            ),
          ),
          const SizedBox(width: 6),
          GestureDetector(
            onTap: () => _showCenteredModal(
              const _ScrollableModalContent(
                  title: 'Privacy Policy & Financial Disclaimers',
                  child: _TermsContent()),
            ),
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: _kBorder),
              ),
              child: Icon(Icons.description_outlined,
                  color: Colors.white.withValues(alpha: 0.4), size: 16),
            ),
          ),
          const SizedBox(width: 6),
          GestureDetector(
            onTap: () {
              Clipboard.setData(ClipboardData(text: user.displayId));
              NotificationService.show('Copied ${user.displayId}');
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: _kBorder),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(user.displayId,
                      style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.5),
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          fontFamily: 'monospace')),
                  const SizedBox(width: 4),
                  Icon(Icons.copy_rounded,
                      color: Colors.white.withValues(alpha: 0.3), size: 12),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ── Balance Card ──
  Widget _buildBalanceCard(NullCardUser user) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: _GlassCard(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Available Balance',
                  style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.35),
                      fontSize: 12,
                      fontWeight: FontWeight.w500)),
              const SizedBox(height: 6),
              Text(_fmt(user.fiatBalanceCents),
                  style: const TextStyle(
                      color: Colors.white,
                      fontSize: 36,
                      fontWeight: FontWeight.bold,
                      letterSpacing: -1)),
              const SizedBox(height: 16),
              Row(children: [
                _StatChip(
                    label: 'Daily Spent',
                    value: _fmt(user.dailySpentCents),
                    icon: Icons.today_rounded),
                const SizedBox(width: 10),
                _StatChip(
                    label: 'Cashback',
                    value: _fmt(user.cashbackCents),
                    icon: Icons.card_giftcard_rounded,
                    valueColor: _kGreen),
              ]),
            ],
          ),
        ),
      ),
    );
  }

  // ── Loyalty Section ──
  Widget _buildLoyaltySection(NullCardLoyalty loyalty) {
    final hasNext = loyalty.nextMilestoneDepositCents != null &&
        loyalty.nextMilestoneDepositCents! > 0;
    final progress = hasNext
        ? (loyalty.totalDepositedCents / loyalty.nextMilestoneDepositCents!)
            .clamp(0.0, 1.0)
        : 1.0;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
      child: _GlassCard(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(children: [
                Icon(Icons.stars_rounded,
                    color: _kPurple.withValues(alpha: 0.7), size: 16),
                const SizedBox(width: 6),
                Text('Loyalty Status',
                    style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.55),
                        fontSize: 12,
                        fontWeight: FontWeight.w600)),
              ]),
              const SizedBox(height: 14),
              Row(children: [
                _LoyaltyCol(
                    label: 'Deposit Fee',
                    value: '${loyalty.feePct.toStringAsFixed(2)}%',
                    sub: 'per deposit'),
                _LoyaltyCol(
                    label: 'Daily Limit',
                    value: _fmt(loyalty.dailyLimitCents),
                    sub: '${_fmt(loyalty.monthlyLimitCents)}/mo'),
                _LoyaltyCol(
                    label: 'Cashback',
                    value: '${loyalty.cashbackPct.toStringAsFixed(2)}%',
                    sub: 'on spending'),
                _LoyaltyCol(
                  label: 'Lifetime',
                  value: _fmt(loyalty.totalDepositedCents),
                  sub: hasNext
                      ? 'Next: ${_fmt(loyalty.nextMilestoneDepositCents!)}'
                      : 'Max level',
                ),
              ]),
              const SizedBox(height: 14),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: progress,
                  minHeight: 4,
                  backgroundColor: Colors.white.withValues(alpha: 0.04),
                  valueColor: AlwaysStoppedAnimation<Color>(
                      _kPurple.withValues(alpha: 0.6)),
                ),
              ),
              if (hasNext) ...[
                const SizedBox(height: 6),
                Text(
                  'Next milestone: ${_fmt(loyalty.nextMilestoneDepositCents!)} deposited → ${loyalty.nextMilestoneFeePct?.toStringAsFixed(2) ?? ""}% fee',
                  style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.2), fontSize: 10),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  // ── Quick Actions ──
  Widget _buildQuickActions(NullCardService svc) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
      child: Row(children: [
        _ActionBtn(
            icon: Icons.download_rounded,
            label: 'Deposit',
            onTap: () => _showCenteredModal(const NullCardDepositModal())),
        const SizedBox(width: 10),
        _ActionBtn(
            icon: Icons.upload_rounded,
            label: 'Withdraw',
            onTap: () => _showCenteredModal(const NullCardWithdrawalModal())),
        const SizedBox(width: 10),
        _ActionBtn(
            icon: Icons.swap_horiz_rounded,
            label: 'Transfer',
            onTap: () => _showCenteredModal(const NullCardTransferModal(),
                maxHeightFraction: 0.55)),
        const SizedBox(width: 10),
        _ActionBtn(
            icon: Icons.people_rounded,
            label: 'Referral',
            onTap: () => _showCenteredModal(_ReferralModal(service: svc),
                maxHeightFraction: 0.6)),
      ]),
    );
  }

  // ── Cards Section ──
  Widget _buildCardsSection(NullCardUser user, NullCardService svc) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(mainAxisAlignment: MainAxisAlignment.spaceBetween, children: [
          Text('Your Cards',
              style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.65),
                  fontSize: 15,
                  fontWeight: FontWeight.w600)),
          if (user.kycStatus == 'APPROVED')
            GestureDetector(
              onTap: () async {
                final err = await svc.issueCard();
                if (err != null && mounted) {
                  NotificationService.show(err, type: NotificationType.error);
                }
              },
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                      colors: [_kPurple.withValues(alpha: 0.8), _kPurpleDim]),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.add_rounded, color: Colors.white, size: 14),
                  SizedBox(width: 4),
                  Text('New Card',
                      style: TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w600)),
                ]),
              ),
            ),
        ]),
        const SizedBox(height: 12),
        if (user.cards.isEmpty)
          _GlassCard(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Center(
                  child: Column(children: [
                Icon(Icons.credit_card_off_rounded,
                    color: Colors.white.withValues(alpha: 0.15), size: 32),
                const SizedBox(height: 8),
                Text('No cards yet',
                    style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.25),
                        fontSize: 13)),
              ])),
            ),
          )
        else
          ...user.cards.map((card) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: NullCardVirtualCard(
                    card: card, getEmbedUrl: svc.getEmbedUrl),
              )),
      ]),
    );
  }

  // ── Activity / Transactions ──
  Widget _buildActivitySection(NullCardUser user, NullCardService svc) {
    final allItems = <_TxItem>[];

    for (final tx in user.transactions) {
      allItems.add(_TxItem(
        title: tx.merchantName,
        subtitle: tx.status,
        type: 'spending',
        amount: '-${_fmt(tx.amountCents)}',
        date: tx.createdAt,
        isPositive: false,
        cashback: tx.cashbackCents > 0 ? '+${_fmt(tx.cashbackCents)}' : null,
      ));
    }
    for (final t in svc.transfers) {
      allItems.add(_TxItem(
        title: t.isSent
            ? 'To ${t.receiverDisplayId}'
            : 'From ${t.senderDisplayId}',
        subtitle: 'Transfer',
        type: 'transfers',
        amount: '${t.isSent ? "-" : "+"}${_fmt(t.amountCents)}',
        date: t.createdAt,
        isPositive: !t.isSent,
      ));
    }
    for (final d in svc.deposits) {
      allItems.add(_TxItem(
        title: '${d.sentAmount} ${d.currency}',
        type: 'deposits',
        subtitle: d.status == 'CONFIRMED'
            ? 'Credited'
            : d.status == 'CONFIRMING'
                ? 'Confirming...'
                : d.status,
        amount: d.usdValueCents != null ? '+${_fmt(d.usdValueCents!)}' : '...',
        date: d.createdAt,
        isPositive: true,
      ));
    }
    for (final w in svc.withdrawals) {
      allItems.add(_TxItem(
        title:
            '${w.currency} → ${w.address.length > 10 ? '${w.address.substring(0, 6)}...${w.address.substring(w.address.length - 4)}' : w.address}',
        subtitle: w.status,
        type: 'deposits',
        amount: '-${_fmt(w.amountCents)}',
        date: w.createdAt,
        isPositive: false,
      ));
    }
    for (final r in svc.referralEarnings) {
      allItems.add(_TxItem(
        title:
            'Referral Bonus${r.refereeDisplayId != null ? ' from ${r.refereeDisplayId}' : ''}',
        subtitle: 'Referral',
        type: 'referrals',
        amount: '+${_fmt(r.earningCents)}',
        date: r.createdAt,
        isPositive: true,
      ));
    }

    allItems.sort((a, b) => b.date.compareTo(a.date));

    final filtered = allItems.where((item) {
      if (_activeFilters.isNotEmpty) {
        if (item.type == 'spending' &&
            item.cashback != null &&
            _activeFilters.contains('cashback')) {
          // pass
        } else if (!_activeFilters.contains(item.type)) {
          if (!(_activeFilters.contains('cashback') &&
              item.type == 'spending' &&
              item.cashback != null)) {
            return false;
          }
        }
      }
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        return item.title.toLowerCase().contains(q) ||
            item.subtitle.toLowerCase().contains(q) ||
            item.amount.toLowerCase().contains(q);
      }
      return true;
    }).toList();

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 20, 16, 0),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Text('Activity',
              style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.65),
                  fontSize: 15,
                  fontWeight: FontWeight.w600)),
          const Spacer(),
          GestureDetector(
            onTap: () => setState(() {
              _searchExpanded = !_searchExpanded;
              if (!_searchExpanded) {
                _searchController.clear();
                _searchQuery = '';
              }
            }),
            child: Container(
              padding: const EdgeInsets.all(6),
              decoration: BoxDecoration(
                color: _searchExpanded
                    ? _kPurple.withValues(alpha: 0.15)
                    : Colors.white.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                    color: _searchExpanded
                        ? _kPurple.withValues(alpha: 0.3)
                        : _kBorder),
              ),
              child: Icon(Icons.search_rounded,
                  color: _searchExpanded
                      ? _kPurple
                      : Colors.white.withValues(alpha: 0.4),
                  size: 16),
            ),
          ),
        ]),
        if (_searchExpanded) ...[
          const SizedBox(height: 10),
          TextField(
            controller: _searchController,
            autofocus: true,
            style: TextStyle(
                color: Colors.white.withValues(alpha: 0.8), fontSize: 14),
            onChanged: (v) => setState(() => _searchQuery = v),
            decoration: InputDecoration(
              hintText: 'Search transactions...',
              hintStyle: TextStyle(
                  color: Colors.white.withValues(alpha: 0.2), fontSize: 14),
              prefixIcon: Icon(Icons.search_rounded,
                  color: Colors.white.withValues(alpha: 0.2), size: 18),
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
                  borderSide:
                      BorderSide(color: _kPurple.withValues(alpha: 0.4))),
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              isDense: true,
            ),
          ),
        ],
        const SizedBox(height: 10),
        Wrap(
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final f in const [
              {'key': 'deposits', 'label': 'Deposits & Withdrawals'},
              {'key': 'spending', 'label': 'Spending'},
              {'key': 'referrals', 'label': 'Referrals'},
              {'key': 'cashback', 'label': 'Cashback'},
              {'key': 'transfers', 'label': 'Transfers'},
            ])
              GestureDetector(
                onTap: () => setState(() {
                  if (_activeFilters.contains(f['key'])) {
                    _activeFilters.remove(f['key']);
                  } else {
                    _activeFilters.add(f['key']!);
                  }
                }),
                child: Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  decoration: BoxDecoration(
                    color: _activeFilters.contains(f['key'])
                        ? _kPurple.withValues(alpha: 0.15)
                        : Colors.white.withValues(alpha: 0.03),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: _activeFilters.contains(f['key'])
                          ? _kPurple.withValues(alpha: 0.4)
                          : _kBorder,
                    ),
                  ),
                  child: Text(f['label']!,
                      style: TextStyle(
                          color: _activeFilters.contains(f['key'])
                              ? _kPurple
                              : Colors.white.withValues(alpha: 0.4),
                          fontSize: 11,
                          fontWeight: FontWeight.w500)),
                ),
              ),
          ],
        ),
        const SizedBox(height: 12),
        ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 300),
          child: Column(
            children: filtered.isEmpty
                ? [
                    _GlassCard(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Center(
                            child: Text(
                          allItems.isEmpty
                              ? 'No transactions yet'
                              : 'No matching transactions',
                          style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.25),
                              fontSize: 13),
                        )),
                      ),
                    ),
                  ]
                : filtered.take(50).map((item) => _TxRow(item: item)).toList(),
          ),
        ),
      ]),
    );
  }

  // ── Terms Gate ──
  Widget _buildTermsGate(double topPad, NullCardService svc) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
            colors: [_kBg1, _kBg2],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter),
      ),
      child: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(children: [
            Row(children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  gradient: LinearGradient(
                      colors: [_kPurple.withValues(alpha: 0.8), _kPurpleDim]),
                ),
                child: const Icon(Icons.credit_card_rounded,
                    color: Colors.white, size: 16),
              ),
              const SizedBox(width: 8),
              Text('NullCard',
                  style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.9),
                      fontSize: 16,
                      fontWeight: FontWeight.w600)),
            ]),
            const SizedBox(height: 8),
            Text(
                'Please review and accept our Privacy Policy & Financial Disclaimers to continue.',
                style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.3), fontSize: 12)),
            const SizedBox(height: 16),
            const Expanded(
                child: _GlassCard(
                    child: Padding(
              padding: EdgeInsets.all(16),
              child: SingleChildScrollView(
                  physics: BouncingScrollPhysics(), child: _TermsContent()),
            ))),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: GradientButton(
                  text: 'Accept',
                  onPressed: () async => await svc.acceptTerms()),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _buildLoading(double topPad) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
            colors: [_kBg1, _kBg2],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter),
      ),
      child: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
        SizedBox(
            width: 32,
            height: 32,
            child: CircularProgressIndicator(
                strokeWidth: 2, color: _kPurple.withValues(alpha: 0.5))),
        const SizedBox(height: 16),
        Text('Loading NullCard...',
            style: TextStyle(
                color: Colors.white.withValues(alpha: 0.3), fontSize: 13)),
      ])),
    );
  }

  Widget _buildPlaceholder(double topPad, String message) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
            colors: [_kBg1, _kBg2],
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter),
      ),
      child: Center(
          child: Padding(
        padding: const EdgeInsets.all(40),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              gradient: LinearGradient(
                  colors: [_kPurple.withValues(alpha: 0.8), _kPurpleDim]),
            ),
            child: const Icon(Icons.credit_card_rounded,
                color: Colors.white, size: 28),
          ),
          const SizedBox(height: 20),
          Text('NullCard',
              style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.8),
                  fontSize: 22,
                  fontWeight: FontWeight.bold)),
          const SizedBox(height: 8),
          Text(message,
              textAlign: TextAlign.center,
              style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.3), fontSize: 13)),
        ]),
      )),
    );
  }
}

// ═══════════════════════════════════════════════════════
//  REUSABLE WIDGETS
// ═══════════════════════════════════════════════════════

class _GlassCard extends StatelessWidget {
  final Widget child;
  const _GlassCard({required this.child});

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.03),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: _kBorder),
        boxShadow: [
          BoxShadow(color: Colors.black.withValues(alpha: 0.2), blurRadius: 12)
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
          child: child,
        ),
      ),
    );
  }
}

class _StatChip extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;
  final Color? valueColor;
  const _StatChip(
      {required this.label,
      required this.value,
      required this.icon,
      this.valueColor});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.03),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _kBorder),
        ),
        child: Row(children: [
          Icon(icon, color: Colors.white.withValues(alpha: 0.25), size: 16),
          const SizedBox(width: 8),
          Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(label,
                style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.25), fontSize: 10)),
            Text(value,
                style: TextStyle(
                    color: valueColor ?? Colors.white.withValues(alpha: 0.7),
                    fontSize: 14,
                    fontWeight: FontWeight.w600)),
          ]),
        ]),
      ),
    );
  }
}

class _LoyaltyCol extends StatelessWidget {
  final String label;
  final String value;
  final String sub;
  const _LoyaltyCol(
      {required this.label, required this.value, required this.sub});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: Column(children: [
        Text(label.toUpperCase(),
            style: TextStyle(
                color: Colors.white.withValues(alpha: 0.3),
                fontSize: 9,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.5),
            textAlign: TextAlign.center),
        const SizedBox(height: 4),
        Text(value,
            style: TextStyle(
                color: Colors.white.withValues(alpha: 0.85),
                fontSize: 14,
                fontWeight: FontWeight.w600),
            textAlign: TextAlign.center),
        const SizedBox(height: 2),
        Text(sub,
            style: TextStyle(
                color: Colors.white.withValues(alpha: 0.25), fontSize: 9),
            textAlign: TextAlign.center),
      ]),
    );
  }
}

class _ActionBtn extends StatelessWidget {
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  const _ActionBtn(
      {required this.icon, required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 14),
          decoration: BoxDecoration(
            color: _kPurple.withValues(alpha: 0.06),
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: _kPurple.withValues(alpha: 0.15)),
          ),
          child: Column(children: [
            Icon(icon, color: _kPurple.withValues(alpha: 0.7), size: 22),
            const SizedBox(height: 4),
            Text(label,
                style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.55),
                    fontSize: 11,
                    fontWeight: FontWeight.w500)),
          ]),
        ),
      ),
    );
  }
}

class _TxItem {
  final String title;
  final String subtitle;
  final String amount;
  final DateTime date;
  final bool isPositive;
  final String? cashback;
  final String type;

  _TxItem({
    required this.title,
    required this.subtitle,
    required this.amount,
    required this.date,
    required this.isPositive,
    this.cashback,
    required this.type,
  });
}

class _TxRow extends StatelessWidget {
  final _TxItem item;
  const _TxRow({required this.item});

  String _formatDate(DateTime d) {
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec'
    ];
    final h = d.hour % 12 == 0 ? 12 : d.hour % 12;
    final amPm = d.hour < 12 ? 'AM' : 'PM';
    final time =
        '${h.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')} $amPm';
    if (d.year == DateTime.now().year) {
      return '${months[d.month - 1]} ${d.day}, $time';
    }
    return '${months[d.month - 1]} ${d.day}, ${d.year}, $time';
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.015),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(children: [
          Expanded(
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                Text(item.title,
                    style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.65),
                        fontSize: 13,
                        fontWeight: FontWeight.w500),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text('${item.subtitle}  ·  ${_formatDate(item.date)}',
                    style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.2),
                        fontSize: 11)),
              ])),
          Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
            Text(item.amount,
                style: TextStyle(
                  color: item.isPositive
                      ? _kGreen.withValues(alpha: 0.8)
                      : Colors.white.withValues(alpha: 0.55),
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                )),
            if (item.cashback != null)
              Text(item.cashback!,
                  style: TextStyle(
                      color: _kGreen.withValues(alpha: 0.5), fontSize: 10)),
          ]),
        ]),
      ),
    );
  }
}

// ═══════════════════════════════════════════════════════
//  REFERRAL MODAL
// ═══════════════════════════════════════════════════════

class _ReferralModal extends StatefulWidget {
  final NullCardService service;
  const _ReferralModal({required this.service});
  @override
  State<_ReferralModal> createState() => _ReferralModalState();
}

class _ReferralModalState extends State<_ReferralModal> {
  final _controller = TextEditingController();
  Map<String, dynamic>? _referralData;
  String? _msg;
  String? _err;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final data = await widget.service.fetchReferralData();
    if (mounted) {
      setState(() {
        _referralData = data;
        _loading = false;
      });
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(children: [
              Text('Referral Program',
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
            const SizedBox(height: 20),
            if (_loading)
              Center(
                  child: Padding(
                padding: const EdgeInsets.all(20),
                child: CircularProgressIndicator(
                    strokeWidth: 2, color: _kPurple.withValues(alpha: 0.5)),
              ))
            else ...[
              if (_referralData != null &&
                  _referralData!['displayId'] != null) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.03),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _kBorder),
                  ),
                  child: Row(children: [
                    Expanded(
                        child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                          Text('Your Referral ID',
                              style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.3),
                                  fontSize: 11)),
                          const SizedBox(height: 4),
                          Text(_referralData!['displayId'] ?? '',
                              style: TextStyle(
                                  color: Colors.white.withValues(alpha: 0.8),
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  fontFamily: 'monospace')),
                        ])),
                    GestureDetector(
                      onTap: () {
                        Clipboard.setData(ClipboardData(
                            text: _referralData!['displayId'] ?? ''));
                        NotificationService.show(
                            'Copied ${_referralData!['displayId']}');
                      },
                      child: Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: _kPurple.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(Icons.copy_rounded,
                            color: _kPurple.withValues(alpha: 0.7), size: 16),
                      ),
                    ),
                  ]),
                ),
                const SizedBox(height: 12),
                Row(children: [
                  Expanded(
                      child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Column(children: [
                      Text('${_referralData!['refereeCount'] ?? 0}',
                          style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.85),
                              fontSize: 18,
                              fontWeight: FontWeight.w700)),
                      const SizedBox(height: 2),
                      Text('Referees',
                          style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.3),
                              fontSize: 11)),
                    ]),
                  )),
                  Container(
                      width: 1,
                      height: 30,
                      color: Colors.white.withValues(alpha: 0.06)),
                  Expanded(
                      child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Column(children: [
                      Text(
                          '\$${((_referralData!['totalEarningsCents'] ?? 0) / 100).toStringAsFixed(2)}',
                          style: TextStyle(
                              color: _kGreen.withValues(alpha: 0.85),
                              fontSize: 18,
                              fontWeight: FontWeight.w700)),
                      const SizedBox(height: 2),
                      Text('Total Earned',
                          style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.3),
                              fontSize: 11)),
                    ]),
                  )),
                ]),
              ],
              if (_referralData?['referrerId'] == null) ...[
                const SizedBox(height: 16),
                Text('Set Referrer',
                    style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.45),
                        fontSize: 12,
                        fontWeight: FontWeight.w600)),
                const SizedBox(height: 8),
                Row(children: [
                  Expanded(
                      child: TextField(
                    controller: _controller,
                    style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.8),
                        fontSize: 14),
                    decoration: InputDecoration(
                      hintText: 'NC-XXXXXX',
                      hintStyle: TextStyle(
                          color: Colors.white.withValues(alpha: 0.15),
                          fontSize: 14),
                      filled: true,
                      fillColor: Colors.white.withValues(alpha: 0.03),
                      border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: _kBorder)),
                      enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(color: _kBorder)),
                      contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14, vertical: 12),
                    ),
                  )),
                  const SizedBox(width: 10),
                  GestureDetector(
                    onTap: () async {
                      if (_controller.text.trim().isEmpty) return;
                      final err = await widget.service
                          .setReferrer(_controller.text.trim().toUpperCase());
                      if (mounted) {
                        setState(() {
                          if (err != null) {
                            _err = err;
                            _msg = null;
                          } else {
                            _msg = 'Referrer set!';
                            _err = null;
                          }
                        });
                        _load();
                      }
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 16, vertical: 12),
                      decoration: BoxDecoration(
                          gradient: LinearGradient(colors: [
                            _kPurple.withValues(alpha: 0.8),
                            _kPurpleDim
                          ]),
                          borderRadius: BorderRadius.circular(12)),
                      child: const Text('Set',
                          style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.w600,
                              fontSize: 14)),
                    ),
                  ),
                ]),
                if (_msg != null)
                  Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(_msg!,
                          style: TextStyle(
                              color: _kGreen.withValues(alpha: 0.8),
                              fontSize: 12))),
                if (_err != null)
                  Padding(
                      padding: const EdgeInsets.only(top: 8),
                      child: Text(_err!,
                          style: TextStyle(
                              color: Colors.red.withValues(alpha: 0.8),
                              fontSize: 12))),
              ],
            ],
          ]),
    );
  }
}

class _ScrollableModalContent extends StatelessWidget {
  final String title;
  final Widget child;
  const _ScrollableModalContent({required this.title, required this.child});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        Row(children: [
          Expanded(
              child: Text(title,
                  style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.9),
                      fontSize: 16,
                      fontWeight: FontWeight.bold))),
          GestureDetector(
            onTap: () => Navigator.of(context).pop(),
            child: Icon(Icons.close_rounded,
                color: Colors.white.withValues(alpha: 0.3), size: 22),
          ),
        ]),
        const SizedBox(height: 16),
        Flexible(
          child: SingleChildScrollView(
            physics: const BouncingScrollPhysics(),
            child: child,
          ),
        ),
      ]),
    );
  }
}

class _HowItWorksContent extends StatelessWidget {
  const _HowItWorksContent();

  @override
  Widget build(BuildContext context) {
    final descStyle = TextStyle(
        color: Colors.white.withValues(alpha: 0.3), fontSize: 12, height: 1.5);
    final titleStyle = TextStyle(
        color: Colors.white.withValues(alpha: 0.7),
        fontSize: 13,
        fontWeight: FontWeight.w600);
    final subHeading = TextStyle(
        color: Colors.white.withValues(alpha: 0.6),
        fontSize: 13,
        fontWeight: FontWeight.w600);

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      ...[
        {
          'step': '1',
          'title': 'Deposit Crypto',
          'desc':
              'Choose any supported cryptocurrency (BTC, ETH, SOL, USDT, and more). You\u2019ll receive a permanent deposit address for each network. Send crypto anytime \u2014 it auto-converts to USDT and credits your USD balance.'
        },
        {
          'step': '2',
          'title': 'Get Your Card',
          'desc':
              'Issue a virtual Visa/Mastercard instantly. View the full card details (number, expiry, CVV) securely on your dashboard. Use it for online purchases, subscriptions, or add it to Apple Pay / Google Pay.'
        },
        {
          'step': '3',
          'title': 'Spend Anywhere',
          'desc':
              'Use your card at any merchant worldwide that accepts Visa/Mastercard. Your crypto-funded USD balance is debited in real-time. Earn cashback on every purchase.'
        },
      ].map((item) => Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                width: 28,
                height: 28,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  color: Colors.white.withValues(alpha: 0.04),
                ),
                alignment: Alignment.center,
                child: Text(item['step']!,
                    style: TextStyle(
                        color: Colors.white.withValues(alpha: 0.3),
                        fontSize: 11,
                        fontWeight: FontWeight.bold)),
              ),
              const SizedBox(width: 12),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text(item['title']!, style: titleStyle),
                    const SizedBox(height: 4),
                    Text(item['desc']!, style: descStyle),
                  ])),
            ]),
          )),
      const SizedBox(height: 8),
      Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: _kPurple.withValues(alpha: 0.04),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: _kPurple.withValues(alpha: 0.08)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('24-Hour Full Access',
              style: TextStyle(
                  color: _kPurple.withValues(alpha: 0.6),
                  fontSize: 12,
                  fontWeight: FontWeight.w600)),
          const SizedBox(height: 4),
          RichText(
              text: TextSpan(
            style: TextStyle(
                color: Colors.white.withValues(alpha: 0.3),
                fontSize: 11,
                height: 1.5),
            children: [
              const TextSpan(text: 'Your '),
              TextSpan(
                  text:
                      'entire deposited balance becomes fully available for spending 24 hours after deposit confirmation',
                  style: TextStyle(
                      color: Colors.white.withValues(alpha: 0.5),
                      fontWeight: FontWeight.w500)),
              const TextSpan(
                  text: ', regardless of your daily spending limit.'),
            ],
          )),
        ]),
      ),
      const SizedBox(height: 20),
      Container(height: 1, color: Colors.white.withValues(alpha: 0.04)),
      const SizedBox(height: 20),
      Text('Loyalty Rewards', style: subHeading),
      const SizedBox(height: 8),
      Text(
        'The more you deposit over time, the better your rates get \u2014 automatically. No tiers, no subscriptions.',
        style: descStyle,
      ),
      const SizedBox(height: 12),
      ...[
        {
          'title': 'Fee Reduction',
          'desc':
              'Starts at 1.5% for new users. Decreases with every deposit down to 0.1%. At \$10K lifetime deposits your fee drops to ~0.5%.'
        },
        {
          'title': 'Spending Limits',
          'desc':
              'New accounts start at \$200/day. Limits grow with your deposit volume up to \$50,000/day.'
        },
        {
          'title': 'Cashback',
          'desc':
              'Earn up to 0.5% back on every card purchase. Increases automatically the more you\u2019ve deposited.'
        },
      ].map((item) => Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('\u25B8 ',
                  style: TextStyle(
                      color: _kPurple.withValues(alpha: 0.4), fontSize: 10)),
              Expanded(
                  child: RichText(
                      text: TextSpan(
                style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.3),
                    fontSize: 11,
                    height: 1.5),
                children: [
                  TextSpan(
                      text: item['title']!,
                      style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.5),
                          fontWeight: FontWeight.w500)),
                  TextSpan(text: ' \u2014 ${item['desc']}'),
                ],
              ))),
            ]),
          )),
      const SizedBox(height: 16),
      Container(height: 1, color: Colors.white.withValues(alpha: 0.04)),
      const SizedBox(height: 16),
      Text('Balance Transfers', style: subHeading),
      const SizedBox(height: 8),
      Text(
        'Send USD from your NullCard balance to any other NullCard user using their display ID (e.g. NC-A3B7F2). Transfers are instant and do not affect loyalty standings.',
        style: descStyle,
      ),
      const SizedBox(height: 16),
      Container(height: 1, color: Colors.white.withValues(alpha: 0.04)),
      const SizedBox(height: 16),
      Text('Fee Schedule', style: subHeading),
      const SizedBox(height: 12),
      _FeeTable(),
    ]);
  }
}

class _FeeTable extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    final headerStyle = TextStyle(
        color: Colors.white.withValues(alpha: 0.25),
        fontSize: 11,
        fontWeight: FontWeight.w600);
    final cellStyle = TextStyle(
        color: Colors.white.withValues(alpha: 0.35),
        fontSize: 11,
        fontFamily: 'monospace');
    final rows = [
      ['\$0', '1.50%', '\$200', '0.00%'],
      ['\$1K', '1.34%', '\$1,781', '0.05%'],
      ['\$5K', '0.85%', '\$3,736', '0.20%'],
      ['\$10K', '0.50%', '\$5,200', '0.32%'],
      ['\$25K', '0.16%', '\$11,380', '0.46%'],
      ['\$50K', '0.10%', '\$15,811', '0.50%'],
    ];

    return Column(children: [
      Row(children: [
        Expanded(child: Text('Deposited', style: headerStyle)),
        Expanded(child: Text('Fee', style: headerStyle)),
        Expanded(child: Text('Daily Limit', style: headerStyle)),
        Expanded(child: Text('Cashback', style: headerStyle)),
      ]),
      const SizedBox(height: 6),
      ...rows.map((row) => Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(children: [
              Expanded(
                  child: Text(row[0],
                      style: cellStyle.copyWith(
                          color: Colors.white.withValues(alpha: 0.4)))),
              Expanded(child: Text(row[1], style: cellStyle)),
              Expanded(child: Text(row[2], style: cellStyle)),
              Expanded(child: Text(row[3], style: cellStyle)),
            ]),
          )),
    ]);
  }
}

class _TermsContent extends StatelessWidget {
  const _TermsContent();

  @override
  Widget build(BuildContext context) {
    final style = TextStyle(
        color: Colors.white.withValues(alpha: 0.35), fontSize: 12, height: 1.6);
    final heading = TextStyle(
        color: Colors.white.withValues(alpha: 0.55),
        fontSize: 13,
        fontWeight: FontWeight.w600);
    final bullet = TextStyle(
        color: Colors.white.withValues(alpha: 0.35), fontSize: 12, height: 1.6);
    final highlight = TextStyle(
        color: Colors.white.withValues(alpha: 0.6),
        fontWeight: FontWeight.w500);

    Widget section(String title, List<Widget> children) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 20),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(title, style: heading),
          const SizedBox(height: 6),
          ...children,
        ]),
      );
    }

    Widget bulletItem(String text, {TextSpan? richPrefix}) {
      return Padding(
        padding: const EdgeInsets.only(left: 12, bottom: 3),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('\u2022 ', style: bullet),
          Expanded(
              child: richPrefix != null
                  ? RichText(
                      text: TextSpan(
                          style: bullet,
                          children: [richPrefix, TextSpan(text: text)]))
                  : Text(text, style: bullet)),
        ]),
      );
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      section('1. Introduction', [
        Text(
            'NullCard ("we," "us," or "the Platform") provides a digital financial service that enables users to deposit cryptocurrency, convert it to fiat currency, and spend it using a virtual debit card. By accessing or using NullCard, you agree to the terms outlined below.',
            style: style),
      ]),
      section('2. Third-Party Services', [
        Text(
            'To deliver our services, we work with licensed third-party providers including:',
            style: style),
        const SizedBox(height: 6),
        bulletItem(
            'Licensed card program managers that issue virtual debit cards and handle PCI-compliant card data storage. Your full card details are rendered through a secure iframe and are never stored on NullCard servers.',
            richPrefix: TextSpan(text: 'Card Issuance: ', style: highlight)),
        bulletItem(
            'Cryptocurrency payment processors that provide deposit addresses, handle receipt of funds, and perform auto-conversion to stablecoins.',
            richPrefix:
                TextSpan(text: 'Crypto Processing: ', style: highlight)),
        bulletItem(
            'Licensed money transmission and settlement partners that convert stablecoins to USD for card transaction funding.',
            richPrefix: TextSpan(text: 'Fiat Settlement: ', style: highlight)),
      ]),
      Container(height: 1, color: Colors.white.withValues(alpha: 0.04)),
      const SizedBox(height: 20),
      Text('Financial Disclaimers',
          style: TextStyle(
              color: Colors.white.withValues(alpha: 0.7),
              fontSize: 14,
              fontWeight: FontWeight.w600)),
      const SizedBox(height: 16),
      section('3. Cryptocurrency Risk Disclosure', [
        RichText(
            text: TextSpan(style: style, children: [
          TextSpan(
              text:
                  'Cryptocurrency involves significant risk. By using this Platform, you acknowledge:',
              style: highlight),
        ])),
        const SizedBox(height: 6),
        bulletItem(
            'Cryptocurrency values are highly volatile and can decrease in value rapidly'),
        bulletItem(
            'Deposits may lose value between the time of sending and conversion to stablecoins'),
        bulletItem(
            'Blockchain transactions are irreversible \u2014 funds sent to incorrect addresses cannot be recovered'),
        bulletItem(
            'Network congestion or failures may delay deposit confirmations'),
        bulletItem(
            'The Platform is not responsible for losses arising from cryptocurrency price fluctuations during the deposit and conversion process'),
      ]),
      section('4. Not a Bank \u2014 No FDIC Insurance', [
        Text(
            'IMPORTANT: NullCard is not a bank, credit union, or licensed depository institution.',
            style: TextStyle(
                color: _kPurple.withValues(alpha: 0.5),
                fontSize: 12,
                fontWeight: FontWeight.w500)),
        const SizedBox(height: 6),
        bulletItem(
            'Funds held on the Platform are not insured by the FDIC, SIPC, or any government agency',
            richPrefix: TextSpan(text: '', style: highlight)),
        bulletItem(
            'Your balance represents a claim against the Platform\u2019s treasury reserves, not a deposit in a regulated bank account'),
        bulletItem(
            'In the event of Platform insolvency, you may lose part or all of your balance'),
        bulletItem(
            'Virtual debit cards are issued by a licensed card program manager, not by NullCard directly'),
      ]),
      section('5. Deposit Fees & Loyalty Program', [
        bulletItem(
            'A platform fee (starting at 1.5%, decreasing based on lifetime deposit volume) is deducted from each deposit before crediting your balance'),
        bulletItem(
            'Fee rates, cashback percentages, and spending limits are subject to change at the Platform\u2019s discretion with reasonable notice'),
        bulletItem(
            'Cashback rewards are funded from card interchange revenue and may be modified or discontinued'),
        bulletItem(
            'Daily and monthly spending limits are enforced for risk management purposes'),
        bulletItem(''),
        Padding(
          padding: const EdgeInsets.only(left: 12),
          child: RichText(
              text: TextSpan(style: bullet, children: [
            TextSpan(
                text:
                    'Your full deposited balance becomes fully available for spending 24 hours after deposit confirmation',
                style: highlight),
            const TextSpan(text: ', regardless of daily spending limits'),
          ])),
        ),
      ]),
      section('6. Conversion & Settlement', [
        bulletItem(
            'All cryptocurrency deposits are auto-converted to stablecoins at prevailing market rates at the time of receipt'),
        bulletItem(
            'The USD value credited to your account is based on the stablecoin amount received after conversion, minus the platform fee'),
        bulletItem(
            'Exchange rates are determined by our liquidity providers and may differ from publicly quoted rates'),
        bulletItem(
            'Settlement of card transactions occurs via just-in-time (JIT) funding from your Platform balance'),
      ]),
      section('7. Balance Transfers', [
        bulletItem(
            'You may transfer balance to other NullCard users using their platform-assigned display ID'),
        bulletItem('Transfers are instant and irreversible once confirmed'),
        bulletItem(
            'Transferred funds do not affect either party\u2019s loyalty standing (lifetime deposit totals)'),
        bulletItem(
            'The Platform reserves the right to limit or restrict transfer functionality at any time'),
      ]),
      section('8. Limitation of Liability', [
        Text(
            'To the maximum extent permitted by law, NullCard and its affiliates shall not be liable for any indirect, incidental, special, consequential, or punitive damages, including but not limited to loss of profits, data, or cryptocurrency, arising from your use of or inability to use the Platform. Our total liability shall not exceed the amount of fees you have paid to the Platform in the preceding 12 months.',
            style: style),
      ]),
      section('9. Regulatory Compliance', [
        Text(
            'NullCard operates in compliance with applicable anti-money laundering (AML) and know-your-customer (KYC) regulations. We reserve the right to suspend or terminate accounts, freeze funds, or report suspicious activity to relevant authorities as required by law. Users are responsible for complying with all tax obligations in their jurisdiction.',
            style: style),
      ]),
      section('10. Changes to These Terms', [
        Text(
            'We may update these terms at any time. Material changes will be communicated through the Platform. Continued use after changes constitutes acceptance.',
            style: style),
      ]),
      Padding(
        padding: const EdgeInsets.only(top: 8),
        child: Text('Last updated: March 2026 \u2014 NullCard by NullTrace',
            style: TextStyle(
                color: Colors.white.withValues(alpha: 0.15), fontSize: 10)),
      ),
    ]);
  }
}
