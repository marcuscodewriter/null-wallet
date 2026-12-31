import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:null_wallet/data/analytics_database.dart';

void main() {
  late AnalyticsDatabase db;

  setUp(() {
    // Use in-memory database for testing
    db = AnalyticsDatabase(NativeDatabase.memory());
  });

  tearDown(() async {
    await db.close();
  });

  test('Database inserts and retrieves events', () async {
    // 1. Insert Event
    await db.insertEvent(AnalyticsEventsCompanion(
      eventType: const Value('send'),
      tokenSymbol: const Value('SOL'),
      tokenMint: const Value('So11111111111111111111111111111111111111112'),
      amount: const Value(1.5),
      amountUsd: const Value(150.0),
      network: const Value('mainnet'),
      isPrivate: const Value(false),
      timestamp: Value(DateTime.now()),
    ));

    // 2. Query
    final events = await db.getAllEvents();

    expect(events.length, 1);
    expect(events.first.eventType, 'send');
    expect(events.first.amount, 1.5);
    expect(events.first.isPrivate, false);
  });

  test('getFilteredEvents filters correctly', () async {
    // 1. Insert multiple events
    await db.insertEvent(AnalyticsEventsCompanion(
      eventType: const Value('send'),
      tokenSymbol: const Value('SOL'),
      tokenMint: const Value('So111...'),
      amount: const Value(10.0),
      amountUsd: const Value(1000.0),
      network: const Value('mainnet'),
      isPrivate: const Value(false),
      timestamp: Value(DateTime.now()),
    ));
    await db.insertEvent(AnalyticsEventsCompanion(
      eventType: const Value('swap'),
      tokenSymbol: const Value('USDC'),
      tokenMint: const Value('EPj...'),
      amount: const Value(500.0),
      amountUsd: const Value(500.0),
      network: const Value('mainnet'),
      isPrivate: const Value(true),
      timestamp: Value(DateTime.now().subtract(const Duration(minutes: 5))),
    ));

    // 2. Test Type Filter
    final swaps = await db.getFilteredEvents(type: 'swap');
    expect(swaps.length, 1);
    expect(swaps.first.tokenSymbol, 'USDC');

    // 3. Test Search (Token Symbol)
    final sols = await db.getFilteredEvents(searchQuery: 'SOL');
    expect(sols.length, 1);
    expect(sols.first.eventType, 'send');

    // 4. Test Network Filter (Assumed all mainnet)
    final mainnet = await db.getFilteredEvents(network: 'mainnet');
    expect(mainnet.length, 2);
  });
}
