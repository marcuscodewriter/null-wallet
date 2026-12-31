import 'dart:convert';
import '../utils/logger.dart';

class PaymentRequest {
  final String recipient;
  final double amount;
  final String token; // 'SOL' or Mint Address
  final String network;
  final String? reference;
  final String? memo;

  PaymentRequest({
    required this.recipient,
    required this.amount,
    required this.token,
    required this.network,
    this.reference,
    this.memo,
  });

  factory PaymentRequest.fromJson(Map<String, dynamic> json) {
    return PaymentRequest(
      recipient: json['recipient'] ?? '',
      amount: (json['amount'] is int)
          ? (json['amount'] as int).toDouble()
          : (json['amount'] as double? ?? 0.0),
      token: json['token'] ?? 'SOL',
      network: json['network'] ?? 'mainnet-beta',
      reference: json['reference'],
      memo: json['memo'],
    );
  }

  Map<String, dynamic> toJson() => {
        'recipient': recipient,
        'amount': amount,
        'token': token,
        'network': network,
        'reference': reference,
        'memo': memo,
      };
}

class X402Service {
  // Parse the body of a 402 response
  PaymentRequest? parsePaymentRequest(String jsonBody) {
    try {
      final Map<String, dynamic> data = jsonDecode(jsonBody);
      // Support different formats if needed, but standardizing on a 'paymentInfo' or root object
      // Based on the user prompt example: { paymentInfo: { ... } } or root

      if (data.containsKey('paymentInfo')) {
        return PaymentRequest.fromJson(data['paymentInfo']);
      } else {
        return PaymentRequest.fromJson(data);
      }
    } catch (e) {
      logError('Error parsing x402 request: $e');
      return null;
    }
  }

  // In a real implementation, this would construct the transaction
  // For now, we will rely on the AppStateProvider to send the transaction
  // using the parsed data.
}
