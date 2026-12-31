import 'dart:async';
import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_inappwebview/flutter_inappwebview.dart';
import '../config/env.dart';
import '../utils/logger.dart';

class JsService {
  static final JsService _instance = JsService._internal();
  factory JsService() => _instance;
  JsService._internal();

  InAppWebViewController? _controller;
  Completer<void>? _initCompleter;
  bool _isBridgeReady = false;

  // Pending requests map: reqId -> Completer
  final Map<String, Completer<dynamic>> _pendingRequests = {};
  int _reqIdCounter = 0;
  VoidCallback? _reloadHandler;

  void setReloadHandler(VoidCallback? handler) {
    _reloadHandler = handler;
  }

  void setController(InAppWebViewController controller) {
    _controller = controller;
  }

  void completeInit() {
    _isBridgeReady = true;
    if (_initCompleter != null && !_initCompleter!.isCompleted) {
      _initCompleter!.complete();
    }
  }

  void failInit(String error) {
    if (_initCompleter != null && !_initCompleter!.isCompleted) {
      _initCompleter!.completeError(error);
    }
  }

  Future<void> ensureInitialized() async {
    // If already ready, verify controller and return
    if (_isBridgeReady && _controller != null) {
      return;
    }

    // If init is in progress (completer exists) wait for it
    if (_initCompleter == null || _initCompleter!.isCompleted) {
      _initCompleter = Completer<void>();
    }

    // If bridge marked ready but controller lost (unlikely), reset
    if (_isBridgeReady && _controller == null) {
      _isBridgeReady = false;
    }

    // Check if we missed the init event (controller set but completer waiting)
    if (_controller != null && _isBridgeReady && !_initCompleter!.isCompleted) {
      _initCompleter!.complete();
    }

    return _initCompleter!.future;
  }

  Future<dynamic> evaluate(String method, dynamic args,
      {int retryCount = 1}) async {
    await ensureInitialized();

    if (_controller == null) {
      throw Exception("JS Controller not initialized");
    }

    final reqId = 'req_${_reqIdCounter++}';
    final completer = Completer<dynamic>();
    _pendingRequests[reqId] = completer;

    final jsonArgs = jsonEncode(args);
    // Use jsonEncode again to create a valid JS string literal for the JSON args
    // This avoids manual escaping and handles special characters correctly
    final safeArgs = jsonEncode(jsonArgs);

    // Call window.nullWallet.bridgeCall(method, jsonArgs, reqId)
    // We wrap in a void operator to ensure undefined is returned, or use null
    // The previous issues with "unsupported type" were likely due to the Promise returned by the async function
    // Call window.nullWallet.bridgeCall(method, jsonArgs, reqId)
    // We wrap in an IIFE to ensure strict undefined return, avoiding "Unsupported Type" errors
    final jsCode = '''
      (function() {
        try {
          if (!window.nullWallet) {
            console.error("JS Bridge Error: window.nullWallet is undefined");
            return "MISSING_WALLET";
          }
          // Use setTimeout to completely decouple the bridge call from the evaluation context
          // This prevents "Unsupported Type" errors caused by Promises or async operations interfering with the return value
          setTimeout(function() {
            try {
              window.nullWallet.bridgeCall('$method', $safeArgs, '$reqId');
            } catch (e) {
              console.error("JS Bridge Invocation Failed: " + e.toString());
              if (window.NullWalletBridge) {
                window.NullWalletBridge.postMessage(JSON.stringify({
                  reqId: '$reqId',
                  error: 'INVOCATION_FAILED: ' + e.toString()
                }));
              }
            }
          }, 0);
          return "SENT";
        } catch (e) {
          console.error("JS Bridge Exception: " + e.toString());
          return "EXCEPTION: " + e.toString();
        }
      })();
    ''';

    try {
      final result = await _controller!.evaluateJavascript(source: jsCode);

      if (result == null) {
        if (retryCount < 3) {
          logError(
              "CRITICAL: JS Execution returned null (Unsupported Type Error). Attempting Bridge Reload & Retry (${retryCount + 1}/3)...");

          // 1. Reset Bridge State to force wait
          _isBridgeReady = false;
          // Ensure we have a fresh completer for the reload wait
          if (_initCompleter == null || _initCompleter!.isCompleted) {
            _initCompleter = Completer<void>();
          }

          // 2. Trigger Reload
          if (_reloadHandler != null) {
            _reloadHandler!();
          } else {
            // If no handler, we can't reload, so just throw
            throw Exception(
                "JS Bridge returned null and no reload handler set.");
          }

          // 3. Cleanup current failed request
          _pendingRequests.remove(reqId);

          // 4. Wait for Bridge to be ready again
          await ensureInitialized();

          // 5. Retry
          return await evaluate(method, args, retryCount: retryCount + 1);
        } else {
          logError(
              "CRITICAL: JS Execution returned null. Max retries reached.");
          if (_reloadHandler != null) {
            _reloadHandler!(); // Trigger one last reload just to fix state for user
          }
          throw Exception("JS Bridge returned null. Max retries reached.");
        }
      }

      final futureResult = await completer.future;
      return futureResult;
    } catch (e) {
      _pendingRequests.remove(reqId);
      logError("JS Execution Error ($method): $e");
      rethrow;
    }
  }

