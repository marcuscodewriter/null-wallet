import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';
import 'package:http/http.dart' as http;
import 'package:solana/solana.dart';
import 'package:solana/encoder.dart';
import 'package:solana/base58.dart';
import 'package:bip39/bip39.dart' as bip39;
import 'package:ed25519_hd_key/ed25519_hd_key.dart';
import 'js_service.dart';

import 'rate_limiter.dart';
import '../config/env.dart';
import '../utils/logger.dart';

class SolanaService {
  // Helper for Transaction Timeout/Retry Strategy
  Future<T> _executeWithRetryStrategy<T>({
    required String actionName,
    required Future<dynamic> Function() prep,
    required Future<T> Function(dynamic context) submit,
    Duration prepTimeout = const Duration(seconds: 15),
    Duration submitTimeout = const Duration(seconds: 90),
  }) async {
    dynamic prepResult;
    try {
      try {
        prepResult = await prep().timeout(prepTimeout);
      } catch (e) {
        if (e is TimeoutException || e.toString().contains('Timeout')) {
          logDebug('$actionName Prep timeout. Retrying once...');
          logError('$e');
          prepResult = await prep();
        } else {
          rethrow;
        }
      }

      return await submit(prepResult).timeout(
        submitTimeout,
        onTimeout: () {
          logError(
              '$actionName submission timed out (${submitTimeout.inSeconds}s).');
          throw Exception(
              'Transaction Unconfirmed, it may have succeeded and may have failed please check balances');
        },
      );
    } catch (e) {
      if (e.toString().contains('Transaction Unconfirmed')) rethrow;
      logError('$actionName failed: $e');
      throw Exception('$e');
    }
  }

  /// Sends a base64-encoded transaction via RPC, resubmitting every 2s
  /// while polling for on-chain confirmation. Hard errors (insufficient funds,
  /// instruction failures) fail immediately.
  Future<String> _sendAndConfirmWithRetry(
    String encodedTx, {
    Duration timeout = const Duration(seconds: 60),
  }) async {
    final rpcUrl = useDevnet ? devnetRpc : mainnetRpc;
    final deadline = DateTime.now().add(timeout);
    String? signature;
    int attempt = 0;

    while (DateTime.now().isBefore(deadline)) {
      attempt++;

      try {
        final response = await _httpClient
            .post(
              Uri.parse(rpcUrl),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({
                'jsonrpc': '2.0',
                'id': 1,
                'method': 'sendTransaction',
                'params': [
                  encodedTx,
                  {
                    'encoding': 'base64',
                    'skipPreflight': true,
                    'preflightCommitment': 'confirmed',
                    'commitment': 'confirmed',
                    'maxRetries': 0,
                  }
                ]
              }),
            )
            .timeout(const Duration(seconds: 5));

        final data = jsonDecode(response.body);
        if (data['error'] != null) {
          final error = data['error'];
          final errorMsg = error['message']?.toString() ?? 'Unknown RPC Error';

          if (error['data'] is Map && error['data']['logs'] != null) {
            final logs = (error['data']['logs'] as List).join('\n');
            if (logs.contains('insufficient funds')) {
              throw Exception('Insufficient funds for transaction fee');
            }
            if (logs.contains('InstructionError')) {
              if (logs.contains('0x1')) throw Exception('Insufficient funds');
              throw Exception('Transaction failed: $errorMsg');
            }
          }

          if (!errorMsg.contains('already been processed') &&
              !errorMsg.contains('AlreadyProcessed')) {
            if (signature == null && attempt <= 2) {
              logError('Send attempt $attempt failed: $errorMsg');
            }
          }
        } else if (data['result'] != null) {
          signature ??= data['result'] as String;
          if (attempt == 1) logDebug('Transaction submitted: $signature');
        }
      } catch (e) {
        if (e.toString().contains('Insufficient funds') ||
            e.toString().contains('Transaction failed')) {
          rethrow;
        }
      }

      if (signature != null) {
        try {
          final statusResponse = await _httpClient
              .post(
                Uri.parse(rpcUrl),
                headers: {'Content-Type': 'application/json'},
                body: jsonEncode({
                  'jsonrpc': '2.0',
                  'id': 1,
                  'method': 'getSignatureStatuses',
                  'params': [
                    [signature],
                    {'searchTransactionHistory': false}
                  ]
                }),
              )
              .timeout(const Duration(seconds: 5));

          final statusData = jsonDecode(statusResponse.body);
          final values = statusData['result']?['value'];
          if (values is List && values.isNotEmpty && values[0] != null) {
            final status = values[0];
            if (status['err'] != null) {
              throw Exception('Transaction failed on-chain: ${status['err']}');
            }
            final confirmation = status['confirmationStatus'];
            if (confirmation == 'confirmed' || confirmation == 'finalized') {
              logDebug('Transaction $confirmation: $signature');
              return signature;
            }
          }
        } catch (e) {
          if (e.toString().contains('Transaction failed on-chain')) rethrow;
        }
      }

      await Future.delayed(const Duration(seconds: 2));
    }

    if (signature != null) {
      logError(
          'Transaction not confirmed in ${timeout.inSeconds}s: $signature');
      return signature;
    }
    throw Exception(
        'Failed to submit transaction within ${timeout.inSeconds}s');
  }

  static String get heliusRpc => EnvConfig.heliusRpc;
  static String get mainnetRpc => EnvConfig.heliusRpc;
  static String get devnetRpc => EnvConfig.heliusDevnetRpc;
  static String get heliusRest => EnvConfig.heliusRestBase;
  static String get heliusWalletApi => EnvConfig.heliusWalletApi;
  static const String apiBaseUrl = EnvConfig.privacyApiUrl;

  late final SolanaClient _client;
  SubscriptionClient? _wsClient;
  final bool useDevnet;
  StreamSubscription? _accountSubscription;

  // Persistent HTTP client for connection pooling (Task 2.7)
  final http.Client _httpClient = http.Client();

  // RPC failover state (Task 2.6)

  // Blockhash cache (Task 2.5)
  String? _cachedBlockhash;
  DateTime? _blockhashFetchTime;
  static const Duration _blockhashTTL = Duration(seconds: 60);

  // Rate Limiter
  late RateLimiter _rateLimiter;

  // Retry configuration
  static const int _maxRetries = 3;
  static const Duration _baseDelay = Duration(milliseconds: 500);

  // Default priority fee fallback in microLamports
  static const int _defaultPriorityFee = 5000;
  static const int _defaultComputeUnits = 1400000;

  // WebSocket reconnection
  int _wsReconnectAttempts = 0;
  static const int _maxWsReconnectAttempts = 5;

  // Helper for robust HTTP Post with Exponential Backoff
  Future<http.Response> _getWithRetry(Uri uri,
      {Map<String, String>? headers,
      RateLimitType limitType = RateLimitType.rpc}) async {
    int attempts = 0;
    while (true) {
      try {
        // Enforce Rate Limit before request
        await _rateLimiter.consume(limitType);

        attempts++;
        final response = await _httpClient.get(uri, headers: headers).timeout(
              const Duration(seconds: 15),
            );

        if (response.statusCode != 200) {
          // Attempt to parse error message from body if JSON
          String errorDetails = 'Server error (${response.statusCode})';
          try {
            if (response.headers['content-type']
                    ?.contains('application/json') ??
                false) {
              final errorData = jsonDecode(response.body);
              if (errorData['error'] != null) {
                if (errorData['error'] is Map) {
                  errorDetails = errorData['error']['message'] ??
                      jsonEncode(errorData['error']);
                } else {
                  errorDetails = errorData['error'].toString();
                }
              } else if (errorData['message'] != null) {
                errorDetails = errorData['message'];
              }
            }
          } catch (_) {
            errorDetails =
                'Server error (${response.statusCode}): ${response.body}';
          }

          if (response.statusCode == 429) {
            // Check Retry-After header
            final retryAfter = response.headers['retry-after'];
            if (retryAfter != null) {
              final seconds = int.tryParse(retryAfter);
              if (seconds != null) {
                logDebug('Rate limit 429. Retry-After: $seconds seconds');
                await Future.delayed(Duration(seconds: seconds));
                continue; // Retry after waiting
              }
            }
            throw Exception('Rate limit exceeded: $errorDetails');
          }
          throw Exception(errorDetails);
        }

        return response;
      } catch (e) {
        if (attempts >= _maxRetries) {
          rethrow;
        }
        final delayMs =
            _baseDelay.inMilliseconds * pow(2, attempts - 1).toInt();
        final jitter = Random().nextInt(100);
        logError(
            'Retrying GET request to $uri (Attempt $attempts)... Error: $e');
        await Future.delayed(Duration(milliseconds: delayMs + jitter));
      }
    }
  }

  // Helper for robust HTTP Post with Exponential Backoff
  Future<http.Response> _postWithRetry(Uri uri,
      {required Map<String, String> headers,
      Object? body,
      RateLimitType limitType = RateLimitType.rpc}) async {
    int attempts = 0;
    while (true) {
      try {
        // Enforce Rate Limit before request
        await _rateLimiter.consume(limitType);

        attempts++;
        final response =
            await _httpClient.post(uri, headers: headers, body: body).timeout(
                  const Duration(seconds: 15),
                );

        if (response.statusCode != 200) {
          // Attempt to parse error message from body if JSON
          String errorDetails = 'Server error (${response.statusCode})';
          try {
            if (response.headers['content-type']
                    ?.contains('application/json') ??
                false) {
              final errorData = jsonDecode(response.body);
              if (errorData['error'] != null) {
                if (errorData['error'] is Map) {
                  errorDetails = errorData['error']['message'] ??
                      jsonEncode(errorData['error']);
                } else {
                  errorDetails = errorData['error'].toString();
                }
              } else if (errorData['message'] != null) {
                errorDetails = errorData['message'];
              }
            }
          } catch (_) {
            // parsing failed, stick with status code
            errorDetails =
                'Server error (${response.statusCode}): ${response.body}';
          }

          if (response.statusCode == 429) {
            // Check Retry-After header
            final retryAfter = response.headers['retry-after'];
            if (retryAfter != null) {
              final seconds = int.tryParse(retryAfter);
              if (seconds != null) {
                logDebug('Rate limit 429. Retry-After: $seconds seconds');
                await Future.delayed(Duration(seconds: seconds));
                continue; // Retry after waiting
              }
            }
            throw Exception('Rate limit exceeded: $errorDetails');
          }

          throw Exception(errorDetails);
        }

        return response;
      } catch (e) {
        if (attempts >= _maxRetries) {
          rethrow;
        }
        // Exponential backoff with jitter
        final delayMs =
            _baseDelay.inMilliseconds * pow(2, attempts - 1).toInt();
        final jitter = Random().nextInt(100);
        logError('Retrying request to $uri (Attempt $attempts)... Error: $e');
        await Future.delayed(Duration(milliseconds: delayMs + jitter));
      }
    }
  }

  // Get Priority Fee Estimate
  Future<int> getPriorityFeeEstimate(List<String> accountKeys) async {
    try {
      final response = await _postWithRetry(
        Uri.parse(heliusRpc),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'jsonrpc': '2.0',
          'id': 'get-priority-fee',
          'method': 'getPriorityFeeEstimate',
          'params': [
            {
              'accountKeys': accountKeys,
              'options': {'recommended': true}
            }
          ]
        }),
        limitType: RateLimitType.rpc, // Priority fee is a standard RPC call
      );

