import 'dart:io';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;
import 'package:sqlite3/sqlite3.dart';
import 'package:sqlite3_flutter_libs/sqlite3_flutter_libs.dart';

part 'analytics_database.g.dart';

@DataClassName('AnalyticsEvent')
class AnalyticsEvents extends Table {
  IntColumn get id => integer().autoIncrement()();
  TextColumn get eventType =>
      text()(); // send, swap, bridge, nullify, reveal, burn
  DateTimeColumn get timestamp => dateTime()();
  TextColumn get txSignature => text().nullable()();
  TextColumn get tokenSymbol => text()();
  TextColumn get tokenMint => text()();
  RealColumn get amount => real()();
  RealColumn get amountUsd => real()();
  TextColumn get sender => text().nullable()();
  TextColumn get recipient => text().nullable()();
  TextColumn get network => text()(); // mainnet/devnet
  BoolColumn get isPrivate => boolean()();
  TextColumn get walletAddress => text().nullable()(); // Add wallet address
  TextColumn get metadata => text().nullable()(); // JSON blob
}

@DriftDatabase(tables: [AnalyticsEvents])
class AnalyticsDatabase extends _$AnalyticsDatabase {
  AnalyticsDatabase([QueryExecutor? e]) : super(e ?? _openConnection());

  @override
  int get schemaVersion => 3;

  @override
  MigrationStrategy get migration {
    return MigrationStrategy(
      onCreate: (Migrator m) async {
        await m.createAll();
        await _createIndexes(m);
      },
      onUpgrade: (Migrator m, int from, int to) async {
        if (from < 2) {
          await m.addColumn(analyticsEvents, analyticsEvents.walletAddress);
        }
        if (from < 3) {
          await _createIndexes(m);
        }
      },
    );
  }

  Future<void> _createIndexes(Migrator m) async {
    await customStatement(
        'CREATE INDEX IF NOT EXISTS idx_event_type ON analytics_events(event_type)');
    await customStatement(
        'CREATE INDEX IF NOT EXISTS idx_timestamp ON analytics_events(timestamp)');
    await customStatement(
        'CREATE INDEX IF NOT EXISTS idx_network ON analytics_events(network)');
    await customStatement(
        'CREATE INDEX IF NOT EXISTS idx_wallet ON analytics_events(wallet_address)');
    await customStatement(
        'CREATE INDEX IF NOT EXISTS idx_token_symbol ON analytics_events(token_symbol)');
  }

  Future<int> insertEvent(AnalyticsEventsCompanion entry) {
    return into(analyticsEvents).insert(entry);
  }

  Future<List<AnalyticsEvent>> getAllEvents() {
    return select(analyticsEvents).get();
  }

  Future<List<AnalyticsEvent>> getEventsByType(String type) {
    return (select(analyticsEvents)..where((tbl) => tbl.eventType.equals(type)))
        .get();
  }

  /// Delete events older than [days] days. Defaults to 90 days.
  Future<int> pruneOldEvents({int days = 90}) {
    final cutoff = DateTime.now().subtract(Duration(days: days));
    return (delete(analyticsEvents)
          ..where((tbl) => tbl.timestamp.isSmallerThanValue(cutoff)))
        .go();
  }

  Future<List<AnalyticsEvent>> getFilteredEvents({
    String? type,
    String? searchQuery,
    String? network,
    String? walletAddress,
    String sortBy = 'date', // date, amount_desc, amount_asc
  }) {
    return (select(analyticsEvents)
          ..where((tbl) {
            final List<Expression<bool>> predicates = [];

            if (type != null && type != 'all') {
              predicates.add(tbl.eventType.equals(type));
            }
            if (network != null) {
              predicates.add(tbl.network.equals(network));
            }
            if (searchQuery != null && searchQuery.isNotEmpty) {
              predicates.add(tbl.tokenSymbol.contains(searchQuery) |
                  tbl.txSignature.contains(searchQuery) |
                  tbl.metadata.contains(searchQuery));
            }
            if (walletAddress != null) {
              predicates.add(tbl.walletAddress.equals(walletAddress));
            }

            return predicates.isEmpty
                ? const Constant(true)
                : Expression.and(predicates);
          })
          ..orderBy([
            (t) {
              if (sortBy == 'amount_desc') {
                return OrderingTerm(
                    expression: t.amountUsd, mode: OrderingMode.desc);
              } else if (sortBy == 'amount_asc') {
                return OrderingTerm(
                    expression: t.amountUsd, mode: OrderingMode.asc);
              } else {
                return OrderingTerm(
                    expression: t.timestamp, mode: OrderingMode.desc);
              }
            }
          ]))
        .get();
  }
}

LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dbFolder = await getApplicationDocumentsDirectory();
    final file = File(p.join(dbFolder.path, 'analytics.sqlite'));

    // Also work around limitations on old Android versions
    if (Platform.isAndroid) {
      await applyWorkaroundToOpenSqlite3OnOldAndroidVersions();
    }

    // Make sqlite3 pick a more suitable location for temporary files - the
    // one from the system may be inaccessible due to sandboxing.
    final cachebase = (await getTemporaryDirectory()).path;
    // We can't access /tmp on Android, which sqlite3 would try by default.
    // Explicitly tell it about the correct temporary directory.
    sqlite3.tempDirectory = cachebase;

    return NativeDatabase.createInBackground(file);
  });
}
