import 'package:flutter/material.dart';
import 'package:flutter_slidable/flutter_slidable.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import '../config/theme.dart';
import '../services/bridge_service.dart';
import '../utils/logger.dart';
import 'glass_container.dart';
import '../services/notification_service.dart';
import 'glass_notification.dart';
import 'custom_loader.dart';

class BridgeHistorySheet extends StatefulWidget {
  const BridgeHistorySheet({super.key});

  @override
  State<BridgeHistorySheet> createState() => _BridgeHistorySheetState();
}

class _BridgeHistorySheetState extends State<BridgeHistorySheet> {
  final BridgeService _bridgeService = BridgeService();
  List<BridgeOrder> _history = [];
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _loadHistory();
  }

  Future<void> _loadHistory() async {
    final history = await _bridgeService.getHistory();
    // if (mounted) {
    setState(() {
      _history = history;
      _isLoading = false;
    });
    // }

    // Check status for pending transactions
    bool needsRefresh = false;

    for (final tx in history) {
      if (tx.status.toLowerCase() == 'pending' ||
          tx.status.toLowerCase() == 'waiting' ||
          tx.status.toLowerCase() == 'bridging') {
        try {
          // getStatus automatically updates local storage
          final updatedOrder = await _bridgeService.getStatus(tx.id);
          if (updatedOrder != null && updatedOrder.status != tx.status) {
            needsRefresh = true;
          }
        } catch (e) {
          logError('Error checking status for ${tx.id}: $e');
        }
      }
    }

    if (needsRefresh) {
      final updatedHistory = await _bridgeService.getHistory();
      setState(() {
        _history = updatedHistory;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: MediaQuery.of(context).size.height * 0.8,
      child: ScaffoldMessenger(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          body: Container(
            decoration: const BoxDecoration(
              color: AppTheme.spaceCard,
              borderRadius: BorderRadius.vertical(top: Radius.circular(30)),
              border: Border(top: BorderSide(color: AppTheme.glassBorder)),
            ),
            child: Column(
              children: [
                const SizedBox(height: 16),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.grey[700],
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 24),
                Text(
                  'Bridge History',
                  style:
                      AppTheme.textTheme.displayMedium?.copyWith(fontSize: 24),
                ),
                const SizedBox(height: 24),
                Expanded(
                  child: _isLoading
                      ? const Center(
                          child: CustomLoader(
                          width: 40,
                          height: 40,
                        ))
                      : _history.isEmpty
                          ? Center(
                              child: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(Icons.history_rounded,
                                      size: 64,
                                      color: AppTheme.textGrey
                                          .withValues(alpha: 0.5)),
                                  const SizedBox(height: 16),
                                  const Text(
                                    'No bridge history yet',
                                    style: TextStyle(color: AppTheme.textGrey),
                                  ),
                                ],
                              ),
                            )
                          : ListView.builder(
                              padding:
                                  const EdgeInsets.symmetric(horizontal: 20),
                              itemCount: _history.length,
                              itemBuilder: (context, index) {
                                final tx = _history[index];
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 16),
                                  child: Slidable(
                                    key: Key(tx.id),
                                    endActionPane: ActionPane(
                                      motion: const ScrollMotion(),
                                      extentRatio: 0.25,
                                      children: [
                                        CustomSlidableAction(
                                          padding: const EdgeInsets.symmetric(
                                              horizontal: 0),
                                          onPressed: (_) async {
                                            final id = tx.id;
                                            setState(() {
                                              _history.removeAt(index);
                                            });
                                            await _bridgeService
                                                .deleteBridgeOrder(id);
                                            // if (context.mounted) {
                                            NotificationService.show(
                                                'Bridge order deleted',
                                                type: NotificationType.info);
                                            // }
                                          },
                                          backgroundColor: Colors.transparent,
                                          foregroundColor: Colors.red,
                                          child: _buildCircularAction(
                                            icon: Icons.delete_outline_rounded,
                                            color: Colors.red,
                                            label: 'Delete',
                                          ),
                                        ),
                                      ],
                                    ),
                                    child: GlassContainer(
                                      padding: const EdgeInsets.all(16),
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.spaceBetween,
                                            children: [
                                              Text(
                                                DateFormat('MMM d, y HH:mm')
                                                    .format(DateTime
                                                        .fromMillisecondsSinceEpoch(
                                                            tx.createdAt)),
                                                style: const TextStyle(
                                                    color: AppTheme.textGrey,
                                                    fontSize: 12),
                                              ),
                                              Row(
                                                children: [
                                                  Container(
                                                    margin:
                                                        const EdgeInsets.only(
                                                            right: 8),
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                        horizontal: 8,
                                                        vertical: 4),
                                                    decoration: BoxDecoration(
                                                      color: _getPrivacyColor(
                                                              tx.privacy)
                                                          .withValues(
                                                              alpha: 0.1),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              8),
                                                      border: Border.all(
                                                          color:
                                                              _getPrivacyColor(tx
                                                                      .privacy)
                                                                  .withValues(
                                                                      alpha:
                                                                          0.3)),
                                                    ),
                                                    child: Row(
                                                      children: [
                                                        if (tx.privacy ==
                                                            'full')
                                                          Padding(
                                                            padding:
                                                                const EdgeInsets
                                                                    .only(
                                                                    right: 4),
                                                            child: Icon(
                                                              Icons
                                                                  .security_rounded,
                                                              size: 10,
                                                              color:
                                                                  _getPrivacyColor(
                                                                      tx.privacy),
                                                            ),
                                                          ),
                                                        Text(
                                                          _getPrivacyLabel(
                                                              tx.privacy),
                                                          style: TextStyle(
                                                            color:
                                                                _getPrivacyColor(
                                                                    tx.privacy),
                                                            fontSize: 10,
                                                            fontWeight:
                                                                FontWeight.bold,
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                  Container(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                        horizontal: 8,
                                                        vertical: 4),
                                                    decoration: BoxDecoration(
                                                      color: _getStatusColor(
                                                              tx.status)
                                                          .withValues(
                                                              alpha: 0.2),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              8),
                                                      border: Border.all(
                                                          color:
                                                              _getStatusColor(
                                                                      tx.status)
                                                                  .withValues(
                                                                      alpha:
                                                                          0.5)),
                                                    ),
                                                    child: Text(
                                                      tx.status.toUpperCase(),
                                                      style: TextStyle(
                                                        color: _getStatusColor(
                                                            tx.status),
                                                        fontSize: 10,
                                                        fontWeight:
                                                            FontWeight.bold,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 12),
                                          Row(
                                            children: [
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    Text(
                                                      '${NumberFormat('#,##0.######').format(tx.fromAmount)} ${tx.fromCurrency.toUpperCase()}',
                                                      style: const TextStyle(
                                                          color: Colors.white,
                                                          fontWeight:
                                                              FontWeight.bold),
                                                    ),
                                                    Text(
                                                      tx.fromNetwork
                                                          .toUpperCase(),
                                                      style: const TextStyle(
                                                          color:
                                                              AppTheme.textGrey,
                                                          fontSize: 10),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              const Icon(
                                                  Icons.arrow_forward_rounded,
                                                  color: AppTheme.textGrey,
                                                  size: 16),
                                              const SizedBox(width: 16),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.end,
                                                  children: [
                                                    Text(
                                                      '~${NumberFormat('#,##0.######').format(tx.toAmount)} ${tx.toCurrency.toUpperCase()}',
                                                      style: const TextStyle(
                                                          color: Colors.white,
                                                          fontWeight:
                                                              FontWeight.bold),
                                                    ),
                                                    Text(
                                                      tx.toNetwork
                                                          .toUpperCase(),
                                                      style: const TextStyle(
                                                          color:
                                                              AppTheme.textGrey,
                                                          fontSize: 10),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 12),
                                          const Divider(
                                              color: AppTheme.glassBorder),
                                          const SizedBox(height: 8),
                                          Row(
                                            mainAxisAlignment:
                                                MainAxisAlignment.spaceBetween,
                                            children: [
                                              const Text('Order ID',
                                                  style: TextStyle(
                                                      color: AppTheme.textGrey,
                                                      fontSize: 12)),
                                              Material(
                                                color: Colors.transparent,
                                                child: InkWell(
                                                  onTap: () {
                                                    Clipboard.setData(
                                                        ClipboardData(
                                                            text: tx.id));
                                                    NotificationService.show(
                                                        'Copied to clipboard!',
                                                        type: NotificationType
                                                            .success);
                                                  },
                                                  borderRadius:
                                                      BorderRadius.circular(4),
                                                  highlightColor: AppTheme
                                                      .neonPurple
                                                      .withValues(alpha: 0.2),
                                                  splashColor: AppTheme
                                                      .neonPurple
                                                      .withValues(alpha: 0.3),
                                                  child: Container(
                                                    padding: const EdgeInsets
                                                        .symmetric(
                                                        horizontal: 4,
                                                        vertical: 2),
                                                    decoration: BoxDecoration(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                              4),
                                                    ),
                                                    child: Text(
                                                      tx.id,
                                                      style: const TextStyle(
                                                          color: AppTheme
                                                              .neonPurple,
                                                          fontSize: 12,
                                                          fontFamily:
                                                              'monospace'),
                                                    ),
                                                  ),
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
                            ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Color _getStatusColor(String status) {
    switch (status.toLowerCase()) {
      case 'completed':
      case 'success':
        return Colors.green;
      case 'pending':
      case 'waiting':
        return Colors.orange;
      case 'failed':
        return Colors.red;
      default:
        return AppTheme.neonPurple;
    }
  }

  String _getPrivacyLabel(String privacy) {
    switch (privacy.toLowerCase()) {
      case 'full':
        return 'XMR';
      case 'semi':
        return 'Private';
      case 'fast':
      default:
        return 'Standard';
    }
  }

  Color _getPrivacyColor(String privacy) {
    switch (privacy.toLowerCase()) {
      case 'full':
        return AppTheme.neonPurple;
      case 'semi':
        return AppTheme.neonPurple.withValues(alpha: 0.8);
      case 'fast':
      default:
        return AppTheme.textGrey;
    }
  }

  Widget _buildCircularAction({
    required IconData icon,
    required Color color,
    required String label,
  }) {
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.2),
            shape: BoxShape.circle,
            border: Border.all(color: color.withValues(alpha: 0.5), width: 1.5),
            boxShadow: [
              BoxShadow(
                color: color.withValues(alpha: 0.3),
                blurRadius: 8,
                spreadRadius: 1,
              )
            ],
          ),
          child: Icon(icon, color: color, size: 24),
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: TextStyle(
            color: color,
            fontSize: 10,
            fontWeight: FontWeight.bold,
          ),
        ),
      ],
    );
  }
}
