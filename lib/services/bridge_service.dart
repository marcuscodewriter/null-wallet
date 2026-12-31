import 'dart:async';
import 'dart:convert';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import '../config/env.dart';
import 'analytics_service.dart';
import '../utils/logger.dart';

class BridgeCurrency {
  final String network;
  final String ticker;
  final String name;
  final String image;

  BridgeCurrency({
    required this.network,
    required this.ticker,
    required this.name,
    required this.image,
  });

  factory BridgeCurrency.fromJson(Map<String, dynamic> json) {
    return BridgeCurrency(
      network: json['network'],
      ticker: json['ticker'],
      name: json['name'],
      image: json['image'],
    );
  }
}

class BridgeSimulation {
  final double toAmount;
  final String fee;
  final String fromCurrency;
  final String fromNetwork;
  final String toCurrency;
  final String toNetwork;
  final double minInput;
  final double maxInput;
  final double fromAmount;
  final String estimatedTime;
  final String? warningMessage;

  BridgeSimulation({
    required this.toAmount,
    required this.fee,
    required this.fromCurrency,
    required this.fromNetwork,
    required this.toCurrency,
    required this.toNetwork,
    required this.minInput,
    required this.maxInput,
    required this.fromAmount,
    required this.estimatedTime,
    this.warningMessage,
  });

  factory BridgeSimulation.fromJson(Map<String, dynamic> json) {
    return BridgeSimulation(
      toAmount: (json['toAmount'] as num).toDouble(),
      fee: json['fee'],
      fromCurrency: json['fromCurrency'],
      fromNetwork: json['fromNetwork'],
      toCurrency: json['toCurrency'],
      toNetwork: json['toNetwork'],
      minInput: (json['minInput'] as num).toDouble(),
      maxInput: (json['maxInput'] as num).toDouble(),
      fromAmount: (json['fromAmount'] as num).toDouble(),
      estimatedTime: json['estimatedTime'],
      warningMessage: json['warningMessage'],
    );
  }
}

class BridgeOrder {
  final String id;
  final double fromAmount;
  final double toAmount;
  final String fromCurrency;
  final String toCurrency;
  final String toNetwork;
  final String fromNetwork;
  final String recipientAddress;
  final String depositAddress;
  final String status;
  final int step;
  final String privacy;
  final int createdAt;
  final int updatedAt;
  final String ref;

  BridgeOrder({
    required this.id,
    required this.fromAmount,
    required this.toAmount,
    required this.fromCurrency,
    required this.toCurrency,
    required this.toNetwork,
    required this.fromNetwork,
    required this.recipientAddress,
    required this.depositAddress,
    required this.status,
    required this.step,
    required this.privacy,
    required this.createdAt,
    required this.updatedAt,
    required this.ref,
  });

  factory BridgeOrder.fromJson(Map<String, dynamic> json) {
    return BridgeOrder(
      id: json['id'],
      fromAmount: (json['fromAmount'] as num).toDouble(),
      toAmount: (json['toAmount'] as num).toDouble(),
      fromCurrency: json['fromCurrency'],
      toCurrency: json['toCurrency'],
      toNetwork: json['toNetwork'],
      fromNetwork: json['fromNetwork'],
      recipientAddress: json['recipientAddress'],
      depositAddress: json['depositAddress'],
      status: json['status'],
      step: json['step'],
      privacy: json['privacy'],
      createdAt: json['createdAt'],
      updatedAt: json['updatedAt'],
      ref: json['ref'],
    );
  }

  Map<String, dynamic> toJson() {
    return {
      'id': id,
      'fromAmount': fromAmount,
      'toAmount': toAmount,
      'fromCurrency': fromCurrency,
      'toCurrency': toCurrency,
      'toNetwork': toNetwork,
      'fromNetwork': fromNetwork,
      'recipientAddress': recipientAddress,
      'depositAddress': depositAddress,
      'status': status,
      'step': step,
      'privacy': privacy,
      'createdAt': createdAt,
      'updatedAt': updatedAt,
      'ref': ref,
    };
  }
}

class BridgeService {
  static const String baseUrl = EnvConfig.bridgeApiUrl;
  static const String _historyKey = 'bridge_history';