      final data = jsonDecode(response.body);
      if (data['result'] != null &&
          data['result']['priorityFeeEstimate'] != null) {
        return (data['result']['priorityFeeEstimate'] as num).toInt();
      }
      return 0;
    } catch (e) {
      logError('Error getting priority fee estimate: $e');
      return 0;
    }
  }

  /// Returns priority fee instructions to prepend to any transaction.
  /// Falls back to [_defaultPriorityFee] if the estimate call fails.
  Future<List<Instruction>> _buildPriorityFeeInstructions(
      List<String> accountKeys) async {
    int feeEstimate;
    try {
      feeEstimate = await getPriorityFeeEstimate(accountKeys);
      if (feeEstimate <= 0) feeEstimate = _defaultPriorityFee;
    } catch (_) {
      feeEstimate = _defaultPriorityFee;
    }
    return [
      ComputeBudgetInstruction.setComputeUnitPrice(microLamports: feeEstimate),
      ComputeBudgetInstruction.setComputeUnitLimit(units: _defaultComputeUnits),
    ];
  }

  /// Returns a fresh blockhash, using cache when still valid. (Task 2.5)
  Future<String> _getFreshBlockhash() async {
    if (_cachedBlockhash != null &&
        _blockhashFetchTime != null &&
        DateTime.now().difference(_blockhashFetchTime!) < _blockhashTTL) {
      return _cachedBlockhash!;
    }
    final result = await _client.rpcClient.getLatestBlockhash(
      commitment: Commitment.confirmed,
    );
    _cachedBlockhash = result.value.blockhash;
    _blockhashFetchTime = DateTime.now();
    return _cachedBlockhash!;
  }

  /// Dispose persistent resources.
  void dispose() {
    _httpClient.close();
    _accountSubscription?.cancel();
    try {
      final client = _wsClient as dynamic;
      client.close();
    } catch (_) {}
    _wsClient = null;
  }

  SolanaService({this.useDevnet = false}) {
    // specific cleanup of previous subscription not possible here as it is instance specific
    final rpcUrl = useDevnet ? devnetRpc : heliusRpc;
    // basic wss derivation or explicit helius wss
    final wsUrl = useDevnet
        ? devnetRpc.replaceAll('https', 'wss')
        : 'wss://mainnet.helius-rpc.com/?api-key=${EnvConfig.heliusApiKey}';

    _client = SolanaClient(
      rpcUrl: Uri.parse(rpcUrl),
      websocketUrl: Uri.parse(wsUrl),
      timeout: const Duration(seconds: 60),
    );

    // Initialize Rate Limiter with Developer Plan defaults
    // You can expose this to constructor if needed later
    _rateLimiter = RateLimiter(plan: HeliusPlan.developer);
  }

  // Configure Helius Plan dynamically
  void setHeliusPlan(HeliusPlan plan) {
    logDebug('Switching Helius Plan to: $plan');
    _rateLimiter = RateLimiter(plan: plan);
  }

  Future<void> _cleanupWebSocket() async {
    try {
      await _accountSubscription?.cancel();
    } catch (_) {}
    _accountSubscription = null;

    try {
      final client = _wsClient as dynamic;
      client.close();
    } catch (_) {
      try {
        final client = _wsClient as dynamic;
        client.dispose();
      } catch (_) {}
    }
    _wsClient = null;
  }

  Future<void> monitorWallet(String address, Function() onUpdate) async {
    await _cleanupWebSocket();

    if (EnvConfig.heliusApiKey.isEmpty) {
      logError('Skipping WS monitor — HELIUS_API_KEY is empty. '
          'Run with: flutter run --dart-define-from-file=.env');
      return;
    }

    try {
      final wsUrl = useDevnet
          ? devnetRpc.replaceAll('https', 'wss')
          : 'wss://mainnet.helius-rpc.com/?api-key=${EnvConfig.heliusApiKey}';
      _wsClient = SubscriptionClient.connect(wsUrl);
      _wsReconnectAttempts = 0;

      _accountSubscription = _wsClient?.accountSubscribe(address).listen(
        (_) {
          logDebug('WS: Account update for $address');
          onUpdate();
        },
        onError: (error) {
          logError('WS subscription error: $error');
          _cleanupWebSocket();
          _scheduleWsReconnect(address, onUpdate);
        },
        onDone: () {
          logDebug('WS subscription closed for $address');
          _cleanupWebSocket();
          _scheduleWsReconnect(address, onUpdate);
        },
      );
    } catch (e) {
      logError('Error subscribing to wallet updates: $e');
      _scheduleWsReconnect(address, onUpdate);
    }
  }

  void _scheduleWsReconnect(String address, Function() onUpdate) {
    _wsReconnectAttempts++;
    if (_wsReconnectAttempts > _maxWsReconnectAttempts) {
      logError('WS reconnect limit reached ($_maxWsReconnectAttempts). '
          'Falling back to polling only.');
      return;
    }
    final delay = Duration(seconds: 5 * _wsReconnectAttempts);
    logDebug(
        'WS reconnect attempt $_wsReconnectAttempts/$_maxWsReconnectAttempts '
        'in ${delay.inSeconds}s');
    Future.delayed(delay, () => monitorWallet(address, onUpdate));
  }

  // Generate a new wallet with mnemonic
  Future<Map<String, String>> generateWallet() async {
    // Generate 12-word mnemonic
    final mnemonic = bip39.generateMnemonic();

    // Derive keypair from mnemonic
    final seed = bip39.mnemonicToSeed(mnemonic);
    final keyData = await ED25519_HD_KEY.derivePath("m/44'/501'/0'/0'", seed);

    final keyPair = await Ed25519HDKeyPair.fromPrivateKeyBytes(
      privateKey: keyData.key,
    );

    // Store the exact private key bytes that create this public key
    // Use keyData.key (32 bytes) which is the seed
    logDebug(
        'Generated wallet - Public: ${keyPair.address}, PrivateKeyLength: ${keyData.key.length}');

    return {
      'mnemonic': mnemonic,
      'publicKey': keyPair.address,
      'privateKey':
          base58encode(keyData.key), // Store exactly 32 bytes as Base58
    };
  }

  // Import wallet from mnemonic
  Future<Map<String, String>> importWalletFromMnemonic(String mnemonic) async {
    if (!bip39.validateMnemonic(mnemonic)) {
      throw Exception('Invalid mnemonic phrase');
    }

    final seed = bip39.mnemonicToSeed(mnemonic);
    final keyData = await ED25519_HD_KEY.derivePath("m/44'/501'/0'/0'", seed);

    final keyPair = await Ed25519HDKeyPair.fromPrivateKeyBytes(
      privateKey: keyData.key,
    );

    logDebug(
        'Imported from mnemonic - Public: ${keyPair.address}, PrivateKeyLength: ${keyData.key.length}');

    return {
      'mnemonic': mnemonic,
      'publicKey': keyPair.address,
      'privateKey':
          base58encode(keyData.key), // Store exactly 32 bytes as Base58
    };
  }

  // Import wallet from base58 private key
  Future<Map<String, String>> importWalletFromPrivateKey(
      String privateKeyBase58Raw) async {
    try {
      // Decode base58 to bytes
      final privateKeyBytes = base58decode(privateKeyBase58Raw.trim());

      logDebug('Importing private key:');
      logDebug('  Input length: ${privateKeyBase58Raw.length} chars');
      logDebug('  Decoded length: ${privateKeyBytes.length} bytes');

      // Solana private keys can be either:
      // - 32 bytes (seed only)
      // - 64 bytes (seed + public key)
      List<int> seed;
      String privateKeyToStore;

      if (privateKeyBytes.length == 64) {
        // Take first 32 bytes as seed
        seed = privateKeyBytes.sublist(0, 32);
        // Re-encode just the seed
        privateKeyToStore = base58encode(seed);
        logDebug('  64-byte key detected, extracted 32-byte seed');
      } else if (privateKeyBytes.length == 32) {
        // Already the correct size, use original input
        seed = privateKeyBytes;
        privateKeyToStore = privateKeyBase58Raw.trim();
        logDebug('  32-byte key detected, using as-is');
      } else {
        throw Exception(
            'Invalid private key length: ${privateKeyBytes.length} bytes. Expected 32 or 64 bytes.');
      }

      // Create keypair from seed
      final keyPair = await Ed25519HDKeyPair.fromPrivateKeyBytes(
        privateKey: seed,
      );

      logDebug('  Generated address: ${keyPair.address}');

      // VERIFICATION: Test that stored key recreates same address
      final testBytes = base58decode(privateKeyToStore);
      final testSeed =
          testBytes.length == 64 ? testBytes.sublist(0, 32) : testBytes;
      final testKeyPair = await Ed25519HDKeyPair.fromPrivateKeyBytes(
        privateKey: testSeed,
      );

      logDebug('  Verification:');
      logDebug('    Stored key will create: ${testKeyPair.address}');
      logDebug('    Match: ${keyPair.address == testKeyPair.address}');

      if (keyPair.address != testKeyPair.address) {
        throw Exception(
            'Private key verification failed! Storage would create wrong address.');
      }

      // Generate a placeholder mnemonic (since we don't have the original)
      final placeholderMnemonic =
          'imported wallet ${DateTime.now().millisecondsSinceEpoch}';

      return {
        'mnemonic': placeholderMnemonic,
        'publicKey': keyPair.address,
        'privateKey': privateKeyToStore, // Store verified base58 string
      };
    } catch (e) {
      throw Exception('Invalid private key: $e');
    }
  }

  // Get full 64-byte private key (base58) from stored key (which might be 32-byte seed)
  Future<String> getFullPrivateKey(String storedKey) async {
    try {
      final keyBytes = base58decode(storedKey);
      if (keyBytes.length == 64) {
        return storedKey; // Already full key
      } else if (keyBytes.length == 32) {
        // It's a seed, derive the full keypair
        final keyPair = await Ed25519HDKeyPair.fromPrivateKeyBytes(
          privateKey: keyBytes,
        );
        // The private key of the keypair object is actually the seed (32 bytes)
        // We need to construct the full 64-byte private key (seed + public key)
        // Ed25519 private key format: 32-byte seed + 32-byte public key
        final fullKey = Uint8List(64);
        fullKey.setAll(0, keyBytes);
        fullKey.setAll(32, keyPair.publicKey.bytes);
        return base58encode(fullKey);
      } else {
        throw Exception('Invalid key length: ${keyBytes.length}');
      }
    } catch (e) {
      logError('Error getting full private key: $e');
      return storedKey; // Return original as fallback
    }
  }

  // Get SOL balance
  Future<double> getBalance(String address) async {
    logDebug('getting balance');
    try {
      final balance = await _client.rpcClient.getBalance(
        address,
        commitment: Commitment.confirmed,
      );
      return balance.value / lamportsPerSol;
    } catch (e) {
      logError('Error fetching balance: $e');
      // Return 0 instead of throwing - wallet might be new or network issue
      return 0.0;
    }
  }

  // Get Multiple Accounts Info
  Future<List<Map<String, dynamic>?>> getMultipleAccounts(
      List<String> addresses) async {
    try {
      // Chunk requests if > 100
      final List<Map<String, dynamic>?> allInfos = [];
      for (var i = 0; i < addresses.length; i += 100) {
        final chunk = addresses.sublist(i, min(i + 100, addresses.length));

        final response = await _postWithRetry(
          Uri.parse(useDevnet ? devnetRpc : mainnetRpc),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({
            'jsonrpc': '2.0',
            'id': 1,
            'method': 'getMultipleAccounts',
            'params': [
              chunk,
              {'encoding': 'jsonParsed'}
            ]
          }),
        );

        final data = jsonDecode(response.body);
        if (data['result'] != null && data['result']['value'] is List) {
          final values = data['result']['value'] as List;
          allInfos.addAll(values.map((v) {
            if (v == null) return null;
            return {
              'lamports': v['lamports'],
              'owner': v['owner'],
              'data': v['data'] is List ? (v['data'] as List)[0] : v['data'],
              'executable': v['executable'],
              'rentEpoch': v['rentEpoch']
            };
          }));
        }
      }
      return allInfos;
    } catch (e) {
      logError('Error fetching multiple accounts: $e');
      return List.filled(addresses.length, null);
    }
  }

  // Get all token accounts for an address using HTTP RPC
  // Supports both SPL Token and Token-2022 programs
  Future<List<TokenAccount>> getTokenAccounts(String address) async {
    try {
      final rpcUrl = useDevnet ? devnetRpc : mainnetRpc;

      // Fetch from both SPL Token and Token-2022 programs
      const splTokenProgramId = 'TokenkegQfeZyiNwAJbNbGKPFXCWuBvf9Ss623VQ5DA';
      const token2022ProgramId = 'TokenzQdBNbLqP5VEhdkAS6EPFLC1PHnBqCXEpPxuEb';

      // Combine results from both programs
      final results = await Future.wait([
        _fetchTokenAccountsForProgram(rpcUrl, address, splTokenProgramId),
        _fetchTokenAccountsForProgram(rpcUrl, address, token2022ProgramId),
      ]);

      return [...results[0], ...results[1]];
    } catch (e) {
      logError('Error fetching token accounts: $e');
      return [];
    }
  }

  // Helper method to fetch token accounts for a specific program
  Future<List<TokenAccount>> _fetchTokenAccountsForProgram(
    String rpcUrl,
    String address,
    String programId,
  ) async {
    const maxRetries = 2;

    for (int attempt = 0; attempt <= maxRetries; attempt++) {
      try {
        final response = await http
            .post(
              Uri.parse(rpcUrl),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({
                'jsonrpc': '2.0',
                'id': 1,
                'method': 'getTokenAccountsByOwner',
                'params': [
                  address,
                  {'programId': programId},
                  {'encoding': 'jsonParsed'}
                ]
              }),
            )
            .timeout(const Duration(seconds: 10));

        if (response.statusCode == 200) {
          final data = jsonDecode(response.body);

          if (data['result'] == null) {
            return [];
          }

          final accounts = data['result']['value'] as List;
          List<TokenAccount> tokenAccounts = [];

          for (var account in accounts) {
            try {
              final accountData = account['account']['data'];
              final parsed = accountData['parsed'];
              final info = parsed['info'];
              final tokenAmount = info['tokenAmount'];

              final uiAmount = tokenAmount['uiAmount'];

              // Only add tokens with non-zero balance
              if (uiAmount != null && uiAmount > 0) {
                tokenAccounts.add(TokenAccount(
                  mint: info['mint'] as String,
                  amount: (uiAmount as num).toDouble(),
                  decimals: tokenAmount['decimals'] as int,
                ));
              }
            } catch (e) {
              logError('Error parsing token account: $e');
              continue;
            }
          }

          return tokenAccounts;
        } else if (response.statusCode == 429) {
          if (attempt < maxRetries) {
            logDebug(
                'RPC 429 Too Many Requests for $programId. Retrying in ${attempt + 1}s...');
            await Future.delayed(Duration(seconds: attempt + 1));
            continue;
          } else {
            logDebug('Max retries reached for 429 on $programId');
            return [];
          }
        } else {
          logError('RPC error for program $programId: ${response.statusCode}');
          return [];
        }
      } catch (e) {
        logError('Error fetching tokens for program $programId: $e');
        return [];
      }
    }
    return [];
  }

  // Get compressed token balances using Helius/Light Protocol RPC
  Future<List<TokenAccount>> getCompressedTokenBalancesByOwner(
      String address) async {
    try {
      final response = await _postWithRetry(
        Uri.parse(heliusRpc),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'jsonrpc': '2.0',
          'id': 'get-compressed-token-balances',
          'method': 'getCompressedTokenBalancesByOwnerV2',
          'params': {
            'owner': address,
          },
        }),
        limitType: RateLimitType.das,
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode != 200) {
        logError('Helius Compressed Token API error: ${response.statusCode}');
        return [];
      }

      final data = jsonDecode(response.body);
      if (data['error'] != null) {
        return [];
      }

      if (data['result'] == null || data['result']['value'] == null) {
        return [];
      }

      final value = data['result']['value'];
      final tokenBalances = value['items'] as List?;

      if (tokenBalances == null) {
        logDebug('No compressed token balances found.');
        return [];
      }

      final List<TokenAccount> compressedTokens = [];

      for (var item in tokenBalances) {
        try {
          final mint = item['mint'];
          final balanceData = item['balance'];

          // Balance might be a raw number or an object depending on the API version
          // The docs say "UnsignedInteger" which usually means a number or string
          double amount = 0;

          if (balanceData is int) {
            amount = balanceData.toDouble();
          } else if (balanceData is String) {
            amount = double.tryParse(balanceData) ?? 0;
          } else if (balanceData is double) {
            amount = balanceData;
          }

          if (amount > 0) {
            // We need to fetch metadata to know decimals and normalize the amount
            // For now, assume raw amount and fetch metadata

            // Store metadata in cache immediately to avoid re-fetching
            // We'll fetch it in AppStateProvider, but we can try to get it here if cached

            // Note: We don't know decimals yet, so we pass raw amount and let AppStateProvider handle it?
            // Or we fetch metadata here.
            // AppStateProvider calls getTokenMetadata for compressed tokens.

            // Let's try to get metadata to get decimals
            // optimization: logic moved to AppStateProvider or specific calls
            // final metadata = await getTokenMetadata(mint);
            final decimals = await getTokenDecimals(mint);
            compressedTokens.add(TokenAccount(
              mint: mint,
              amount: amount / pow(10, decimals),
              decimals: decimals,
              isCompressed: true,
            ));
          }
        } catch (e) {
          logError('Error parsing compressed token balance: $e');
        }
      }

      return compressedTokens;
    } catch (e) {
      logError('Error fetching compressed tokens: $e');
      return [];
    }
  }

  // [NEW] Optimized Single-Token Fetching

  // Get specific Public SPL token balance
  Future<double?> getPublicTokenBalance(
      String address, String mintAddress) async {
    try {
      final response = await _postWithRetry(
        Uri.parse(useDevnet ? devnetRpc : mainnetRpc),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'jsonrpc': '2.0',
          'id': 'get-token-balance',
          'method': 'getTokenAccountsByOwner',
          'params': [
            address,
            {'mint': mintAddress},
            {'encoding': 'jsonParsed'}
          ]
        }),
      ).timeout(const Duration(seconds: 10));

      final data = jsonDecode(response.body);
      if (data['result'] != null && data['result']['value'] is List) {
        final accounts = data['result']['value'] as List;
        if (accounts.isNotEmpty) {
          final info = accounts[0]['account']['data']['parsed']['info'];
          return double.tryParse(info['tokenAmount']['uiAmountString'] ?? '0');
        }
      }
      return 0.0; // Account not found usually means 0 balance
    } catch (e) {
      logError('Error fetching public token balance: $e');
      return null;
    }
  }

  // Get specific Compressed token balance
  Future<double> getCompressedBalance(String address) async {
    try {
      final response = await _postWithRetry(
        Uri.parse(heliusRpc),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'jsonrpc': '2.0',
          'id': 'get-compressed-balance',
          'method': 'getCompressedBalanceByOwner',
          'params': {'owner': address},
        }),
        limitType: RateLimitType.das,
      ).timeout(const Duration(seconds: 10));

      final data = jsonDecode(response.body);
      if (data['result'] == null || data['result']['value'] == null) {
        return 0.0;
      }

      final value = data['result']['value'];

      return value / lamportsPerSol;
    } catch (e) {
      logError('Error fetching compressed token balance: $e');
      return 0.0;
    }
  }

  // Get specific Compressed token balance
  Future<double?> getCompressedTokenBalance(
      String address, String mintAddress) async {
    try {
      // Helius currently doesn't support filtering by mint in getCompressedTokenBalancesByOwner
      // So we fetch all, but we do NOT fetch metadata, making it faster.
      final response = await _postWithRetry(
        Uri.parse(heliusRpc),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'jsonrpc': '2.0',
          'id': 'get-single-compressed-balance',
          'method': 'getCompressedTokenBalancesByOwnerV2',
          'params': {
            'owner': address,
          },
        }),
        limitType: RateLimitType.das,
      ).timeout(const Duration(seconds: 10));

      final data = jsonDecode(response.body);
      if (data['result'] == null || data['result']['value'] == null) {
        return 0.0;
      }

      final value = data['result']['value'];
      final tokenBalances = value['items'] as List?;

      if (tokenBalances == null) return 0.0;

      for (var item in tokenBalances) {
        if (item['mint'] == mintAddress) {
          final balanceData = item['balance'];
          double amount = 0;
          if (balanceData is int) amount = balanceData.toDouble();
          if (balanceData is double) amount = balanceData;
          if (balanceData is String) {
            amount = double.tryParse(balanceData) ?? 0.0;
          }
          return amount;
          // if (amount > 0) {
          //   final decimals = await getTokenDecimals(mintAddress);
          //   return amount / pow(10, decimals);
          // }
        }
      }

      return 0.0;
    } catch (e) {
      logError('Error fetching compressed token balance: $e');
      return null;
    }
  }

  // Cache for token metadata to avoid repeated API calls
  static final Map<String, Map<String, String>> _tokenMetadataCache = {};

  // Get token metadata from Jupiter token list
  // Get asset metadata using Helius DAS API (Standard for Compressed & Regular tokens)
  Future<Map<String, dynamic>?> getAsset(String id) async {
    try {
      final response = await _postWithRetry(
        Uri.parse(heliusRpc),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'jsonrpc': '2.0',
          'id': 'get-asset',
          'method': 'getAsset',
          'params': {
            'id': id,
          },
        }),
        limitType: RateLimitType.das,
      ).timeout(const Duration(seconds: 10));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['result'] != null) {
          return data['result'];
        }
      }
      return null;
    } catch (e) {
      logError('Error fetching asset $id: $e');
      return null;
    }
  }

  // Get token metadata from Jupiter token list or Helius DAS
  Future<Map<String, String>> getTokenMetadata(String mintAddress) async {
    // Check cache first
    if (_tokenMetadataCache.containsKey(mintAddress)) {
      return _tokenMetadataCache[mintAddress]!;
    }

    try {
      // Fallback to Helius DAS API (getAsset)
      // This works for both compressed and regular tokens
      final asset = await getAsset(mintAddress);

      if (asset != null) {
        final content = asset['content'];
        final metadata = asset['token_info'];

        String logoURI = '';
        if (content != null) {
          try {
            if (content['links']?['image'] != null) {
              logoURI = content['links']['image'].toString();
            } else if (content['files'] is List) {
              final files = content['files'] as List;
              final imageFile = files.firstWhere(
                (f) =>
                    f is Map &&
                    f['mime'] != null &&
                    f['mime'].toString().startsWith('image'),
                orElse: () => null,
              );
              if (imageFile != null) {
                logoURI = imageFile['uri']?.toString() ?? '';
              }
            }
          } catch (e) {
            logError('Error extracting logo URI: $e');
          }
        }

        final result = <String, String>{
          'symbol': (metadata?['symbol'] ??
                  content?['metadata']?['symbol'] ??
                  'TOKEN')
              .toString(),
          'name': (content?['metadata']?['name'] ?? 'Unknown Token').toString(),
          'decimals': (metadata?['decimals']?.toString() ?? '0'),
          'logoURI': logoURI,
        };

        _tokenMetadataCache[mintAddress] = result;
        return result;
      }

      // 3. Final Fallback
      logDebug('No metadata found for $mintAddress, using fallback');
      final fallback = <String, String>{
        'symbol': 'TOKEN',
        'name': 'Unknown Token',
        'decimals': '9',
        'logoURI': '',
      };

      _tokenMetadataCache[mintAddress] = fallback;
      return fallback;
    } catch (e) {
      logError('Error in getTokenMetadata: $e');
      final fallback = <String, String>{
        'symbol': 'TOKEN',
        'name': 'Unknown Token',
        'decimals': '9',
        'logoURI': '',
      };

      _tokenMetadataCache[mintAddress] = fallback;
      return fallback;
    }
  }

  // Expose cache for synchronous access if needed
  Map<String, String>? getCachedMetadata(String mint) =>
      _tokenMetadataCache[mint];

  // [NEW] Fetch ALL wallet assets (Native, SPL, Compressed) in ONE call
  // Uses Helius DAS 'getAssetsByOwner'
  Future<List<Map<String, dynamic>>> getWalletAssets(String address,
      {int page = 1}) async {
    const heliusUrl =
        'https://mainnet.helius-rpc.com/?api-key=${EnvConfig.heliusApiKey}';
    try {
      final response = await _postWithRetry(
        Uri.parse(heliusUrl),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          "jsonrpc": "2.0",
          "id": "get-assets",
          "method": "getAssetsByOwner",
          "params": {
            "ownerAddress": address,
            "page": page,
            "limit": 1000,
            "displayOptions": {
              "showFungible": true,
              "showNativeBalance": true,
            }
          }
        }),
      ).timeout(const Duration(seconds: 15));

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['result'] != null && data['result']['items'] != null) {
          final items =
              List<Map<String, dynamic>>.from(data['result']['items']);

          // Also check for Native Balance wrapper in the result if present or if it's just in items?
          // Helius docs say native balance might be separate or an item with 'native' interface?
          // Actually, showNativeBalance: true adds a 'nativeBalance' field to the result root or includes it as an item.
          // Let's check result['nativeBalance']

          if (data['result']['nativeBalance'] != null) {
            final nativeLamports = data['result']['nativeBalance']['lamports'];
            // Manually inject SOL item if not in items list (usually it is NOT in items list for getAssetsByOwner unless wrapped)
            // We create a synthetic item for SOL to unify processing
            items.add({
              'interface': 'FungibleAsset', // Custom tag
              'id': 'So11111111111111111111111111111111111111112',
              'content': {
                'metadata': {
                  'name': 'Solana',
                  'symbol': 'SOL',
                },
                'files': [
                  {
                    'uri':
                        'https://raw.githubusercontent.com/solana-labs/token-list/main/assets/mainnet/So11111111111111111111111111111111111111112/logo.png',
                    'mime': 'image/png'
                  }
                ]
              },
              'token_info': {
                'balance': nativeLamports,
                'decimals': 9,
                'price_info': data['result']['nativeBalance']
                    ['price_per_sol'], // Sometimes Helius returns price
              }
            });
          }

          return items;
        }
      }
      return [];
    } catch (e) {
      logError('Error fetching wallet assets via DAS: $e');
      return [];
    }
  }

  // Get transaction history with details
  Future<List<TransactionInfo>> getTransactionHistory(
    String address, {
    int limit = 50,
  }) async {
    try {
      final signatures = await _client.rpcClient.getSignaturesForAddress(
        address,
        limit: limit,
      );

      List<TransactionInfo> transactions = [];

      // Fetch details for each transaction (in batches to avoid overwhelming)
      // Reduced batch size and added delay to avoid 429s
      for (var sig in signatures.take(10)) {
        try {
          // Add small delay between requests
          await Future.delayed(const Duration(milliseconds: 200));

          final txDetails = await getTransactionDetails(sig.signature);

          String? type;
          String? otherAddress;
          double? amount;
          String? tokenSymbol;

          if (txDetails != null && txDetails['instructions'] != null) {
            final instructions = txDetails['instructions'] as List<dynamic>;

            // Parse first instruction to determine type
            if (instructions.isNotEmpty) {
              final firstInstruction = instructions[0];

              if (firstInstruction['type'] == 'transfer') {
                // SOL transfer
                final from = firstInstruction['from'] as String?;
                final to = firstInstruction['to'] as String?;
                final lamports = firstInstruction['lamports'] as int?;

                if (from == address) {
                  type = 'sent';
                  otherAddress = to;
                } else if (to == address) {
                  type = 'received';
                  otherAddress = from;
                }

                if (lamports != null) {
                  amount = lamports / lamportsPerSol;
                  tokenSymbol = 'SOL';
                }
              } else if (firstInstruction['type'] == 'tokenTransfer' ||
                  firstInstruction['type'] == 'tokenTransferChecked') {
                // Token transfer
                type = 'sent'; // Simplified for now
                tokenSymbol = 'TOKEN';
              }
            }
          }

          transactions.add(TransactionInfo(
            signature: sig.signature,
            timestamp: sig.blockTime != null
                ? DateTime.fromMillisecondsSinceEpoch(sig.blockTime! * 1000)
                : null,
            status: sig.err == null ? 'Success' : 'Failed',
            slot: sig.slot,
            type: type ?? 'unknown',
            description: 'Legacy Transaction',
            source: 'SOLANA_RPC',
            otherAddress: otherAddress,
            amount: amount,
            tokenSymbol: tokenSymbol,
          ));
        } catch (e) {
          // If details fail, add basic info
          transactions.add(TransactionInfo(
            signature: sig.signature,
            timestamp: sig.blockTime != null
                ? DateTime.fromMillisecondsSinceEpoch(sig.blockTime! * 1000)
                : null,
            status: sig.err == null ? 'Success' : 'Failed',
            slot: sig.slot,
            type: 'unknown',
            description: 'Legacy Transaction',
            source: 'SOLANA_RPC',
          ));
        }
      }

      return transactions;
    } catch (e) {
      logError('Error fetching transaction history: $e');
      return [];
    }
  }

  // Get optimized transaction history using Helius REST API
  Future<List<TransactionInfo>> getHeliusTransactions(String address,
      {int limit = 50}) async {
    try {
      // Use Helius REST API for parsed transactions
      final url =
          '$heliusRest/$address/transactions?api-key=${EnvConfig.heliusApiKey}';

      final response = await _httpClient.get(Uri.parse(url));

      // If the method doesn't exist or fails, fallback
      if (response.statusCode != 200) {
        logError('Helius REST API error: ${response.statusCode}');
        return getTransactionHistory(address, limit: limit);
      }

      final List<dynamic> results = jsonDecode(response.body);
      final List<TransactionInfo> transactions = [];

      for (var tx in results) {
        String type = 'unknown';
        String? otherAddress;
        double? amount;
        String? tokenSymbol;

        if (tx['type'] != null) {
          final rawType = tx['type'].toString();
          if (rawType == 'SWAP') {
            type = 'swap';
          } else if (rawType == 'COMPRESSED_NFT_MINT') {
            type = 'mint';
          } else if (rawType == 'TRANSFER') {
            type = 'transfer'; // Will be refined below
          } else {
            type = rawType.toLowerCase();
          }
        }

        // Try to extract amount and symbol from token transfers or native transfers
        if (tx['nativeTransfers'] != null &&
            (tx['nativeTransfers'] as List).isNotEmpty) {
          final transfer = tx['nativeTransfers'][0];
          amount = (transfer['amount'] as num).toDouble() / lamportsPerSol;
          tokenSymbol = 'SOL';

          if (type == 'transfer' || type == 'unknown') {
            if (transfer['fromUserAccount'] == address) {
              type = 'sent';
              otherAddress = transfer['toUserAccount'];
            } else {
              type = 'received';
              otherAddress = transfer['fromUserAccount'];
            }
          }
        } else if (tx['tokenTransfers'] != null &&
            (tx['tokenTransfers'] as List).isNotEmpty) {
          final transfer = tx['tokenTransfers'][0];
          amount = (transfer['tokenAmount'] as num).toDouble();
          tokenSymbol = transfer['mint'];
          // Try to get symbol from metadata cache if available, otherwise use mint
          if (_tokenMetadataCache.containsKey(transfer['mint'])) {
            tokenSymbol = _tokenMetadataCache[transfer['mint']]!['symbol'];
          }

          if (type == 'transfer' || type == 'unknown') {
            if (transfer['fromUserAccount'] == address) {
              type = 'sent';
              otherAddress = transfer['toUserAccount'];
            } else {
              type = 'received';
              otherAddress = transfer['fromUserAccount'];
            }
          }
        } else if (type == 'swap') {
          // Handle swap details if needed
          // We might want to find what we received or sent
          // For now, just keep type as swap
        }

        transactions.add(TransactionInfo(
          signature: tx['signature'] ?? '',
          timestamp: tx['timestamp'] != null
              ? DateTime.fromMillisecondsSinceEpoch(tx['timestamp'] * 1000)
              : null,
          status:
              'Success', // Helius only returns successful by default or has 'confirmationStatus'
          slot: tx['slot'] ?? 0,
          type: type,
          description: 'Helius V0 Transaction',
          source: 'HELIUS_V0',
          otherAddress: otherAddress,
          amount: amount,
          tokenSymbol: tokenSymbol,
        ));
      }

      return transactions;
    } catch (e) {
      logError('Error fetching Helius transactions: $e');
      return getTransactionHistory(address, limit: limit);
    }
  }

  // Get detailed transaction
  Future<Map<String, dynamic>?> getTransactionDetails(String signature) async {
    try {
      final tx = await _client.rpcClient.getTransaction(
        signature,
        commitment: Commitment.processed,
      );

      if (tx == null) return null;

      final instructions = <Map<String, dynamic>>[];

      return {
        'signature': signature,
        'slot': tx.slot,
        'blockTime': tx.blockTime,
        'fee': tx.meta?.fee,
        'status': tx.meta?.err == null ? 'Success' : 'Failed',
        'instructions': instructions,
      };
    } catch (e) {
      logError('Error fetching transaction details: $e');
      return null;
    }
  }

  // Send SOL
  Future<String> sendSol({
    required String fromAddress,
    required String toAddress,
    required double baseAmount,
    required Ed25519HDKeyPair signer,
    bool isMaxAmount = false,
    String? memo,
  }) async {
    return _executeWithRetryStrategy<String>(
      actionName: 'Send SOL',
      prep: () async {
        try {
          await _rateLimiter.consume(RateLimitType.sending);

          final toAccountInfo = await _client.rpcClient.getAccountInfo(
            toAddress,
          );

          final minRent =
              await _client.rpcClient.getMinimumBalanceForRentExemption(0);

          double amount = baseAmount;

          if (fromAddress == toAddress) {
            // Sending to self, no rent needed
          } else if (toAccountInfo.value == null) {
            amount += minRent.toDouble() / lamportsPerSol.toDouble();
          } else {
            amount += max(0, minRent - (toAccountInfo.value?.lamports ?? 0))
                    .toDouble() /
                lamportsPerSol.toDouble();
          }

          logDebug(
              'Sending SOL from $fromAddress to $toAddress with amount $amount');
          logDebug('Signer: ${signer.publicKey.toString()}');
          final lamports = (amount * lamportsPerSol).toInt();

          final instructions = <Instruction>[];

          instructions.addAll(
            await _buildPriorityFeeInstructions([fromAddress, toAddress]),
          );

          instructions.add(
            SystemInstruction.transfer(
              fundingAccount: Ed25519HDPublicKey.fromBase58(fromAddress),
              recipientAccount: Ed25519HDPublicKey.fromBase58(toAddress),
              lamports: lamports,
            ),
          );

          if (memo != null && memo.isNotEmpty) {
            instructions.add(
              MemoInstruction(
                signers: [Ed25519HDPublicKey.fromBase58(fromAddress)],
                memo: memo,
              ),
            );
          }

          final recentBlockhash = await _getFreshBlockhash();

          final message = Message(instructions: instructions);
          final compiledMessage = message.compile(
            recentBlockhash: recentBlockhash,
            feePayer: Ed25519HDPublicKey.fromBase58(fromAddress),
          );

          final signatureBytes =
              await signer.sign(compiledMessage.toByteArray());

          final signedTx = SignedTx(
            signatures: [signatureBytes],
            compiledMessage: compiledMessage,
          );

          final encodedTx = base64Encode(signedTx.toByteArray().toList());
          return encodedTx;
        } catch (e) {
          if (e is Exception && e.toString().contains('Rate limit')) rethrow;
          final msg = e.toString().replaceAll('Exception: ', '');
          throw Exception(msg);
        }
      },
      submit: (context) async {
        final encodedTx = context as String;
        return await _sendAndConfirmWithRetry(encodedTx);
      },
    );
  }

  // Send pre-signed transaction bytes (for dApps)
  Future<String> sendSignedTransactionBytes(List<int> signedTxBytes) async {
    return _executeWithRetryStrategy<String>(
      actionName: 'Send Signed Transaction',
      prep: () async => base64Encode(signedTxBytes),
      submit: (context) async {
        final encodedTx = context as String;
        return await _sendAndConfirmWithRetry(encodedTx);
      },
    );
  }

  // Send SPL Token
  Future<String> sendSplToken({
    required String fromAddress,
    required String toAddress,
    required String mintAddress,
    required double amount,
    required int decimals,
    required Ed25519HDKeyPair signer,
    String? memo,
  }) async {
    return _executeWithRetryStrategy<String>(
      actionName: 'Send SPL Token',
      prep: () async {
        try {
          await _rateLimiter.consume(RateLimitType.sending);

          final rawAmount = (amount * pow(10, decimals)).toInt();

          final rpcUrl =
              useDevnet ? SolanaService.devnetRpc : SolanaService.mainnetRpc;

          final mintAccInfoRes = await _httpClient.post(
            Uri.parse(rpcUrl),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'jsonrpc': '2.0',
              'id': 1,
              'method': 'getAccountInfo',
              'params': [
                mintAddress,
                {'encoding': 'jsonParsed'}
              ]
            }),
          );
          final mintAccInfoJson = jsonDecode(mintAccInfoRes.body);
          final mintAccountExists = mintAccInfoJson['result'] != null &&
              mintAccInfoJson['result']['value'] != null;

          final tokenProgramId = mintAccountExists
              ? mintAccInfoJson['result']['value']['owner']
              : null;

          final tokenDecimals = mintAccountExists
              ? mintAccInfoJson['result']['value']['data']['parsed']['info']
                  ['decimals']
              : null;

          final fromTokenAccount = await _getAssociatedTokenAddress(
            owner: fromAddress,
            mint: mintAddress,
            tokenProgramId: tokenProgramId,
          );

          final toTokenAccount = await _getAssociatedTokenAddress(
            owner: toAddress,
            mint: mintAddress,
            tokenProgramId: tokenProgramId,
          );

          final instructions = <Instruction>[];

          instructions.addAll(
            await _buildPriorityFeeInstructions(
                [fromAddress, mintAddress, toTokenAccount.toBase58()]),
          );

          // Use raw RPC to ensure base64 encoding, preventing base58 errors for large data
          final accInfoRes = await _httpClient.post(
            Uri.parse(rpcUrl),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'jsonrpc': '2.0',
              'id': 1,
              'method': 'getAccountInfo',
              'params': [
                toTokenAccount.toBase58(),
                {'encoding': 'base64'}
              ]
            }),
          );
          final accInfoJson = jsonDecode(accInfoRes.body);
          final accountExists = accInfoJson['result'] != null &&
              accInfoJson['result']['value'] != null;

          if (!accountExists) {
            instructions.add(AssociatedTokenAccountInstruction.createAccount(
              funder: Ed25519HDPublicKey.fromBase58(fromAddress),
              mint: Ed25519HDPublicKey.fromBase58(mintAddress),
              address: Ed25519HDPublicKey.fromBase58(toTokenAccount.toBase58()),
              owner: Ed25519HDPublicKey.fromBase58(toAddress),
              tokenProgramId: Ed25519HDPublicKey.fromBase58(tokenProgramId),
            ));
          }

          instructions.add(
            TokenInstruction.transferChecked(
                source: fromTokenAccount,
                destination: toTokenAccount,
                owner: Ed25519HDPublicKey.fromBase58(fromAddress),
                amount: rawAmount,
                mint: Ed25519HDPublicKey.fromBase58(mintAddress),
                decimals: tokenDecimals,
                tokenProgram: TokenProgramType.tokenProgram.id.toBase58() ==
                        tokenProgramId
                    ? TokenProgramType.tokenProgram
                    : TokenProgramType.token2022Program),
          );

          if (memo != null && memo.isNotEmpty) {
            instructions.add(
              MemoInstruction(
                signers: [Ed25519HDPublicKey.fromBase58(fromAddress)],
                memo: memo,
              ),
            );
          }

          final recentBlockhash = await _getFreshBlockhash();

          final message = Message(instructions: instructions);
          final compiledMessage = message.compile(
            recentBlockhash: recentBlockhash,
            feePayer: Ed25519HDPublicKey.fromBase58(fromAddress),
          );

          final messageBytes = compiledMessage.toByteArray();
          final signatureData = await signer.sign(messageBytes);

          final signedTx = SignedTx(
            signatures: [signatureData],
            compiledMessage: compiledMessage,
          );

          final encodedTx = base64Encode(signedTx.toByteArray().toList());
          return encodedTx;
        } catch (e) {
          if (e is Exception && e.toString().contains('Rate limit')) rethrow;
          final msg = e.toString().replaceAll('Exception: ', '');
          throw Exception(msg);
        }
      },
      submit: (context) async {
        final encodedTx = context as String;
        return await _sendAndConfirmWithRetry(encodedTx);
      },
    );
  }

  // Burn Token
  Future<String> burnToken({
    required String privateKey,
    required String mintAddress,
    required double amount,
    required int decimals,
    required bool closeAccount,
  }) async {
    return _executeWithRetryStrategy<String>(
      actionName: 'Burn Token',
      prep: () async {
        try {
          await _rateLimiter.consume(RateLimitType.sending);

          // Prepare keys
          final keyPair = await Ed25519HDKeyPair.fromPrivateKeyBytes(
            privateKey: base58decode(privateKey),
          );
          final ownerAddress = keyPair.address;

          // Get Token Program ID
          final rpcUrl =
              useDevnet ? SolanaService.devnetRpc : SolanaService.mainnetRpc;
          final mintAccInfoRes = await _httpClient.post(
            Uri.parse(rpcUrl),
            headers: {'Content-Type': 'application/json'},
            body: jsonEncode({
              'jsonrpc': '2.0',
              'id': 1,
              'method': 'getAccountInfo',
              'params': [
                mintAddress,
                {'encoding': 'jsonParsed'}
              ]
            }),
          );
          final mintAccInfoJson = jsonDecode(mintAccInfoRes.body);
          final mintAccountExists = mintAccInfoJson['result'] != null &&
              mintAccInfoJson['result']['value'] != null;

          final tokenProgramId = mintAccountExists
              ? mintAccInfoJson['result']['value']['owner']
              : 'TokenkegQfeZyiNwAJbNbGKPFXCWuBvf9Ss623VQ5DA';

          // Get User's Token Account
          final userTokenAccount = await _getAssociatedTokenAddress(
            owner: ownerAddress,
            mint: mintAddress,
            tokenProgramId: tokenProgramId,
          );

          final rawAmount = (amount * pow(10, decimals)).toInt();

          final instructions = <Instruction>[];

          instructions.addAll(
            await _buildPriorityFeeInstructions(
                [ownerAddress, mintAddress, userTokenAccount.toBase58()]),
          );

          instructions.add(
            TokenInstruction.burnChecked(
              amount: rawAmount,
              decimals: decimals,
              accountToBurnFrom: userTokenAccount,
              mint: Ed25519HDPublicKey.fromBase58(mintAddress),
              owner: keyPair.publicKey,
              tokenProgram:
                  TokenProgramType.tokenProgram.id.toBase58() == tokenProgramId
                      ? TokenProgramType.tokenProgram
                      : TokenProgramType.token2022Program,
            ),
          );

          if (closeAccount) {
            instructions.add(
              TokenInstruction.closeAccount(
                accountToClose: userTokenAccount,
                destination: Ed25519HDPublicKey.fromBase58(ownerAddress),
                owner: keyPair.publicKey,
                tokenProgram: TokenProgramType.tokenProgram.id.toBase58() ==
                        tokenProgramId
                    ? TokenProgramType.tokenProgram
                    : TokenProgramType.token2022Program,
              ),
            );
          }

          final recentBlockhash = await _getFreshBlockhash();

          final message = Message(instructions: instructions);
          final compiledMessage = message.compile(
            recentBlockhash: recentBlockhash,
            feePayer: keyPair.publicKey,
          );

          final signatureBytes =
              await keyPair.sign(compiledMessage.toByteArray());

          final signedTx = SignedTx(
            signatures: [signatureBytes],
            compiledMessage: compiledMessage,
          );

          return base64Encode(signedTx.toByteArray().toList());
        } catch (e) {
          final msg = e.toString().replaceAll('Exception: ', '');
          throw Exception(msg);
        }
      },
      submit: (context) async {
        final encodedTx = context as String;
        return await _sendAndConfirmWithRetry(encodedTx);
      },
    );
  }

  // Get associated token address
  Future<Ed25519HDPublicKey> _getAssociatedTokenAddress({
    required String owner,
    required String mint,
    required String tokenProgramId,
  }) async {
    final ownerPubkey = Ed25519HDPublicKey.fromBase58(owner);
    final mintPubkey = Ed25519HDPublicKey.fromBase58(mint);

    return await findAssociatedTokenAddress(
      owner: ownerPubkey,
      mint: mintPubkey,
      tokenProgramType:
          TokenProgramType.token2022Program.id.toBase58() == tokenProgramId
              ? TokenProgramType.token2022Program
              : TokenProgramType.tokenProgram,
    );
  }

  // Request airdrop (devnet only)
  Future<String?> requestAirdrop(String address, double amount) async {
    if (!useDevnet) {
      throw Exception('Airdrops are only available on devnet');
    }

    try {
      final lamports = (amount * lamportsPerSol).toInt();
      final signature = await _client.requestAirdrop(
        address: Ed25519HDPublicKey.fromBase58(address),
        lamports: lamports,
      );
      return signature;
    } catch (e) {
      logError('Error requesting airdrop: $e');
      return null;
    }
  }

  // Simulate transaction
  Future<Map<String, dynamic>> simulateTransaction(List<int> transactionBytes,
      {List<String>? inspectAddresses}) async {
    try {
      // Encode transaction as base64
      final base64Tx = base64Encode(transactionBytes);
      final rpcEndpoint = useDevnet ? devnetRpc : mainnetRpc;

      final config = {
        'encoding': 'base64',
        'preflightCommitment': "processed",
        'commitment': 'processed',
        'maxRetries': 3,
      };

      if (inspectAddresses != null) {
        config['accounts'] = {
          'encoding': 'jsonParsed',
          'addresses': inspectAddresses
        };
      }

      // Call simulate transaction RPC
      final response = await _postWithRetry(
        Uri.parse(rpcEndpoint),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'jsonrpc': '2.0',
          'id': 1,
          'method': 'simulateTransaction',
          'params': [base64Tx, config],
        }),
      );

      final data = jsonDecode(response.body);

      if (data['result'] != null && data['result']['value'] != null) {
        final value = data['result']['value'];
        return {
          'success': value['err'] == null,
          'error': value['err']?.toString(),
          'logs': value['logs'],
          'unitsConsumed': value['unitsConsumed'],
          'accounts': value['accounts'], // List of AccountInfo or null
        };
      }

      return {
        'success': false,
        'error': 'Simulation failed',
      };
    } catch (e) {
      logError('Error simulating transaction: $e');
      return {
        'success': false,
        'error': e.toString(),
      };
    }
  }

  // Sign raw message bytes
  Future<List<int>> signMessageBytes({
    required List<int> messageBytes,
    required Ed25519HDKeyPair signer,
  }) async {
    try {
      final signature = await signer.sign(Uint8List.fromList(messageBytes));
      // Ed25519HDKeyPair from solana package returns Signature object which has .bytes property
      return signature.bytes.toList();
    } catch (e) {
      logError('Error signing message bytes: $e');
      rethrow;
    }
  }

  // Sign raw transaction bytes (Legacy or Versioned)
  // Uses JS Bridge to extract message and reconstruct transaction
  Future<List<int>> signTransactionBytes({
    required List<int> transactionBytes,
    required Ed25519HDKeyPair signer,
  }) async {
    try {
      await _initJsBridge();
      final txBase64 = base64Encode(transactionBytes);

      // 1. Extract Message
      final extractResult = await JsService()
          .evaluate('extractMessage', {'transaction': txBase64});
      logDebug('JS Extract Result: $extractResult');
      if (extractResult['error'] != null) {
        throw Exception('JS Extract Error: ${extractResult['error']}');
      }
      final msgBase64 = extractResult['message'];

      // 2. Sign Message
      final msgBytes = base64Decode(msgBase64);
      final sigBytes = await signMessageBytes(
        messageBytes: msgBytes,
        signer: signer,
      );
      final sigBase64 = base64Encode(sigBytes);

      // 3. Add Signature
      final addResult = await JsService().evaluate('addSignature', {
        'transaction': txBase64,
        'signature': sigBase64,
        'publicKey': signer.address,
      });
      if (addResult['error'] != null) {
        throw Exception('JS AddSig Error: ${addResult['error']}');
      }

      return base64Decode(addResult['transaction']);
    } catch (e) {
      logError('Error signing transaction bytes: $e');
      rethrow;
    }
  }

  // Helper for dApp Browser: Sign base64 transaction string
  Future<String> signTransaction(
      String base64Tx, Ed25519HDKeyPair signer) async {
    try {
      final txBytes = base64Decode(base64Tx);
      final signedBytes = await signTransactionBytes(
        transactionBytes: txBytes,
        signer: signer,
      );
      return base64Encode(signedBytes);
    } catch (e) {
      logError('Error in signTransaction helper: $e');
      rethrow;
    }
  }

  // Helper for dApp Browser: Sign base64 encoded message
  Future<String> signMessage(
      String base64Message, Ed25519HDKeyPair signer) async {
    try {
      final messageBytes = base64Decode(base64Message);
      final signatureBytes = await signMessageBytes(
        messageBytes: messageBytes,
        signer: signer,
      );
      return base64Encode(signatureBytes);
    } catch (e) {
      logError('Error in signMessage helper: $e');
      rethrow;
    }
  }

  // Decode Transaction for UI
  Future<Map<String, dynamic>> decodeTransaction(String txBase64) async {
    try {
      await _initJsBridge();
      final result = await JsService()
          .evaluate('decodeTransaction', {'transaction': txBase64});

      if (result['error'] != null) throw Exception(result['error']);
      return Map<String, dynamic>.from(result);
    } catch (e) {
      logError('Error decoding transaction: $e');
      return {'error': e.toString()};
    }
  }

  // Get token decimals
  Future<int> getTokenDecimals(String mint) async {
    try {
      if (mint == 'So11111111111111111111111111111111111111112') return 9;
      final metadata = await getTokenMetadata(mint);
      return int.tryParse(metadata['decimals'] ?? '0') ?? 9;
    } catch (e) {
      logError('Error fetching token decimals: $e');
      return 9; // Default to 9
    }
  }

  // Sign and send a base64 encoded transaction (e.g. from Jupiter)
  Future<String> signAndSendTransaction({
    required String base64Transaction,
    required Ed25519HDKeyPair signer,
  }) async {
    try {
      // Decode base64 transaction
      final txBytes = base64Decode(base64Transaction);

      // Sign the transaction
      final signedTxBytes = await signTransactionBytes(
        transactionBytes: txBytes,
        signer: signer,
      );

      // Encode signed transaction
      final encodedTx = base64Encode(signedTxBytes);

      // Send transaction
      final signature = await _client.rpcClient.sendTransaction(
        encodedTx,
        skipPreflight: true,
        // preflightCommitment: Commitment.processed,
        maxRetries: 3,
      );

      return signature;
    } catch (e) {
      if (e is Exception && e.toString().contains('Rate limit')) rethrow;
      // Try to parse 'Simulation failed' or other specific errors
      String errorMsg = e.toString();
      if (errorMsg.contains('InstructionError')) {
        // e.g. "Exception: Transaction simulation failed: Error processing Instruction 0: custom program error: 0x1"
        if (errorMsg.contains('0x1')) {
          errorMsg = 'Insufficient funds';
        } else if (errorMsg.contains('0x0')) {
          errorMsg = 'Instruction error';
        } else {
          // extract "custom program error: ..."
          final match = RegExp(r'custom program error: (0x[0-9a-fA-F]+)')
              .firstMatch(errorMsg);
          if (match != null) {
            errorMsg = 'Transaction failed (Error ${match.group(1)})';
          } else {
            errorMsg =
                'Transaction failed: ${errorMsg.replaceAll('Exception: ', '')}';
          }
        }
      } else {
        errorMsg = errorMsg.replaceAll('Exception: ', '');
      }
      throw Exception(errorMsg);
    }
  }

  // Get compressed accounts by owner (for private SOL balance)
  Future<List<Map<String, dynamic>>> getCompressedAccountsByOwner(
      String ownerAddress) async {
    if (useDevnet) {
      // Compressed accounts might not be fully supported on standard devnet RPCs
      // or require specific setup. For now, return empty on devnet unless using Helius devnet.
      // If using Helius devnet, this would work.
      // return [];
    }

    try {
      final response = await _postWithRetry(
        Uri.parse(heliusRpc),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({
          'jsonrpc': '2.0',
          'id': 'get-compressed-accounts',
          'method': 'getCompressedAccountsByOwner',
          'params': {
            'owner': ownerAddress,
            // 'limit': 1000, // Optional: limit results
          },
        }),
      );

      if (response.statusCode == 200) {
        final data = jsonDecode(response.body);
        if (data['error'] != null) {
          logError('Error fetching compressed accounts: ${data['error']}');
          return [];
        }

        final result = data['result'];
        if (result != null && result['value'] != null) {
          final items = result['value']['items'] as List;
          return items.cast<Map<String, dynamic>>();
        }
      } else {
        logError(
            'Failed to fetch compressed accounts. Status: ${response.statusCode}');
      }
    } catch (e) {
      logError('Exception fetching compressed accounts: $e');
    }

    return [];
  }

  // Check if JS Bridge is initialized with correct RPC
  bool _jsInitialized = false;
  Future<void>? _initFuture;

  Future<void> _initJsBridge() async {
    logDebug('Initializing JS Bridge..._jsInitialized: $_jsInitialized');
    if (_jsInitialized) return;

    // Join existing in-flight init request
    if (_initFuture != null) {
      logDebug('Joining in-flight JS init...');
      await _initFuture;
      return;
    }

    _initFuture = _performInitJsBridge();

    try {
      await _initFuture;
    } finally {
      _initFuture = null;
    }
  }

  Future<void> _performInitJsBridge() async {
    final rpcUrl = EnvConfig.heliusRpc;

    logDebug('RPC URL: $rpcUrl');

    // Use Helius for both standard and compression RPC as it supports both well
    final result = await JsService().evaluate('init', {
      'rpcUrl': rpcUrl,
      'compressionRpcUrl': rpcUrl,
    });

    logDebug('JS Init Result!');
    logDebug('$result');

    if (result['error'] != null) {
      throw Exception("JS Init Failed: ${result['error']}");
    }
    _jsInitialized = true;
  }

  // Move token balance between public and private flows
  // Implements functionality similar to Light Protocol's compress/decompress
  // Corresponds to 'nullify' (Shield) and 'reveal' (Unshield) in the dApp
  Future<String> moveTokenBalance({
    required String walletAddress,
    required String tokenMint,
    required double amount,
    required int decimals,
    required bool
        toPrivate, // true = Public to Private (Shield), false = Private to Public (Unshield)
    required Ed25519HDKeyPair signer,
    String? recipient,
    bool isGasless = false, // Add gasless parameter
  }) async {
    logDebug(
        '----------------------------------------------------------------');
    logDebug('MOVING TOKEN BALANCE');
    logDebug('Wallet: $walletAddress');
    logDebug('Token: $tokenMint');
    logDebug('Amount: $amount');
    logDebug('Gasless: $isGasless');
    logDebug(
        'Direction: ${toPrivate ? "Public -> Private (Shield)" : "Private -> Public (Unshield)"}');
    logDebug(
        '----------------------------------------------------------------');

    try {
      if (toPrivate) {
        return await _shieldAsset(
            walletAddress, tokenMint, amount, signer, recipient);
      } else {
        return await _unshieldAsset(walletAddress, tokenMint, amount, decimals,
            signer, isGasless, recipient);
      }
    } catch (e) {
      logError('Error moving token balance: $e');
      rethrow;
    }
  }

  // Shield Assets (Nullify)
  // Public -> Private
  Future<String> _shieldAsset(
    String walletAddress,
    String tokenMint,
    double amount,
    Ed25519HDKeyPair signer,
    String? recipient,
  ) async {
    return _executeWithRetryStrategy<String>(
      actionName: 'Shield Asset',
      prep: () async {
        logDebug('Starting Shield (Nullify) Prep...');
        await _initJsBridge();
        final decimals = await getTokenDecimals(tokenMint);
        final int atomicAmount = (amount * pow(10, decimals)).floor();

        // 1. Build
        final buildResult = await JsService().evaluate('buildShieldTx', {
          'walletAddress': walletAddress,
          'tokenMint': tokenMint,
          'amount': atomicAmount.toString(),
          'recipient': recipient,
        }).timeout(const Duration(seconds: 30));

        if (buildResult['error'] != null) {
          String errMsg = buildResult['error'].toString();
          if (errMsg.startsWith('Error: ')) errMsg = errMsg.substring(7);
          throw Exception(errMsg);
        }
        final String msgBase64 = buildResult['message'];

        // 2. Sign
        final msgBytes = base64Decode(msgBase64);
        final signatureBytes = await signMessageBytes(
          messageBytes: msgBytes,
          signer: signer,
        );
        final signatureBase64 = base64Encode(signatureBytes);

        return {'msg': msgBase64, 'sig': signatureBase64};
      },
      submit: (context) async {
        final data = context as Map;
        logDebug('Broadcasting shield transaction...');
        final broadcastResult =
            await JsService().evaluate('createAndBroadcast', {
          'messages': [data['msg']],
          'signatures': [data['sig']]
        });

        if (broadcastResult['error'] != null) {
          String errMsg = broadcastResult['error'].toString();
          if (errMsg.startsWith('Error: ')) errMsg = errMsg.substring(7);
          throw Exception(errMsg);
        }
        final signatures = broadcastResult['signatures'] as List;
        return signatures.isNotEmpty
            ? signatures[0].toString()
            : 'shield_success';
      },
    );
  }

  // Unshield Assets (Reveal)
  // Private -> Public
  Future<String> _unshieldAsset(
    String walletAddress,
    String tokenMint,
    double amount,
    int decimals,
    Ed25519HDKeyPair signer,
    bool isGasless,
    String? recipient,
  ) async {
    return _executeWithRetryStrategy<String>(
      actionName: 'Unshield (Reveal)',
      prep: () async {
        logDebug('Starting Unshield Prep...');
        final List<String> signaturesBase64 = [];
        if (tokenMint != 'So11111111111111111111111111111111111111112') {
          await _initJsBridge();
          final decimals =
              (tokenMint == 'So11111111111111111111111111111111111111112')
                  ? 9
                  : await getTokenDecimals(tokenMint);
          final int atomicAmount = (amount * pow(10, decimals)).floor();

          // 1. Build
          final buildResult = await JsService().evaluate('buildRevealTxs', {
            'publicKey': walletAddress,
            'mintAddress': tokenMint,
            'amount': atomicAmount.toString(),
            'recipient': recipient,
          });

          logDebug('$buildResult');

          if (buildResult['error'] != null) {
            String errMsg = buildResult['error'].toString();
            if (errMsg.startsWith('Error: ')) errMsg = errMsg.substring(7);
            throw Exception(errMsg);
          }

          final List<dynamic> messagesBase64 = buildResult['messages'];

          for (String msgBase64 in messagesBase64) {
            final msgBytes = base64Decode(msgBase64);
            final signatureBytes = await signMessageBytes(
              messageBytes: msgBytes,
              signer: signer,
            );
            signaturesBase64.add(base64Encode(signatureBytes));
          }
          return {'msgs': messagesBase64, 'sigs': signaturesBase64};
        }

        logDebug("signing");
        logDebug(json.encode({
          'selectedToken': {
            'mint': tokenMint,
            'owner': walletAddress,
            'decimals': decimals
          },
          'amount': amount,
          'publicKey': walletAddress,
        }));

        // 2. Sign
        final gaslessTxs = await _httpClient.post(
          Uri.parse('$apiBaseUrl/reveal'),
          headers: {'Content-Type': 'application/json'},
          body: json.encode({
            'selectedToken': {
              'mint': tokenMint,
              'owner': walletAddress,
              'decimals': decimals
            },
            'amount': amount,
            'publicKey': walletAddress,
            'destination': recipient ?? walletAddress,
          }),
        );

        final body = json.decode(gaslessTxs.body);
        logDebug('$body');
        final messagesBase64 = body['unsignedTxs'];
        for (final tx in messagesBase64) {
          final unsignedTxBytes = base64Decode(tx);
          final signatureBytes = await signTransactionBytes(
            transactionBytes: unsignedTxBytes,
            signer: signer,
          );
          signaturesBase64.add(base64Encode(signatureBytes));
        }

        return {'msgs': messagesBase64, 'sigs': signaturesBase64};
      },
      submit: (context) async {
        final data = context as Map;
        logDebug('Broadcasting reveal transactions...');
        if (tokenMint != 'So11111111111111111111111111111111111111112') {
          final broadcastResult = await JsService().evaluate(
              'createAndBroadcast',
              {'messages': data['msgs'], 'signatures': data['sigs']});

          if (broadcastResult['error'] != null) {
            String errMsg = broadcastResult['error'].toString();
            if (errMsg.startsWith('Error: ')) errMsg = errMsg.substring(7);
            throw Exception(errMsg);
          }
          final signatures = broadcastResult['signatures'] as List;
          return signatures.isNotEmpty
              ? signatures.last.toString()
              : 'unshield_success';
        }
        final gaslessExecution =
            await _httpClient.post(Uri.parse('$apiBaseUrl/gasless/reveal'),
                headers: {'Content-Type': 'application/json'},
                body: json.encode({
                  'signedTransactions': data['sigs'],
                }));
        logDebug(gaslessExecution.body);
        if (!json.decode(gaslessExecution.body)['success']) {
          logError('Failed to execute gasless reveal');
          logError('${json.decode(gaslessExecution.body)['error']}');
          throw Exception('Failed to execute gasless reveal');
        }
        return 'unshield_success';
      },
    );
  }

  Future<String> executePrivateTransfer({
    required String privateKey,
    required String recipient,
    required String mint,
    required double amount,
    required int decimals,
  }) async {
    if (amount <= 0) {
      return 'private_transfer_submitted';
    }
    return _executeWithRetryStrategy<String>(
      actionName: 'Private Transfer',
      prep: () async {
        final keyPair = await Ed25519HDKeyPair.fromPrivateKeyBytes(
            privateKey: base58decode(privateKey));
        final publicKey = keyPair.address;
        final amountInt = (amount * pow(10, decimals)).floor();
        final amountStr = amountInt.toString();

        if (amountStr == '' || int.parse(amountStr) == 0) {
          return 'private_transfer_submitted';
        }

        logDebug(
            'Preparing private transfer $amount ($amountStr) to $recipient');
        final buildResult = await JsService().buildPrivateTransferTxs(
          publicKey: publicKey,
          amount: amountStr,
          mintAddress: mint,
          recipientAddress: recipient,
          decimals: decimals,
        );

        if (buildResult.containsKey('error')) {
          throw Exception(
              'Failed to build transfer txs: ${buildResult['error']}');
        }

        final messages = List<String>.from(buildResult['messages']);
        final signedTxs = <String>[];
        for (final txBase64 in messages) {
          final msgRes = await JsService()
              .evaluate('extractMessage', {'transaction': txBase64});
          if (msgRes is Map && msgRes.containsKey('error')) {
            throw Exception(msgRes['error']);
          }
          final messageBytes = base64Decode(msgRes['message']);
          final signature = await keyPair.sign(messageBytes);
          final signatureBase64 = base64Encode(signature.bytes);
          final signedRes = await JsService().evaluate('addSignature', {
            'transaction': txBase64,
            'signature': signatureBase64,
            'publicKey': publicKey
          });
          if (signedRes is Map && signedRes.containsKey('error')) {
            throw Exception(signedRes['error']);
          }
          signedTxs.add(signedRes['transaction']);
        }
        return {'signedTxs': signedTxs};
      },
      submit: (context) async {
        final data = context as Map;
        final signedTxs = data['signedTxs'] as List<String>;
        logDebug('Submitting bundle of ${signedTxs.length} transactions...');
        final response = await _httpClient.post(
          Uri.parse('$apiBaseUrl/jito/bundle'),
          body: jsonEncode({'transactions': signedTxs}),
          headers: {'Content-Type': 'application/json'},
        );

        if (response.statusCode != 200) {
          throw Exception(
              'Transfer API failed: ${response.statusCode} - ${response.body}');
        }
        final body = jsonDecode(response.body);
        if (body['success'] != true) {
          throw Exception(
              'Transfer failed: ${body['error'] ?? 'Unknown error'}');
        }
        return body['bundleId'] ?? 'private_transfer_submitted';
      },
    );
  }

  Future<double> executePrivateSwap({
    required String privateKey,
    required String fromMint,
    required String toMint,
    required double amount,
    required int fromDecimals,
    required int toDecimals,
    required String fromSymbol,
    required String toSymbol,
    double? expectedOutputAmount,
    int slippageBps = 500,
  }) async {
    return _executeWithRetryStrategy<double>(
      actionName: 'Private Swap',
      prep: () async {
        final keyPair = await Ed25519HDKeyPair.fromPrivateKeyBytes(
            privateKey: base58decode(privateKey));
        final publicKey = keyPair.address;
        final amountInt = (amount * pow(10, fromDecimals)).floor();
        final amountStr = amountInt.toString();

        logDebug(
            'Preparing private swap of $amount $fromSymbol ($amountStr units) to $toSymbol');
        final buildResult = await JsService().buildPrivateSwapTxs(
          publicKey: publicKey,
          amount: amountStr,
          mintAddress: fromMint,
          decimals: fromDecimals,
        );

        if (buildResult.containsKey('error')) {
          throw Exception('Failed to build swap txs: ${buildResult['error']}');
        }

        final messages = List<String>.from(buildResult['messages']);
        final signedTxs = <String>[];
        for (final txBase64 in messages) {
          final msgRes = await JsService()
              .evaluate('extractMessage', {'transaction': txBase64});
          if (msgRes is Map && msgRes.containsKey('error')) {
            throw Exception(msgRes['error']);
          }
          final messageBytes = base64Decode(msgRes['message']);
          final signature = await keyPair.sign(messageBytes);
          final signatureBase64 = base64Encode(signature.bytes);
          final signedRes = await JsService().evaluate('addSignature', {
            'transaction': txBase64,
            'signature': signatureBase64,
            'publicKey': publicKey
          });
          if (signedRes is Map && signedRes.containsKey('error')) {
            throw Exception(signedRes['error']);
          }
          signedTxs.add(signedRes['transaction']);
        }

        final payload = {
          'signedTransferTxs': signedTxs,
          'isSplitTransaction': true,
          'fromToken': fromMint,
          'toToken': toMint,
          'amount': amount.toString(),
          'amountValue': amountInt,
          'userPublicKey': publicKey,
          'slippage': slippageBps,
          'fromTokenSymbol': fromSymbol,
          'fromTokenDecimals': fromDecimals,
          'toTokenSymbol': toSymbol,
          'toTokenDecimals': toDecimals,
          'recipient': publicKey,
        };
        if (expectedOutputAmount != null) {
          payload['expectedOutputAmount'] = expectedOutputAmount;
        }
        return payload;
      },
      submit: (context) async {
        final payload = context as Map;
        logDebug('Submitting swap execution...');
        final response = await _httpClient.post(
          Uri.parse('$apiBaseUrl/execute/'),
          body: jsonEncode(payload),
          headers: {'Content-Type': 'application/json'},
        );

        logDebug('Swap execution response: ${response.body}');

        // Parse Response
        if (response.statusCode != 200) {
          try {
            final err = jsonDecode(response.body);
            throw Exception(
                'Swap API failed: ${err['error'] ?? response.body}');
          } catch (_) {
            throw Exception(
                'Swap API failed: ${response.statusCode} - ${response.body}');
          }
        }

        final body = jsonDecode(response.body);
        // Correctly handle response where swapId implies success
        if (body['success'] != true && body['swapId'] == null) {
          throw Exception('Swap failed: ${body['error'] ?? 'Unknown error'}');
        }

        final swapId = body['swapId'];
        if (swapId == null) {
          throw Exception('Swap failed: No swapId returned');
        }
        logDebug('Swap initiated. ID: $swapId. Polling status...');

        // Poll Status
        int consecutiveErrors = 0;
        const maxErrors = 5;
        bool completed = false;

        final startTime = DateTime.now();
        double outputAmount = 0;
        while (!completed) {
          if (DateTime.now().difference(startTime).inSeconds > 30) {
            throw Exception('Swap status check timed out after 30 seconds');
          }
          await Future.delayed(const Duration(milliseconds: 1200));

          try {
            final statusRes =
                await _httpClient.get(Uri.parse('$apiBaseUrl/status/$swapId/'));
            if (statusRes.statusCode == 200) {
              final statusData = jsonDecode(statusRes.body);
              final status = statusData['status'];

              if (status == 'completed') {
                completed = true;
                outputAmount = double.parse(statusData['outputAmount']);
                logDebug('Swap Completed Successfully!');
                break;
              } else if (status == 'failed' ||
                  status == 'failed_with_recovery' ||
                  status == 'failed_no_recovery') {
                throw Exception(
                    'Swap failed: ${statusData['error'] ?? 'Unknown error'}');
              } else {
                consecutiveErrors = 0;
              }
            } else {
              logError('Status check failed: ${statusRes.statusCode}');
              consecutiveErrors++;
            }
          } catch (e) {
            logError('Error polling status: $e');
            consecutiveErrors++;
            if (e.toString().contains('Swap failed:')) rethrow;
          }

          if (consecutiveErrors >= maxErrors) {
            throw Exception('Swap status check failed too many times');
          }
        }
        return (outputAmount / pow(10, toDecimals)).toDouble();
      },
    );
  }

  // [NEW] Get Transactions using Helius getTransactionsForAddress RPC
  // Returns List<TransactionInfo> and paginationToken
  // [NEW] Get Transactions using Helius Enhanced Transactions API
  // Returns List<TransactionInfo> directly
  Future<List<TransactionInfo>> getEnhancedTransactions({
    required String address,
    int limit = 100,
    String? beforeSignature,
    String? type,
  }) async {
    try {
      if (useDevnet) {
        // Fallback or use Devnet RPC if Enhanced API not supported on Devnet?
        // Helius Enhanced API supports Devnet (retention 2 weeks).
        // URL format: https://api-devnet.helius-rpc.com/v0/addresses/...
      }

      final baseUrl = useDevnet
          ? 'https://api-devnet.helius-rpc.com'
          : 'https://api-mainnet.helius-rpc.com';

      var url =
          '$baseUrl/v0/addresses/$address/transactions?api-key=${EnvConfig.heliusApiKey}';

      // Add parameters
      url += '&limit=$limit';
      if (beforeSignature != null) {
        url += '&before-signature=$beforeSignature';
      }
      if (type != null) {
        url += '&type=$type';
      }

      logDebug('Fetching enhanced txs: $url');

      final response = await _getWithRetry(Uri.parse(url))
          .timeout(const Duration(seconds: 15));

      if (response.statusCode != 200) {
        logError(
            'Helius Enhanced API error: ${response.statusCode} - ${response.body}');
        return [];
      }

      final List<dynamic> data = jsonDecode(response.body);
      final List<TransactionInfo> transactions = [];

      for (var rawTx in data) {
        try {
          transactions.add(TransactionInfo.fromEnhanced(rawTx));
        } catch (e) {
          logError('Error parsing enhanced transaction: $e');
        }
      }

      return transactions;
    } catch (e) {
      logError('Error in getEnhancedTransactions: $e');
      return [];
    }
  }

  // ============================================================
  // Helius Wallet API (Beta) - Clean single-call endpoints
  // ============================================================

  /// Fetch all token balances with USD values, metadata, and logos.
  /// Returns the raw JSON response with 'balances', 'totalUsdValue', 'pagination'.
  Future<Map<String, dynamic>> getWalletApiBalances(
    String address, {
    int page = 1,
    int limit = 100,
    bool showNative = true,
    bool showZeroBalance = false,
  }) async {
    try {
      final url =
          '$heliusWalletApi/$address/balances?api-key=${EnvConfig.heliusApiKey}'
          '&page=$page&limit=$limit'
          '&showNative=$showNative&showZeroBalance=$showZeroBalance';

      logDebug('Fetching wallet API balances page $page: $url');

      final response = await _getWithRetry(Uri.parse(url))
          .timeout(const Duration(seconds: 15));

      if (response.statusCode != 200) {
        logError(
            'Wallet API balances error: ${response.statusCode} - ${response.body}');
        return {
          'balances': [],
          'totalUsdValue': 0.0,
          'pagination': {'page': page, 'limit': limit, 'hasMore': false}
        };
      }

      return jsonDecode(response.body) as Map<String, dynamic>;
    } catch (e) {
      logError('Error in getWalletApiBalances: $e');
      return {
        'balances': [],
        'totalUsdValue': 0.0,
        'pagination': {'page': page, 'limit': limit, 'hasMore': false}
      };
    }
  }

  /// Fetch parsed transaction history with balance changes per transaction.
  /// Returns the raw JSON response with 'data' and 'pagination'.
  Future<Map<String, dynamic>> getWalletApiHistory(
    String address, {
    int limit = 100,
    String? before,
    String? type,
    String tokenAccounts = 'balanceChanged',
  }) async {
    try {
      var url =
          '$heliusWalletApi/$address/history?api-key=${EnvConfig.heliusApiKey}'
          '&limit=$limit&tokenAccounts=$tokenAccounts';

      if (before != null) url += '&before=$before';
      if (type != null) url += '&type=$type';

      logDebug('Fetching wallet API history: $url');

      final response = await _getWithRetry(Uri.parse(url))
          .timeout(const Duration(seconds: 20));

      if (response.statusCode != 200) {
        logError(
            'Wallet API history error: ${response.statusCode} - ${response.body}');
        return {
          'data': [],
          'pagination': {'hasMore': false}
        };
      }

      return jsonDecode(response.body) as Map<String, dynamic>;
    } catch (e) {
      logError('Error in getWalletApiHistory: $e');
      return {
        'data': [],
        'pagination': {'hasMore': false}
      };
    }
  }
}

