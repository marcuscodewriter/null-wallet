import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:provider/provider.dart';
import '../services/app_state_provider.dart';
import '../services/analytics_service.dart';
import '../data/analytics_database.dart';
import '../config/theme.dart';
import '../utils/logger.dart';
import '../widgets/custom_text_field.dart';
import '../widgets/glass_container.dart';

class AnalyticsViewerScreen extends StatefulWidget {
  const AnalyticsViewerScreen({super.key});

  @override
  State<AnalyticsViewerScreen> createState() => _AnalyticsViewerScreenState();
}

class _AnalyticsViewerScreenState extends State<AnalyticsViewerScreen> {
  final AnalyticsService _analytics = AnalyticsService();
  final TextEditingController _searchController = TextEditingController();

  List<AnalyticsEvent> _events = [];
  bool _isLoading = true;
  String _selectedType = 'all';
  String _sortBy = 'date'; // date, amount_desc, amount_asc

  final List<String> _eventTypes = [
    'all',
    'send',
    'swap',
    'bridge',
    'nullify',
    'reveal',
    'burn'
  ];

  @override
  void initState() {
    super.initState();
    _loadEvents();
  }

  Future<void> _loadEvents() async {
    setState(() => _isLoading = true);
    try {
      final provider = Provider.of<AppStateProvider>(context, listen: false);
      // Determine active wallet address based on network?
      // Analytics is local, so we filter by wallet.
      // Provider doesn't expose address directly in a simple getter?
      // It has `activeWallet` map.

      // We need to access the active wallet address.
      // Assuming provider has a way to get it or we inspect provider state.
      // Reviewing AppStateProvider usage patterns (step 272)...
      // `_activeWallet` is private but likely exposed or we use key methods.
      // Ah, `AppStateProvider` has `activeWallet` getter?
      // Let's check `AppStateProvider` interface again or just try.
      // Actually, line 1500 uses `_activeWallet!['publicKey']`.
      // It seems `activeWallet` might be exposed as `get activeWallet`.

      // Let's check `AnalyticsViewerScreen` imports. `AppStateProvider` is imported.

      String? currentWalletAddress;
      try {
        final walletData = provider.activeWallet;
        if (walletData != null) {
          currentWalletAddress = walletData['publicKey'];
        }
      } catch (e) {
        // Fallback or ignore
      }

      final events = await _analytics.getFilteredEvents(
        type: _selectedType == 'all' ? null : _selectedType,
        network: provider
            .networkType, // Filter by current network too? User didn't explicitly ask but implied.
        // "Separated by wallet" implies wallet + network usually?
        // Actually prior code (Step 248) filtered by network if provided.
        // Viewer (Step 223) passed `_networkType` to `logEvent`.
        // The viewer UI didn't have a network filter dropdown yet (removed/todo).
        // But passing `provider.networkType` makes sense to show relevant history.
        walletAddress: currentWalletAddress,
        searchQuery: _searchController.text.trim(),
        sortBy: _sortBy,
      );
      if (mounted) {
        setState(() {
          _events = events;
          _isLoading = false;
        });
      }
    } catch (e) {
      logError('Error loading analytics: $e');
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _onSearchChanged(String value) {
    _loadEvents();
  }

  void _toggleSort() {
    setState(() {
      if (_sortBy == 'date') {
        _sortBy = 'amount_desc';
      } else if (_sortBy == 'amount_desc') {
        _sortBy = 'amount_asc';
      } else {
        _sortBy = 'date';
      }
    });
    _loadEvents();
  }

  void _openSolscan(String signature) {
    if (signature.isEmpty) return;
    final url = 'https://solscan.io/tx/$signature';
    Provider.of<AppStateProvider>(context, listen: false)
        .navigateToBrowser(url);
  }

  @override
  Widget build(BuildContext context) {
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
              _buildStatsCard(), // Aggregated Stats
              _buildFilters(),
              Expanded(
                child: _isLoading
                    ? const Center(
                        child: CircularProgressIndicator(
                            color: AppTheme.neonPurple))
                    : _events.isEmpty
                        ? _buildEmptyState()
                        : _buildEventList(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildAppBar(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            children: [
              IconButton(
                onPressed: () => Navigator.pop(context),
                icon: Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.1),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.arrow_back_rounded,
                        color: Colors.white, size: 20)),
              ),
              const SizedBox(width: 12),
              const Text('Analytics',
                  style: TextStyle(
                      color: Colors.white,
                      fontSize: 24,
                      fontWeight: FontWeight.bold)),
            ],
          ),
          IconButton(
            onPressed: _toggleSort,
            tooltip: 'Sort by: $_sortBy',
            icon: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                  color: AppTheme.neonPurple.withValues(alpha: 0.2),
                  shape: BoxShape.circle,
                  border: Border.all(
                      color: AppTheme.neonPurple.withValues(alpha: 0.5))),
              child: Icon(
                  _sortBy == 'date'
                      ? Icons.calendar_today_rounded
                      : Icons.attach_money_rounded,
                  color: Colors.white,
                  size: 20),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatsCard() {
    // if (_isLoading) return const SizedBox.shrink();

    double totalVolume = 0;
    int totalOps = _events.length;

    for (var e in _events) {
      totalVolume += e.amountUsd;
    }

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: GlassContainer(
        padding: const EdgeInsets.all(16),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceAround,
          children: [
            _buildStatItem(
                'Total Volume', '\$${totalVolume.toStringAsFixed(2)}'),
            Container(height: 40, width: 1, color: Colors.white10),
            _buildStatItem('Operations', '$totalOps'),
          ],
        ),
      ),
    );
  }