  void handleMessage(String message) {
    try {
      final data = jsonDecode(message);
      final reqId = data['reqId'];

      if (reqId != null && _pendingRequests.containsKey(reqId)) {
        final completer = _pendingRequests.remove(reqId)!;

        // JS sends detailed result or error.
        // If error, it might be in 'error' field
        if (data['error'] != null) {
          completer.complete({'error': data['error']});
        } else {
          completer.complete(data['result']);
        }
      }
    } catch (e) {
      logError("Error handling JS message: $e");
    }
  }

  Future<Map<String, dynamic>> buildPrivateTransferTxs({
    required String publicKey,
    required String amount,
    required String mintAddress,
    required String recipientAddress,
    required int decimals,
  }) async {
    final result = await evaluate('buildPrivateTransferTxs', {
      'publicKey': publicKey,
      'amount': amount,
      'mintAddress': mintAddress,
      'recipientAddress': recipientAddress,
      'decimals': decimals,
    });
    if (result is Map && result.containsKey('error')) {
      throw Exception(result['error']);
    }
    return Map<String, dynamic>.from(result);
  }

  Future<Map<String, dynamic>> buildPrivateSwapTxs({
    required String publicKey,
    required String amount,
    required String mintAddress,
    required int decimals,
  }) async {
    final result = await evaluate('buildPrivateSwapTxs', {
      'publicKey': publicKey,
      'amount': amount,
      'mintAddress': mintAddress,
      'decimals': decimals,
    });
    if (result is Map && result.containsKey('error')) {
      throw Exception(result['error']);
    }
    return Map<String, dynamic>.from(result);
  }
}

class JsBridgeWidget extends StatefulWidget {
  final Widget child;
  const JsBridgeWidget({super.key, required this.child});

  @override
  State<JsBridgeWidget> createState() => _JsBridgeWidgetState();
}