// Data models
class TokenAccount {
  final String mint;
  final double amount;
  final int decimals;
  final bool isCompressed;

  TokenAccount({
    required this.mint,
    required this.amount,
    required this.decimals,
    this.isCompressed = false,
  });
}

class TransactionInfo {
  final String signature;
  final DateTime? timestamp;
  final String status;
  final int slot;
  final String type; // 'SWAP', 'TRANSFER', 'NFT_SALE', etc.
  final String description; // Human readable description
  final String source; // 'SYSTEM_PROGRAM', 'JUPITER', 'WALLET_API', etc.
  final double? fee; // in SOL
  final double? amount; // Primary amount changed (inferred)
  final String? tokenSymbol; // Primary token symbol (inferred)
  final String? otherAddress;
  final Map<String, dynamic>? rawData;
  final List<Map<String, dynamic>>?
      balanceChanges; // From Wallet API: [{mint, amount, decimals}]

  TransactionInfo({
    required this.signature,
    this.timestamp,
    required this.status,
    required this.slot,
    required this.type,
    required this.description,
    required this.source,
    this.fee,
    this.amount,
    this.tokenSymbol,
    this.otherAddress,
    this.rawData,
    this.balanceChanges,
  });

  Map<String, dynamic> toJson() {
    return {
      'signature': signature,
      'timestamp': timestamp?.toIso8601String(),
      'status': status,
      'slot': slot,
      'type': type,
      'description': description,
      'source': source,
      'fee': fee,
      'amount': amount,
      'tokenSymbol': tokenSymbol,
      'otherAddress': otherAddress,
      'rawData': rawData != null ? jsonEncode(rawData) : null,
      'balanceChanges':
          balanceChanges != null ? jsonEncode(balanceChanges) : null,
    };
  }

