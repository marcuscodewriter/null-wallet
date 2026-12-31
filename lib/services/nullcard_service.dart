import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:solana/solana.dart';
import 'package:solana/base58.dart';
import '../config/env.dart';
import '../utils/logger.dart';

class NullCardUser {
  final String id;
  final String displayId;
  final String? walletAddress;
  final String kycStatus;
  final int fiatBalanceCents;
  final int totalDepositedCents;
  final int dailySpentCents;
  final int monthlySpentCents;
  final int cashbackCents;
  final DateTime? termsAcceptedAt;
  final List<NullCardCard> cards;
  final List<NullCardTransaction> transactions;

  NullCardUser({
    required this.id,
    required this.displayId,
    this.walletAddress,
    required this.kycStatus,
    required this.fiatBalanceCents,
    required this.totalDepositedCents,
    required this.dailySpentCents,
    required this.monthlySpentCents,
    required this.cashbackCents,
    this.termsAcceptedAt,
    this.cards = const [],
    this.transactions = const [],
  });

  factory NullCardUser.fromJson(Map<String, dynamic> json) {
    return NullCardUser(
      id: json['id'] ?? '',
      displayId: json['displayId'] ?? '',
      walletAddress: json['walletAddress'],
      kycStatus: json['kycStatus'] ?? 'PENDING',
      fiatBalanceCents: json['fiatBalanceCents'] ?? 0,
      totalDepositedCents: json['totalDepositedCents'] ?? 0,
      dailySpentCents: json['dailySpentCents'] ?? 0,
      monthlySpentCents: json['monthlySpentCents'] ?? 0,
      cashbackCents: json['cashbackCents'] ?? 0,
      termsAcceptedAt: json['termsAcceptedAt'] != null
          ? DateTime.tryParse(json['termsAcceptedAt'])
          : null,
      cards: (json['cards'] as List<dynamic>?)
              ?.map((c) => NullCardCard.fromJson(c))
              .toList() ??
          [],
      transactions: (json['transactions'] as List<dynamic>?)
              ?.map((t) => NullCardTransaction.fromJson(t))
              .toList() ??
          [],
    );
  }
}

class NullCardCard {
  final String id;
  final String lithicCardToken;
  final String last4;
  final String status;

  NullCardCard({
    required this.id,
    required this.lithicCardToken,
    required this.last4,
    required this.status,
  });

  factory NullCardCard.fromJson(Map<String, dynamic> json) {
    return NullCardCard(
      id: json['id'] ?? '',
      lithicCardToken: json['lithicCardToken'] ?? '',
      last4: json['last4'] ?? '0000',
      status: json['status'] ?? 'UNKNOWN',
    );
  }
}

class NullCardTransaction {
  final String id;
  final int amountCents;
  final String merchantName;
  final String status;
  final int cashbackCents;
  final DateTime createdAt;

  NullCardTransaction({
    required this.id,
    required this.amountCents,
    required this.merchantName,
    required this.status,
    required this.cashbackCents,
    required this.createdAt,
  });

  factory NullCardTransaction.fromJson(Map<String, dynamic> json) {
    return NullCardTransaction(
      id: json['id'] ?? '',
      amountCents: json['amountCents'] ?? 0,
      merchantName: json['merchantName'] ?? 'Unknown',
      status: json['status'] ?? 'UNKNOWN',
      cashbackCents: json['cashbackCents'] ?? 0,
      createdAt: DateTime.tryParse(json['createdAt'] ?? '') ?? DateTime.now(),
    );
  }
}

class NullCardLoyalty {
  final double feePct;
  final int dailyLimitCents;
  final int monthlyLimitCents;
  final double cashbackPct;
  final int totalDepositedCents;
  final int? nextMilestoneDepositCents;
  final double? nextMilestoneFeePct;
  final int? remainingCents;

  NullCardLoyalty({
    required this.feePct,
    required this.dailyLimitCents,
    required this.monthlyLimitCents,
    required this.cashbackPct,
    required this.totalDepositedCents,
    this.nextMilestoneDepositCents,
    this.nextMilestoneFeePct,
    this.remainingCents,
  });

