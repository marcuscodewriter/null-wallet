import '../config/constants.dart';

class Token {
  final String symbol;
  final String name;
  final double publicBalance;
  final double privateBalance;
  final double priceUsd;
  final String? logoUrl;
  final String
      mintAddress; // Token mint address (for SPL tokens, SOL uses native)
  final int decimals; // Token decimals
  final bool isNft;

  Token({
    required this.symbol,
    required this.name,
    this.publicBalance = 0.0,
    this.privateBalance = 0.0,
    required this.priceUsd,
    this.priceChange24h,
    this.marketCap,
    this.logoUrl,
    this.mintAddress = SolConstants.solMintAddress,
    this.decimals = 9, // Default 9 decimals for SOL
    this.isCompressed = false, // Kept for backward compatibility/metadata
    this.isNft = false,
  });

  final bool isCompressed;
  final double? priceChange24h;
  final double? marketCap;

  double get balance => publicBalance + privateBalance;
  double get valueUsd => balance * priceUsd;

  Map<String, dynamic> toJson() {
    return {
      'symbol': symbol,
      'name': name,
      'publicBalance': publicBalance,
      'privateBalance': privateBalance,
      'priceUsd': priceUsd,
      'priceChange24h': priceChange24h,
      'marketCap': marketCap,
      'logoUrl': logoUrl,
      'mintAddress': mintAddress,
      'decimals': decimals,
      'isCompressed': isCompressed,
      'isNft': isNft,
    };
  }

  factory Token.fromJson(Map<String, dynamic> json) {
    // Handle legacy JSON that might only have 'balance'
    double balance = (json['balance'] as num?)?.toDouble() ?? 0.0;
    double pubBal = (json['publicBalance'] as num?)?.toDouble() ?? 0.0;
    double privBal = (json['privateBalance'] as num?)?.toDouble() ?? 0.0;

    // If legacy balance exists and new fields are 0, assume it's public (or private based on flag)
    if (balance > 0 && pubBal == 0 && privBal == 0) {
      if (json['isCompressed'] == true) {
        privBal = balance;
      } else {
        pubBal = balance;
      }
    }

    return Token(
      symbol: json['symbol'] as String,
      name: json['name'] as String,
      publicBalance: pubBal,
      privateBalance: privBal,
      priceUsd: (json['priceUsd'] as num).toDouble(),
      priceChange24h: (json['priceChange24h'] as num?)?.toDouble(),
      marketCap: (json['marketCap'] as num?)?.toDouble(),
      logoUrl: json['logoUrl'] as String?,
      mintAddress:
          json['mintAddress'] as String? ?? SolConstants.solMintAddress,
      decimals: json['decimals'] as int? ?? 9,
      isCompressed: json['isCompressed'] as bool? ?? false,
      isNft: (json['decimals'] as int? ?? 9) == 0
          ? true
          : json['isNft'] as bool? ?? false,
    );
  }
  Token copyWith({
    String? symbol,
    String? name,
    double? publicBalance,
    double? privateBalance,
    double? priceUsd,
    double? priceChange24h,
    double? marketCap,
    String? logoUrl,
    String? mintAddress,
    int? decimals,
    bool? isCompressed,
    bool? isNft,
  }) {
    return Token(
      symbol: symbol ?? this.symbol,
      name: name ?? this.name,
      publicBalance: publicBalance ?? this.publicBalance,
      privateBalance: privateBalance ?? this.privateBalance,
      priceUsd: priceUsd ?? this.priceUsd,
      priceChange24h: priceChange24h ?? this.priceChange24h,
      marketCap: marketCap ?? this.marketCap,
      logoUrl: logoUrl ?? this.logoUrl,
      mintAddress: mintAddress ?? this.mintAddress,
      decimals: decimals ?? this.decimals,
      isCompressed: isCompressed ?? this.isCompressed,
      isNft: isNft ?? this.isNft,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is Token &&
          runtimeType == other.runtimeType &&
          mintAddress == other.mintAddress &&
          publicBalance == other.publicBalance &&
          privateBalance == other.privateBalance &&
          priceUsd == other.priceUsd;

  @override
  int get hashCode =>
      mintAddress.hashCode ^
      publicBalance.hashCode ^
      privateBalance.hashCode ^
      priceUsd.hashCode;
}