  factory TransactionInfo.fromJson(Map<String, dynamic> json) {
    List<Map<String, dynamic>>? balanceChanges;
    if (json['balanceChanges'] != null) {
      try {
        final decoded = json['balanceChanges'] is String
            ? jsonDecode(json['balanceChanges'])
            : json['balanceChanges'];
        balanceChanges =
            (decoded as List).map((c) => Map<String, dynamic>.from(c)).toList();
      } catch (_) {}
    }

    return TransactionInfo(
      signature: json['signature'],
      timestamp:
          json['timestamp'] != null ? DateTime.parse(json['timestamp']) : null,
      status: json['status'],
      slot: json['slot'] ?? 0,
      type: json['type'] ?? 'UNKNOWN',
      description: json['description'] ?? '',
      source: json['source'] ?? 'UNKNOWN',
      fee: json['fee'] != null ? (json['fee'] as num).toDouble() : null,
      amount:
          json['amount'] != null ? (json['amount'] as num).toDouble() : null,
      tokenSymbol: json['tokenSymbol'],
      otherAddress: json['otherAddress'],
      rawData: json['rawData'] != null ? jsonDecode(json['rawData']) : null,
      balanceChanges: balanceChanges,
    );
  }

  // Parse from Helius Enhanced API response (legacy, kept for compatibility)
  factory TransactionInfo.fromEnhanced(Map<String, dynamic> data) {
    final signature = data['signature'] ?? '';
    final slot = data['slot'] ?? 0;
    final timestamp = data['timestamp']; // Unix timestamp
    final type = data['type'] ?? 'UNKNOWN';
    final description = data['description'] ?? '';
    final source = data['source'] ?? 'UNKNOWN';
    final fee = (data['fee'] ?? 0) / 1000000000.0; // Lamports to SOL

    final status = data['transactionError'] == null ? 'Success' : 'Failed';

    double? netAmount;
    String? symbol;
    String? other;

    if (data['nativeTransfers'] != null &&
        (data['nativeTransfers'] as List).isNotEmpty) {
      final transfer = (data['nativeTransfers'] as List).first;
      netAmount = (transfer['amount'] ?? 0) / 1000000000.0;
      symbol = 'SOL';
    } else if (data['tokenTransfers'] != null &&
        (data['tokenTransfers'] as List).isNotEmpty) {
      final transfer = (data['tokenTransfers'] as List).first;
      netAmount = (transfer['tokenAmount'] ?? 0).toDouble();
      symbol = transfer['tokenSymbol'] ?? 'TOKEN';
    }

    return TransactionInfo(
      signature: signature,
      timestamp: timestamp != null
          ? DateTime.fromMillisecondsSinceEpoch(timestamp * 1000)
          : null,
      status: status,
      slot: slot,
      type: type,
      description: description,
      source: source,
      fee: fee,
      amount: netAmount,
      tokenSymbol: symbol,
      otherAddress: other,
      rawData: data,
    );
  }

