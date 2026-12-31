import 'dart:convert';
import 'package:http/http.dart' as http;
import '../config/env.dart';
import '../utils/logger.dart';

class PriceService {
  static const String coingeckoBase = 'https://api.coingecko.com/api/v3';
  static const String jupiterPriceApi = 'https://api.jup.ag/price/v3';

  final Map<String, PriceData> _priceCache = {};
  final List<String> _cacheAccessOrder = []; // LRU tracking
  static const Duration _cacheDuration = Duration(minutes: 5);
  static const int _maxCacheSize = 1000;

  // Get SOL price in USD
  Future<double> getSolPrice() async {
    try {
      final cached = _getCachedPrice('solana');
      if (cached != null) return cached;

      final response = await http.get(
        Uri.parse('$coingeckoBase/simple/price?ids=solana&vs_currencies=usd'),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        final price = (data['solana']['usd'] as num).toDouble();
        _cachePrice('solana', price);
        return price;
      }
      return 0.0;
    } catch (e) {
      logError('Error fetching SOL price: $e');
      return 0.0;
    }
  }

  // Get multiple token prices using Jupiter Asset API (Richer data)
  Future<Map<String, double>> getTokenPrices(List<String> mintAddresses) async {
    if (mintAddresses.isEmpty) return {};

    try {
      final query = mintAddresses.join(',');
      // Using the new endpoint provided
      final response = await http.get(
        Uri.parse('https://datapi.jup.ag/v1/assets/search?query=$query'),
      );

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        Map<String, double> prices = {};

        for (var token in data) {
          final id = token['id'];
          final price = token['usdPrice'];
          if (id != null && price != null) {
            if (price is num) {
              prices[id] = price.toDouble();
            }
          }
          // We can also cache other metadata if needed here, but for now just prices
          if (id != null && price != null) {
            _cachePrice(id, (price as num).toDouble());
          }
        }
        return prices;
      }
      return {};
    } catch (e) {
      logError('Error fetching token prices: $e');
      return {};
    }
  }

  // Fetch full token info (Price + Metadata) from Jupiter
  Future<Map<String, TokenPriceInfo>> getTokenInfoMap(
      List<String> mintAddresses) async {
    if (mintAddresses.isEmpty) return {};

    try {
      final query = mintAddresses.join(',');
      final response = await http.get(
        Uri.parse('https://datapi.jup.ag/v1/assets/search?query=$query'),
      );

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        Map<String, TokenPriceInfo> infoMap = {};

        for (var token in data) {
          final id = token['id'];
          if (id == null) continue;

          final price = (token['usdPrice'] as num?)?.toDouble() ?? 0.0;
          double? change24h;

          if (token['stats24h'] != null &&
              token['stats24h']['priceChange'] != null) {
            change24h = (token['stats24h']['priceChange'] as num?)?.toDouble();
          }

          infoMap[id] = TokenPriceInfo(
            symbol: token['symbol'] ?? 'UNK',
            name: token['name'] ?? 'Unknown',
            price: price,
            priceChange24h: change24h,
            marketCap: (token['mcap'] as num?)?.toDouble(),
            image: token['icon'],
          );

          _cachePrice(id, price);
        }
        return infoMap;
      }
      return {};
    } catch (e) {
      logError('Error fetching token info map: $e');
      return {};
    }
  }

  // Get price for a single token by mint address
  Future<double> getTokenPrice(String mintAddress) async {
    try {
      final cached = _getCachedPrice(mintAddress);
      if (cached != null) return cached;

      final response = await http.get(
        Uri.parse('$jupiterPriceApi?ids=$mintAddress'),
        headers: {
          'x-api-key': EnvConfig.jupiterApiKey,
        },
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['data'] != null && data['data'][mintAddress] != null) {
          final price = (data['data'][mintAddress]['price'] as num).toDouble();
          _cachePrice(mintAddress, price);
          return price;
        }
      }
      return 0.0;
    } catch (e) {
      logError('Error fetching token price: $e');
      return 0.0;
    }
  }

  // Get token info by symbol using CoinGecko
  Future<TokenPriceInfo?> getTokenBySymbol(String symbol) async {
    try {
      final response = await http.get(
        Uri.parse(
            '$coingeckoBase/coins/markets?vs_currency=usd&symbols=${symbol.toLowerCase()}'),
      );

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        if (data.isNotEmpty) {
          final coin = data[0];
          return TokenPriceInfo(
            symbol: symbol.toUpperCase(),
            name: coin['name'],
            price: (coin['current_price'] as num).toDouble(),
            priceChange24h:
                (coin['price_change_percentage_24h'] as num?)?.toDouble(),
            marketCap: (coin['market_cap'] as num?)?.toDouble(),
          );
        }
      }
      return null;
    } catch (e) {
      logError('Error fetching token by symbol: $e');
      return null;
    }
  }

  // Get popular Solana tokens with prices
  Future<List<TokenPriceInfo>> getPopularSolanaTokens() async {
    try {
      final response = await http.get(
        Uri.parse(
            '$coingeckoBase/coins/markets?vs_currency=usd&category=solana-ecosystem&order=market_cap_desc&per_page=50&page=1'),
      );

      if (response.statusCode == 200) {
        final List<dynamic> data = jsonDecode(response.body);
        return data
            .map((coin) => TokenPriceInfo(
                  symbol: (coin['symbol'] as String).toUpperCase(),
                  name: coin['name'],
                  price: (coin['current_price'] as num).toDouble(),
                  priceChange24h:
                      (coin['price_change_percentage_24h'] as num?)?.toDouble(),
                  marketCap: (coin['market_cap'] as num?)?.toDouble(),
                  image: coin['image'],
                ))
            .toList();
      }
      return [];
    } catch (e) {
      logError('Error fetching popular tokens: $e');
      return [];
    }
  }

  double? _getCachedPrice(String identifier) {
    final cached = _priceCache[identifier];
    if (cached == null) return null;

    if (DateTime.now().difference(cached.timestamp) > _cacheDuration) {
      _priceCache.remove(identifier);
      _cacheAccessOrder.remove(identifier);
      return null;
    }

    // Update LRU order
    _cacheAccessOrder.remove(identifier);
    _cacheAccessOrder.add(identifier);
    return cached.price;
  }

  void _cachePrice(String identifier, double price) {
    _priceCache[identifier] =
        PriceData(price: price, timestamp: DateTime.now());

    _cacheAccessOrder.remove(identifier);
    _cacheAccessOrder.add(identifier);

    // Evict LRU entries if over limit
    while (_priceCache.length > _maxCacheSize) {
      final oldest = _cacheAccessOrder.removeAt(0);
      _priceCache.remove(oldest);
    }
  }

  void clearCache() {
    _priceCache.clear();
    _cacheAccessOrder.clear();
  }
}

// Data models
class PriceData {
  final double price;
  final DateTime timestamp;

  PriceData({required this.price, required this.timestamp});
}

class TokenPriceInfo {
  final String symbol;
  final String name;
  final double price;
  final double? priceChange24h;
  final double? marketCap;
  final String? image;

  TokenPriceInfo({
    required this.symbol,
    required this.name,
    required this.price,
    this.priceChange24h,
    this.marketCap,
    this.image,
  });

  bool get isPriceUp => (priceChange24h ?? 0) >= 0;
}
