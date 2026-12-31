import 'dart:convert';
import 'dart:collection';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:solana/solana.dart';
import 'package:solana/base58.dart';
import 'package:solana/encoder.dart';
import '../services/solana_service.dart';
import '../config/theme.dart';
import '../services/app_state_provider.dart';
import '../services/dapp_connection_service.dart';
import '../services/notification_service.dart';
import '../widgets/glass_notification.dart';
import 'package:null_wallet/widgets/connection_sheet.dart';
import '../widgets/glass_container.dart';
import '../widgets/gradient_button.dart';
import '../services/x402_service.dart';
import '../widgets/x402_payment_sheet.dart';
import '../widgets/custom_loader.dart';
import '../models/simulation_change.dart';
import '../widgets/sign_sheet.dart';
import '../services/wallet_connect_service.dart';
import '../utils/logger.dart';

class BrowserTab {
  final String id;
  String url;
  String title;
  InAppWebViewController? controller;
  bool isConnected;
  Uint8List? screenshot; // For tab preview

  BrowserTab({
    required this.id,
    required this.url,
    this.title = 'New Tab',
    this.controller,
    this.isConnected = false,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'url': url,
        'title': title,
      };

  factory BrowserTab.fromJson(Map<String, dynamic> json) => BrowserTab(
        id: json['id'],
        url: json['url'],
        title: json['title'] ?? 'New Tab',
      );
}

class BrowserScreen extends StatefulWidget {
  final String? initialUrl;
  final bool isViewOnly;
  final bool isVisible; // Controls background behavior

  const BrowserScreen(
      {super.key,
      this.initialUrl,
      this.isViewOnly = false,
      this.isVisible = true});

  @override
  State<BrowserScreen> createState() => _BrowserScreenState();
}

class _BrowserScreenState extends State<BrowserScreen> {
  final TextEditingController _urlController = TextEditingController();
  final FocusNode _urlFocusNode = FocusNode();
  final DAppConnectionService _connectionService = DAppConnectionService();
  final X402Service _x402Service = X402Service();

  List<BrowserTab> _tabs = [];
  int _currentTabIndex = 0;
  bool _showTabsView = false;
  bool _isLoading = false;
  double _progress = 0;

  @override
  void initState() {
    super.initState();

    _connectionService.initialize();
    WalletConnectService().initialize();

    if (widget.initialUrl != null && widget.initialUrl!.isNotEmpty) {
      _addNewTab(url: widget.initialUrl!);
    } else {
      _loadState();
    }

    // Check pending nav after frame
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkPendingNavigation();
    });