  /// Parse from Helius Wallet API /v1/wallet/{wallet}/history response item
  factory TransactionInfo.fromWalletApiHistory(Map<String, dynamic> data) {
    final signature = data['signature'] ?? '';
    final timestamp = data['timestamp']; // Unix timestamp
    final slot = data['slot'] ?? 0;
    final fee = (data['fee'] as num?)?.toDouble(); // Already in SOL
    final error = data['error'];
    final status = error == null ? 'Success' : 'Failed';

    final rawChanges = (data['balanceChanges'] as List?) ?? [];
    final balanceChanges =
        rawChanges.map((c) => Map<String, dynamic>.from(c as Map)).toList();

    // Infer type and primary amount from balance changes
    String type = data['type']?.toString() ?? 'UNKNOWN';
    double? amount;
    String? tokenSymbol;
    String description = data['description']?.toString() ?? '';

    // Filter out dust for type inference
    final meaningful = balanceChanges
        .where((c) => ((c['amount'] as num?) ?? 0).abs() > 0.000001)
        .toList();

    if (type == 'UNKNOWN' && meaningful.isNotEmpty) {
      final positives = meaningful.where((c) => (c['amount'] as num) > 0);
      final negatives = meaningful.where((c) => (c['amount'] as num) < 0);

      if (positives.isNotEmpty && negatives.isNotEmpty) {
        type = 'SWAP';
        // Show the received (positive) token as the primary
        final received = positives.first;
        amount = (received['amount'] as num).toDouble();
        final mint = received['mint']?.toString() ?? '';
        tokenSymbol = (mint == 'SOL' ||
                mint == 'So11111111111111111111111111111111111111112')
            ? 'SOL'
            : null;
      } else if (positives.isNotEmpty) {
        type = 'RECEIVED';
        final received = positives.first;
        amount = (received['amount'] as num).toDouble();
        final mint = received['mint']?.toString() ?? '';
        tokenSymbol = (mint == 'SOL' ||
                mint == 'So11111111111111111111111111111111111111112')
            ? 'SOL'
            : null;
      } else if (negatives.isNotEmpty) {
        type = 'SENT';
        final sent = negatives.first;
        amount = (sent['amount'] as num).abs().toDouble();
        final mint = sent['mint']?.toString() ?? '';
        tokenSymbol = (mint == 'SOL' ||
                mint == 'So11111111111111111111111111111111111111112')
            ? 'SOL'
            : null;
      }
    }

    return TransactionInfo(
      signature: signature,
      timestamp: timestamp != null
          ? DateTime.fromMillisecondsSinceEpoch(timestamp * 1000)
          : null,
      status: status,
      slot: slot,
      type: type,
      description: description,
      source: 'WALLET_API',
      fee: fee,
      amount: amount,
      tokenSymbol: tokenSymbol,
      rawData: data,
      balanceChanges: balanceChanges,
    );
  }

