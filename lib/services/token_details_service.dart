import 'dart:convert';
import 'package:http/http.dart' as http;
import '../config/env.dart';

class TokenDetailsService {
  static String get _bitqueryApiKey => EnvConfig.bitqueryApiKey;
  static const String _bitqueryUrl = 'https://streaming.bitquery.io/graphql';

  // Keep DexScreener for Metadata/Price (It has high limits: 300/min)
  Future<Map<String, dynamic>?> getDexScreenerData(String mintAddress) async {
    try {
      final url = Uri.parse(
          'https://api.dexscreener.com/latest/dex/tokens/$mintAddress');
      final response = await http.get(url);

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        List<dynamic> pairs = data['pairs']
            .where((pair) =>
                pair['chainId'] == 'solana' && pair['marketCap'] != null)
            .toList();
        if (pairs.isNotEmpty) {
          double totalBaseLiquidity = 0;
          double totalQuoteLiquidity = 0;
          double totalUsdLiquidity = 0;

          for (final pair in pairs) {
            final liquidity = pair['liquidity'];
            if (liquidity != null) {
              totalBaseLiquidity +=
                  double.tryParse(liquidity['base']?.toString() ?? '0') ?? 0;
              totalQuoteLiquidity +=
                  double.tryParse(liquidity['quote']?.toString() ?? '0') ?? 0;
              totalUsdLiquidity +=
                  double.tryParse(liquidity['usd']?.toString() ?? '0') ?? 0;
            }
          }

          // Update mainPair with aggregated liquidity
          final Map<String, dynamic> mainPair =
              Map<String, dynamic>.from(pairs.first);
          mainPair['liquidity'] = {
            'base': totalBaseLiquidity,
            'quote': totalQuoteLiquidity,
            'usd': totalUsdLiquidity,
          };

          return mainPair;
        }
      }
      return null;
    } catch (e) {
      return null;
    }
  }

  // REPLACEMENT: Fetch OHLCV Data using Bitquery GraphQL
  // Returns: List<[time(seconds), open, high, low, close, volume]>
  Future<List<List<double>>> getTokenPriceHistory(
    String poolAddress,
    String mintAddress,
    String timeframe, // passed from UI: 'minute', 'hour', 'day'
  ) async {
    // 1. Map UI timeframe string to Bitquery GraphQL Interval
    int intervalValue = 15;
    String intervalUnit = 'minutes';

    switch (timeframe) {
      case 'minute': // Usually 1m, 5m, 15m in UI
        intervalValue = 15; // Aggregating to 15m candles to save points/data
        intervalUnit = 'minutes';
        break;
      case 'hour':
        intervalValue = 1;
        intervalUnit = 'hours';
        break;
      case 'day':
        intervalValue = 1;
        intervalUnit = 'days';
        break;
      default:
        intervalValue = 15;
        intervalUnit = 'minutes';
    }

    // 2. Construct GraphQL Query
    // We query the 'Solana' dataset for trades aggregated by the specific pool address
    final String query = '''
    {
      Solana {
        DEXTradeByTokens(
          orderBy: {descending: Block_Time}
          where: {
            Trade: {
              Market: {MarketAddress: {is: "$poolAddress"}}
              Currency: {MintAddress: {is: "$mintAddress"}}
            }
          }
          limit: {count: 1000}
        ) {
          Block {
            Time(interval: {in: $intervalUnit, count: $intervalValue})
          }
          Trade {
            high: PriceInUSD(maximum: Trade_Price)
            low: PriceInUSD(minimum: Trade_Price)
            open: PriceInUSD(minimum: Block_Time)
            close: PriceInUSD(maximum: Block_Time)
          }
          volume: sum(of: Trade_Amount)
        }
      }
    }
    ''';

    try {
      final response = await http.post(
        Uri.parse(_bitqueryUrl),
        headers: {
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $_bitqueryApiKey',
        },
        body: json.encode({'query': query}),
      );

      if (response.statusCode == 200) {
        final jsonResponse = json.decode(response.body);

        // Check for GraphQL errors
        if (jsonResponse['errors'] != null) {
          return [];
        }

        final data =
            jsonResponse['data']?['Solana']?['DEXTradeByTokens'] as List?;
        if (data == null) return [];

        // 3. Map Response to [time, open, high, low, close, volume]
        List<List<double>> chartPoints = [];
        for (var item in data) {
          if (item['Block'] == null || item['Trade'] == null) continue;

          final blockTimeStr = item['Block']['Time']; // ISO String
          final trade = item['Trade'];

          // Parse Time to Unix Seconds
          double timeSeconds =
              DateTime.parse(blockTimeStr).toUtc().millisecondsSinceEpoch /
                  1000;

          double open = double.tryParse(trade['open'].toString()) ?? 0;
          double high = double.tryParse(trade['high'].toString()) ?? 0;
          double low = double.tryParse(trade['low'].toString()) ?? 0;
          double close = double.tryParse(trade['close'].toString()) ?? 0;
          double volume = double.tryParse(item['volume'].toString()) ?? 0;

          chartPoints.add([timeSeconds, open, high, low, close, volume]);
        }

        // 4. Sort by time ascending (Bitquery returns descending)
        chartPoints.sort((a, b) => a[0].compareTo(b[0]));

        // 5. Forward-fill zero prices
        double lastClose = 0;
        for (var point in chartPoints) {
          // point: [time, open, high, low, close, volume]
          // If close is 0, it means no trades in this interval
          if (point[4] == 0 && lastClose != 0) {
            point[1] = lastClose; // Open
            point[2] = lastClose; // High
            point[3] = lastClose; // Low
            point[4] = lastClose; // Close
          } else if (point[4] != 0) {
            lastClose = point[4];
          }
        }

        return chartPoints;
      } else {
        return [];
      }
    } catch (e) {
      return [];
    }
  }
}