  factory NullCardLoyalty.fromApiResponse(Map<String, dynamic> fullResponse) {
    final loyalty = fullResponse['loyalty'] as Map<String, dynamic>? ?? {};
    final next = loyalty['nextMilestone'] as Map<String, dynamic>?;
    return NullCardLoyalty(
      feePct: (loyalty['feePct'] ?? 1.5).toDouble(),
      dailyLimitCents: loyalty['dailyLimitCents'] ?? 200000,
      monthlyLimitCents: loyalty['monthlyLimitCents'] ?? 1000000,
      cashbackPct: (loyalty['cashbackPct'] ?? 0.0).toDouble(),
      totalDepositedCents: fullResponse['totalDepositedCents'] ?? 0,
      nextMilestoneDepositCents: next != null
          ? ((next['depositUsd'] ?? 0).toDouble() * 100).round()
          : null,
      nextMilestoneFeePct: next?['feePctAtMilestone']?.toDouble(),
      remainingCents: next != null
          ? ((next['remainingUsd'] ?? 0).toDouble() * 100).round()
          : null,
    );
  }
}

class NullCardTransfer {
  final String id;
  final String senderDisplayId;
  final String receiverDisplayId;
  final int amountCents;
  final DateTime createdAt;
  final bool isSent;

  NullCardTransfer({
    required this.id,
    required this.senderDisplayId,
    required this.receiverDisplayId,
    required this.amountCents,
    required this.createdAt,
    required this.isSent,
  });

  factory NullCardTransfer.fromJson(
      Map<String, dynamic> json, String myUserId) {
    return NullCardTransfer(
      id: json['id'] ?? '',
      senderDisplayId: json['sender']?['displayId'] ?? '',
      receiverDisplayId: json['receiver']?['displayId'] ?? '',
      amountCents: json['amountCents'] ?? 0,
      createdAt: DateTime.tryParse(json['createdAt'] ?? '') ?? DateTime.now(),
      isSent: json['senderUserId'] == myUserId,
    );
  }
}

class NullCardDeposit {
  final String id;
  final String txHash;
  final String currency;
  final String network;
  final double sentAmount;
  final double? convertedAmount;
  final int? usdValueCents;
  final String status;
  final DateTime createdAt;

  NullCardDeposit({
    required this.id,
    required this.txHash,
    required this.currency,
    required this.network,
    required this.sentAmount,
    this.convertedAmount,
    this.usdValueCents,
    required this.status,
    required this.createdAt,
  });

  factory NullCardDeposit.fromJson(Map<String, dynamic> json) {
    return NullCardDeposit(
      id: json['id'] ?? '',
      txHash: json['txHash'] ?? '',
      currency: json['currency'] ?? '',
      network: json['network'] ?? '',
      sentAmount: (json['sentAmount'] ?? 0).toDouble(),
      convertedAmount: json['convertedAmount']?.toDouble(),
      usdValueCents: json['usdValueCents'],
      status: json['status'] ?? 'UNKNOWN',
      createdAt: DateTime.tryParse(json['createdAt'] ?? '') ?? DateTime.now(),
    );
  }
}

class NullCardWithdrawal {
  final String id;
  final String currency;
  final String network;
  final String address;
  final int amountCents;
  final int platformFeeCents;
  final String status;
  final String? txHash;
  final DateTime createdAt;

  NullCardWithdrawal({
    required this.id,
    required this.currency,
    required this.network,
    required this.address,
    required this.amountCents,
    required this.platformFeeCents,
    required this.status,
    this.txHash,
    required this.createdAt,
  });

  factory NullCardWithdrawal.fromJson(Map<String, dynamic> json) {
    return NullCardWithdrawal(
      id: json['id'] ?? '',
      currency: json['currency'] ?? '',
      network: json['network'] ?? '',
      address: json['address'] ?? '',
      amountCents: json['amountCents'] ?? 0,
      platformFeeCents: json['platformFeeCents'] ?? 0,
      status: json['status'] ?? 'UNKNOWN',
      txHash: json['txHash'],
      createdAt: DateTime.tryParse(json['createdAt'] ?? '') ?? DateTime.now(),
    );
  }
}

class DepositOption {
  final String currency;
  final String currencyName;
  final String network;
  final String networkName;
  final double depositMin;

  DepositOption({
    required this.currency,
    required this.currencyName,
    required this.network,
    required this.networkName,
    required this.depositMin,
  });

  factory DepositOption.fromJson(Map<String, dynamic> json) {
    return DepositOption(
      currency: json['currency'] ?? '',
      currencyName: json['currencyName'] ?? '',
      network: json['network'] ?? '',
      networkName: json['networkName'] ?? '',
      depositMin: (json['depositMin'] ?? 0).toDouble(),
    );
  }
}