  // Sign Transaction (for Browser Injection)
  Future<String> signTransaction(
      String base64Tx, Ed25519HDKeyPair signer) async {
    try {
      final txBytes = base64Decode(base64Tx);

      // Attempt to parse as SignedTx
      // Note: Phantom sends a serialized transaction which corresponds to SignedTx in the solana package
      SignedTx signedTx;
      try {
        signedTx = SignedTx.fromBytes(txBytes);
      } catch (e) {
        // Fallback: If it's not a valid SignedTx, we can't easily sign it blindly.
        // But some implementations might just send the Message bytes?
        // Let's assume strict SignedTx format for now to avoid invalid signatures.
        logError('Failed to parse SignedTx: $e');
        rethrow;
      }

      final compiledMessage = signedTx.compiledMessage;

      // Check if we are a signer
      final signerPubkey = signer.publicKey.toBase58();
      final accountKeys = compiledMessage.accountKeys;
      final numSigners = compiledMessage.header.numRequiredSignatures;
      int myIndex = -1;

      for (int i = 0; i < numSigners; i++) {
        if (accountKeys[i].toBase58() == signerPubkey) {
          myIndex = i;
          break;
        }
      }

      if (myIndex == -1) {
        throw Exception(
            'Active wallet is not a required signer for this transaction');
      }

      // Sign the compiled message
      // Note: We sign the bytes of the compiled message
      final signature = await signer.sign(compiledMessage.toByteArray());

      // Prepare signatures list
      // We must preserve existing signatures if any, or initialize
      List<Signature> signatures = List.from(signedTx.signatures);

      // Ensure lists are correct size matching numSigners
      // SignedTx.fromBytes should have handled this, but just in case
      if (signatures.length != numSigners) {
        // If mismatch, we might need to resize, but usually SignedTx ensures consistency
        // or we have a malformed tx.
        // Resize logic if strictly needed, but let's trust fromBytes or existing content
        // However, if we are adding a signature where there was a dummy one:
        if (signatures.length < numSigners) {
          final diff = numSigners - signatures.length;
          signatures.addAll(List.generate(
              diff,
              (_) => Signature(List.filled(64, 0),
                  publicKey: Ed25519HDPublicKey(List.filled(32, 0)))));
        }
      }

      // Update our signature
      signatures[myIndex] =
          Signature(signature.bytes, publicKey: signer.publicKey);

      final newSignedTx = SignedTx(
        signatures: signatures,
        compiledMessage: compiledMessage,
      );

      return base64Encode(newSignedTx.toByteArray().toList());
    } catch (e) {
      logError("[SolanaService] signTransaction error: $e");
      rethrow;
    }
  }

