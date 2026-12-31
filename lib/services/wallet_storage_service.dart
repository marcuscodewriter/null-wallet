import 'dart:convert';
import 'dart:math';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../utils/logger.dart';

class WalletStorageService {
  static const String _mnemonicKey = 'wallet_mnemonic';
  static const String _privateKeyKey = 'wallet_private_key';
  static const String _walletsListKey = 'wallets_list';
  static const String _activeWalletKey = 'active_wallet_index';

  final FlutterSecureStorage _secureStorage = const FlutterSecureStorage(
    aOptions: AndroidOptions(
      encryptedSharedPreferences: true,
    ),
  );

  // Save a new wallet
  Future<void> saveWallet({
    required String mnemonic,
    required String publicKey,
    required String privateKey,
    String? name,
    bool setAsActive =
        true, // New parameter to control if wallet becomes active
  }) async {
    final prefs = await SharedPreferences.getInstance();

    // Get existing wallets
    final walletsList = await getWalletsList();

    // Generate wallet ID
    final walletId = DateTime.now().millisecondsSinceEpoch.toString();
    final walletName = name ?? 'Wallet ${walletsList.length + 1}';

    // Save sensitive data in secure storage
    await _secureStorage.write(
      key: '${_mnemonicKey}_$walletId',
      value: mnemonic,
    );
    await _secureStorage.write(
      key: '${_privateKeyKey}_$walletId',
      value: privateKey,
    );

    // Save wallet info
    final walletInfo = {
      'id': walletId,
      'name': walletName,
      'publicKey': publicKey,
      'createdAt': DateTime.now().toIso8601String(),
    };

    walletsList.add(walletInfo);
    await prefs.setString(_walletsListKey, jsonEncode(walletsList));

    // Set as active wallet if it's the first one OR if setAsActive is true
    if (walletsList.length == 1 || setAsActive) {
      await setActiveWallet(walletsList.length - 1);
    }
  }