class NullCardReferralEarning {
  final String id;
  final int earningCents;
  final int platformFeeCents;
  final DateTime createdAt;
  final String? refereeDisplayId;

  NullCardReferralEarning({
    required this.id,
    required this.earningCents,
    required this.platformFeeCents,
    required this.createdAt,
    this.refereeDisplayId,
  });

  factory NullCardReferralEarning.fromJson(Map<String, dynamic> json) {
    return NullCardReferralEarning(
      id: json['id'] ?? '',
      earningCents: json['earningCents'] ?? 0,
      platformFeeCents: json['platformFeeCents'] ?? 0,
      createdAt: DateTime.tryParse(json['createdAt'] ?? '') ?? DateTime.now(),
      refereeDisplayId: json['deposit']?['user']?['displayId'],
    );
  }
}

typedef PrivateKeyProvider = Future<String?> Function();

class NullCardService extends ChangeNotifier {
  final String _baseUrl = EnvConfig.nullcardApiUrl;
  final http.Client _client = http.Client();

  String? _sessionCookie;
  String? _authedAddress;

  NullCardUser? _user;
  NullCardLoyalty? _loyalty;
  List<NullCardTransfer> _transfers = [];
  List<NullCardDeposit> _deposits = [];
  List<NullCardWithdrawal> _withdrawals = [];
  List<NullCardReferralEarning> _referralEarnings = [];

  bool _isLoading = false;
  bool _isAuthenticating = false;
  String? _error;
  Timer? _pollTimer;
  bool _isVisible = false;

  NullCardUser? get user => _user;
  NullCardLoyalty? get loyalty => _loyalty;
  List<NullCardTransfer> get transfers => _transfers;
  List<NullCardDeposit> get deposits => _deposits;
  List<NullCardWithdrawal> get withdrawals => _withdrawals;
  List<NullCardReferralEarning> get referralEarnings => _referralEarnings;
  bool get isLoading => _isLoading;
  bool get isAuthenticating => _isAuthenticating;
  bool get isAuthenticated => _user != null && _sessionCookie != null;
  String? get error => _error;
  String? get authedAddress => _authedAddress;

  Map<String, String> get _headers => {
        'Content-Type': 'application/json',
        if (_sessionCookie != null) 'Cookie': _sessionCookie!,
      };

  void _extractCookie(http.Response response) {
    final setCookie = response.headers['set-cookie'];
    if (setCookie != null) {
      final match = RegExp(r'nc_session=[^;]+').firstMatch(setCookie);
      if (match != null) {
        _sessionCookie = match.group(0);
      }
    }
  }