  // Sign Message (for Browser Injection)
  Future<String> signMessage(
      String base64Message, Ed25519HDKeyPair signer) async {
    try {
      final messageBytes = base64Decode(base64Message);
      final signature = await signer.sign(messageBytes);
      // signature.bytes is List<int>
      return base64Encode(signature.bytes);
    } catch (e) {
      logError("[SolanaService] signMessage error: $e");
      rethrow;
    }
  }
}

extension SolanaServiceExtensions on SolanaService {
  /// Confirms a transaction using HTTP polling with exponential backoff.
  /// Requires at least 'confirmed' status for reliability.
  Future<bool> confirmTransaction(String signature,
      {Duration timeout = const Duration(seconds: 30)}) async {
    logDebug('Confirming transaction: $signature');
    final rpcUrl =
        useDevnet ? SolanaService.devnetRpc : SolanaService.mainnetRpc;
    final deadline = DateTime.now().add(timeout);
    int delayMs = 400; // start fast, back off

    while (DateTime.now().isBefore(deadline)) {
      try {
        final response = await _httpClient
            .post(
              Uri.parse(rpcUrl),
              headers: {'Content-Type': 'application/json'},
              body: jsonEncode({
                'jsonrpc': '2.0',
                'id': 1,
                'method': 'getSignatureStatuses',
                'params': [
                  [signature],
                  {'searchTransactionHistory': false}
                ]
              }),
            )
            .timeout(const Duration(seconds: 5));

        final data = jsonDecode(response.body);
        if (data['result'] != null && data['result']['value'] != null) {
          final statuses = data['result']['value'] as List;
          if (statuses.isNotEmpty && statuses[0] != null) {
            final status = statuses[0]['confirmationStatus'];
            if (status == 'confirmed' || status == 'finalized') {
              logDebug('Transaction $status: $signature');
              return true;
            }
            // 'processed' — keep polling, not yet reliable
          }
        }
      } catch (e) {
        logError('Confirmation poll error: $e');
      }
      await Future.delayed(Duration(milliseconds: delayMs));
      delayMs = (delayMs * 1.5).toInt().clamp(400, 4000);
    }
    logError('Transaction confirmation timed out: $signature');
    return false;
  }
}