  // Save wallets list order
  Future<void> saveWalletsOrder(List<Map<String, dynamic>> wallets) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_walletsListKey, jsonEncode(wallets));
  }

  // Get list of all wallets (without sensitive data)
  Future<List<Map<String, dynamic>>> getWalletsList() async {
    final prefs = await SharedPreferences.getInstance();
    final walletsJson = prefs.getString(_walletsListKey);

    if (walletsJson == null) return [];

    final List<dynamic> decoded = jsonDecode(walletsJson);
    return decoded.cast<Map<String, dynamic>>();
  }

  // Get active wallet index
  Future<int> getActiveWalletIndex() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getInt(_activeWalletKey) ?? 0;
  }

  // Set active wallet
  Future<void> setActiveWallet(int index) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setInt(_activeWalletKey, index);
  }

  // Get active wallet
  Future<Map<String, dynamic>?> getActiveWallet() async {
    final wallets = await getWalletsList();
    if (wallets.isEmpty) return null;

    final activeIndex = await getActiveWalletIndex();
    if (activeIndex >= wallets.length) return null;

    return wallets[activeIndex];
  }

  // Get wallet mnemonic (sensitive)
  Future<String?> getWalletMnemonic(String walletId) async {
    return await _secureStorage.read(key: '${_mnemonicKey}_$walletId');
  }

  // Get wallet private key (sensitive)
  Future<String?> getWalletPrivateKey(String walletId) async {
    return await _secureStorage.read(key: '${_privateKeyKey}_$walletId');
  }

  // Update wallet name (alias for renameWallet)
  Future<void> updateWalletName(String walletId, String newName) async {
    await renameWallet(walletId, newName);
  }

  // Rename wallet
  Future<void> renameWallet(String walletId, String newName) async {
    final prefs = await SharedPreferences.getInstance();
    final wallets = await getWalletsList();

    final index = wallets.indexWhere((w) => w['id'] == walletId);
    if (index != -1) {
      wallets[index]['name'] = newName;
      await prefs.setString(_walletsListKey, jsonEncode(wallets));
    }
  }

  // Delete a wallet
  Future<void> deleteWallet(String walletId) async {
    final prefs = await SharedPreferences.getInstance();
    final wallets = await getWalletsList();

    // Remove from list
    wallets.removeWhere((w) => w['id'] == walletId);
    await prefs.setString(_walletsListKey, jsonEncode(wallets));

    // Delete sensitive data
    await _secureStorage.delete(key: '${_mnemonicKey}_$walletId');
    await _secureStorage.delete(key: '${_privateKeyKey}_$walletId');

    // Reset active wallet if needed
    final activeIndex = await getActiveWalletIndex();
    if (activeIndex >= wallets.length && wallets.isNotEmpty) {
      await setActiveWallet(max(0, activeIndex - 1));
    }
  }

  // Delete all wallets
  Future<void> deleteAllWallets() async {
    final prefs = await SharedPreferences.getInstance();
    final wallets = await getWalletsList();

    // Delete all sensitive data
    for (var wallet in wallets) {
      final walletId = wallet['id'];
      await _secureStorage.delete(key: '${_mnemonicKey}_$walletId');
      await _secureStorage.delete(key: '${_privateKeyKey}_$walletId');
    }

    // Clear wallets list
    await prefs.remove(_walletsListKey);
    await prefs.remove(_activeWalletKey);
  }

  // Check if any wallet exists
  Future<bool> hasWallet() async {
    final wallets = await getWalletsList();
    return wallets.isNotEmpty;
  }

  // Export wallet (for backup)
  Future<Map<String, String>?> exportWallet(String walletId) async {
    final wallets = await getWalletsList();
    final wallet = wallets.firstWhere(
      (w) => w['id'] == walletId,
      orElse: () => {},
    );

    if (wallet.isEmpty) return null;

    final mnemonic = await getWalletMnemonic(walletId);
    final privateKey = await getWalletPrivateKey(walletId);

    if (mnemonic == null || privateKey == null) return null;

    return {
      'name': wallet['name'],
      'publicKey': wallet['publicKey'],
      'mnemonic': mnemonic,
      'privateKey': privateKey,
      'createdAt': wallet['createdAt'],
    };
  }

  // Save tokens for a wallet (Caching)
  Future<void> saveWalletTokens(
      String walletId, List<Map<String, dynamic>> tokensJson) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('wallet_tokens_$walletId', jsonEncode(tokensJson));
  }

  // Get cached tokens for a wallet
  Future<List<Map<String, dynamic>>> getWalletTokens(String walletId) async {
    final prefs = await SharedPreferences.getInstance();
    final tokensString = prefs.getString('wallet_tokens_$walletId');
    if (tokensString == null) return [];

    try {
      final List<dynamic> decoded = jsonDecode(tokensString);
      return decoded.cast<Map<String, dynamic>>();
    } catch (e) {
      logError('Error loading cached tokens: $e');
      return [];
    }
  }

  // Save total balance for a wallet
  Future<void> saveWalletBalance(String walletId, double balance) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setDouble('wallet_balance_$walletId', balance);
  }

  // Get cached total balance for a wallet
  Future<double> getWalletBalance(String walletId) async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getDouble('wallet_balance_$walletId') ?? 0.0;
  }

  // Save transactions for a wallet
  Future<void> saveWalletTransactions(
      String walletId, List<Map<String, dynamic>> transactionsJson) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        'wallet_transactions_$walletId', jsonEncode(transactionsJson));
  }

  // Get cached transactions for a wallet
  Future<List<Map<String, dynamic>>> getWalletTransactions(
      String walletId) async {
    final prefs = await SharedPreferences.getInstance();
    final txString = prefs.getString('wallet_transactions_$walletId');
    if (txString == null) return [];

    try {
      final List<dynamic> decoded = jsonDecode(txString);
      return decoded.cast<Map<String, dynamic>>();
    } catch (e) {
      logError('Error loading cached transactions: $e');
      return [];
    }
  }
}
