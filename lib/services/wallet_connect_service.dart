import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:reown_walletkit/reown_walletkit.dart';
import 'package:provider/provider.dart';
import 'package:solana/solana.dart';
import 'package:solana/encoder.dart';
import 'package:solana/base58.dart';
// Added by instruction
import 'app_state_provider.dart';
import 'package:null_wallet/widgets/sign_sheet.dart'; // Changed by instruction
import 'package:null_wallet/widgets/connection_sheet.dart'; // Added by instruction
import '../models/simulation_change.dart';
import '../main.dart';
import '../utils/logger.dart';

class WalletConnectService {
  static final WalletConnectService _instance =
      WalletConnectService._internal();
  factory WalletConnectService() => _instance;
  WalletConnectService._internal();

  late ReownWalletKit _walletKit;
  bool _isInitialized = false;
  final ValueNotifier<List<SessionData>> _activeSessions =
      ValueNotifier<List<SessionData>>([]);
  ValueNotifier<List<SessionData>> get activeSessions => _activeSessions;

  // Constants for Solana Chains
  static const String mainnetChainId =
      'solana:5eykt4UsFv8P8NJdTREpY1vzqKqZKvdp';
  static const String devnetChainId = 'solana:4sGjMW1sUnHzSxGspuhpqLDx6wiyjNtZ';
  static const String testnetChainId =
      'solana:EtWTRABZaYq6iMfeYKouRu166VU2xqa1';
  static const String deprecatedDevnetChainId =
      'solana:8E9rvCKLFQia2Y35HXjjpWzj8weVo44K'; // Sometimes used

  final List<String> _solanaChains = [
    mainnetChainId,
    devnetChainId,
    testnetChainId,
    deprecatedDevnetChainId,
  ];

  Future<void> initialize() async {
    if (_isInitialized) return;

    try {
      _walletKit = await ReownWalletKit.createInstance(
        projectId: 'f15ead67c361b14ea2a3a1a4d8e1e57d',
        metadata: const PairingMetadata(
          name: 'Null Wallet',
          description: 'NullTrace Privacy Wallet',
          url: 'https://nulltrace.app',
          icons: ['https://nulltrace.app/null.gif'],
          redirect: Redirect(
              native: 'nullwallet://',
              universal: 'https://nulltrace.app/wallet',
              linkMode: true),
        ),
      );

      // _walletKit.onSessionRequest.subscribe(_onSessionRequest); // Removed in favor of registerRequestHandler
      _walletKit.onSessionProposal.subscribe(_onSessionProposal);
      _walletKit.onSessionConnect.subscribe(_onSessionUpdate);
      _walletKit.onSessionDelete.subscribe(_onSessionUpdate);
      _walletKit.onSessionExpire.subscribe(_onSessionUpdate);
      _walletKit.onProposalExpire.subscribe(_onSessionUpdate);
      _walletKit.onSessionAuthRequest.subscribe(_onSessionUpdate);
      _walletKit.onSessionPing.subscribe(_onSessionUpdate);
      _walletKit.onSessionProposalError.subscribe(_onSessionUpdate);
      _walletKit.onSessionRequest.subscribe(_onSessionUpdate);

      await _walletKit.init();
      _walletKit.core.pairing.getPairings().forEach((p) {
        logDebug('Exiting pairing: ${p.topic} : ${p.active}');
      });
      _isInitialized = true;
      _updateActiveSessions();
      logDebug("WalletKit Initialized");

      // Process queued registration
      if (_queuedAddress != null) {
        registerSolanaAccount(_queuedAddress!);
        _queuedAddress = null;
      }
    } catch (e) {
      logError("Error initializing WalletKit: $e");
    }
  }

  String? _queuedAddress;

