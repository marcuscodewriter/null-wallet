import 'dart:convert';
import 'package:http/http.dart' as http;
import '../utils/logger.dart';

class JupiterToken {
  final String id;
  final String name;
  final String symbol;
  final String icon;
  final int decimals;
  final double? usdPrice;
  final bool isVerified;

  JupiterToken({
    required this.id,
    required this.name,
    required this.symbol,
    required this.icon,
    required this.decimals,
    this.usdPrice,
    this.isVerified = false,
  });

  factory JupiterToken.fromJson(Map<String, dynamic> json) {
    return JupiterToken(
      id: json['id'],
      name: json['name'],
      symbol: (json['symbol'] as String).toUpperCase(),
      icon: json['icon'] ?? '',
      decimals: json['decimals'] ?? 9,
      usdPrice: json['usdPrice'] != null
          ? (json['usdPrice'] as num).toDouble()
          : null,
      isVerified: json['isVerified'] ?? false,
    );
  }
}

class JupiterTokenService {
  static const String baseUrl = 'https://datapi.jup.ag/v1/assets';

  // Get trending tokens
  Future<List<JupiterToken>> getTrendingTokens() async {
    try {
      final response = await http
          .get(
            Uri.parse('$baseUrl/search?query=us&sortBy=verified'),
          )
          .timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        return data.map((t) => JupiterToken.fromJson(t)).toList();
      }
      return [];
    } catch (e) {
      logError('Error fetching trending tokens: $e');
      return [];
    }
  }

  // Search tokens
  Future<List<JupiterToken>> searchTokens(String query) async {
    if (query.isEmpty) return [];

    try {
      final response = await http
          .get(
            Uri.parse('$baseUrl/search?query=${Uri.encodeComponent(query)}'),
          )
          .timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final List<dynamic> data = json.decode(response.body);
        return data.map((t) => JupiterToken.fromJson(t)).toList();
      }
      return [];
    } catch (e) {
      logError('Error searching tokens: $e');
      return [];
    }
  }
}