  Widget _buildStatItem(String label, String value) {
    return Column(
      children: [
        Text(label,
            style: const TextStyle(color: AppTheme.textGrey, fontSize: 12)),
        const SizedBox(height: 4),
        Text(value,
            style: const TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.bold)),
      ],
    );
  }

  Widget _buildFilters() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CustomTextField(
            controller: _searchController,
            hintText: 'Search token, hash, or details...',
            prefixIcon: Icons.search,
            onChanged: _onSearchChanged,
          ),
          const SizedBox(height: 12),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _eventTypes.map((type) {
                final isSelected = _selectedType == type;
                return Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: FilterChip(
                    label: Text(
                      type.toUpperCase(),
                      style: TextStyle(
                          color: isSelected ? Colors.white : AppTheme.textGrey,
                          fontSize: 12,
                          fontWeight: FontWeight.bold),
                    ),
                    selected: isSelected,
                    onSelected: (bool selected) {
                      setState(() => _selectedType = type);
                      _loadEvents();
                    },
                    backgroundColor: Colors.black.withValues(alpha: 0.3),
                    selectedColor: AppTheme.neonPurple.withValues(alpha: 0.6),
                    checkmarkColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(20),
                      side: BorderSide(
                        color: isSelected
                            ? AppTheme.neonPurple
                            : AppTheme.glassBorder,
                      ),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyState() {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(Icons.history_toggle_off_rounded,
              size: 64, color: AppTheme.textGrey.withValues(alpha: 0.5)),
          const SizedBox(height: 16),
          const Text('No events found',
              style: TextStyle(color: AppTheme.textGrey, fontSize: 16)),
        ],
      ),
    );
  }

  Widget _buildEventList() {
    return ListView.builder(
      padding: const EdgeInsets.all(16),
      itemCount: _events.length,
      itemBuilder: (context, index) {
        final event = _events[index];
        return _buildEventCard(event);
      },
    );
  }

  Widget _buildEventCard(AnalyticsEvent event) {
    Color typeColor = AppTheme.neonCyan;
    IconData typeIcon = Icons.swap_horiz_rounded;

    switch (event.eventType) {
      case 'send':
        typeColor = Colors.orangeAccent;
        typeIcon = Icons.send_rounded;
        break;
      case 'swap':
        typeColor = AppTheme.neonCyan;
        typeIcon = Icons.swap_vert_rounded;
        break;
      case 'bridge':
        typeColor = Colors.purpleAccent;
        typeIcon = Icons.compare_arrows_rounded;
        break;
      case 'nullify':
        typeColor = Colors.grey;
        typeIcon = Icons.visibility_off_rounded;
        break;
      case 'reveal':
        typeColor = Colors.greenAccent;
        typeIcon = Icons.visibility_rounded;
        break;
      case 'burn':
        typeColor = Colors.redAccent;
        typeIcon = Icons.local_fire_department_rounded;
        break;
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GestureDetector(
        onTap: () => _showEventDetails(event),
        child: GlassContainer(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: typeColor.withValues(alpha: 0.2),
                          shape: BoxShape.circle,
                        ),
                        child: Icon(typeIcon, color: typeColor, size: 20),
                      ),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            event.eventType.toUpperCase(),
                            style: TextStyle(
                              color: typeColor,
                              fontWeight: FontWeight.bold,
                              fontSize: 14,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            DateFormat('MMM d, HH:mm').format(event.timestamp),
                            style: const TextStyle(
                                color: AppTheme.textGrey, fontSize: 12),
                          ),
                        ],
                      ),
                    ],
                  ),
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        '${event.amount.toStringAsFixed(4)} ${event.tokenSymbol}',
                        style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 16),
                      ),
                      if (event.amountUsd > 0)
                        Text(
                          '\$${event.amountUsd.toStringAsFixed(2)}',
                          style: const TextStyle(
                              color: AppTheme.textGrey, fontSize: 12),
                        ),
                      if (event.txSignature != null)
                        InkWell(
                          onTap: () => _openSolscan(event.txSignature!),
                          child: Padding(
                            padding: const EdgeInsets.only(top: 8.0),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text('Solscan',
                                    style: TextStyle(
                                        color: AppTheme.neonPurple
                                            .withValues(alpha: 0.8),
                                        fontSize: 10,
                                        fontWeight: FontWeight.bold)),
                                const SizedBox(width: 4),
                                Icon(Icons.open_in_new,
                                    size: 10,
                                    color: AppTheme.neonPurple
                                        .withValues(alpha: 0.8)),
                              ],
                            ),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
              if (event.isPrivate) ...[
                const SizedBox(height: 8),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: Colors.black45,
                    borderRadius: BorderRadius.circular(4),
                    border: Border.all(color: Colors.white12),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.lock_outline,
                          size: 10, color: AppTheme.textGrey),
                      SizedBox(width: 4),
                      Text('PRIVATE',
                          style: TextStyle(
                              color: AppTheme.textGrey, fontSize: 10)),
                    ],
                  ),
                ),
              ]
            ],
          ),
        ),
      ),
    );
  }

  void _showEventDetails(AnalyticsEvent event) {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      useRootNavigator: true, // Display on top of bottom nav
      builder: (context) => DraggableScrollableSheet(
        initialChildSize: 0.6,
        minChildSize: 0.4,
        maxChildSize: 0.9,
        builder: (context, scrollController) => Container(
          decoration: BoxDecoration(
              color: const Color(0xFF1E1E2C)
                  .withValues(alpha: 0.95), // Deep dark background
              borderRadius:
                  const BorderRadius.vertical(top: Radius.circular(32)),
              border: Border.all(color: Colors.white.withValues(alpha: 0.1)),
              boxShadow: [
                BoxShadow(
                    color: Colors.black.withValues(alpha: 0.5),
                    blurRadius: 20,
                    spreadRadius: 5)
              ]),
          child: Column(
            children: [
              const SizedBox(height: 12),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                    color: Colors.grey[600],
                    borderRadius: BorderRadius.circular(2)),
              ),
              const SizedBox(height: 20),
              Expanded(
                child: ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.all(24),
                  children: [
                    // Header Icon
                    Center(
                      child: Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                            color: AppTheme.neonPurple.withValues(alpha: 0.1),
                            shape: BoxShape.circle,
                            border: Border.all(
                                color: AppTheme.neonPurple
                                    .withValues(alpha: 0.3))),
                        child: Icon(_getIconForEvent(event.eventType),
                            size: 40, color: AppTheme.neonPurple),
                      ),
                    ),
                    const SizedBox(height: 16),
                    Center(
                      child: Text('${event.amount} ${event.tokenSymbol}',
                          style: const TextStyle(
                              color: Colors.white,
                              fontSize: 28,
                              fontWeight: FontWeight.bold)),
                    ),
                    Center(
                      child: Text('\$${event.amountUsd.toStringAsFixed(2)}',
                          style: const TextStyle(
                              color: AppTheme.textGrey, fontSize: 16)),
                    ),
                    const SizedBox(height: 32),

                    // Tx Hash Field
                    if (event.txSignature != null)
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 16, vertical: 12),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.3),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: Colors.white10),
                        ),
                        child: Row(
                          children: [
                            const Icon(Icons.receipt_long_rounded,
                                color: AppTheme.textGrey, size: 20),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  const Text('Transaction Hash',
                                      style: TextStyle(
                                          color: AppTheme.textGrey,
                                          fontSize: 10)),
                                  Text(_shortenHash(event.txSignature!),
                                      style: const TextStyle(
                                          color: Colors.white,
                                          fontFamily: 'monospace')),
                                ],
                              ),
                            ),
                            IconButton(
                              onPressed: () {
                                Clipboard.setData(
                                    ClipboardData(text: event.txSignature!));
                                ScaffoldMessenger.of(context).showSnackBar(
                                    const SnackBar(
                                        content: Text('Copied Signature'),
                                        duration: Duration(seconds: 1)));
                              },
                              icon: const Icon(Icons.copy_rounded,
                                  color: Colors.white, size: 18),
                            )
                          ],
                        ),
                      ),

                    const SizedBox(height: 24),
                    const Text('Details',
                        style: TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            fontSize: 18)),
                    const SizedBox(height: 16),

                    // Grid details
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.05),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: Colors.white10)),
                      child: Column(
                        children: [
                          _buildModernRow(
                              'Event Type', event.eventType.toUpperCase()),
                          const Divider(color: Colors.white10),
                          _buildModernRow(
                              'Date',
                              DateFormat('yyyy-MM-dd HH:mm')
                                  .format(event.timestamp)),
                          const Divider(color: Colors.white10),
                          _buildModernRow(
                              'Network', event.network.toUpperCase()),
                          const Divider(color: Colors.white10),
                          _buildModernRow(
                              'Privacy', event.isPrivate ? 'PRIVATE' : 'PUBLIC',
                              valueColor: event.isPrivate
                                  ? Colors.lightGreen
                                  : Colors.white),
                        ],
                      ),
                    ),

                    if (event.txSignature != null) ...[
                      const SizedBox(height: 16),
                      Center(
                        child: TextButton.icon(
                          onPressed: () => _openSolscan(event.txSignature!),
                          style: TextButton.styleFrom(
                              backgroundColor:
                                  AppTheme.neonPurple.withValues(alpha: 0.1),
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 24, vertical: 12),
                              shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(24),
                                  side: BorderSide(
                                      color: AppTheme.neonPurple
                                          .withValues(alpha: 0.3)))),
                          icon: const Icon(Icons.open_in_browser_rounded,
                              color: AppTheme.neonPurple, size: 20),
                          label: const Text('View on Solscan',
                              style: TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold)),
                        ),
                      ),
                    ],

                    if (event.metadata != null) ...[
                      const SizedBox(height: 24),
                      const Text('Metadata',
                          style: TextStyle(
                              color: Colors.white,
                              fontWeight: FontWeight.bold,
                              fontSize: 18)),
                      const SizedBox(height: 12),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                            color: Colors.black54,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: Colors.white10)),
                        child: Text(
                          _prettyJson(event.metadata),
                          style: const TextStyle(
                              color: AppTheme.textGrey,
                              fontFamily: 'monospace',
                              fontSize: 12),
                        ),
                      ),
                    ]
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  String _shortenHash(String hash) {
    if (hash.length < 16) return hash;
    return '${hash.substring(0, 12)}...${hash.substring(hash.length - 12)}';
  }

  IconData _getIconForEvent(String type) {
    switch (type) {
      case 'send':
        return Icons.send_rounded;
      case 'swap':
        return Icons.swap_vert_rounded;
      case 'bridge':
        return Icons.compare_arrows_rounded;
      case 'nullify':
        return Icons.visibility_off_rounded;
      case 'reveal':
        return Icons.visibility_rounded;
      case 'burn':
        return Icons.local_fire_department_rounded;
      default:
        return Icons.circle;
    }
  }

  String _prettyJson(String? jsonString) {
    if (jsonString == null) return '{}';
    try {
      final jsonObject = jsonDecode(jsonString);
      return const JsonEncoder.withIndent('  ').convert(jsonObject);
    } catch (_) {
      return jsonString;
    }
  }

  Widget _buildModernRow(String label, String value,
      {Color valueColor = Colors.white}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(label, style: const TextStyle(color: AppTheme.textGrey)),
          Text(value,
              style: TextStyle(color: valueColor, fontWeight: FontWeight.w600)),
        ],
      ),
    );
  }
}