  Map<String, dynamic>? _tryDecodeJson(String body) {
    final trimmed = body.trimLeft();
    if (trimmed.isEmpty ||
        (!trimmed.startsWith('{') && !trimmed.startsWith('['))) {
      return null;
    }
    try {
      final decoded = jsonDecode(trimmed);
      if (decoded is Map<String, dynamic>) return decoded;
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<Map<String, dynamic>?> _get(String path) async {
    try {
      final response = await _client
          .get(Uri.parse('$_baseUrl$path'), headers: _headers)
          .timeout(const Duration(seconds: 15));
      _extractCookie(response);
      if (response.statusCode == 200) {
        final data = _tryDecodeJson(response.body);
        if (data != null) return data;
        logDebug('[NullCard] GET $path → 200 but non-JSON body');
        return null;
      }
      logDebug('[NullCard] GET $path → ${response.statusCode}');
      return null;
    } catch (e) {
      logError('[NullCard] GET $path error: $e');
      return null;
    }
  }

  Future<Map<String, dynamic>?> _post(
      String path, Map<String, dynamic> body) async {
    try {
      final response = await _client
          .post(
            Uri.parse('$_baseUrl$path'),
            headers: _headers,
            body: jsonEncode(body),
          )
          .timeout(const Duration(seconds: 15));
      _extractCookie(response);
      final data = _tryDecodeJson(response.body);
      if (data == null) {
        logDebug(
            '[NullCard] POST $path → ${response.statusCode} non-JSON response');
        return {
          '_error':
              'Server returned an unexpected response (${response.statusCode})'
        };
      }
      if (response.statusCode >= 200 && response.statusCode < 300) {
        return data;
      }
      logDebug(
          '[NullCard] POST $path → ${response.statusCode}: ${data['error']}');
      return {
        '_error': data['error'] ?? 'Request failed',
        '_status': response.statusCode
      };
    } catch (e) {
      logError('[NullCard] POST $path error: $e');
      return {'_error': e.toString()};
    }
  }

  /// Authenticate using the active wallet's private key (no user prompt).
  Future<bool> authenticate(
      String walletAddress, PrivateKeyProvider getPrivateKey) async {
    if (_isAuthenticating) return false;
    _isAuthenticating = true;
    _error = null;
    notifyListeners();

    try {
      final privateKeyString = await getPrivateKey();
      if (privateKeyString == null || privateKeyString.isEmpty) {
        _error = 'Could not retrieve wallet key';
        return false;
      }

      final privateKeyBytes = _decodePrivateKey(privateKeyString);
      final signer = await Ed25519HDKeyPair.fromPrivateKeyBytes(
        privateKey: privateKeyBytes,
      );

      final timestamp = DateTime.now().millisecondsSinceEpoch;
      final message = 'Sign in to NullCard: $timestamp';
      final messageBytes = Uint8List.fromList(utf8.encode(message));
      final signature = await signer.sign(messageBytes);
      final signatureBase58 = base58encode(Uint8List.fromList(signature.bytes));

      final result = await _post('/api/auth/wallet', {
        'walletAddress': walletAddress,
        'signature': signatureBase58,
        'message': message,
      });

      if (result == null || result.containsKey('_error')) {
        _error = result?['_error'] ?? 'Authentication failed';
        return false;
      }

      _authedAddress = walletAddress;
      final needsTerms = result['termsAcceptedAt'] == null;

      if (needsTerms) {
        _user = NullCardUser(
          id: result['userId'],
          displayId: result['displayId'],
          walletAddress: walletAddress,
          kycStatus: 'PENDING',
          fiatBalanceCents: 0,
          totalDepositedCents: 0,
          dailySpentCents: 0,
          monthlySpentCents: 0,
          cashbackCents: 0,
          termsAcceptedAt: null,
        );
        return true;
      }

      await _loadFullUser(result['userId']);
      return true;
    } catch (e) {
      logError('[NullCard] Auth error: $e');
      _error = 'Authentication failed';
      return false;
    } finally {
      _isAuthenticating = false;
      notifyListeners();
    }
  }

  List<int> _decodePrivateKey(String keyString) {
    List<int> bytes;
    final trimmed = keyString.trim();
    try {
      bytes = base58decode(trimmed);
    } catch (_) {
      try {
        bytes = base64Decode(trimmed);
      } catch (e) {
        throw Exception('Failed to decode private key: $e');
      }
    }
    if (bytes.length == 64) return bytes.sublist(0, 32);
    if (bytes.length == 33) return bytes.sublist(1, 33);
    if (bytes.length > 32 && bytes.length < 64) {
      return bytes.sublist(bytes.length - 32);
    }
    if (bytes.length == 32) return bytes;
    throw Exception('Invalid private key length: ${bytes.length}');
  }

  Future<void> _loadFullUser(String userId) async {
    _isLoading = true;
    notifyListeners();

    try {
      final results = await Future.wait([
        _get('/api/user?userId=$userId'),
        _get('/api/user/loyalty?userId=$userId'),
        _get('/api/transfer'),
      ]);

      final userData = results[0];
      final loyaltyData = results[1];
      final transferData = results[2];

      if (userData != null) {
        _user = NullCardUser.fromJson(userData);
        _deposits = (userData['deposits'] as List<dynamic>?)
                ?.map((d) => NullCardDeposit.fromJson(d))
                .toList() ??
            [];
        _withdrawals = (userData['withdrawals'] as List<dynamic>?)
                ?.map((w) => NullCardWithdrawal.fromJson(w))
                .toList() ??
            [];
        _referralEarnings = (userData['referralEarnings'] as List<dynamic>?)
                ?.map((r) => NullCardReferralEarning.fromJson(r))
                .toList() ??
            [];
      }
      if (loyaltyData != null) {
        _loyalty = NullCardLoyalty.fromApiResponse(loyaltyData);
      }
      if (transferData != null && _user != null) {
        _transfers = (transferData['transfers'] as List<dynamic>?)
                ?.map((t) => NullCardTransfer.fromJson(t, _user!.id))
                .toList() ??
            [];
      }
      _error = null;
    } catch (e) {
      logError('[NullCard] Load user error: $e');
      _error = 'Failed to load account data';
    } finally {
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> refreshUser() async {
    if (_user == null) return;
    await _loadFullUser(_user!.id);
  }

  void setVisible(bool visible) {
    _isVisible = visible;
    if (visible && isAuthenticated) {
      _startPolling();
    } else {
      _stopPolling();
    }
  }

  void _startPolling() {
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(const Duration(seconds: 5), (_) {
      if (_isVisible && isAuthenticated) {
        refreshUser();
      }
    });
  }

  void _stopPolling() {
    _pollTimer?.cancel();
    _pollTimer = null;
  }

  Future<bool> acceptTerms() async {
    if (_user == null) return false;
    final result = await _post('/api/user/accept-terms', {'userId': _user!.id});
    if (result != null && !result.containsKey('_error')) {
      await _loadFullUser(_user!.id);
      return true;
    }
    return false;
  }

  Future<String?> issueCard() async {
    final result = await _post('/api/cards/issue', {});
    if (result != null && !result.containsKey('_error')) {
      await refreshUser();
      return null;
    }
    return result?['_error'] ?? 'Failed to issue card';
  }

  Future<String?> getEmbedUrl(String cardId) async {
    final result = await _post('/api/cards/embed-token', {'cardId': cardId});
    if (result != null && result.containsKey('embedUrl')) {
      return result['embedUrl'] as String;
    }
    return null;
  }

  Future<String?> transfer(String recipientDisplayId, int amountCents) async {
    final result = await _post('/api/transfer', {
      'receiverDisplayId': recipientDisplayId,
      'amountCents': amountCents,
    });
    if (result != null && !result.containsKey('_error')) {
      await refreshUser();
      return null;
    }
    return result?['_error'] ?? 'Transfer failed';
  }

  Future<List<DepositOption>> fetchDepositCurrencies() async {
    final result = await _get('/api/deposit/currencies');
    if (result != null && result.containsKey('currencies')) {
      return (result['currencies'] as List<dynamic>)
          .map((c) => DepositOption.fromJson(c))
          .toList();
    }
    return [];
  }

  Future<Map<String, dynamic>?> createDepositAddress(String network) async {
    final result = await _post('/api/deposit/address', {'network': network});
    if (result != null && !result.containsKey('_error')) {
      return result;
    }
    return null;
  }

  Future<Map<String, dynamic>?> getWithdrawalQuote(
      String currency, String network, int amountCents) async {
    final result = await _post('/api/withdrawal/quote', {
      'currency': currency,
      'network': network,
      'amountCents': amountCents,
    });
    if (result != null && !result.containsKey('_error')) return result;
    return null;
  }

  Future<String?> createWithdrawal({
    required String currency,
    required String network,
    required String address,
    required int amountCents,
    String? memo,
  }) async {
    final result = await _post('/api/withdrawal/create', {
      'currency': currency,
      'network': network,
      'address': address,
      'amountCents': amountCents,
      if (memo != null) 'memo': memo,
    });
    if (result != null && !result.containsKey('_error')) {
      await refreshUser();
      return null;
    }
    return result?['_error'] ?? 'Withdrawal failed';
  }

  Future<List<NullCardWithdrawal>> fetchWithdrawalHistory() async {
    final result = await _get('/api/withdrawal/history');
    if (result != null && result.containsKey('withdrawals')) {
      return (result['withdrawals'] as List<dynamic>)
          .map((w) => NullCardWithdrawal.fromJson(w))
          .toList();
    }
    return [];
  }

  Future<Map<String, dynamic>?> fetchReferralData() async {
    return await _get('/api/user/referral');
  }

  Future<String?> setReferrer(String referrerId) async {
    final result = await _post('/api/user/referral', {
      'userId': _user?.id ?? '',
      'referrerId': referrerId,
    });
    if (result != null && !result.containsKey('_error')) return null;
    return result?['_error'] ?? 'Failed to set referrer';
  }

  void logout() {
    _user = null;
    _loyalty = null;
    _transfers = [];
    _deposits = [];
    _withdrawals = [];
    _referralEarnings = [];
    _sessionCookie = null;
    _authedAddress = null;
    _error = null;
    _stopPolling();
    notifyListeners();
  }

  @override
  void dispose() {
    _stopPolling();
    _client.close();
    super.dispose();
  }
}