    _urlFocusNode.addListener(_onUrlFocusChanged);
  }

  bool _isTabActive(BrowserTab tab) {
    if (_tabs.isEmpty) return false;
    return _tabs[_currentTabIndex].id == tab.id;
  }

  static const String _kMobileUA =
      "Mozilla/5.0 (iPhone; CPU iPhone OS 17_2 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.2 Mobile/15E148 Safari/604.1";

  String? _getUserAgentForUrl(String url) {
    if (url.contains("dexscreener.com")) {
      return _kMobileUA;
    }
    // null = use WebView's real default UA. A fake desktop Chrome UA
    // triggers Cloudflare bot detection (JS engine fingerprint mismatch).
    return null;
  }

  final List<Map<String, String>> _suggestedSites = [
    {
      'name': 'NullTrace',
      'url': 'https://nulltrace.app',
      'icon':
          'https://cdn.dexscreener.com/cms/images/4c6a29dcbee0894c60a640c6877bf0733426f61f49e82acdf0d772e5154d8b73?width=800&height=800&quality=90',
      'type': 'network'
    },
    {
      'name': 'Spinning.cat',
      'url': 'https://spinning.cat',
      'icon': 'lib/imgs/spinning_cat.png',
      'type': 'png'
    },
    {
      'name': 'Pump Fun',
      'url': 'https://pump.fun',
      'icon': 'lib/imgs/pump.png',
      'type': 'png'
    },
    {
      'name': 'Bonk Fun',
      'url': 'https://bonk.fun',
      'icon': 'lib/imgs/bonk.png',
      'type': 'png'
    },
    {
      'name': 'Jupiter',
      'url': 'https://jup.ag',
      'icon': 'lib/imgs/jupiter_logo.png',
      'type': 'png'
    },
    {
      'name': 'Sol Incinerator',
      'url': 'https://sol-incinerator.com',
      'icon': 'lib/imgs/sol-incinerator.png',
      'type': 'png'
    },
    {
      'name': 'Solscan',
      'url': 'https://solscan.io',
      'icon': 'lib/imgs/solscan_logo.svg',
      'type': 'svg'
    },
    {
      'name': 'Solana',
      'url': 'https://solana.com',
      'icon': 'lib/imgs/solana_logo.svg',
      'type': 'svg'
    },
  ];

  void _onUrlFocusChanged() {
    setState(() {});
  }

  @override
  void didUpdateWidget(BrowserScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    // If we became visible or just updated, check pending
    if (widget.isVisible) {
      _checkPendingNavigation();
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final provider = Provider.of<AppStateProvider>(context);
    final newPubKey = provider.activeWallet?['publicKey'];

    if (_lastSeenPubKey != null && _lastSeenPubKey != newPubKey) {
      // Wallet changed!
      _updateTabsWallets(newPubKey);
    }
    _lastSeenPubKey = newPubKey;
  }

  String? _lastSeenPubKey;

  Future<void> _updateTabsWallets(String? newPubKey) async {
    debugPrint("[Browser] Updating tabs with new wallet: $newPubKey");

    for (final tab in _tabs) {
      if (tab.controller == null) continue;

      if (newPubKey == null) {
        // Disconnect all
        _disconnectWallet(tab);
      } else {
        // Update connected tabs
        if (tab.isConnected) {
          // Update connection service just in case
          _connectionService.addConnection(DAppConnection(
              url: tab.url,
              name: tab.title,
              connectedAt: DateTime.now(),
              walletAddress: newPubKey));

          if (tab.controller != null) {
            // 1. Remove old scripts
            await tab.controller!.removeAllUserScripts();

            // 2. Add new script with updated wallet info
            final newScriptSource =
                _getWalletProviderScript(tab); // This will pull newPubKey
            await tab.controller!.addUserScript(
                userScript: UserScript(
                    source: newScriptSource,
                    injectionTime: UserScriptInjectionTime.AT_DOCUMENT_START,
                    forMainFrameOnly: true));

            // 3. Reload to apply changes
            tab.controller!.reload();
          }
        }
      }
    }
  }

  void _checkPendingNavigation() {
    final provider = Provider.of<AppStateProvider>(context, listen: false);
    if (provider.pendingBrowserUrl != null) {
      final url = provider.pendingBrowserUrl!;
      provider.clearPendingBrowserUrl();
      if (_tabs.isEmpty) {
        _addNewTab(url: url);
      } else {
        _addNewTab(url: url);
      }
    }
  }

  @override
  void dispose() {
    _urlFocusNode.dispose();
    _urlController.dispose();
    super.dispose();
  }

  Future<void> _loadState() async {
    if (widget.isViewOnly) {
      if (widget.initialUrl != null) {
        _addNewTab(url: widget.initialUrl!, save: false);
      }
      return;
    }

    final prefs = await SharedPreferences.getInstance();
    // Ensure connections are ready
    await _connectionService.initialize();

    final tabsJson = prefs.getString('browser_tabs');
    if (tabsJson != null) {
      final List<dynamic> tabsList = json.decode(tabsJson);
      _tabs = tabsList.map((t) {
        final tab = BrowserTab.fromJson(t);
        tab.isConnected = _connectionService.isConnected(tab.url);
        return tab;
      }).toList();
    }

    _currentTabIndex = prefs.getInt('browser_current_tab') ?? 0;

    if (_tabs.isEmpty) {
      if (widget.initialUrl != null) {
        _addNewTab(url: widget.initialUrl!, save: false);
      } else {
        _addNewTab(save: false);
      }
    } else {
      if (widget.initialUrl != null) {
        _addNewTab(url: widget.initialUrl!, save: true);
      } else {
        if (_currentTabIndex >= _tabs.length) {
          _currentTabIndex = _tabs.length - 1;
        }
        _urlController.text = _tabs[_currentTabIndex].url;
      }
    }
    setState(() {});
  }

  Future<void> _saveState() async {
    if (widget.isViewOnly) return;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
        'browser_tabs', json.encode(_tabs.map((t) => t.toJson()).toList()));
    await prefs.setInt('browser_current_tab', _currentTabIndex);
  }

  // Generate the injected script string
  String _getWalletProviderScript(BrowserTab tab) {
    final activeWallet =
        Provider.of<AppStateProvider>(context, listen: false).activeWallet;
    final isConnected = _connectionService.isConnected(tab.url);
    final publicKey = activeWallet?['publicKey'] ?? '';

    List<int> publicKeyBytes = [];
    if (publicKey.isNotEmpty) {
      try {
        publicKeyBytes = base58decode(publicKey);
      } catch (e) {
        logError('Error decoding public key: $e');
      }
    }
    final publicKeyBytesString = jsonEncode(publicKeyBytes);

    return '''
    (function() {
      if (window.solana && window.solana.isNullWallet) return;
      console.log("[NullWallet] Initializing Phantom-compatible Provider...");

      // 0. Response Listener (Handles calls from Dart)
      window.addEventListener('null_wallet_response', (event) => {
          const data = event.detail;
          console.log("[NullWallet] Received native response", data);
          
          // Helper to decode Base64 to Uint8Array
          const decodeBytes = (b64) => {
              const str = atob(b64);
              const bytes = new Uint8Array(str.length);
              for (let i = 0; i < str.length; i++) {
                  bytes[i] = str.charCodeAt(i);
              }
              return bytes;
          };

          if (data.requestId) {
             // Future: Support concurrent requests map if needed
          }

          // Connect
          if (window.solanaConnectResolve) {
              if (data.approved) window.solanaConnectResolve({ publicKey: window.solana.publicKey });
              else window.solanaConnectReject(new Error(data.error || "User rejected"));
              window.solanaConnectResolve = null;
              window.solanaConnectReject = null;
          }
          
          // Sign Transaction (Single or All)
          if (window.solanaSignTransactionResolve) {
               if (data.approved) {
                   if (data.signedTransaction) {
                       // Single Transaction
                       const bytes = decodeBytes(data.signedTransaction);
                       window.solanaSignTransactionResolve(bytes);
                   } else if (data.signedTransactions) {
                       // All Transactions
                       const txs = data.signedTransactions.map(decodeBytes);
                       window.solanaSignTransactionResolve(txs);
                   }
               } else {
                   window.solanaSignTransactionReject(new Error(data.error || "User rejected"));
               }
               window.solanaSignTransactionResolve = null;
               window.solanaSignTransactionReject = null;
          }

          // Sign Message
          if (window.solanaSignMessageResolve) {
              if (data.approved && data.signature) {
                  const bytes = decodeBytes(data.signature);
                  window.solanaSignMessageResolve({ signature: bytes });
              } else {
                  window.solanaSignMessageReject(new Error(data.error || "User rejected"));
              }
              window.solanaSignMessageResolve = null;
              window.solanaSignMessageReject = null;
          }
      });

      // 1. Basic Event Emitter Polyfill
      class EventEmitter {
        constructor() { this._listeners = {}; }
        on(event, callback) {
          if (!this._listeners[event]) this._listeners[event] = [];
          this._listeners[event].push(callback);
          return this;
        }
        off(event, callback) {
          if (!this._listeners[event]) return this;
          this._listeners[event] = this._listeners[event].filter(cb => cb !== callback);
          return this;
        }
        emit(event, ...args) {
          if (!this._listeners[event]) return false;
          this._listeners[event].forEach(cb => cb(...args));
          return true;
        }
        addListener(event, callback) { return this.on(event, callback); }
        removeListener(event, callback) { return this.off(event, callback); }
      }

      // 2. PublicKey Polyfill
      const publicKeyBase58 = "$publicKey";
      const isConnected = $isConnected;
      const publicKeyBytes = new Uint8Array($publicKeyBytesString);
      
      class PublicKeyPolyfill {
          constructor(value) {
              this._bn = null;
              if (value && value.constructor && value.constructor.name === 'PublicKey') {
                  this._base58 = value.toBase58();
                  this._bytes = value.toBytes();
              } else if (typeof value === 'string') {
                  this._base58 = value;
                  this._bytes = null; 
              } else if (value instanceof Uint8Array) {
                  this._bytes = value;
                  this._base58 = null; 
              } else {
                  this._base58 = publicKeyBase58;
                  this._bytes = publicKeyBytes;
              }
          }
          equals(other) { return other && this.toBase58() === other.toBase58(); }
          toBase58() { return this._base58 || publicKeyBase58; }
          toBytes() { return this._bytes || publicKeyBytes; }
          toBuffer() { return this.toBytes(); }
          toString() { return this.toBase58(); }
          toJSON() { return this.toBase58(); }
          toBase58String() { return this.toBase58(); }
      }
      window.PublicKeyPolyfill = PublicKeyPolyfill;

      // 3. The Provider Object (Legacy window.solana)
      class NullWalletProvider extends EventEmitter {
        constructor() {
            super();
            this.isNullWallet = true;
            this.isPhantom = true; // Masquerade as Phantom
            this.publicKey = isConnected ? new PublicKeyPolyfill() : null;
            this.isConnected = isConnected;
            this.autoApprove = false;
        }

        async connect(options) {
            console.log("[NullWallet] connect called", options);
            if (window.flutter_inappwebview) {
                window.flutter_inappwebview.callHandler('solana_connect');
                return new Promise((resolve, reject) => {
                   window.solanaConnectResolve = resolve;
                   window.solanaConnectReject = reject;
                });
            }
        }

        async disconnect() {
            console.log("[NullWallet] disconnect called");
            if (window.flutter_inappwebview) {
                window.flutter_inappwebview.callHandler('solana_disconnect');
            }
            this.isConnected = false;
            this.publicKey = null;
            this.emit('disconnect');
            return Promise.resolve();
        }

        async signTransaction(transaction) {
             console.log("[NullWallet] signTransaction called");
             let msg = transaction;
             if (transaction && typeof transaction.serialize === 'function') {
                 try {
                    const serialized = transaction.serialize({ verifySignatures: false });
                    let binary = '';
                    const len = serialized.byteLength;
                    for (let i = 0; i < len; i++) {
                        binary += String.fromCharCode(serialized[i]);
                    }
                    msg = btoa(binary);
                 } catch(e) { console.error("Serialization error", e); }
             }
             
             if (window.flutter_inappwebview) {
                window.solanaPendingTransaction = transaction;
                const result = await window.flutter_inappwebview.callHandler('solana_signTransaction', msg);
                
                const signedBytes = result.transaction;
                const signatureBytes = result.signature;
                
                // Monkey-patch result
                const tx = window.solanaPendingTransaction || {};
                tx.serialize = () => new Uint8Array(signedBytes);
                
                // Update Signature in Transaction Object
                if (signatureBytes) {
                     const sigBuffer = new Uint8Array(signatureBytes);
                     if (window.solana.publicKey) {
                         const myPubkey = window.solana.publicKey.toString();
                         console.log("[NullWallet] My PubKey:", myPubkey);
                         
                         // Helper to find signer index
                         const findSignerIndex = (transaction) => {
                             if (transaction.message && transaction.message.staticAccountKeys) {
                                 // Versioned Transaction
                                 const keys = transaction.message.staticAccountKeys;
                                 for(let i=0; i<keys.length; i++) {
                                     if(keys[i].toString() === myPubkey) return i;
                                 }
                             } else if (transaction.signatures && transaction.signatures.length > 0 && transaction.signatures[0].publicKey) {
                                 // Legacy Transaction
                                 for(let i=0; i<transaction.signatures.length; i++) {
                                     if(transaction.signatures[i].publicKey.toString() === myPubkey) return i;
                                 }
                             } else if (transaction.feePayer) {
                                  // Fallback: assume we are fee payer
                                 if (transaction.feePayer.toString() === myPubkey) return 0;
                             }
                             return -1;
                         };

                         const signerIndex = findSignerIndex(tx);
                         console.log("[NullWallet] Found signer index:", signerIndex);

                         if (signerIndex >= 0 && tx.signatures) {
                             if (tx.signatures[signerIndex] && tx.signatures[signerIndex].constructor === Uint8Array) {
                                  // Versioned Transaction (array of bytes)
                                 console.log("[NullWallet] Updating Versioned Transaction signature");
                                 tx.signatures[signerIndex] = sigBuffer;
                             } else if (tx.signatures[signerIndex] && tx.signatures[signerIndex].publicKey) {
                                 // Legacy Transaction (array of objects)
                                 console.log("[NullWallet] Updating Legacy Transaction signature");
                                 tx.signatures[signerIndex].signature = sigBuffer;
                             } else {
                                 console.warn("[NullWallet] Unknown signature format at index", signerIndex);
                             }
                         } else {
                             console.warn("[NullWallet] Could not determine signer index or signatures array missing");
                         }
                         
                         // Fallback for singular signature property
                         if (!tx.signature) {
                             // Only set if not already set or it matches our signature (simplification)
                             tx.signature = sigBuffer;
                         }
                     }
                }

                // Clean up
                window.solanaPendingTransaction = null;
                return tx;
             }
        }

        async signAllTransactions(transactions) {
            console.log("[NullWallet] signAllTransactions called");
            const serializedTxs = transactions.map(tx => {
                if (tx && typeof tx.serialize === 'function') {
                    const serialized = tx.serialize({ verifySignatures: false });
                    let binary = '';
                    const len = serialized.byteLength;
                    for (let i = 0; i < len; i++) {
                        binary += String.fromCharCode(serialized[i]);
                    }
                    return btoa(binary);
                }
                return tx;
            });

            if (window.flutter_inappwebview) {
                window.solanaPendingTransactions = transactions;
                const resultsArg = await window.flutter_inappwebview.callHandler('solana_signAllTransactions', JSON.stringify(serializedTxs));
                
                // Return array of monkey-patched transactions
                const results = [];
                for(let i=0; i<transactions.length; i++) {
                     const tx = transactions[i];
                     const result = resultsArg[i];
                     
                     if(result && result.transaction) {
                          const signedBytes = result.transaction;
                          const signatureBytes = result.signature;

                          tx.serialize = () => new Uint8Array(signedBytes);
                          
                          // Update Signature
                          if (signatureBytes && window.solana.publicKey) {
                               const sigBuffer = new Uint8Array(signatureBytes);
                               const myPubkey = window.solana.publicKey.toString();
                               
                               const findSignerIndex = (transaction) => {
                                     if (transaction.message && transaction.message.staticAccountKeys) {
                                         const keys = transaction.message.staticAccountKeys;
                                         for(let k=0; k<keys.length; k++) if(keys[k].toString() === myPubkey) return k;
                                     } else if (transaction.signatures && transaction.signatures.length > 0 && transaction.signatures[0].publicKey) {
                                         for(let k=0; k<transaction.signatures.length; k++) if(transaction.signatures[k].publicKey.toString() === myPubkey) return k;
                                     } else if (transaction.feePayer) {
                                         if (transaction.feePayer.toString() === myPubkey) return 0;
                                     }
                                     return -1;
                               };

                               const idx = findSignerIndex(tx);
                               if (idx >= 0 && tx.signatures) {
                                   if (tx.signatures[idx] instanceof Uint8Array) {
                                       tx.signatures[idx] = sigBuffer;
                                   } else if (tx.signatures[idx] && tx.signatures[idx].publicKey) {
                                       tx.signatures[idx].signature = sigBuffer;
                                   }
                               }
                               if (!tx.signature) tx.signature = sigBuffer;
                          }
                     }
                     results.push(tx);
                }
                window.solanaPendingTransactions = null;
                return results;
            }
        }

        async signMessage(message, display) {
            console.log("[NullWallet] signMessage called");
            let encodedMessage = message;
            if (message instanceof Uint8Array) {
                // Safe B64 encoding for large arrays
                let binary = '';
                const len = message.byteLength;
                for (let i = 0; i < len; i++) {
                    binary += String.fromCharCode(message[i]);
                }
                encodedMessage = btoa(binary);
            } else if (typeof message === 'string') {
                 const encoder = new TextEncoder();
                 const bytes = encoder.encode(message);
                 let binary = '';
                 const len = bytes.byteLength;
                 for (let i = 0; i < len; i++) {
                     binary += String.fromCharCode(bytes[i]);
                 }
                 encodedMessage = btoa(binary);
            }
            
            if (window.flutter_inappwebview) {
                const signatureBytes = await window.flutter_inappwebview.callHandler('solana_signMessage', encodedMessage);
                return { signature: new Uint8Array(signatureBytes) };
            }
        }
      }

      const provider = new NullWalletProvider();

      window.solana = provider;
      window.phantom = { solana: provider }; 
      
      // ---------------------------------------------------------
      // 4. Wallet Standard Polyfill (window.navigator.wallets)
      // ---------------------------------------------------------
      
      // Standard Wallet Adapter (Wallet Standard)
      class StandardPhantomWallet {
        constructor() {
             this.version = '1.0.0';
             this.name = 'Phantom';
             this.icon = 'data:image/svg+xml;base64,PHN2ZyB4bWxucz0iaHR0cDovL3d3dy53My5vcmcvMjAwMC9zdmciIHZpZXdCb3g9IjAgMCAxMjggMTI4Ij48cGF0aCBmaWxsPSIjNTM0QkIyIiBkPSJNMCAwaDEyOHYxMjhIMHoiLz48cGF0aCBmaWxsPSIjRkZGIiBkPSJNNjcuOTIgODguNDhsNi45OC0yNS44SDY2LjhsLTYuOTggMjUuOEg0My42bDYuOTctMjUuOGgtOC4xMWwtNi45OCAyNS44SDMwLjhsOS4yNC0zNC4xaDguMTFsNS42Ny0yMS4yOWg5LjU4bC01LjY3IDIxLjI5aDguMTFsNS42Ny0yMS4yOWg5LjU4bC01LjY3IDIxLjI5aDYuMjhsLTkuMjQgMzQuMXptMzYuMjYtMi4zaC05Ljg0bC02LjMyLTIzLjM3aC0zLjU2bC02LjMzMjMuMzdoLTkuODRsMTIuNTUtNDMuMThowTEuODhsMTIuNDUgNDMuMTh6bS0xOC40NS0zMS4xNWwzLjE3IDExLjY4aDYuMzVsMy4xNi0xMS42OGgtMTIuNjh6Ii8+PC9zdmc+';
             this.chains = ['solana:5eykt4UsFv8P8NJdTREpY1vzqKqZKvdp', 'solana:mainnet', 'solana:devnet'];
             this.isPhantom = true; 
             this._listeners = {};
        }

        get features() {
             return {
                 'standard:connect': {
                     version: '1.0.0',
                     connect: this.connect.bind(this),
                 },
                 'standard:events': {
                     version: '1.0.0',
                     on: this.on.bind(this),
                 },
                 'solana:signTransaction': {
                     version: '1.0.0',
                     signTransaction: this.signTransaction.bind(this),
                 },
                 'solana:signAndSendTransaction': {
                     version: '1.0.0',
                     signAndSendTransaction: this.signAndSendTransaction.bind(this),
                 },
                 'solana:signMessage': {
                     version: '1.0.0',
                     signMessage: this.signMessage.bind(this),
                 },
             };
        }

        get accounts() {
            if (!provider.isConnected || !provider.publicKey) return [];
            return [{
                address: provider.publicKey.toBase58(),
                publicKey: provider.publicKey.toBytes(),
                chains: this.chains,
                features: Object.keys(this.features),
            }];
        }
          
        on(event, listener) {
            this._listeners[event] = this._listeners[event] || [];
            this._listeners[event].push(listener);
            return () => {
                this._listeners[event] = this._listeners[event].filter(l => l !== listener);
            };
        }
          
        _emit(event, ...args) {
            if (this._listeners[event]) {
                this._listeners[event].forEach(listener => listener(...args));
            }
        }

        async connect() {
             if (!provider.isConnected) {
                 await provider.connect();
             }
             const accounts = this.accounts;
             if (accounts.length > 0) {
                 this._emit('change', { accounts });
             }
             return { accounts };
        }

        async signTransaction(input) {
             const transaction = input.transaction;
             const serialized = btoa(String.fromCharCode(...input.transaction));
               
             if (window.flutter_inappwebview) {
                const signedBytes = await window.flutter_inappwebview.callHandler('solana_signTransaction', serialized);
                // Return as object expected by dApps
                return { transaction: new Uint8Array(signedBytes) };
             }
        }

        async signAllTransactions(transactions) {
             const serialized = transactions.map(t => btoa(String.fromCharCode(...t.transaction)));
             if (window.flutter_inappwebview) {
                 const signedTxList = await window.flutter_inappwebview.callHandler('solana_signAllTransactions', JSON.stringify(serialized));
                 return signedTxList.map(bytes => new Uint8Array(bytes));
             }
        }

        async signAndSendTransaction(input) {
            console.log("signAndSendTransaction called");
             const serialized = btoa(String.fromCharCode(...input.transaction));
             if (window.flutter_inappwebview) {
                const result = await window.flutter_inappwebview.callHandler('solana_signAndSendTransaction', serialized);
                return { signature: new Uint8Array(result.bytes) };
             }
        }

        async signMessage(input) {
             const message = input.message; // Uint8Array
             const encoded = btoa(String.fromCharCode(...message));
             if (window.flutter_inappwebview) {
                const signatureBytes = await window.flutter_inappwebview.callHandler('solana_signMessage', encoded);
                return {
                    signedMessage: message,
                    signature: new Uint8Array(signatureBytes)
                };
             }
        }
      }

      function registerWallet(wallet) {
          console.log("[NullWallet] Registering wallet:", wallet.name);
          const callback = ({ register }) => {
              console.log("[NullWallet] Register callback fired");
              register(wallet);
          };
          const wallets = (window.navigator.wallets = window.navigator.wallets || []);
          wallets.push = (...callbacks) => {
              callbacks.forEach(callback);
              return Array.prototype.push.apply(wallets, callbacks);
          };
          wallets.push(callback);
          console.log("[NullWallet] Wallet registered into window.navigator.wallets");
      }

      registerWallet(new StandardPhantomWallet());

      // ---------------------------------------------------------
      
      const dispatchEvents = () => {
           console.log("[NullWallet] Dispatching initialized events");
           window.dispatchEvent(new Event('solana#initialized'));
           window.dispatchEvent(new Event('phantom#initialized'));
      };

      if (document.readyState === 'complete') {
          dispatchEvents();
      } else {
          window.addEventListener('load', dispatchEvents);
      }
      
      dispatchEvents();
      console.log("[NullWallet] Provider injected.");
    })();
    ''';
  }

  Future<bool> _showSignSheet(BrowserTab tab, String type, String details,
      {List<SimulationChange>? changes}) async {
    return await showModalBottomSheet<bool>(
          context: context,
          backgroundColor: Colors.transparent,
          isScrollControlled: true,
          builder: (context) => SignSheet(
            type: type,
            title: tab.title,
            details: details,
            changes: changes,
          ),
        ) ??
        false;
  }

  Future<void> _handleWalletMessage(String message, BrowserTab tab) async {
    try {
      final data = jsonDecode(message);
      final type = data['type'];
      final requestId = data['requestId'];

      if (type == 'connect') {
        if (!widget.isVisible) return; // Block background
        final approved = await _showConnectionSheet(tab);
        if (!mounted) return;
        final provider = Provider.of<AppStateProvider>(context, listen: false);
        _sendResponse(tab, requestId, {
          'approved': approved,
          'publicKey': approved ? provider.activeAddress : null,
        });
        if (approved) {
          setState(() => tab.isConnected = true);
          _connectionService.addConnection(DAppConnection(
            url: tab.url,
            name: tab.title,
            connectedAt: DateTime.now(),
            walletAddress: provider.activeAddress ?? '',
          ));
        }
      } else if (type == 'disconnect') {
        _connectionService.removeConnection(tab.url);
        setState(() => tab.isConnected = false);
      } else if (type == 'signTransaction' ||
          type == 'signAllTransactions' ||
          type == 'signMessage') {
        if (!widget.isVisible) return; // Block background
        final provider = Provider.of<AppStateProvider>(context, listen: false);
        final solanaService =
            SolanaService(useDevnet: provider.networkType == 'devnet');
        final privateKeyString = await provider.getActivePrivateKey();
        if (privateKeyString == null) {
          _sendResponse(tab, requestId,
              {'approved': false, 'error': 'No active wallet found'});
          return;
        }

        try {
          final privateKeyBytes = base58decode(privateKeyString);
          // Handle 64-byte keys (Seed + PubKey) by taking first 32 bytes as seed
          final seed = privateKeyBytes.length == 64
              ? privateKeyBytes.sublist(0, 32)
              : privateKeyBytes;

          final signer =
              await Ed25519HDKeyPair.fromPrivateKeyBytes(privateKey: seed);

          // Verify signer matches active wallet
          if (signer.address != provider.activeAddress) {
            logDebug(
                'WARNING: Signer address ${signer.address} does not match active wallet ${provider.activeAddress}');
          }

          if (type == 'signTransaction') {
            final encodedTx = data['data'];
            final signedTx =
                await solanaService.signTransaction(encodedTx, signer);
            final analysis = await provider.analyzeTransaction(signedTx);
            final error = analysis['error'] as String?;
            final success = analysis['success'] as bool;
            if (!success) {
              throw Exception("Simulation failed: ${error ?? "Unknown error"}");
            }
          } else if (type == 'signAllTransactions') {
            final List<dynamic> txs = jsonDecode(data['data']);
            for (var tx in txs) {
              final signedTx = await solanaService.signTransaction(tx, signer);
              final analysis = await provider.analyzeTransaction(signedTx);
              final error = analysis['error'] as String?;
              final success = analysis['success'] as bool;
              if (!success) {
                throw Exception(
                    "Simulation failed: ${error ?? "Unknown error"}");
              }
            }
          }

          final approved = await _showSignSheet(
              tab, type, "Legacy Message Format\n\nRequest ID: $requestId");

          if (!approved) {
            _sendResponse(tab, requestId, {'approved': false});
            return;
          }

          if (type == 'signTransaction') {
            logDebug('[Dart] Signing transaction...');
            final encodedTx = data['data'];
            final signedTx =
                await solanaService.signTransaction(encodedTx, signer);
            _sendResponse(tab, requestId, {
              'approved': true,
              'signedTransaction': signedTx,
            });
          } else if (type == 'signAllTransactions') {
            logDebug('[Dart] Signing all transactions...');
            final List<dynamic> txs = jsonDecode(data['data']);
            List<String> signedTxs = [];
            for (var tx in txs) {
              signedTxs.add(await solanaService.signTransaction(tx, signer));
            }
            _sendResponse(tab, requestId, {
              'approved': true,
              'signedTransactions': signedTxs,
            });
          } else if (type == 'signMessage') {
            logDebug('[Dart] Signing message...');
            // Check if data is hex (sometimes sent by adapters)
            // But usually Base64 from our JS.
            final signature =
                await solanaService.signMessage(data['data'], signer);

            logDebug(
                '[Dart] Message signed. Signature: ${(signature.length > 20) ? '${signature.substring(0, 20)}...' : signature}');

            _sendResponse(tab, requestId, {
              'approved': true,
              'signature': signature,
            });
          }
        } catch (e) {
          logError('Error signing: $e');
          _sendResponse(
              tab, requestId, {'approved': false, 'error': e.toString()});
        }
      } else if (type == 'x402_payment') {
        await _handleX402Payment(requestId, data['data'], data['url'], tab);
      }
    } catch (e) {
      logError('Error handling wallet message: $e');
    }
  }

  Future<bool> _showConnectionSheet(BrowserTab tab) async {
    return await showModalBottomSheet<bool>(
          context: context,
          backgroundColor: Colors.transparent,
          isScrollControlled: true,
          builder: (context) => ConnectionSheet(
            title: tab.title,
            url: tab.url,
            iconUrl:
                null, // Tab doesn't easily expose icon URL yet, or could use default
          ),
        ) ??
        false;
  }

  void _sendResponse(
      BrowserTab tab, String requestId, Map<String, dynamic> response) {
    if (tab.controller != null) {
      // With direct return refactor, we no longer need to manually dispatch events for these requests
      // But we keep this for `connect` or other legacy flows if they still use it.
      // However, our refactor target was primarily the signing methods.
      // If we update `connect` as well, we should fetch it.
      // `connect` in JS is:
      /*
        async connect() {
             if (!provider.isConnected) {
                 await provider.connect();
             }
             const accounts = this.accounts;
             if (accounts.length > 0) {
                 this._emit('change', { accounts });
             }
             return { accounts };
        }
      */
      // Wait, `provider.connect()` is what calls Flutter?
      // No, looking at JS code:
      /*
                 if (this._listeners[event]) {
                this._listeners[event].forEach(listener => listener(...args));
            }
        }

        async connect() {
             // ...
      */
      // Ah, the JS `connect` method doesn't seem to call Flutter in the snippet I saw earlier (lines 670-679)?
      // Wait, let me check the previous `view_file`.
      // Lines 670-679:
      /*
        async connect() {
             if (!provider.isConnected) {
                 await provider.connect();
             }
             // ...
      */
      // This looks highly suspicious if `provider` is the instance itself.
      // AND I don't see any `callHandler` in the `connect` method in the file content I read.
      // BUT `_handleWalletMessage` in Dart clearly handles `connect` (lines 787).
      // Maybe I missed a part of JS or it's implicitly handled?
      // Actually, standard Phantom/Solana provider often has a lower level `_handleRequest`?
      // Let's stick to fixing the Signing methods first as requested.

      final responseData = Map<String, dynamic>.from(response);
      responseData['requestId'] = requestId;

      tab.controller!.evaluateJavascript(source: '''
          (function() {
            window.dispatchEvent(new CustomEvent('null_wallet_response', { detail: ${jsonEncode(responseData)} }));
          })();
        ''');
    }
  }

  void _loadUrl(String url) {
    if (url.trim().isEmpty) return;

    String formattedUrl = url.trim();
    if (!formattedUrl.startsWith('http')) {
      formattedUrl = 'https://$formattedUrl';
    }

    final tab = _tabs[_currentTabIndex];

    setState(() {
      tab.url = formattedUrl;
      tab.isConnected = _connectionService.isConnected(formattedUrl);
    });

    // If controller exists, load. If not (new tab), the IndexedStack will build it.
    if (tab.controller != null) {
      final ua = _getUserAgentForUrl(formattedUrl);
      if (ua != null) {
        tab.controller!
            .setSettings(settings: InAppWebViewSettings(userAgent: ua));
      }
      tab.controller!
          .loadUrl(urlRequest: URLRequest(url: WebUri(formattedUrl)));
    }

    FocusScope.of(context).unfocus();
  }

  void _addNewTab({String url = '', bool save = true}) {
    final newTab = BrowserTab(
      id: DateTime.now().millisecondsSinceEpoch.toString(),
      url: url,
      title: url.isEmpty ? 'New Tab' : 'Loading...',
      isConnected: _connectionService.isConnected(url),
    );

    setState(() {
      _tabs.add(newTab);
      _currentTabIndex = _tabs.length - 1;
      _urlController.text = newTab.url;
      _showTabsView = false;
    });

    if (save) _saveState();

    if (url.isEmpty) {
      // WidgetsBinding.instance.addPostFrameCallback((_) {
      //   _urlFocusNode.requestFocus();
      // });
    }
  }

  void _closeTab(int index) {
    setState(() {
      _tabs.removeAt(index);
      if (_tabs.isEmpty) {
        _addNewTab(save: false);
      } else {
        if (_currentTabIndex >= index) {
          _currentTabIndex = (_currentTabIndex - 1).clamp(0, _tabs.length - 1);
        }
        _urlController.text = _tabs[_currentTabIndex].url;
      }
    });
    _saveState();
  }

  Future<void> _injectX402Interceptor(BrowserTab tab) async {
    try {
      final jsCode =
          await rootBundle.loadString('assets/js/x402_interceptor.js');
      // Append null to ensure supported return type
      await tab.controller?.evaluateJavascript(source: "$jsCode; null;");
    } catch (e) {
      logError('Error injecting x402 interceptor: $e');
    }
  }

  Future<List<Map<String, dynamic>>> _handleBatchTransactionRequest(
      List<dynamic> args,
      BrowserTab tab,
      InAppWebViewController controller) async {
    debugPrint("[Dart] Batch Transaction Request");

    if (!_isTabActive(tab)) throw Exception("Background tab request rejected");
    if (!widget.isVisible) throw Exception("App not visible");

    // Simulation & Aggregation for All Transactions
    String details = "Multiple Transactions";
    List<SimulationChange>? aggregatedChanges;

    try {
      final List<dynamic> txsBase64 = jsonDecode(args[0]);
      final providerState =
          Provider.of<AppStateProvider>(context, listen: false);
      final myAddress = providerState.activeAddress;

      // 1. Collect all unique keys across all txs
      final Set<String> allKeys = {};
      final List<SignedTx> parsedTxs = [];
      final List<List<int>> txsBytes = [];

      for (var base64Tx in txsBase64) {
        if (base64Tx is String) {
          final bytes = base64Decode(base64Tx);
          final tx = SignedTx.decode(base64Tx);
          parsedTxs.add(tx);
          txsBytes.add(bytes);
          allKeys
              .addAll(tx.compiledMessage.accountKeys.map((k) => k.toString()));
        }
      }

      // 2. Fetch Pre-Balances for ALL keys
      final List<String> sortedKeys = allKeys.toList();
      final preAccounts = await providerState.getMultipleAccounts(sortedKeys);

      // 3. Simulate Each Transaction Sequentially
      final Map<String, double> netChanges = {}; // Address -> Net Change
      final Map<String, String> addressSymbols = {};
      final Map<String, String> addressOwners = {}; // Logic to map ATA to Owner

      // Common Token Mints
      final knownMints = {
        'So11111111111111111111111111111111111111112': 'SOL',
        'EPjFWdd5AufqSSqeM2qN1xzybapC8G4wEGGkZwyTDt1v': 'USDC',
        'Es9vMFrzaCERmJfrF4H2FYD4KCoNkY11McCe8BenwNYB': 'USDT',
        '4k3Dyjzvzp8eMZWUXbBCjEvwSkkk59S5iCNLY3QrkX6R': 'RAY',
        'JUPyiwrYJFskUPiHa7hkeR8VUtAeFoSYbKedZNsDvCN': 'JUP',
        'DezXAZ8z7PnrnRJjz3wXBoRgixCa6xjnB7YaB1pPB263': 'BONK',
        'm3eppQ7sMvM5tFwJ3S1E8M4Q9aF7x2K5Yy7e8X3a1L': 'MEEP',
      };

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

      Future<String?> getSymbol(Map<String, dynamic>? accountData) async {
        if (accountData == null) return null;
        if (accountData['data'] is Map &&
            accountData['data']['program'] == 'spl-token') {
          final info = accountData['data']['parsed']['info'];
          final mint = info['mint'] as String?;
          if (mint != null) {
            if (knownMints.containsKey(mint)) return knownMints[mint]!;
            try {
              final metadata = await providerState.getTokenMetadata(mint);
              if (metadata.containsKey('symbol')) return metadata['symbol']!;
            } catch (_) {}
            return "SPL (${mint.substring(0, 4)}..)";
          }
          return "SPL";
        }
        return "SOL";
      }

      String? getOwner(Map<String, dynamic>? accountData) {
        if (accountData != null &&
            accountData['data'] is Map &&
            accountData['data']['program'] == 'spl-token') {
          final info = accountData['data']['parsed']['info'];
          return info['owner'] as String?;
        }
        return null;
      }

      for (int i = 0; i < txsBytes.length; i++) {
        final txBytes = txsBytes[i];
        final txKeys = parsedTxs[i]
            .compiledMessage
            .accountKeys
            .map((k) => k.toString())
            .toList();
        final simResult = await providerState.simulateTransaction(txBytes,
            inspectAddresses: txKeys);

        if (simResult['success'] == true && simResult['accounts'] != null) {
          final postAccountList = simResult['accounts'] as List;
          for (int k = 0; k < txKeys.length; k++) {
            if (k >= postAccountList.length) break;
            final address = txKeys[k];
            final preDataIdx = sortedKeys.indexOf(address);
            final preData = preDataIdx != -1 ? preAccounts[preDataIdx] : null;
            final preBal = getAmount(preData);
            final postData = postAccountList[k];
            final postBal = getAmount(postData);
            final diff = postBal - preBal;

            if (diff.abs() > 0.000000001) {
              netChanges[address] = (netChanges[address] ?? 0) + diff;
              if (!addressSymbols.containsKey(address)) {
                addressSymbols[address] = await getSymbol(postData) ??
                    await getSymbol(preData) ??
                    "SOL";
              }
              final owner = getOwner(postData) ?? getOwner(preData);
              if (owner != null) addressOwners[address] = owner;
            }
          }
        } else {
          final error = simResult['error'] as String?;
          throw Exception("Simulation failed: ${error ?? "Unknown error"}");
        }
      }

      // 4. Convert to SimulationChange list
      aggregatedChanges = [];
      netChanges.forEach((algoAddress, diff) {
        if (diff.abs() > 0.000000001) {
          String formatted = (diff >= 0 ? "+" : "") + diff.toStringAsFixed(9);
          if (formatted.contains('.')) {
            formatted = formatted
                .replaceAll(RegExp(r"0*$"), "")
                .replaceAll(RegExp(r"\.$"), "");
          }
          aggregatedChanges!.add(SimulationChange(
              addressOwners[algoAddress] ?? algoAddress,
              diff,
              formatted,
              (addressOwners[algoAddress] ?? algoAddress) == myAddress,
              symbol: addressSymbols[algoAddress] == "SOL"
                  ? null
                  : addressSymbols[algoAddress]));
        }
      });
      aggregatedChanges.sort((a, b) => a.isMe ? -1 : (b.isMe ? 1 : 0));
    } catch (e) {
      debugPrint("Batch Simulation logic error: $e");
      details = "Error analyzing transactions: $e";
    }

    final approved = await _showSignSheet(tab, "Transaction", details,
        changes: aggregatedChanges);

    if (approved) {
      try {
        final providerState =
            Provider.of<AppStateProvider>(context, listen: false);
        final List<dynamic> txsBase64 = jsonDecode(args[0]);
        final List<Map<String, dynamic>> signedTxsBytes = [];

        for (var txBase64 in txsBase64) {
          if (txBase64 is String) {
            final txBytes = base64Decode(txBase64);
            final signedBytes =
                await providerState.signTransactionBytes(txBytes);

            // Extract signature
            final signedTx = SignedTx.decode(base64Encode(signedBytes));
            final sig = signedTx.signatures.first;

            signedTxsBytes.add(
                {'transaction': signedBytes, 'signature': sig.bytes.toList()});
          }
        }
        return signedTxsBytes;
      } catch (e) {
        debugPrint("Sign all error: $e");
        throw Exception("Signing failed: $e");
      }
    } else {
      throw Exception("User rejected");
    }
  }

  Future<List<int>> _handleSignMessageRequest(
      List<dynamic> args, BrowserTab tab) async {
    debugPrint("[Dart] solana_signMessage");
    if (!_isTabActive(tab)) throw Exception("Background tab request rejected");
    if (!widget.isVisible) throw Exception("App not visible");

    // Decode message for display
    String displayMessage = "Message Signature Request";
    Uint8List messageBytes;
    try {
      messageBytes = base64Decode(args[0]);
      try {
        displayMessage = utf8.decode(messageBytes);
      } catch (_) {
        displayMessage = "Binary data:\n${args[0]}";
      }
    } catch (e) {
      messageBytes = Uint8List(0);
    }

    final approved = await _showSignSheet(tab, "Message", displayMessage);

    if (approved) {
      try {
        final providerState =
            Provider.of<AppStateProvider>(context, listen: false);
        if (messageBytes.isEmpty && args[0].isNotEmpty) {
          messageBytes = base64Decode(args[0]);
        }
        final signatureBytes =
            await providerState.signMessageBytes(messageBytes);
        logDebug("Signature generated");
        return signatureBytes;
      } catch (e) {
        debugPrint("Sign message error: $e");
        throw Exception("Signing failed: $e");
      }
    } else {
      throw Exception("User rejected");
    }
  }

  Future<void> _handleX402Payment(String requestId, Map<String, dynamic> data,
      String url, BrowserTab tab) async {
    final paymentRequest = _x402Service.parsePaymentRequest(jsonEncode(data));

    if (paymentRequest == null) {
      logError('Invalid x402 payment request');
      return;
    }

    final signature = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => X402PaymentSheet(
        request: paymentRequest,
        origin: Uri.parse(url).host,
      ),
    );

    _sendResponse(tab, requestId, {
      'approved': signature != null,
      'signature': signature,
    });
  }

  Future<dynamic> _handleTransactionRequest(
      List<dynamic> args, BrowserTab tab, InAppWebViewController controller,
      {bool send = false}) async {
    debugPrint("[Dart] Transaction Request (Send: $send): ${args.first}");

    // Removed JS variable definitions as we use direct returns now

    if (!_isTabActive(tab)) {
      throw Exception("Background tab request rejected");
    }

    if (!widget.isVisible) throw Exception("App not visible");

    // args[0] is base64 encoded transaction or message
    String details = "Transaction Request";

    // Simulation & Analysis
    List<SimulationChange>? changes;
    try {
      final providerState =
          Provider.of<AppStateProvider>(context, listen: false);

      final analysis = await providerState.analyzeTransaction(args[0]);
      details = analysis['details'] ?? "Transaction Request";
      changes = analysis['changes'] as List<SimulationChange>?;
      final error = analysis['error'] as String?;
      final success = analysis['success'] as bool;
      if (!success) {
        throw Exception("Simulation failed: ${error ?? "Unknown error"}");
      }
    } catch (e) {
      debugPrint("Simulation calculation error: $e");
      details = "Error analyzing simulation: $e";
    }

    final approved =
        await _showSignSheet(tab, "Transaction", details, changes: changes);

    if (approved) {
      if (!mounted) throw Exception("View unmounted");
      try {
        final providerState =
            Provider.of<AppStateProvider>(context, listen: false);

        final txBytes = base64Decode(args[0]);
        final signedTxBytes = await providerState.signTransactionBytes(txBytes);

        if (send) {
          // Send (Broadcast)
          final signature =
              await providerState.sendSignedTransactionBytes(signedTxBytes);
          debugPrint("Broadcasted transaction: $signature");

          // if (mounted) {
          NotificationService.show("Transaction Sent!",
              type: NotificationType.success);
          // }

          // Convert signature base58 to bytes for JS return
          return {'b58': signature, 'bytes': base58decode(signature).toList()};
        } else {
          // Just Return Signed Transaction Bytes AND Signature
          final signedTx = SignedTx.decode(base64Encode(signedTxBytes));
          // Assume first signature is the payer/signer (us)
          final sig = signedTx.signatures.first;

          return {
            'transaction': signedTxBytes.toList(),
            'signature': sig.bytes.toList()
          };
        }
      } catch (e) {
        debugPrint("Signing error: $e");
        throw Exception("Signing failed: $e");
      }
    } else {
      throw Exception("User rejected");
    }
  }

  Widget _buildNewTabPage() {
    return Container(
      width: double.infinity,
      color: AppTheme.deepSpace,
      padding: const EdgeInsets.all(24),
      child: Center(
        child: SingleChildScrollView(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Image.network(
                  'https://cdn.dexscreener.com/cms/images/4c6a29dcbee0894c60a640c6877bf0733426f61f49e82acdf0d772e5154d8b73?width=800&height=800&quality=90',
                  width: 80,
                  height: 80),
              const SizedBox(height: 24),
              Text(
                'Null Browser',
                style: AppTheme.textTheme.displayMedium?.copyWith(
                    color: Colors.white, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              Text(
                'Search or enter website name',
                style: TextStyle(color: Colors.grey[400], fontSize: 16),
              ),
              const SizedBox(height: 48),

              // Favorites / Shortcuts Grid
              Wrap(
                spacing: 24,
                runSpacing: 24,
                alignment: WrapAlignment.center,
                children: _suggestedSites.map((site) {
                  return GestureDetector(
                    onTap: () => _loadUrl(site['url']!),
                    child: Column(
                      children: [
                        Container(
                          width: 72,
                          height: 72,
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: AppTheme.spaceCard,
                            shape: BoxShape.rectangle,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                                color: AppTheme.glassBorder, width: 1),
                            boxShadow: [
                              BoxShadow(
                                  color: Colors.black.withValues(alpha: 0.3),
                                  blurRadius: 8,
                                  offset: const Offset(0, 4))
                            ],
                          ),
                          child: site['type'] == 'network'
                              ? Image.network(site['icon']!,
                                  width: 32, height: 32)
                              : site['type'] == 'svg'
                                  ? SvgPicture.asset(site['icon']!,
                                      width: 32, height: 32)
                                  : Image.asset(site['icon']!,
                                      width: 32, height: 32),
                        ),
                        const SizedBox(height: 8),
                        Text(site['name']!,
                            style: const TextStyle(
                                color: Colors.white, fontSize: 12)),
                      ],
                    ),
                  );
                }).toList(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final currentTab = _tabs.isNotEmpty ? _tabs[_currentTabIndex] : null;

    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: Container(
        color: AppTheme.deepSpace,
        child: SafeArea(
          child: Column(
            children: [
              // URL Bar
              // Pinned - no animation offset
              if (!_showTabsView)
                IgnorePointer(
                  ignoring: _showTabsView,
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    color: AppTheme.deepSpace,
                    child: Row(
                      children: [
                        if (widget.isViewOnly)
                          IconButton(
                            icon: const Icon(Icons.close_rounded,
                                color: Colors.white),
                            onPressed: () => Navigator.pop(context),
                          ),
                        Expanded(
                          child: _buildUrlBar(),
                        ),
                      ],
                    ),
                  ),
                ),

              // Progress Bar
              if (_isLoading && !_showTabsView)
                LinearProgressIndicator(
                    value: _progress,
                    color: AppTheme.neonPurple,
                    backgroundColor: Colors.transparent,
                    minHeight: 2),

              // Main Content
              Expanded(
                child: Stack(
                  children: [
                    IndexedStack(
                      index: _currentTabIndex,
                      children: _tabs.map((tab) {
                        if (tab.url.isEmpty) {
                          return _KeepAliveWrapper(
                              key: ValueKey(tab.id), child: _buildNewTabPage());
                        }

                        // Prepare User Scripts
                        final walletScript = UserScript(
                            source: _getWalletProviderScript(tab),
                            injectionTime:
                                UserScriptInjectionTime.AT_DOCUMENT_START,
                            forMainFrameOnly: true);

                        return _KeepAliveWrapper(
                          key: ValueKey(tab.id),
                          child: InAppWebView(
                            initialSettings: InAppWebViewSettings(
                              userAgent: _getUserAgentForUrl(tab.url),
                              isInspectable: kDebugMode,
                              javaScriptEnabled: true,
                              domStorageEnabled: true,
                              transparentBackground: true,
                              thirdPartyCookiesEnabled: true,
                              sharedCookiesEnabled: true,
                              cacheEnabled: true,
                              javaScriptCanOpenWindowsAutomatically: true,
                              supportMultipleWindows: false,
                              mixedContentMode:
                                  MixedContentMode.MIXED_CONTENT_ALWAYS_ALLOW,
                              allowsBackForwardNavigationGestures: true,
                            ),
                            initialUrlRequest: URLRequest(url: WebUri(tab.url)),
                            initialUserScripts:
                                UnmodifiableListView([walletScript]),
                            onWebViewCreated: (controller) {
                              tab.controller = controller;

                              // 1. Connect Handler
                              controller.addJavaScriptHandler(
                                  handlerName: 'solana_connect',
                                  callback: (args) async {
                                    debugPrint("[Dart] solana_connect called");
                                    if (!_isTabActive(tab)) {
                                      await controller
                                          .evaluateJavascript(source: '''
                                        (function() {
                                          console.log("Rejecting background connect request");
                                          if (window.solanaConnectReject) {
                                            window.solanaConnectReject(new Error("Background tab request rejected"));
                                          }
                                        })();
                                      ''');
                                      return;
                                    }

                                    // Block if not visible
                                    if (!widget.isVisible) {
                                      debugPrint(
                                          "[Dart] Blocked background connection request");
                                      return;
                                    }

                                    final approved =
                                        await _showConnectionSheet(tab);
                                    if (!mounted) return;

                                    if (approved) {
                                      final providerState =
                                          Provider.of<AppStateProvider>(context,
                                              listen: false);
                                      final pubKey =
                                          providerState.activeAddress;
                                      _connectionService.addConnection(
                                          DAppConnection(
                                              url: tab.url,
                                              name: tab.title,
                                              connectedAt: DateTime.now(),
                                              walletAddress: pubKey ?? ''));
                                      setState(() => tab.isConnected = true);

                                      // Resolve Global Promise
                                      await controller
                                          .evaluateJavascript(source: '''
                                          (function() {
                                            console.log("[NullWallet] Resolving connect promise...");
                                            window.solana.isConnected = true;
                                            window.solana.publicKey = new PublicKeyPolyfill("$pubKey");
                                            window.solana.emit('connect', window.solana.publicKey);
                                            if (window.solanaConnectResolve) {
                                              window.solanaConnectResolve({ publicKey: window.solana.publicKey });
                                            } else {
                                              console.error("[NullWallet] No connect resolver found!");
                                            }
                                          })();
                                        ''');
                                    } else {
                                      await controller
                                          .evaluateJavascript(source: '''
                                          (function() {
                                            if (window.solanaConnectReject) {
                                              window.solanaConnectReject(new Error("User rejected"));
                                            }
                                          })();
                                        ''');
                                    }
                                  });

                              // 2. Disconnect Handler
                              controller.addJavaScriptHandler(
                                  handlerName: 'solana_disconnect',
                                  callback: (args) async {
                                    if (!_isTabActive(tab)) {
                                      await controller
                                          .evaluateJavascript(source: '''
                                        (function() {
                                          console.log("Rejecting background disconnect request");
                                        })();
                                      ''');
                                      return;
                                    }
                                    _connectionService
                                        .removeConnection(tab.url);
                                    setState(() => tab.isConnected = false);
                                  });

                              // 3. Sign Transaction
                              controller.addJavaScriptHandler(
                                  handlerName: 'solana_signTransaction',
                                  callback: (args) async =>
                                      await _handleTransactionRequest(
                                          args, tab, controller,
                                          send: false));

                              // 3.5 Sign And Send Transaction
                              controller.addJavaScriptHandler(
                                  handlerName: 'solana_signAndSendTransaction',
                                  callback: (args) async =>
                                      await _handleTransactionRequest(
                                          args, tab, controller,
                                          send: true));

                              // 4. Sign All Transactions
                              controller.addJavaScriptHandler(
                                  handlerName: 'solana_signAllTransactions',
                                  callback: (args) async =>
                                      await _handleBatchTransactionRequest(
                                          args, tab, controller));

                              // 5. Sign Message
                              controller.addJavaScriptHandler(
                                  handlerName: 'solana_signMessage',
                                  callback: (args) async =>
                                      await _handleSignMessageRequest(
                                          args, tab));

                              // Legacy / Manual Handler (Keep just in case)
                              controller.addJavaScriptHandler(
                                  handlerName: 'NullWallet',
                                  callback: (args) {
                                    if (args.isNotEmpty) {
                                      debugPrint(
                                          "JS Bridge Message: ${args[0]}");
                                      _handleWalletMessage(args[0], tab);
                                    }
                                  });
                            },
                            onConsoleMessage: (controller, consoleMessage) {
                              if (kDebugMode) {
                                debugPrint(
                                    "WebView Console: ${consoleMessage.message}");
                              }
                            },
                            shouldOverrideUrlLoading:
                                (controller, navigationAction) async {
                              final uri = navigationAction.request.url;
                              if (uri == null) {
                                return NavigationActionPolicy.ALLOW;
                              }

                              // Handle WalletConnect Deep Links
                              if (uri.scheme == 'wc' ||
                                  uri.toString().contains('wc?uri=')) {
                                debugPrint(
                                    "Intercepted WalletConnect Link: $uri");
                                await WalletConnectService().pair(uri);
                                return NavigationActionPolicy.CANCEL;
                              }

                              if (uri.scheme == 'phantom' ||
                                  uri.scheme == 'solana') {
                                debugPrint("Blocked deep link: $uri");
                                NotificationService.show(
                                    'Using in-app wallet instead of external app',
                                    type: NotificationType.info);
                                return NavigationActionPolicy.CANCEL;
                              }

                              if (uri.host.contains('phantom.app') &&
                                  uri.path.contains('ul')) {
                                debugPrint(
                                    "Blocked Phantom universal link: $uri");
                                return NavigationActionPolicy.CANCEL;
                              }

                              return NavigationActionPolicy.ALLOW;
                            },
                            onLoadStart: (controller, url) {
                              if (mounted) {
                                setState(() {
                                  _isLoading = true;
                                  _progress = 0;
                                  if (url != null) {
                                    tab.url = url.toString();
                                    if (_tabs[_currentTabIndex].id == tab.id) {
                                      _urlController.text = tab.url;
                                      tab.isConnected = _connectionService
                                          .isConnected(tab.url);
                                    }
                                  }
                                });
                              }
                            },
                            onLoadStop: (controller, url) async {
                              if (mounted) {
                                final title =
                                    await controller.getTitle() ?? 'New Tab';
                                setState(() {
                                  _isLoading = false;
                                  _progress = 0;
                                  tab.title = title;
                                  if (url != null) tab.url = url.toString();
                                  if (_tabs[_currentTabIndex].id == tab.id) {
                                    _urlController.text = tab.url;
                                  }
                                });
                                _saveState();
                                _injectX402Interceptor(tab);
                              }
                            },
                            onProgressChanged: (controller, progress) {
                              if (mounted &&
                                  _tabs[_currentTabIndex].id == tab.id) {
                                setState(() => _progress = progress / 100);
                              }
                            },
                            onUpdateVisitedHistory:
                                (controller, url, isReload) {
                              if (url != null && mounted) {
                                setState(() {
                                  tab.url = url.toString();
                                  if (_tabs[_currentTabIndex].id == tab.id) {
                                    _urlController.text = tab.url;
                                  }
                                });
                              }
                            },
                          ),
                        );
                      }).toList(),
                    ), // Close IndexedStack
                    if (_showTabsView)
                      Container(
                        color: AppTheme.deepSpace,
                        child: _buildTabsView(),
                      ),
                  ],
                ),
              ),

              // Bottom Bar
              Container(
                padding:
                    const EdgeInsets.symmetric(vertical: 12, horizontal: 20),
                decoration: BoxDecoration(
                  color: AppTheme.deepSpace.withValues(alpha: 0.9),
                  border: const Border(
                      top: BorderSide(color: AppTheme.glassBorder)),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Visibility(
                      visible: !_showTabsView,
                      maintainSize: true,
                      maintainAnimation: true,
                      maintainState: true,
                      child: IconButton(
                        icon: const Icon(Icons.arrow_back_ios_new_rounded,
                            color: Colors.white, size: 20),
                        onPressed: () async {
                          if (currentTab?.controller != null &&
                              await currentTab!.controller!.canGoBack()) {
                            currentTab.controller!.goBack();
                          }
                        },
                      ),
                    ),
                    Visibility(
                      visible: !_showTabsView,
                      maintainSize: true,
                      maintainAnimation: true,
                      maintainState: true,
                      child: IconButton(
                        icon: const Icon(Icons.arrow_forward_ios_rounded,
                            color: Colors.white, size: 20),
                        onPressed: () async {
                          if (currentTab?.controller != null &&
                              await currentTab!.controller!.canGoForward()) {
                            currentTab.controller!.goForward();
                          }
                        },
                      ),
                    ),
                    if (!widget.isViewOnly) ...[
                      IconButton(
                        icon: const Icon(Icons.add_circle_outline_rounded,
                            color: AppTheme.neonPurple, size: 32),
                        onPressed: _addNewTab,
                      ),
                      IconButton(
                        icon: Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 4),
                          decoration: BoxDecoration(
                            border: Border.all(color: Colors.white),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text('${_tabs.length}',
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontWeight: FontWeight.bold,
                                  fontSize: 12)),
                        ),
                        onPressed: () async {
                          // If we are opening the tabs view (currently false), take a screenshot first
                          if (!_showTabsView) {
                            if (_tabs.isNotEmpty) {
                              final controller =
                                  _tabs[_currentTabIndex].controller;
                              if (controller != null) {
                                try {
                                  final screenshot =
                                      await controller.takeScreenshot();
                                  if (mounted) {
                                    setState(() {
                                      _tabs[_currentTabIndex].screenshot =
                                          screenshot;
                                    });
                                  }
                                } catch (e) {
                                  debugPrint("Screenshot failed: $e");
                                }
                              }
                            }
                          }
                          setState(() => _showTabsView = !_showTabsView);
                        },
                      ),
                      IconButton(
                        icon: const Icon(Icons.more_horiz_rounded,
                            color: Colors.white),
                        onPressed: () {
                          _showBrowserOptions();
                        },
                      ),
                    ] else ...[
                      const SizedBox(width: 48),
                      const SizedBox(width: 48),
                    ],
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _handleUrlSubmit(String value) {
    if (value.isEmpty) return;
    var url = value.trim();
    if (!url.startsWith('http')) {
      if (url.contains('.') && !url.contains(' ')) {
        url = 'https://$url';
      } else {
        url = 'https://google.com/search?q=$url';
      }
    }

    final tab = _tabs[_currentTabIndex];
    tab.controller?.loadUrl(urlRequest: URLRequest(url: WebUri(url)));
    setState(() {
      tab.url = url;
    });
    _urlFocusNode.unfocus();
  }

  Widget _buildUrlBar() {
    return Container(
      height: 40,
      decoration: BoxDecoration(
        color: AppTheme.spaceCard,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppTheme.glassBorder),
      ),
      child: Row(
        children: [
          const SizedBox(width: 8),
          const Icon(Icons.lock_rounded, size: 14, color: AppTheme.neonPurple),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _urlController,
              focusNode: _urlFocusNode,
              style: const TextStyle(color: Colors.white, fontSize: 14),
              decoration: InputDecoration(
                border: InputBorder.none,
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                    horizontal: 0, vertical: 10), // Vertically center text
                hintText: 'Search or enter URL',
                hintStyle: const TextStyle(color: Colors.white38),
                suffixIcon: IconButton(
                  icon: _urlFocusNode.hasFocus
                      ? const Icon(Icons.close_rounded,
                          size: 16, color: Colors.white54)
                      : (_isLoading
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CustomLoader(width: 16, height: 16))
                          : const Icon(Icons.refresh_rounded,
                              size: 16, color: Colors.white54)),
                  onPressed: () {
                    if (_urlFocusNode.hasFocus) {
                      _urlController.clear();
                    } else if (_isLoading) {
                      _tabs[_currentTabIndex].controller?.stopLoading();
                    } else {
                      _tabs[_currentTabIndex].controller?.reload();
                    }
                  },
                ),
              ),
              onSubmitted: (val) {
                _handleUrlSubmit(val);
                _urlFocusNode.unfocus();
              },
              textInputAction: TextInputAction.send,
              onTapOutside: (_) {
                _urlFocusNode.unfocus();
                if (_tabs.isNotEmpty && _currentTabIndex < _tabs.length) {
                  _urlController.text = _tabs[_currentTabIndex].url;
                }
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabsView() {
    return GridView.builder(
      padding: const EdgeInsets.all(20),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        crossAxisSpacing: 16,
        mainAxisSpacing: 16,
        childAspectRatio: 0.7,
      ),
      itemCount: _tabs.length,
      itemBuilder: (context, index) {
        final tab = _tabs[index];
        final isSelected = index == _currentTabIndex;
        return GestureDetector(
          onTap: () {
            setState(() {
              _currentTabIndex = index;
              _showTabsView = false;
            });
          },
          child: Container(
            decoration: BoxDecoration(
              color: AppTheme.spaceCard,
              borderRadius: BorderRadius.circular(16),
              border: isSelected
                  ? Border.all(color: AppTheme.neonPurple, width: 2)
                  : Border.all(color: AppTheme.glassBorder),
              boxShadow: isSelected
                  ? [
                      BoxShadow(
                          color: AppTheme.neonPurple.withValues(alpha: 0.3),
                          blurRadius: 10)
                    ]
                  : [],
            ),
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(8),
                  child: Row(
                    children: [
                      Expanded(
                          child: Text(tab.title,
                              style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  fontWeight: FontWeight.bold),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis)),
                      GestureDetector(
                        onTap: () => _closeTab(index),
                        child: Container(
                          padding: const EdgeInsets.all(4),
                          color: Colors.transparent, // Hit test behavior
                          child: const Icon(Icons.close_rounded,
                              color: AppTheme.textGrey, size: 20),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: Container(
                    margin: const EdgeInsets.fromLTRB(8, 0, 8, 8),
                    decoration: BoxDecoration(
                      color: Colors.black,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    clipBehavior:
                        Clip.antiAlias, // Ensure image handles rounded corners
                    child: tab.screenshot != null
                        ? Image.memory(
                            tab.screenshot!,
                            fit: BoxFit.cover,
                            width: double.infinity,
                            height: double.infinity,
                          )
                        : const Center(
                            child: Icon(Icons.web_asset_rounded,
                                color: AppTheme.textGrey, size: 40),
                          ),
                  ),
                ),
              ],
            ),
          ),
        ).animate().scale(delay: Duration(milliseconds: index * 50));
      },
    );
  }

  void _disconnectWallet(BrowserTab tab) {
    tab.controller?.evaluateJavascript(
        source: 'if (window.solana) { window.solana.disconnect(); } null;');

    _connectionService.removeConnection(tab.url);
    setState(() => tab.isConnected = false);

    NotificationService.show('Wallet disconnected',
        type: NotificationType.info);
  }

  void _showHelpDialog() {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(20),
        child: GlassContainer(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.help_outline_rounded,
                  color: AppTheme.neonPurple, size: 48),
              const SizedBox(height: 16),
              const Text(
                'Connecting to dApps',
                style: TextStyle(
                    color: Colors.white,
                    fontSize: 20,
                    fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 16),
              Text(
                'Null Wallet includes a universal adapter compatible with most Solana dApps.\n\nTo connect:',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.grey[400], fontSize: 14),
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.black.withValues(alpha: 0.3),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppTheme.glassBorder),
                ),
                child: Column(
                  children: [
                    _buildStep(1, "Tap 'Connect Wallet' on the site"),
                    const SizedBox(height: 12),
                    _buildStep(2, "Select 'Phantom' from the list"),
                    const SizedBox(height: 12),
                    _buildStep(3, "Null Wallet will connect automatically"),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              GradientButton(
                text: 'Got it',
                onPressed: () => Navigator.pop(context),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStep(int number, String text) {
    return Row(
      children: [
        Container(
          width: 24,
          height: 24,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: AppTheme.neonPurple.withValues(alpha: 0.2),
            shape: BoxShape.circle,
          ),
          child: Text(
            '$number',
            style: const TextStyle(
                color: AppTheme.neonPurple,
                fontSize: 12,
                fontWeight: FontWeight.bold),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Text(text,
              style: const TextStyle(color: Colors.white, fontSize: 13)),
        ),
      ],
    );
  }

  void _showBrowserOptions() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        padding: const EdgeInsets.all(20),
        decoration: const BoxDecoration(
          color: AppTheme.spaceCard,
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
          border: Border(top: BorderSide(color: AppTheme.glassBorder)),
        ),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                  child: Container(
                      width: 40,
                      height: 4,
                      color: Colors.grey[700],
                      margin: const EdgeInsets.only(bottom: 20))),

              // Helper Tip
              Container(
                margin: const EdgeInsets.only(bottom: 24),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppTheme.neonPurple.withValues(alpha: 0.1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                      color: AppTheme.neonPurple.withValues(alpha: 0.3)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.lightbulb_outline_rounded,
                        color: AppTheme.neonPurple, size: 20),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        "Select 'Phantom' when connecting to dApps.",
                        style: TextStyle(
                            color: AppTheme.neonPurple.withValues(alpha: 0.9),
                            fontSize: 13,
                            fontWeight: FontWeight.w500),
                      ),
                    ),
                  ],
                ),
              ),

              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _buildOptionItem(Icons.open_in_browser_rounded, 'Open',
                      () async {
                    Navigator.pop(context);
                    final url = Uri.parse(_tabs[_currentTabIndex].url);
                    if (await canLaunchUrl(url)) {
                      await launchUrl(url,
                          mode: LaunchMode.externalApplication);
                    }
                  }),
                  _buildOptionItem(Icons.refresh_rounded, 'Reload', () {
                    Navigator.pop(context);
                    _tabs[_currentTabIndex].controller?.reload();
                  }),
                  _buildOptionItem(Icons.copy_rounded, 'Copy', () {
                    Navigator.pop(context);
                    Clipboard.setData(
                        ClipboardData(text: _tabs[_currentTabIndex].url));
                    NotificationService.show('URL Copied',
                        type: NotificationType.info);
                  }),
                  _buildOptionItem(Icons.help_outline_rounded, 'Help', () {
                    Navigator.pop(context);
                    _showHelpDialog();
                  }),
                ],
              ),
              if (_tabs[_currentTabIndex].isConnected) ...[
                const SizedBox(height: 24),
                Text('Wallet Connection',
                    style: AppTheme.textTheme.bodyMedium
                        ?.copyWith(fontWeight: FontWeight.bold)),
                const SizedBox(height: 16),
                ListTile(
                  leading: Container(
                    width: 40,
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                        color: Colors.red.withValues(alpha: 0.2),
                        shape: BoxShape.circle),
                    child: const Icon(Icons.link_off_rounded,
                        color: Colors.red, size: 20),
                  ),
                  title: const Text('Disconnect Wallet',
                      style: TextStyle(color: Colors.white)),
                  subtitle: const Text('Revoke access to this site',
                      style: TextStyle(color: AppTheme.textGrey, fontSize: 12)),
                  onTap: () {
                    Navigator.pop(context);
                    _disconnectWallet(_tabs[_currentTabIndex]);
                  },
                ),
              ],
              const SizedBox(height: 24),
              Text('Suggested Sites',
                  style: AppTheme.textTheme.bodyMedium
                      ?.copyWith(fontWeight: FontWeight.bold)),
              const SizedBox(height: 16),
              ..._suggestedSites.map((site) => ListTile(
                    leading: Container(
                      width: 32,
                      height: 32,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                          color: Theme.of(context).brightness == Brightness.dark
                              ? Colors.black
                              : Colors.white,
                          shape: BoxShape.rectangle),
                      child: site['type'] == 'network'
                          ? Image.network(site['icon']!, width: 20, height: 20)
                          : site['type'] == 'svg'
                              ? SvgPicture.asset(site['icon']!,
                                  width: 20, height: 20)
                              : Image.asset(site['icon']!,
                                  width: 20, height: 20),
                    ),
                    title: Text(site['name']!,
                        style: const TextStyle(color: Colors.white)),
                    subtitle: Text(site['url']!,
                        style: const TextStyle(
                            color: AppTheme.textGrey, fontSize: 12)),
                    onTap: () {
                      Navigator.pop(context);
                      _loadUrl(site['url']!);
                    },
                  )),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOptionItem(IconData icon, String label, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Column(
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: Colors.white),
          ),
          const SizedBox(height: 8),
          Text(label,
              style: const TextStyle(color: AppTheme.textGrey, fontSize: 12)),
        ],
      ),
    );
  }
}

class _KeepAliveWrapper extends StatefulWidget {
  final Widget child;
  const _KeepAliveWrapper({super.key, required this.child});

  @override
  State<_KeepAliveWrapper> createState() => _KeepAliveWrapperState();
}

class _KeepAliveWrapperState extends State<_KeepAliveWrapper>
    with AutomaticKeepAliveClientMixin {
  @override
  bool get wantKeepAlive => true;

  @override
  Widget build(BuildContext context) {
    super.build(context);
    return widget.child;
  }
}
