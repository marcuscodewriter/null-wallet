import 'dart:convert';
import 'package:http/http.dart' as http;
import '../utils/logger.dart';

class TokenMetadata {
  final String address;
  final String name;
  final String symbol;
  final int decimals;
  final String? logoUrl;
  final double? priceUsd;

  TokenMetadata({
    required this.address,
    required this.name,
    required this.symbol,
    required this.decimals,
    this.logoUrl,
    this.priceUsd,
  });
}

class TokenMetadataService {
  static const String geckoTerminalBase =
      'https://api.geckoterminal.com/api/v2';
  static const String jupiterPortfolioBase =
      'https://portfolio-api-jup-pos.sonar.watch/v1/portfolio';

  // Fetch token metadata and prices from Jupiter Portfolio API
  Future<Map<String, TokenMetadata>> fetchFromJupiterPortfolio(
      String walletAddress) async {
    try {
      final url = Uri.parse(
          '$jupiterPortfolioBase/fetchJup?address=$walletAddress&addressSystem=solana');
      final response = await http.get(url).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        final tokenInfo = data['tokenInfo']?['solana'] as Map<String, dynamic>?;

        if (tokenInfo == null) return {};

        final result = <String, TokenMetadata>{};

        // Also get prices from elements
        final priceMap = <String, double>{};
        final elements = data['elements'] as List<dynamic>?;
        if (elements != null) {
          for (var element in elements) {
            final assets = element['data']?['assets'] as List<dynamic>?;
            if (assets != null) {
              for (var asset in assets) {
                final address = asset['data']?['address'] as String?;
                final price = asset['data']?['price'];
                if (address != null && price != null) {
                  priceMap[address] = (price as num).toDouble();
                }
              }
            }
          }
        }

        for (var entry in tokenInfo.entries) {
          final address = entry.key;
          final info = entry.value as Map<String, dynamic>;

          result[address] = TokenMetadata(
            address: address,
            name: info['name'] ?? 'Unknown',
            symbol: info['symbol'] ?? 'TOKEN',
            decimals: info['decimals'] ?? 9,
            logoUrl: info['logoURI'],
            priceUsd: priceMap[address],
          );
        }

        return result;
      }
    } catch (e) {
      logError('Error fetching from Jupiter Portfolio: $e');
    }
    return {};
  }

  // Fetch token metadata from GeckoTerminal (batch)
  Future<Map<String, TokenMetadata>> fetchFromGeckoTerminal(
      List<String> addresses) async {
    if (addresses.isEmpty) return {};

    try {
      // GeckoTerminal supports up to 30 addresses at once
      final batches = <List<String>>[];
      for (var i = 0; i < addresses.length; i += 30) {
        batches.add(addresses.sublist(
            i, (i + 30 > addresses.length) ? addresses.length : i + 30));
      }

      final result = <String, TokenMetadata>{};

      for (var batch in batches) {
        final addressesStr = batch.join(',');
        final url = Uri.parse(
            '$geckoTerminalBase/networks/solana/tokens/multi/$addressesStr');

        final response =
            await http.get(url).timeout(const Duration(seconds: 10));

        if (response.statusCode == 200) {
          final data = json.decode(response.body);
          final tokens = data['data'] as List<dynamic>?;

          if (tokens != null) {
            for (var token in tokens) {
              final attributes = token['attributes'] as Map<String, dynamic>;
              final address = attributes['address'] as String;

              // Parse price
              double? price;
              if (attributes['price_usd'] != null) {
                final priceStr = attributes['price_usd'].toString();
                price = double.tryParse(priceStr);
              }

              result[address] = TokenMetadata(
                address: address,
                name: attributes['name'] ?? 'Unknown',
                symbol: attributes['symbol'] ?? 'TOKEN',
                decimals: attributes['decimals'] ?? 9,
                logoUrl: attributes['image_url'],
                priceUsd: price,
              );
            }
          }
        }
      }

      return result;
    } catch (e) {
      logError('Error fetching from GeckoTerminal: $e');
    }
    return {};
  }

  // Combined fetch - try Jupiter Portfolio first, then GeckoTerminal for missing tokens
  Future<Map<String, TokenMetadata>> fetchTokenMetadata({
    required String walletAddress,
    required List<String> tokenAddresses,
  }) async {
    final result = <String, TokenMetadata>{};

    // First, try Jupiter Portfolio (gets everything in one call)
    logDebug('Fetching token metadata from Jupiter Portfolio...');
    final jupiterData = await fetchFromJupiterPortfolio(walletAddress);
    result.addAll(jupiterData);

    // Find missing tokens
    final missingAddresses =
        tokenAddresses.where((addr) => !result.containsKey(addr)).toList();

    if (missingAddresses.isNotEmpty) {
      logDebug(
          'Fetching ${missingAddresses.length} missing tokens from GeckoTerminal...');
      final geckoData = await fetchFromGeckoTerminal(missingAddresses);
      result.addAll(geckoData);
    }

    logDebug(
        'Fetched metadata for ${result.length}/${tokenAddresses.length} tokens');
    return result;
  }
}