  // Get available currencies
  Future<List<BridgeCurrency>> getCurrencies() async {
    try {
      final response = await http.get(
        Uri.parse('$baseUrl/currencies'),
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['status'] == 200) {
          final currencies = (data['data'] as List)
              .map((c) => BridgeCurrency.fromJson(c))
              .toList();
          return currencies;
        }
      }
      return [];
    } catch (e) {
      logError('Error fetching currencies: $e');
      return [];
    }
  }

  // Simulate bridge
  Future<BridgeSimulation?> simulate({
    required String fromNetwork,
    required String fromCurrency,
    required String toNetwork,
    required String toCurrency,
    required double amount,
    required String privacy, // 'fast', 'semi', 'full'
  }) async {
    try {
      logDebug('Calling simulate API...');
      final response = await http.post(
        Uri.parse('$baseUrl/simulate'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'fromNetwork': fromNetwork,
          'fromCurrency': fromCurrency,
          'toNetwork': toNetwork,
          'toCurrency': toCurrency,
          'amount': amount,
          'privacy': privacy,
        }),
      );
      logDebug('$response');
      logDebug(response.body);

      logDebug('Simulate API response status: ${response.statusCode}');
      logDebug('Simulate API response body: ${response.body}');

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['status'] == 200) {
          return BridgeSimulation.fromJson(data['data']);
        }
      }
      return null;
    } catch (e) {
      logError('Error simulating bridge: $e');
      return null;
    }
  }

  // Create bridge order
  Future<BridgeOrder?> createBridge({
    required String fromNetwork,
    required String fromCurrency,
    required String toNetwork,
    required String toCurrency,
    required double amount,
    required String privacy,
    required String recipientAddress,
    String? ref,
  }) async {
    try {
      final response = await http
          .post(
        Uri.parse('$baseUrl/bridge'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({
          'fromNetwork': fromNetwork,
          'fromCurrency': fromCurrency,
          'toNetwork': toNetwork,
          'toCurrency': toCurrency,
          'amount': amount,
          'privacy': privacy,
          'recipientAddress': recipientAddress,
          'ref': ref,
        }),
      )
          .timeout(const Duration(seconds: 60), onTimeout: () {
        // Log timeout event
        AnalyticsService().logEvent(
          eventType: 'bridge',
          tokenSymbol: fromCurrency,
          tokenMint: '',
          amount: amount,
          amountUsd: 0,
          network: fromNetwork,
          isPrivate: privacy != 'public',
          walletAddress: recipientAddress,
          metadata: jsonEncode({
            'toNetwork': toNetwork,
            'toCurrency': toCurrency,
            'fromNetwork': fromNetwork,
            'fromCurrency': fromCurrency,
            'privacyMode': privacy,
            'status': 'timeout'
          }),
        );
        throw TimeoutException('Bridge creation timed out');
      });

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['status'] == 200) {
          final order = BridgeOrder.fromJson(data['data']);
          await _saveBridgeOrder(order);

          AnalyticsService().logEvent(
            eventType: 'bridge',
            tokenSymbol: fromCurrency,
            tokenMint: '',
            amount: amount,
            amountUsd: 0,
            network: fromNetwork,
            isPrivate: privacy != 'public', // Capture boolean for quick query
            walletAddress:
                recipientAddress, // Best guess for now, or need update
            metadata: jsonEncode({
              'toNetwork': toNetwork,
              'toCurrency': toCurrency,
              'fromNetwork': fromNetwork,
              'fromCurrency': fromCurrency,
              'privacyMode':
                  privacy, // Capture specific mode: fast, semi, full, standard, xmr
              'id': order.id
            }),
          );

          return order;
        }
      }
      return null;
    } on TimeoutException catch (_) {
      logDebug('Bridge creation timed out (logged to analytics)');
      return null; // UI will likely show "failed" or stays, but we logged it.
    } catch (e) {
      logError('Error creating bridge: $e');
      return null;
    }
  }

  // Get bridge status
  Future<BridgeOrder?> getStatus(String orderId) async {
    try {
      final response = await http.post(
        Uri.parse('$baseUrl/status'),
        headers: {'Content-Type': 'application/json'},
        body: json.encode({'orderId': orderId}),
      );

      if (response.statusCode == 200) {
        final data = json.decode(response.body);
        if (data['status'] == 200) {
          final order = BridgeOrder.fromJson(data['data']);
          await _updateBridgeOrder(order);
          return order;
        }
      }
      return null;
    } catch (e) {
      logError('Error getting bridge status: $e');
      return null;
    }
  }

  // Save bridge order to local storage
  Future<void> _saveBridgeOrder(BridgeOrder order) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final historyJson = prefs.getString(_historyKey);

      List<Map<String, dynamic>> history = [];
      if (historyJson != null) {
        history = List<Map<String, dynamic>>.from(json.decode(historyJson));
      }

      history.insert(0, order.toJson());

      // Keep only last 50 orders
      if (history.length > 50) {
        history = history.sublist(0, 50);
      }

      await prefs.setString(_historyKey, json.encode(history));
    } catch (e) {
      logError('Error saving bridge order: $e');
    }
  }

  // Delete bridge order from local storage
  Future<void> deleteBridgeOrder(String orderId) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final historyJson = prefs.getString(_historyKey);

      if (historyJson != null) {
        List<Map<String, dynamic>> history =
            List<Map<String, dynamic>>.from(json.decode(historyJson));

        history.removeWhere((o) => o['id'] == orderId);
        await prefs.setString(_historyKey, json.encode(history));
      }
    } catch (e) {
      logError('Error deleting bridge order: $e');
    }
  }

  // Update existing bridge order
  Future<void> _updateBridgeOrder(BridgeOrder order) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final historyJson = prefs.getString(_historyKey);

      if (historyJson != null) {
        List<Map<String, dynamic>> history =
            List<Map<String, dynamic>>.from(json.decode(historyJson));

        final index = history.indexWhere((o) => o['id'] == order.id);
        if (index != -1) {
          history[index] = order.toJson();
          await prefs.setString(_historyKey, json.encode(history));
        }
      }
    } catch (e) {
      logError('Error updating bridge order: $e');
    }
  }

  // Get bridge history
  Future<List<BridgeOrder>> getHistory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final historyJson = prefs.getString(_historyKey);

      if (historyJson != null) {
        final history =
            List<Map<String, dynamic>>.from(json.decode(historyJson));
        return history.map((o) => BridgeOrder.fromJson(o)).toList();
      }
      return [];
    } catch (e) {
      logError('Error getting bridge history: $e');
      return [];
    }
  }

  // Clear bridge history
  Future<void> clearHistory() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_historyKey);
    } catch (e) {
      logError('Error clearing bridge history: $e');
    }
  }
}
