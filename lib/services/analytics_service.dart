import 'package:drift/drift.dart';
import '../data/analytics_database.dart';
import '../utils/logger.dart';

class AnalyticsService {
  static final AnalyticsService _instance = AnalyticsService._internal();
  factory AnalyticsService() => _instance;
  AnalyticsService._internal();

  final AnalyticsDatabase _db = AnalyticsDatabase();

  /// Log an analytics event
  Future<void> logEvent({
    required String eventType,
    required String tokenSymbol,
    required String tokenMint,
    required double amount,
    required double amountUsd,
    required String network,
    required bool isPrivate,
    String? walletAddress,
    String? txSignature,
    String? sender,
    String? recipient,
    String? metadata,
    DateTime? timestamp,
  }) async {
    try {
      await _db.insertEvent(AnalyticsEventsCompanion(
        eventType: Value(eventType),
        tokenSymbol: Value(tokenSymbol),
        tokenMint: Value(tokenMint),
        amount: Value(amount),
        amountUsd: Value(amountUsd),
        network: Value(network),
        isPrivate: Value(isPrivate),
        walletAddress: Value(walletAddress),
        timestamp: Value(timestamp ?? DateTime.now()),
        txSignature: Value(txSignature),
        sender: Value(sender),
        recipient: Value(recipient),
        metadata: Value(metadata),
      ));
      logDebug('Analytics Event Logged: $eventType - $tokenSymbol - $amount');
    } catch (e) {
      logError('Failed to log analytics event: $e');
    }
  }

  /// Get all logged events (useful for debugging or export)
  Future<List<AnalyticsEvent>> getAllEvents() async {
    return _db.getAllEvents();
  }

  /// Get events by type
  Future<List<AnalyticsEvent>> getEventsByType(String type) async {
    return _db.getEventsByType(type);
  }

  /// Get filtered events for UI
  Future<List<AnalyticsEvent>> getFilteredEvents({
    String? type,
    String? searchQuery,
    String? network,
    String? walletAddress,
    String sortBy = 'date',
  }) async {
    return _db.getFilteredEvents(
      type: type,
      searchQuery: searchQuery,
      network: network,
      walletAddress: walletAddress,
      sortBy: sortBy,
    );
  }
}