class _JsBridgeWidgetState extends State<JsBridgeWidget>
    with WidgetsBindingObserver {
  InAppWebViewController? _controller;
  DateTime? lastCheckTime;

  @override
  void initState() {
    super.initState();
    JsService().setReloadHandler(_reload);
    WidgetsBinding.instance.addObserver(this);
    lastCheckTime = DateTime.now();
    // Set check bridge health to trigger every 1 minute
    Timer.periodic(const Duration(minutes: 1), (timer) {
      _checkBridgeHealth();
    });
  }

  @override
  void dispose() {
    JsService().setReloadHandler(null);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      logDebug("App Resumed: Checking JS Bridge Health...");
      _checkBridgeHealth();
    }
  }

  Future<void> _checkBridgeHealth() async {
    try {
      // Small delay to let WebView wake up
      await Future.delayed(const Duration(milliseconds: 500));

      // Ping the bridge
      final result = await JsService()
          .evaluate('ping', {}).timeout(const Duration(seconds: 3));

      if (result['pong'] == true) {
        logDebug("JS Bridge Health Check: OK");
      } else {
        logError(
            "JS Bridge Health Check Failed: Invalid Response. Reloading...");
        _reload();
      }
    } catch (e) {
      logError("JS Bridge Health Check Failed: $e. Reloading...");
      _reload();
    }
  }

  void _reload() {
    if (_controller != null) {
      _controller!.reload();
      // Or full re-inject if reload isn't enough, but reload should re-trigger onLoadStop -> completeInit
      // But we need to make sure the bundle is re-injected if we are using loadData?
      // With loadData, reload might just reload the data.
      // Actually, _loadBundle does loadData.
      _loadBundle();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        widget.child,
        // Hidden WebView (offstage)
        Offstage(
          offstage: true,
          child: SizedBox(
            height: 1,
            width: 1,
            child: InAppWebView(
              initialSettings: InAppWebViewSettings(
                isInspectable: kDebugMode,
                javaScriptEnabled: true,
                allowFileAccessFromFileURLs: true,
                allowUniversalAccessFromFileURLs: true,
              ),
              onWebViewCreated: (controller) async {
                _controller = controller;

                // Add Message Handler
                _controller!.addJavaScriptHandler(
                    handlerName: 'NullWalletBridge',
                    callback: (args) {
                      // args is a list of arguments sent from JS.
                      // We expect the first argument to be the message object/string
                      if (args.isNotEmpty) {
                        try {
                          // Try to handle as string first, or object
                          final message = args[0];
                          if (message is String) {
                            logDebug(
                                "JS Message Received: ${message.substring(0, message.length > 200 ? 200 : message.length)}...");
                            JsService().handleMessage(message);
                          } else {
                            // Handle object if auto-decoded
                            JsService().handleMessage(jsonEncode(message));
                          }
                        } catch (e) {
                          logError("Error in NullWalletBridge handler: $e");
                        }
                      }
                    });

                await _loadBundle();
              },
              onConsoleMessage: (controller, consoleMessage) {
                if (kDebugMode) {
                  logDebug("JS Bridge Console: ${consoleMessage.message}");
                }
              },
              onLoadStop: (controller, url) {
                JsService().completeInit();
              },
              onReceivedError: (controller, request, error) {
                logError('JS Bridge Error: ${error.description}');
                JsService().failInit('WebResourceError: ${error.description}');
              },
            ),
          ),
        ),
      ],
    );
  }

  Future<void> _loadBundle() async {
    try {
      final bundleContent = await rootBundle.loadString('assets/js/bundle.js');

      final html = '''
        <!DOCTYPE html>
        <html>
        <head>
          <script>
            window.__NULLWALLET_RPC_URL__ = "${EnvConfig.heliusRpc}";
          </script>
          <script>
            try {
              $bundleContent
            } catch (e) {
              console.error("Bundle Execution Error: " + e.message);
            }
          </script>
          <script>
             // Initialize channel wrapper if needed
             // With addJavaScriptHandler, we use window.flutter_inappwebview.callHandler('NullWalletBridge', message)
             // But existing code might use window.NullWalletBridge.postMessage?
             // Let's shim it for compatibility with the bundle if possible, 
             // OR assume the bundle uses window.NullWalletBridge.postMessage (if it was designed for webview_flutter).
             
             // webview_flutter adds window.NullWalletBridge object with postMessage.
             // flutter_inappwebview does NOT adds it by default, unless we use UserScript or manual injection.
             
             // Shim for compatibility:
             window.NullWalletBridge = {
               postMessage: function(message) {
                 window.flutter_inappwebview.callHandler('NullWalletBridge', message);
               }
             };
          </script>
        </head>
        <body>
          <h1>Null Wallet Bridge</h1>
        </body>
        </html>
      ''';

      // Set a standard mobile User-Agent
      const userAgent =
          "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1";
      await _controller?.setSettings(
          settings: InAppWebViewSettings(userAgent: userAgent));

      // Load HTML data
      await _controller?.loadData(
          data: html, baseUrl: WebUri('https://nullwallet.app'));

      JsService().setController(_controller!);
    } catch (e, stack) {
      logError("Error loading JS Bundle: $e");
      logError('$stack');
      JsService().failInit('Bundle Load Error: $e');
    }
  }
}