  void registerSolanaAccount(String address) {
    if (!_isInitialized) {
      logDebug(
          "DEBUG: Service not initialized. Queuing registration for: $address");
      _queuedAddress = address;
      return;
    }
    logDebug("DEBUG: Registering Solana Account: $address");

    for (final chainId in _solanaChains) {
      // Register Account
      _walletKit.registerAccount(
        chainId: chainId,
        accountAddress: address,
      );

      // Register Supported Methods with Handlers
      _walletKit.registerRequestHandler(
        chainId: chainId,
        method: 'solana_signMessage',
        handler: _handleSignMessage,
      );
      _walletKit.registerRequestHandler(
        chainId: chainId,
        method: 'solana_signTransaction',
        handler: _handleSignTransaction,
      );
      _walletKit.registerRequestHandler(
        chainId: chainId,
        method: 'solana_signAllTransactions',
        handler: _handleSignAllTransactions,
      );
      _walletKit.registerRequestHandler(
        chainId: chainId,
        method: 'solana_signAndSendTransaction',
        handler: _handleSignAndSendTransaction,
      );
      _walletKit.registerRequestHandler(
        chainId: chainId,
        method: 'solana_requestAccounts', // Often used by legacy dApps
        handler: _handleRequestAccounts,
      );
      _walletKit.registerRequestHandler(
        chainId: chainId,
        method: 'solana_getAccounts', // Often used by legacy dApps
        handler: _handleGetAccounts,
      );

      // Register Events
      _walletKit.registerEventEmitter(
        chainId: chainId,
        event: 'chainChanged',
      );
      _walletKit.registerEventEmitter(
        chainId: chainId,
        event: 'accountsChanged',
      );
    }
  }

  // --- Handlers ---

  Future<void> _handleSignMessage(String topic, dynamic params) async {
    final context = navigatorKey.currentContext;
    if (context == null) return;
    final provider = Provider.of<AppStateProvider>(context, listen: false);

    // Params is usually a list, first item is the message object or string
    // Standard format: { message: "..." } or just the string inside a list?
    // Based on previous code: event.params['message']
    // When using registerRequestHandler, params is the JSON-RPC params object directly.
    // If sent as positional params: ["encoded_message", ...]
    // If sent as named params: { "message": "encoded_message" }

    // Safety check for invalid params
    dynamic message;
    if (params is List && params.isNotEmpty) {
      // It could be positional
      message = params.first;
    } else if (params is Map) {
      message = params['message'];
    }

    if (message == null) {
      throw Errors.getSdkError(Errors.MALFORMED_REQUEST_PARAMS).toSignError();
    }

    // We need to find the session to get the ID?
    // registerRequestHandler handles the response logic internally IF we return the result?
    // Wait, the documentation says:
    // "Either you use onSessionRequest event subscription or your methods handlers configured with registerRequestHandler"
    // AND the example shows the handler returning `_walletKit.respondSessionRequest`.
    // We need the request ID.

    // To get the request ID in the handler, we might need to look at pending requests?
    // The example code:
    // "final SessionRequest pendingRequest = _walletKit.pendingRequests.getAll().last;"
    // This seems brittle if multiple requests come in.
    // However, for mobile wallet usage, sequential requests are typical.

    SessionRequest? pendingRequest;
    try {
      // Find request by topic?
      final requests = _walletKit.pendingRequests.getAll();
      pendingRequest = requests.firstWhere((r) => r.topic == topic);
    } catch (_) {
      // Fallback or maybe it's the last one
      if (_walletKit.pendingRequests.getAll().isNotEmpty) {
        pendingRequest = _walletKit.pendingRequests.getAll().last;
      }
    }

    if (pendingRequest == null) {
      logError("ERROR: Could not find pending request for topic $topic");
      throw Errors.getSdkError(Errors.MALFORMED_REQUEST_PARAMS).toSignError();
    }

    final id = pendingRequest.id;

    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) => SignSheet(
        type: 'Message',
        title: 'Sign Message',
        details: message.toString(),
      ),
    );

    if (confirmed == true) {
      final privateKey = await provider.getActivePrivateKey();
      if (privateKey == null) throw Exception("No active wallet");

      List<int> messageBytes;
      try {
        messageBytes = base58decode(message);
      } catch (_) {
        try {
          messageBytes = base64Decode(message);
        } catch (_) {
          messageBytes = utf8.encode(message);
        }
      }

      final keyBytes = base58decode(privateKey);
      final wallet =
          await Ed25519HDKeyPair.fromPrivateKeyBytes(privateKey: keyBytes);
      final signature = await wallet.sign(messageBytes);
      final signatureString = base58encode(signature.bytes);

      await _walletKit.respondSessionRequest(
        topic: topic,
        response:
            JsonRpcResponse(id: id, result: {'signature': signatureString}),
      );
    } else {
      await _walletKit.respondSessionRequest(
        topic: topic,
        response: JsonRpcResponse(
            id: id,
            error: const JsonRpcError(code: 4001, message: "User rejected")),
      );
    }
  }

  Future<void> _handleSignTransaction(String topic, dynamic params) async {
    final context = navigatorKey.currentContext;
    if (context == null) return;
    final provider = Provider.of<AppStateProvider>(context, listen: false);

    dynamic txString;
    if (params is List && params.isNotEmpty) {
      txString = params.first;
    } else if (params is Map) {
      txString = params['transaction'];
    }

    if (txString == null) {
      throw Errors.getSdkError(Errors.MALFORMED_REQUEST_PARAMS).toSignError();
    }

    SessionRequest? pendingRequest;
    try {
      final requests = _walletKit.pendingRequests.getAll();
      pendingRequest = requests.firstWhere((r) => r.topic == topic);
    } catch (_) {
      if (_walletKit.pendingRequests.getAll().isNotEmpty) {
        pendingRequest = _walletKit.pendingRequests.getAll().last;
      }
    }

    if (pendingRequest == null) return; // Should handle error
    final id = pendingRequest.id;

    final analysis = await provider.analyzeTransaction(txString);
    final details = analysis['details'] as String;
    final changes = analysis['changes'] as List<SimulationChange>?;

    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      useRootNavigator: true,
      builder: (context) => SignSheet(
        type: 'Transaction',
        title: 'Sign Transaction',
        details: details,
        changes: changes,
      ),
    );

    if (confirmed == true) {
      final privateKey = await provider.getActivePrivateKey();
      if (privateKey == null) throw Exception("No active wallet");
      final keyBytes = base58decode(privateKey);
      final wallet =
          await Ed25519HDKeyPair.fromPrivateKeyBytes(privateKey: keyBytes);

      final tx = SignedTx.decode(txString);
      final signature = await wallet.sign(tx.compiledMessage.toByteArray());

      final signatureString = base58encode(signature.bytes);

      await _walletKit.respondSessionRequest(
        topic: topic,
        response:
            JsonRpcResponse(id: id, result: {'signature': signatureString}),
      );
    } else {
      await _walletKit.respondSessionRequest(
        topic: topic,
        response: JsonRpcResponse(
            id: id,
            error: const JsonRpcError(code: 4001, message: "User rejected")),
      );
    }
  }

  Future<void> _handleSignAllTransactions(String topic, dynamic params) async {
    final context = navigatorKey.currentContext;
    if (context == null) return;
    final provider = Provider.of<AppStateProvider>(context, listen: false);

    List<String> txStrings = [];
    if (params is Map && params['transactions'] is List) {
      txStrings = (params['transactions'] as List).cast<String>();
    } else if (params is List) {
      // Could be positional list of transactions? rarely used this way
      // Assuming map for now
    }

    SessionRequest? pendingRequest;
    try {
      final requests = _walletKit.pendingRequests.getAll();
      pendingRequest = requests.firstWhere((r) => r.topic == topic);
    } catch (_) {
      if (_walletKit.pendingRequests.getAll().isNotEmpty) {
        pendingRequest = _walletKit.pendingRequests.getAll().last;
      }
    }

    if (pendingRequest == null) return;
    final id = pendingRequest.id;

    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      useRootNavigator: true,
      builder: (context) => SignSheet(
        type: 'Transaction Batch',
        title: 'Sign ${txStrings.length} Transactions',
        details:
            'This request involves signing specific multiple transactions.',
      ),
    );

    if (confirmed == true) {
      final privateKey = await provider.getActivePrivateKey();
      if (privateKey == null) throw Exception("No active wallet");
      final keyBytes = base58decode(privateKey);
      final wallet =
          await Ed25519HDKeyPair.fromPrivateKeyBytes(privateKey: keyBytes);
      final List<String> signedTxStrings = [];

      for (final txString in txStrings) {
        final tx = SignedTx.decode(txString);
        final signature = await wallet.sign(tx.compiledMessage.toByteArray());
        final signedTx = SignedTx(
          compiledMessage: tx.compiledMessage,
          signatures: [signature],
        );
        signedTxStrings.add(signedTx.encode());
      }

      await _walletKit.respondSessionRequest(
        topic: topic,
        response:
            JsonRpcResponse(id: id, result: {'transactions': signedTxStrings}),
      );
    } else {
      await _walletKit.respondSessionRequest(
        topic: topic,
        response: JsonRpcResponse(
            id: id,
            error: const JsonRpcError(code: 4001, message: "User rejected")),
      );
    }
  }

  Future<void> _handleSignAndSendTransaction(
      String topic, dynamic params) async {
    final context = navigatorKey.currentContext;
    if (context == null) return;
    final provider = Provider.of<AppStateProvider>(context, listen: false);

    dynamic txString;
    if (params is List && params.isNotEmpty) {
      txString = params.first;
    } else if (params is Map) {
      txString = params['transaction'];
    }

    if (txString == null) {
      throw Errors.getSdkError(Errors.MALFORMED_REQUEST_PARAMS).toSignError();
    }

    SessionRequest? pendingRequest;
    try {
      final requests = _walletKit.pendingRequests.getAll();
      pendingRequest = requests.firstWhere((r) => r.topic == topic);
    } catch (_) {
      if (_walletKit.pendingRequests.getAll().isNotEmpty) {
        pendingRequest = _walletKit.pendingRequests.getAll().last;
      }
    }

    if (pendingRequest == null) return;
    final id = pendingRequest.id;

    final analysis = await provider.analyzeTransaction(txString);
    final details = analysis['details'] as String;
    final changes = analysis['changes'] as List<SimulationChange>?;
    final success = analysis['success'] as bool;
    final error = analysis['error'] as String?;

    if (!success) {
      await _walletKit.respondSessionRequest(
        topic: topic,
        response: JsonRpcResponse(
            id: id,
            error: JsonRpcError(
                code: 5000, message: error ?? "Transaction failed")),
      );
      return;
    }

    final confirmed = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      useRootNavigator: true,
      builder: (context) => SignSheet(
        type: 'Transaction (Send)',
        title: 'Sign & Send',
        details: details,
        changes: changes,
      ),
    );

    if (confirmed == true) {
      try {
        final privateKey = await provider.getActivePrivateKey();
        if (privateKey == null) throw Exception("No active wallet");
        final keyBytes = base58decode(privateKey);
        final wallet =
            await Ed25519HDKeyPair.fromPrivateKeyBytes(privateKey: keyBytes);

        final tx = SignedTx.decode(txString);
        final signature = await wallet.sign(tx.compiledMessage.toByteArray());

        final signedTx = SignedTx(
          compiledMessage: tx.compiledMessage,
          signatures: [signature],
        );

        // final encodedTx = base64Encode(signedTx.toByteArray().toList());
        final txSignature = await provider.solanaService
            .sendSignedTransactionBytes(signedTx.toByteArray().toList());

        // Log for analytics/history? AppStateProvider monitors via WS, so it should pick it up.

        await _walletKit.respondSessionRequest(
          topic: topic,
          response: JsonRpcResponse(id: id, result: {'signature': txSignature}),
        );
      } catch (e) {
        logError("SignVerifyError: $e");
        await _walletKit.respondSessionRequest(
          topic: topic,
          response: JsonRpcResponse(
              id: id,
              error:
                  JsonRpcError(code: 5000, message: "Transaction failed: $e")),
        );
      }
    } else {
      await _walletKit.respondSessionRequest(
        topic: topic,
        response: JsonRpcResponse(
            id: id,
            error: const JsonRpcError(code: 4001, message: "User rejected")),
      );
    }
  }

  Future<void> _handleRequestAccounts(String topic, dynamic params) async {
    await _respondWithAccounts(topic);
  }

  Future<void> _handleGetAccounts(String topic, dynamic params) async {
    await _respondWithAccounts(topic);
  }

  Future<void> _respondWithAccounts(String topic) async {
    final context = navigatorKey.currentContext;
    if (context == null) return;
    final provider = Provider.of<AppStateProvider>(context, listen: false);
    final address = provider.activeWallet?['publicKey'];

    SessionRequest? pendingRequest;
    try {
      final requests = _walletKit.pendingRequests.getAll();
      pendingRequest = requests.firstWhere((r) => r.topic == topic);
    } catch (_) {
      if (_walletKit.pendingRequests.getAll().isNotEmpty) {
        pendingRequest = _walletKit.pendingRequests.getAll().last;
      }
    }

    if (pendingRequest == null) return;
    final id = pendingRequest.id;

    if (address == null) {
      await _walletKit.respondSessionRequest(
        topic: topic,
        response: JsonRpcResponse(
            id: id,
            error: const JsonRpcError(code: 4001, message: "No active wallet")),
      );
      return;
    }

    await _walletKit.respondSessionRequest(
      topic: topic,
      response: JsonRpcResponse(id: id, result: [address]),
    );
  }

  // --- End Handlers ---

  Future<void> _onSessionUpdate(dynamic args) async {
    logDebug("Session Update Event Received: $args");
    if (args is SessionConnect) {
      final session = args.session;

      // Ensure relay is active before trying to emit events
      await _ensureRelayConnection();

      // Emit events to ensure dApp syncs
      // Wait a bit to ensure Dapp has processed the approval response
      await Future.delayed(const Duration(milliseconds: 250));
      await _emitSessionEvents(session);

      // Retry mechanism to ensure session appears in active sessions list
      // The SDK might take a moment to persist/update the store
      for (int i = 0; i < 5; i++) {
        _updateActiveSessions();
        if (_activeSessions.value.any((s) => s.topic == session.topic)) {
          logDebug("DEBUG: Session found in active list after retry $i");
          break;
        }
        await Future.delayed(const Duration(milliseconds: 500));
      }

      // Fallback: If still not found, we could manually add it, but usually retries work.
      if (!_activeSessions.value.any((s) => s.topic == session.topic)) {
        logDebug("DEBUG: Session still not in active list. Forcing update.");
        _updateActiveSessions();
      }
    } else {
      // For delete/expire, also give it a moment
      await Future.delayed(const Duration(milliseconds: 500));
      _updateActiveSessions();
    }
  }

  Future<void> _emitSessionEvents(SessionData session) async {
    try {
      logDebug("DEBUG: Emitting session events for ${session.topic}");
      final namespace = session.namespaces['solana'];
      if (namespace != null && namespace.accounts.isNotEmpty) {
        // Iterate over all connected accounts in the namespace
        // Since we support multiple chains now, we should emit for all relevant ones
        for (final accountLink in namespace.accounts) {
          // accountLink is solana:chain:address
          final parts = accountLink.split(':');
          if (parts.length >= 3) {
            final chainId = '${parts[0]}:${parts[1]}';
            final address = parts[2];

            logDebug("DEBUG: Emitting for $chainId -> $address");

            await _walletKit.emitSessionEvent(
              topic: session.topic,
              chainId: chainId,
              event: SessionEventParams(name: 'chainChanged', data: chainId),
            );

            await _walletKit.emitSessionEvent(
              topic: session.topic,
              chainId: chainId,
              event:
                  SessionEventParams(name: 'accountsChanged', data: [address]),
            );
          }
        }
      }
    } catch (e) {
      logError("DEBUG: Error emitting session events: $e");
    }
  }

  bool isSessionForAddress(SessionData session, String address) {
    final namespaces = session.namespaces;
    for (final ns in namespaces.values) {
      for (final acc in ns.accounts) {
        if (acc.endsWith(':$address') || acc == address) {
          return true;
        }
      }
    }
    return false;
  }

  void _updateActiveSessions() {
    final sessions = _walletKit.getActiveSessions();
    logDebug("Updating Active Sessions: ${sessions.length} sessions found.");
    _activeSessions.value = List.from(sessions.values);
  }

  Future<void> _ensureRelayConnection() async {
    if (!_walletKit.core.relayClient.isConnected) {
      logDebug("DEBUG: Relay not connected. Attempting to reconnect...");
      await _walletKit.core.relayClient.connect();
      for (int i = 0; i < 5; i++) {
        await Future.delayed(const Duration(milliseconds: 200));
        if (_walletKit.core.relayClient.isConnected) {
          logDebug("DEBUG: Relay Reconnected.");
          return;
        }
      }
      logError("DEBUG: Relay failed to reconnect in time.");
    }
  }

  Future<void> disconnectSession(String topic) async {
    await _ensureRelayConnection();
    logDebug("DEBUG: Disconnecting session: $topic");
    await _walletKit.disconnectSession(
      topic: topic,
      reason: const ReownSignError(code: 6000, message: 'User disconnected'),
    );
    await Future.delayed(const Duration(milliseconds: 500));
    _updateActiveSessions();
    logDebug("DEBUG: Session disconnected locally.");
  }

  Future<void> disconnectSessions(List<String> topics) async {
    if (topics.isEmpty) return;
    await _ensureRelayConnection();
    logDebug("DEBUG: Disconnecting ${topics.length} sessions");

    for (final topic in topics) {
      try {
        await _walletKit.disconnectSession(
          topic: topic,
          reason: Errors.getSdkError(Errors.USER_DISCONNECTED).toSignError(),
        );
      } catch (e) {
        logError("Error disconnecting session $topic: $e");
      }
    }

    await Future.delayed(const Duration(milliseconds: 500));
    _updateActiveSessions();
    logDebug("DEBUG: Sessions disconnected locally.");
  }

  Future<void> pair(Uri uri) async {
    logDebug("Pairing with URI: $uri");
    await _ensureRelayConnection();
    await _walletKit.core.pairing.pair(uri: uri);
  }

  void _onSessionProposal(SessionProposalEvent? event) async {
    if (event == null) return;
    final context = navigatorKey.currentContext;
    if (context == null) return;

    final provider = Provider.of<AppStateProvider>(context, listen: false);
    final address = provider.activeWallet?['publicKey'];
    if (address == null) return;

    var validationStatus = ConnectionValidationStatus.unknown;
    if (event.verifyContext?.validation.scam == true) {
      validationStatus = ConnectionValidationStatus.scam;
    } else if (event.verifyContext?.validation.invalid == true) {
      validationStatus = ConnectionValidationStatus.invalid;
    } else if (event.verifyContext?.validation.valid == true) {
      validationStatus = ConnectionValidationStatus.valid;
    }

    final approved = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      useRootNavigator: true,
      builder: (context) => ConnectionSheet(
        title: event.params.proposer.metadata.name,
        url: event.params.proposer.metadata.url,
        description: event.params.proposer.metadata.description,
        iconUrl: event.params.proposer.metadata.icons.isNotEmpty
            ? event.params.proposer.metadata.icons.first
            : null,
        validationStatus: validationStatus,
      ),
    );

    if (approved == true) {
      logDebug("DEBUG: Session Approved by user");
      logDebug(
          "DEBUG: Generated Namespaces: ${jsonEncode(event.params.generatedNamespaces)}");

      // Use generated namespaces if available (preferred)
      // Since we now register support for all chains, this should populate correctly
      Map<String, Namespace> namespaces =
          event.params.generatedNamespaces ?? {};

      if (namespaces.isEmpty) {
        logDebug("DEBUG: generatedNamespaces empty, constructing manually");
        try {
          event.params.requiredNamespaces.forEach((key, value) {
            final accounts =
                value.chains?.map((c) => '$c:$address').toList() ?? [];
            // Fallback for when chains are empty but we know it's solana
            if (key == 'solana' && accounts.isEmpty) {
              for (var c in _solanaChains) {
                accounts.add('$c:$address');
              }
            }

            namespaces[key] = Namespace(
              accounts: accounts,
              methods: value.methods,
              events: value.events,
            );
          });
        } catch (e) {
          logError("DEBUG: Error processing required namespaces: $e");
        }

        try {
          event.params.optionalNamespaces.forEach((key, value) {
            if (namespaces.containsKey(key)) {
              final existing = namespaces[key]!;
              final newAccounts =
                  value.chains?.map((c) => '$c:$address').toList() ?? [];

              // Add all our supported chains to optional if they match the key
              if (key == 'solana' &&
                  newAccounts.isEmpty &&
                  value.chains == null) {
                for (var c in _solanaChains) {
                  newAccounts.add('$c:$address');
                }
              } else if (key == 'solana' && newAccounts.isNotEmpty) {
                // Even if they requested specific chains, we should add support for the ones we support
                // if they logic allows partials. But strict adherence to optional requests is better safely.
                // Actually, let's just ensure we return what we support.
              }

              final allAccounts =
                  {...existing.accounts, ...newAccounts}.toList();
              final allMethods =
                  {...existing.methods, ...value.methods}.toList();
              final allEvents = {...existing.events, ...value.events}.toList();

              namespaces[key] = Namespace(
                accounts: allAccounts,
                methods: allMethods,
                events: allEvents,
              );
            } else {
              final accounts =
                  value.chains?.map((c) => '$c:$address').toList() ?? [];
              if (key == 'solana' && accounts.isEmpty) {
                // If they ask for solana generally but dont specify chains (unlikely), give all
                for (var c in _solanaChains) {
                  accounts.add('$c:$address');
                }
              }
              // Also, if they asked for specific chains that we support, we are good.

              namespaces[key] = Namespace(
                accounts: accounts,
                methods: value.methods,
                events: value.events,
              );
            }
          });
        } catch (e) {
          logError("DEBUG: Error processing optional namespaces: $e");
        }
      }

      logDebug("DEBUG: Final Constructed Namespaces: $namespaces");

      try {
        await _ensureRelayConnection();
        await _walletKit.approveSession(
          id: event.id,
          namespaces: namespaces,
        );
        await Future.delayed(const Duration(milliseconds: 500));
        logDebug("DEBUG: Session Approval Sent to Relay");
      } catch (e) {
        logError("DEBUG: Error sending session approval: $e");
      }
    } else {
      logDebug("Session Rejected");
      await _ensureRelayConnection();
      await _walletKit.rejectSession(
        id: event.id,
        reason: Errors.getSdkError(Errors.USER_REJECTED).toSignError(),
      );
    }
  }
}
