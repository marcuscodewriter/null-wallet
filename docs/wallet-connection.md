# 🔗 Complete Wallet Connection & Transaction Signing Technical Guide

## Overview
This document explains the **complete technical flow** for implementing wallet connection and transaction signing in a mobile wallet using WebView and Solana libraries.

---

## 🏗️ Architecture Overview

```
┌─────────────────────────────────────────────────────────────┐
│                         Mobile App                          │
│  ┌─────────────────────────────────────────────────────┐   │
│  │                    Flutter Layer                     │   │
│  │  • UI Components (Dialogs, Screens)                 │   │
│  │  • State Management (Provider)                      │   │
│  │  • Secure Storage (Private Keys)                    │   │
│  │  • Solana Service (Transaction Building/Signing)   │   │
│  └──────────────────┬──────────────────────────────────┘   │
│                     │                                        │
│                     ↕ JavaScript Bridge                     │
│                     │                                        │
│  ┌──────────────────┴──────────────────────────────────┐   │
│  │                   WebView Layer                      │   │
│  │  • Injected JavaScript (window.solana)              │   │
│  │  • JavaScript Channels (bidirectional)              │   │
│  │  • Message Passing (JSON)                           │   │
│  └──────────────────┬──────────────────────────────────┘   │
└────────────────────┼────────────────────────────────────────┘
                     │
                     ↕ HTTPS
                     │
┌────────────────────┴────────────────────────────────────────┐
│                      dApp Website                           │
│  • Detects window.solana                                    │
│  • Requests connection                                      │
│  • Sends transactions to sign                               │
│  • Receives signed transactions                             │
└─────────────────────────────────────────────────────────────┘
```

---

## 📡 Part 1: Wallet Provider Injection

### Step 1: Inject Solana Wallet Provider

When a web page loads, inject the wallet provider into `window.solana`:

```dart
// In browser_screen.dart
void _initializeController(BrowserTab tab) {
  tab.controller = WebViewController()
    ..setJavaScriptMode(JavaScriptMode.unrestricted)
    ..addJavaScriptChannel(
      'NullWallet',
      onMessageReceived: (JavaScriptMessage message) {
        _handleWalletMessage(message.message);
      },
    )
    ..setNavigationDelegate(
      NavigationDelegate(
        onPageFinished: (String url) async {
          // Inject wallet provider after page loads
          await tab.controller?.runJavaScript(_getWalletProviderScript());
        },
      ),
    )
    ..loadRequest(Uri.parse(tab.url));
}
```

### Step 2: Wallet Provider JavaScript

```javascript
String _getWalletProviderScript() {
  return '''
    (function() {
      // Prevent duplicate injection
      if (window.solana && window.solana.isNullWallet) {
        return;
      }

      // Create wallet provider
      const nullWallet = {
        isNullWallet: true,
        isPhantom: false, // Some dApps check for Phantom
        publicKey: null,
        isConnected: false,
        autoApprove: false,
        
        // Connect wallet
        connect: async (options = {}) => {
          return new Promise((resolve, reject) => {
            // Generate unique request ID
            const requestId = Date.now().toString();
            
            // Send connection request to Flutter
            NullWallet.postMessage(JSON.stringify({
              type: 'connect',
              requestId: requestId,
              options: options
            }));
            
            // Wait for response from Flutter
            window.addEventListener('nullWalletResponse_' + requestId, (event) => {
              if (event.detail.approved) {
                nullWallet.publicKey = event.detail.publicKey;
                nullWallet.isConnected = true;
                resolve({ publicKey: event.detail.publicKey });
              } else {
                reject(new Error('User rejected connection'));
              }
            }, { once: true });
          });
        },
        
        // Disconnect wallet
        disconnect: async () => {
          nullWallet.publicKey = null;
          nullWallet.isConnected = false;
          NullWallet.postMessage(JSON.stringify({
            type: 'disconnect'
          }));
        },
        
        // Sign transaction
        signTransaction: async (transaction) => {
          return new Promise((resolve, reject) => {
            if (!nullWallet.isConnected) {
              reject(new Error('Wallet not connected'));
              return;
            }
            
            const requestId = Date.now().toString();
            
            // Serialize transaction to base64
            const serialized = transaction.serialize({
              requireAllSignatures: false,
              verifySignatures: false
            }).toString('base64');
            
            // Send to Flutter for signing
            NullWallet.postMessage(JSON.stringify({
              type: 'signTransaction',
              requestId: requestId,
              transaction: serialized
            }));
            
            // Wait for signed transaction
            window.addEventListener('nullWalletResponse_' + requestId, (event) => {
              if (event.detail.approved) {
                // Deserialize signed transaction
                const signedTx = Transaction.from(
                  Buffer.from(event.detail.signedTransaction, 'base64')
                );
                resolve(signedTx);
              } else {
                reject(new Error('User rejected transaction'));
              }
            }, { once: true });
          });
        },
        
        // Sign all transactions (for batch operations)
        signAllTransactions: async (transactions) => {
          return new Promise((resolve, reject) => {
            if (!nullWallet.isConnected) {
              reject(new Error('Wallet not connected'));
              return;
            }
            
            const requestId = Date.now().toString();
            
            // Serialize all transactions
            const serialized = transactions.map(tx => 
              tx.serialize({
                requireAllSignatures: false,
                verifySignatures: false
              }).toString('base64')
            );
            
            NullWallet.postMessage(JSON.stringify({
              type: 'signAllTransactions',
              requestId: requestId,
              transactions: serialized
            }));
            
            window.addEventListener('nullWalletResponse_' + requestId, (event) => {
              if (event.detail.approved) {
                const signedTxs = event.detail.signedTransactions.map(tx =>
                  Transaction.from(Buffer.from(tx, 'base64'))
                );
                resolve(signedTxs);
              } else {
                reject(new Error('User rejected transactions'));
              }
            }, { once: true });
          });
        },
        
        // Sign message (for authentication)
        signMessage: async (message) => {
          return new Promise((resolve, reject) => {
            if (!nullWallet.isConnected) {
              reject(new Error('Wallet not connected'));
              return;
            }
            
            const requestId = Date.now().toString();
            
            NullWallet.postMessage(JSON.stringify({
              type: 'signMessage',
              requestId: requestId,
              message: Array.from(message)
            }));
            
            window.addEventListener('nullWalletResponse_' + requestId, (event) => {
              if (event.detail.approved) {
                resolve({ signature: event.detail.signature });
              } else {
                reject(new Error('User rejected message signing'));
              }
            }, { once: true });
          });
        }
      };
      
      // Set as window.solana
      window.solana = nullWallet;
      
      // Dispatch event so dApps know wallet is ready
      window.dispatchEvent(new Event('solana#initialized'));
      
      console.log('Null Wallet provider injected');
    })();
  ''';
}
```

---

## 🔌 Part 2: Connection Flow

### Step 1: dApp Requests Connection

```javascript
// On dApp website (e.g., Jupiter, Magic Eden)
const connectWallet = async () => {
  try {
    const response = await window.solana.connect();
    console.log('Connected:', response.publicKey);
    // dApp can now use the wallet
  } catch (error) {
    console.error('Connection failed:', error);
  }
};
```

### Step 2: Flutter Receives Connection Request

```dart
// In browser_screen.dart
void _handleWalletMessage(String message) {
  try {
    final data = jsonDecode(message);
    final type = data['type'];
    final requestId = data['requestId'];
    
    switch (type) {
      case 'connect':
        _handleConnectionRequest(requestId, data);
        break;
      case 'disconnect':
        _handleDisconnect();
        break;
      case 'signTransaction':
        _handleSignTransaction(requestId, data);
        break;
      case 'signAllTransactions':
        _handleSignAllTransactions(requestId, data);
        break;
      case 'signMessage':
        _handleSignMessage(requestId, data);
        break;
    }
  } catch (e) {
    print('Error handling wallet message: $e');
  }
}
```

### Step 3: Show Connection Approval Dialog

```dart
Future<void> _handleConnectionRequest(String requestId, Map<String, dynamic> data) async {
  // Get current page info
  final currentUrl = await _tabs[_currentTabIndex].controller?.currentUrl();
  final pageTitle = await _tabs[_currentTabIndex].controller?.getTitle();
  
  // Show approval dialog
  final approved = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (context) => WalletConnectionDialog(
      dappUrl: currentUrl ?? '',
      dappName: pageTitle ?? 'Unknown dApp',
      walletAddress: Provider.of<AppStateProvider>(context, listen: false).activeAddress ?? '',
      onApprove: () => Navigator.pop(context, true),
      onReject: () => Navigator.pop(context, false),
    ),
  );
  
  if (approved == true) {
    // Save connection
    final provider = Provider.of<AppStateProvider>(context, listen: false);
    _connectionService.addConnection(DAppConnection(
      url: currentUrl ?? '',
      name: pageTitle ?? 'Unknown',
      connectedAt: DateTime.now(),
    ));
    
    // Return public key to dApp
    _sendResponseToWebView(requestId, {
      'approved': true,
      'publicKey': provider.activeAddress,
    });
  } else {
    // User rejected
    _sendResponseToWebView(requestId, {
      'approved': false,
    });
  }
}
```

### Step 4: Send Response Back to WebView

```dart
void _sendResponseToWebView(String requestId, Map<String, dynamic> response) {
  final responseJson = jsonEncode(response);
  _tabs[_currentTabIndex].controller?.runJavaScript('''
    window.dispatchEvent(new CustomEvent('nullWalletResponse_$requestId', {
      detail: $responseJson
    }));
  ''');
}
```

---

## 🔐 Part 3: Transaction Signing Flow

### Step 1: dApp Creates Transaction

```javascript
// On dApp (e.g., Jupiter swap)
const sendTransaction = async () => {
  // Create Solana transaction
  const transaction = new Transaction().add(
    SystemProgram.transfer({
      fromPubkey: new PublicKey(wallet.publicKey),
      toPubkey: new PublicKey(recipientAddress),
      lamports: 1000000000, // 1 SOL
    })
  );
  
  // Get recent blockhash
  const { blockhash } = await connection.getLatestBlockhash();
  transaction.recentBlockhash = blockhash;
  transaction.feePayer = new PublicKey(wallet.publicKey);
  
  // Request wallet to sign
  const signedTx = await window.solana.signTransaction(transaction);
  
  // Broadcast to network
  const signature = await connection.sendRawTransaction(
    signedTx.serialize()
  );
  
  console.log('Transaction sent:', signature);
};
```

### Step 2: Flutter Receives Transaction

```dart
Future<void> _handleSignTransaction(String requestId, Map<String, dynamic> data) async {
  final base64Transaction = data['transaction'] as String;
  
  // Decode transaction
  final transactionBytes = base64Decode(base64Transaction);
  
  // Parse transaction to show details
  final parsedTx = await _parseTransaction(transactionBytes);
  
  // Show approval dialog with transaction details
  final approved = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (context) => TransactionApprovalDialog(
      transaction: parsedTx,
      dappUrl: await _tabs[_currentTabIndex].controller?.currentUrl() ?? '',
      onApprove: () => Navigator.pop(context, true),
      onReject: () => Navigator.pop(context, false),
    ),
  );
  
  if (approved == true) {
    // Sign transaction
    final signedTx = await _signTransaction(transactionBytes);
    
    // Return signed transaction to dApp
    _sendResponseToWebView(requestId, {
      'approved': true,
      'signedTransaction': base64Encode(signedTx),
    });
  } else {
    _sendResponseToWebView(requestId, {
      'approved': false,
    });
  }
}
```

### Step 3: Parse Transaction for Display

```dart
Future<Map<String, dynamic>> _parseTransaction(List<int> transactionBytes) async {
  try {
    // Deserialize transaction using Solana library
    final transaction = SignedTx.fromBytes(transactionBytes);
    
    final instructions = transaction.compiledMessage.instructions;
    final accountKeys = transaction.compiledMessage.accountKeys;
    
    // Parse each instruction
    final parsedInstructions = <Map<String, dynamic>>[];
    
    for (var instruction in instructions) {
      final programId = accountKeys[instruction.programIdIndex];
      
      // Identify instruction type based on program ID
      if (programId.toBase58() == SystemProgram.programId) {
        // System program instruction (SOL transfer, create account, etc.)
        parsedInstructions.add(_parseSystemInstruction(instruction, accountKeys));
      } else if (programId.toBase58() == TokenProgram.programId) {
        // Token program instruction (SPL token transfer)
        parsedInstructions.add(_parseTokenInstruction(instruction, accountKeys));
      } else if (programId.toBase58() == AssociatedTokenAccountProgram.programId) {
        // Associated token account instruction
        parsedInstructions.add(_parseAtaInstruction(instruction, accountKeys));
      } else {
        // Unknown program
        parsedInstructions.add({
          'type': 'unknown',
          'programId': programId.toBase58(),
        });
      }
    }
    
    return {
      'instructions': parsedInstructions,
      'feePayer': accountKeys[0].toBase58(),
      'recentBlockhash': transaction.compiledMessage.recentBlockhash,
      'signatures': transaction.signatures.map((s) => base64Encode(s)).toList(),
    };
  } catch (e) {
    print('Error parsing transaction: $e');
    return {
      'error': 'Failed to parse transaction',
      'raw': base64Encode(transactionBytes),
    };
  }
}
```

### Step 4: Parse Specific Instruction Types

```dart
Map<String, dynamic> _parseSystemInstruction(
  CompiledInstruction instruction,
  List<Ed25519HDPublicKey> accountKeys,
) {
  // System instruction discriminator is first byte
  final data = instruction.data;
  final instructionType = data[0];
  
  switch (instructionType) {
    case 2: // Transfer
      // Parse transfer instruction
      // Data format: [type(1), lamports(8)]
      final lamports = ByteData.view(
        Uint8List.fromList(data.sublist(1, 9)).buffer
      ).getUint64(0, Endian.little);
      
      return {
        'type': 'transfer',
        'from': accountKeys[instruction.accounts[0]].toBase58(),
        'to': accountKeys[instruction.accounts[1]].toBase58(),
        'amount': lamports / 1000000000, // Convert to SOL
        'token': 'SOL',
      };
      
    case 0: // Create account
      return {
        'type': 'createAccount',
        'newAccount': accountKeys[instruction.accounts[1]].toBase58(),
      };
      
    default:
      return {
        'type': 'unknown_system',
        'discriminator': instructionType,
      };
  }
}

Map<String, dynamic> _parseTokenInstruction(
  CompiledInstruction instruction,
  List<Ed25519HDPublicKey> accountKeys,
) {
  final data = instruction.data;
  final instructionType = data[0];
  
  switch (instructionType) {
    case 3: // Transfer
      // Parse SPL token transfer
      // Data format: [type(1), amount(8)]
      final amount = ByteData.view(
        Uint8List.fromList(data.sublist(1, 9)).buffer
      ).getUint64(0, Endian.little);
      
      return {
        'type': 'tokenTransfer',
        'source': accountKeys[instruction.accounts[0]].toBase58(),
        'destination': accountKeys[instruction.accounts[1]].toBase58(),
        'owner': accountKeys[instruction.accounts[2]].toBase58(),
        'amount': amount,
        'token': 'SPL', // Need to fetch token info separately
      };
      
    case 7: // Transfer checked (with decimals)
      final amount = ByteData.view(
        Uint8List.fromList(data.sublist(1, 9)).buffer
      ).getUint64(0, Endian.little);
      final decimals = data[9];
      
      return {
        'type': 'tokenTransferChecked',
        'source': accountKeys[instruction.accounts[0]].toBase58(),
        'mint': accountKeys[instruction.accounts[1]].toBase58(),
        'destination': accountKeys[instruction.accounts[2]].toBase58(),
        'owner': accountKeys[instruction.accounts[3]].toBase58(),
        'amount': amount,
        'decimals': decimals,
      };
      
    default:
      return {
        'type': 'unknown_token',
        'discriminator': instructionType,
      };
  }
}
```

### Step 5: Sign Transaction

```dart
Future<List<int>> _signTransaction(List<int> transactionBytes) async {
  final provider = Provider.of<AppStateProvider>(context, listen: false);
  
  // Get wallet private key
  final walletId = provider.activeWallet?['id'] as String;
  final privateKeyHex = await provider.storageService.getWalletPrivateKey(walletId);
  
  if (privateKeyHex == null) {
    throw Exception('Could not retrieve private key');
  }
  
  // Create keypair
  final privateKeyBytes = HEX.decode(privateKeyHex);
  final signer = await Ed25519HDKeyPair.fromPrivateKeyBytes(
    privateKey: privateKeyBytes,
  );
  
  // Deserialize transaction
  final transaction = SignedTx.fromBytes(transactionBytes);
  
  // Sign transaction
  final signature = await signer.sign(transaction.compiledMessage.toByteArray());
  
  // Add signature to transaction
  final signedTransaction = SignedTx(
    signatures: [Signature(signature.bytes)],
    compiledMessage: transaction.compiledMessage,
  );
  
  return signedTransaction.toByteArray().toList();
}
```

---

## 🎨 Part 4: UI Components

### Connection Approval Dialog

```dart
class WalletConnectionDialog extends StatelessWidget {
  final String dappUrl;
  final String dappName;
  final String walletAddress;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  const WalletConnectionDialog({
    super.key,
    required this.dappUrl,
    required this.dappName,
    required this.walletAddress,
    required this.onApprove,
    required this.onReject,
  });

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    
    return Dialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(28),
      ),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            // dApp icon/favicon
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: AppTheme.primaryGradient,
                ),
                borderRadius: BorderRadius.circular(20),
              ),
              child: const Icon(
                Icons.link_rounded,
                color: Colors.white,
                size: 40,
              ),
            ),
            const SizedBox(height: 20),
            
            // Title
            const Text(
              'Connect Wallet',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 12),
            
            // dApp info
            Text(
              dappName,
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w600,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 4),
            Text(
              dappUrl,
              style: TextStyle(
                fontSize: 13,
                color: Colors.grey[600],
              ),
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 20),
            
            // Warning
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.orange.withOpacity(0.1),
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: Colors.orange.withOpacity(0.3),
                  width: 1,
                ),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    color: Colors.orange,
                    size: 20,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'This site wants to connect to your wallet',
                      style: TextStyle(
                        fontSize: 13,
                        color: isDark ? Colors.orange[300] : Colors.orange[900],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            
            // Wallet info
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: isDark ? AppTheme.sleekCard : Colors.grey.withOpacity(0.1),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                children: [
                  const Text(
                    'Connecting with',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _shortenAddress(walletAddress),
                    style: const TextStyle(
                      fontSize: 14,
                      fontFamily: 'monospace',
                      fontWeight: FontWeight.bold,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            
            // Buttons
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: onReject,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.red,
                      side: const BorderSide(color: Colors.red),
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: const Text(
                      'Reject',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ElevatedButton(
                    onPressed: onApprove,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppTheme.sleekAccent,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: const Text(
                      'Connect',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
  
  String _shortenAddress(String address) {
    if (address.length <= 16) return address;
    return '${address.substring(0, 6)}...${address.substring(address.length - 6)}';
  }
}
```

---

## ✍️ Part 5: Transaction Approval Dialog

```dart
class TransactionApprovalDialog extends StatefulWidget {
  final Map<String, dynamic> transaction;
  final String dappUrl;
  final VoidCallback onApprove;
  final VoidCallback onReject;

  const TransactionApprovalDialog({
    super.key,
    required this.transaction,
    required this.dappUrl,
    required this.onApprove,
    required this.onReject,
  });

  @override
  State<TransactionApprovalDialog> createState() => _TransactionApprovalDialogState();
}

class _TransactionApprovalDialogState extends State<TransactionApprovalDialog> {
  bool _isSimulating = true;
  Map<String, dynamic>? _simulationResult;

  @override
  void initState() {
    super.initState();
    _simulateTransaction();
  }

  Future<void> _simulateTransaction() async {
    // Simulate transaction to show expected outcome
    try {
      final provider = Provider.of<AppStateProvider>(context, listen: false);
      final result = await provider.solanaService.simulateTransaction(
        widget.transaction['raw'],
      );
      
      setState(() {
        _simulationResult = result;
        _isSimulating = false;
      });
    } catch (e) {
      setState(() {
        _isSimulating = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final instructions = widget.transaction['instructions'] as List<Map<String, dynamic>>;
    
    return Dialog(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(28),
      ),
      child: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: Colors.orange.withOpacity(0.2),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Icon(
                      Icons.warning_rounded,
                      color: Colors.orange,
                      size: 28,
                    ),
                  ),
                  const SizedBox(width: 16),
                  const Expanded(
                    child: Text(
                      'Approve Transaction',
                      style: TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 20),
              
              // dApp info
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: isDark ? AppTheme.sleekCard : Colors.grey.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.language_rounded, size: 20),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Requesting Site',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            widget.dappUrl,
                            style: TextStyle(
                              fontSize: 13,
                              color: Colors.grey[600],
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 20),
              
              // Transaction details
              const Text(
                'Transaction Details',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 12),
              
              // Instructions
              ...instructions.map((instruction) => _buildInstructionCard(instruction)),
              
              const SizedBox(height: 16),
              
              // Simulation result
              if (_isSimulating)
                const Center(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: CircularProgressIndicator(),
                  ),
                )
              else if (_simulationResult != null)
                _buildSimulationResult(_simulationResult!),
              
              const SizedBox(height: 20),
              
              // Fee estimate
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: isDark ? AppTheme.sleekCard : Colors.grey.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Estimated Fee',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    Text(
                      '~0.000005 SOL',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.sleekAccent,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              
              // Warning
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.red.withOpacity(0.1),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.info_outline_rounded, color: Colors.red, size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Only approve if you trust this site',
                        style: TextStyle(
                          fontSize: 12,
                          color: isDark ? Colors.red[300] : Colors.red[900],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 24),
              
              // Action buttons
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: widget.onReject,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Colors.red,
                        side: const BorderSide(color: Colors.red),
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: const Text(
                        'Reject',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      onPressed: widget.onApprove,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppTheme.sleekAccent,
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                        ),
                      ),
                      child: const Text(
                        'Approve',
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInstructionCard(Map<String, dynamic> instruction) {
    final type = instruction['type'];
    
    IconData icon;
    String title;
    List<Widget> details = [];
    
    switch (type) {
      case 'transfer':
        icon = Icons.send_rounded;
        title = 'Transfer SOL';
        details = [
          _buildDetailRow('From', _shortenAddress(instruction['from'])),
          _buildDetailRow('To', _shortenAddress(instruction['to'])),
          _buildDetailRow('Amount', '${instruction['amount']} SOL'),
        ];
        break;
        
      case 'tokenTransfer':
      case 'tokenTransferChecked':
        icon = Icons.toll_rounded;
        title = 'Transfer Token';
        final amount = instruction['amount'];
        final decimals = instruction['decimals'] ?? 9;
        final displayAmount = amount / pow(10, decimals);
        details = [
          _buildDetailRow('From', _shortenAddress(instruction['source'])),
          _buildDetailRow('To', _shortenAddress(instruction['destination'])),
          _buildDetailRow('Amount', displayAmount.toString()),
        ];
        break;
        
      case 'createAccount':
        icon = Icons.add_circle_rounded;
        title = 'Create Account';
        details = [
          _buildDetailRow('Account', _shortenAddress(instruction['newAccount'])),
        ];
        break;
        
      default:
        icon = Icons.code_rounded;
        title = 'Unknown Instruction';
        details = [
          _buildDetailRow('Type', type),
        ];
    }
    
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(16),
      decoration: AppTheme.sleekCardDecoration(context),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, color: AppTheme.sleekAccent, size: 20),
              const SizedBox(width: 8),
              Text(
                title,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ],
          ),
          if (details.isNotEmpty) ...[
            const SizedBox(height: 12),
            ...details,
          ],
        ],
      ),
    );
  }

  Widget _buildDetailRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 13,
              color: Colors.grey[600],
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSimulationResult(Map<String, dynamic> result) {
    final success = result['success'] ?? false;
    
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: success
            ? Colors.green.withOpacity(0.1)
            : Colors.red.withOpacity(0.1),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: success
              ? Colors.green.withOpacity(0.3)
              : Colors.red.withOpacity(0.3),
          width: 1,
        ),
      ),
      child: Row(
        children: [
          Icon(
            success ? Icons.check_circle_rounded : Icons.error_rounded,
            color: success ? Colors.green : Colors.red,
            size: 20,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              success
                  ? 'Transaction simulation successful'
                  : 'Transaction may fail: ${result['error'] ?? 'Unknown error'}',
              style: TextStyle(
                fontSize: 13,
                color: success ? Colors.green : Colors.red,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _shortenAddress(String address) {
    if (address.length <= 16) return address;
    return '${address.substring(0, 6)}...${address.substring(address.length - 6)}';
  }
}
```

---

## 🔄 Part 6: Complete Flow Diagram

### Connection Flow:
```
dApp Website                Flutter App                 Solana Network
     |                          |                              |
     |-- connect() ------------>|                              |
     |                          |                              |
     |                    [Show Dialog]                        |
     |                    User Approves                        |
     |                          |                              |
     |<-- publicKey ------------|                              |
     |                          |                              |
     |  (Now connected)         |                              |
```

### Transaction Flow:
```
dApp Website                Flutter App                 Solana Network
     |                          |                              |
     |-- signTransaction() ---->|                              |
     |    (serialized tx)       |                              |
     |                          |                              |
     |                    [Parse Transaction]                  |
     |                    [Show Details]                       |
     |                    [Simulate] ---------------------------->|
     |                          |<-- simulation result --------|
     |                    [Show Result]                        |
     |                    User Approves                        |
     |                    [Sign with key]                      |
     |                          |                              |
     |<-- signedTransaction ----|                              |
     |                          |                              |
     |-- sendRawTransaction() --------------------------------->|
     |                          |                              |
     |<-- signature -------------------------------------------|
     |                          |                              |
```

---

## 🛠️ Part 7: Required Solana Methods

### Transaction Simulation

```dart
// In solana_service.dart
Future<Map<String, dynamic>> simulateTransaction(String base64Transaction) async {
  try {
    final transactionBytes = base64Decode(base64Transaction);
    
    // Simulate transaction
    final result = await _client.rpcClient.simulateTransaction(
      base64Transaction,
      commitment: Commitment.confirmed,
    );
    
    return {
      'success': result.value.err == null,
      'error': result.value.err?.toString(),
      'logs': result.value.logs,
      'unitsConsumed': result.value.unitsConsumed,
    };
  } catch (e) {
    return {
      'success': false,
      'error': e.toString(),
    };
  }
}
```

### Get Transaction Fee

```dart
Future<int> getTransactionFee(String base64Transaction) async {
  try {
    final result = await _client.rpcClient.getFeeForMessage(
      base64Transaction,
      commitment: Commitment.confirmed,
    );
    
    return result.value ?? 5000; // Default 5000 lamports
  } catch (e) {
    return 5000;
  }
}
```

---

## 🔐 Part 8: Security Considerations

### 1. **Connection Permissions**
```dart
class ConnectionPermission {
  final String dappUrl;
  final DateTime connectedAt;
  final DateTime? expiresAt;
  final List<String> permissions; // ['connect', 'signTransaction', 'signMessage']
  
  bool isExpired() {
    if (expiresAt == null) return false;
    return DateTime.now().isAfter(expiresAt);
  }
  
  bool hasPermission(String permission) {
    return permissions.contains(permission);
  }
}
```

### 2. **Transaction Validation**
```dart
Future<bool> validateTransaction(Map<String, dynamic> parsedTx) async {
  // Check 1: Verify fee payer is current wallet
  if (parsedTx['feePayer'] != activeAddress) {
    return false;
  }
  
  // Check 2: Verify sufficient balance
  final instructions = parsedTx['instructions'] as List;
  for (var instruction in instructions) {
    if (instruction['type'] == 'transfer') {
      final amount = instruction['amount'] as double;
      if (amount > currentBalance) {
        return false;
      }
    }
  }
  
  // Check 3: Validate addresses
  for (var instruction in instructions) {
    if (instruction['to'] != null) {
      if (!_isValidSolanaAddress(instruction['to'])) {
        return false;
      }
    }
  }
  
  return true;
}
```

### 3. **Phishing Protection**
```dart
Future<bool> checkPhishing(String url) async {
  // Check against known phishing database
  final phishingList = await loadPhishingList();
  
  if (phishingList.contains(url)) {
    return true; // Is phishing
  }
  
  // Check SSL certificate
  // Check domain age
  // Check similarity to known sites
  
  return false;
}
```

---

## 📦 Part 9: Required Packages

### Already in pubspec.yaml:
```yaml
dependencies:
  solana: ^0.30.3          # Solana blockchain
  ed25519_hd_key: ^2.2.0   # Key derivation
  hex: ^0.2.0              # Hex encoding
  webview_flutter: ^4.4.2  # WebView
  qr_flutter: ^4.1.0       # QR codes
```

### May Need to Add:
```yaml
dependencies:
  bs58: ^1.0.2             # Base58 encoding (if not in solana package)
  convert: ^3.1.1          # Data conversion
  crypto: ^3.0.3           # Cryptographic functions
```

---

## 🎯 Part 10: Implementation Checklist

### Phase 1: Connection (4-6 hours)
- [ ] Create `WalletConnectionDialog` widget
- [ ] Implement `_handleConnectionRequest` method
- [ ] Store connection permissions
- [ ] Create connected sites management screen
- [ ] Add connection status indicator
- [ ] Test with real dApp (Jupiter, Magic Eden)

### Phase 2: Transaction Signing (6-8 hours)
- [ ] Create `TransactionApprovalDialog` widget
- [ ] Implement transaction parser
- [ ] Parse System instructions
- [ ] Parse Token instructions
- [ ] Parse other common instructions
- [ ] Implement transaction simulation
- [ ] Implement signing logic
- [ ] Return signed transaction to dApp
- [ ] Test with real dApp transactions

### Phase 3: Advanced Features (4-6 hours)
- [ ] Message signing for authentication
- [ ] Batch transaction signing
- [ ] Transaction simulation display
- [ ] Spending limits
- [ ] Auto-approve for trusted sites
- [ ] Revoke permissions

---

## 🧪 Part 11: Testing Strategy

### Test with Real dApps:

#### 1. **Jupiter (https://jup.ag)**
```
1. Open Jupiter in browser
2. Click "Connect Wallet"
3. Approve connection in app
4. Select tokens to swap
5. Click "Swap"
6. Approve transaction in app
7. Verify swap executes
```

#### 2. **Magic Eden (https://magiceden.io)**
```
1. Open Magic Eden
2. Connect wallet
3. Browse NFTs
4. Click "Buy Now"
5. Approve transaction
6. Verify NFT purchase
```

#### 3. **Solana Explorer (https://explorer.solana.com)**
```
1. Connect wallet
2. View account
3. Sign message for verification
4. Verify signature
```

---

## 💡 Part 12: Key Insights

### Why This Approach Works:

1. **Standard Interface**: Implements Solana wallet standard
2. **Secure**: Private keys never leave the app
3. **Flexible**: Works with any Solana dApp
4. **User Control**: Explicit approval for everything
5. **Native Performance**: Flutter UI is fast and smooth

### Challenges:

1. **Transaction Parsing**: Complex, many instruction types
2. **Simulation**: Not always accurate
3. **Error Handling**: Many edge cases
4. **Security**: Must prevent phishing and malicious transactions
5. **UX**: Balance security with convenience

### Solutions:

1. **Modular Parser**: Handle instructions one by one
2. **Fallback Display**: Show raw data if parsing fails
3. **Comprehensive Validation**: Multiple checks
4. **Clear Warnings**: Inform users of risks
5. **Smart Defaults**: Auto-approve for known safe operations

---

## 🎯 Part 13: Real-World Example

### Complete Jupiter Swap Flow:

```
User Action                  App Response                    Network
-----------                  ------------                    -------
1. Open Jupiter              Inject wallet provider
2. Click "Connect"           Show connection dialog
3. Approve                   Save permission, return pubkey
4. Select SOL → USDC         dApp builds swap route
5. Click "Swap"              dApp creates transaction
6. [Transaction sent]        Parse transaction:
                             • Swap instruction
                             • Token transfers
                             • Fee calculation
                             Show approval dialog
7. Review details            Display:
                             • Swap 1 SOL → ~140 USDC
                             • Route via Orca pool
                             • Price impact: 0.1%
                             • Fee: 0.000005 SOL
8. Approve                   Sign transaction
                             Return to dApp
9. [dApp broadcasts]                                         Confirm transaction
10. Success!                 Refresh balance
                             Show success message
```

---

## 📚 Part 14: Additional Resources

### Solana Documentation:
- [Transaction Structure](https://docs.solana.com/developing/programming-model/transactions)
- [Instruction Format](https://docs.solana.com/developing/programming-model/calling-programs)
- [System Program](https://docs.solana.com/developing/runtime-facilities/programs#system-program)
- [Token Program](https://spl.solana.com/token)

### Wallet Standards:
- [Solana Wallet Adapter](https://github.com/solana-labs/wallet-adapter)
- [Wallet Standard](https://github.com/wallet-standard/wallet-standard)
- [Mobile Wallet Adapter](https://github.com/solana-mobile/mobile-wallet-adapter)

### Example Implementations:
- [Phantom Wallet](https://phantom.app) - Reference implementation
- [Solflare](https://solflare.com) - Another reference
- [Glow Wallet](https://glow.app) - Open source parts

---

## 🎉 Conclusion

The complete wallet connection and transaction signing flow involves:

1. **Injection**: Inject `window.solana` provider
2. **Bridge**: JavaScript ↔ Flutter communication
3. **Parsing**: Decode and parse transactions
4. **UI**: Beautiful approval dialogs
5. **Signing**: Sign with private key
6. **Return**: Send back to dApp
7. **Broadcast**: dApp sends to network

**Complexity**: Medium-High (10-14 hours total)
**Value**: Enables full dApp ecosystem
**Status**: Foundation ready, UI needed

With this implementation, your wallet becomes a **full Solana ecosystem hub**, not just a wallet but a gateway to DeFi, NFTs, and all Solana dApps! 🚀

---

**Next Steps**: Implement the UI components (connection dialog and transaction approval dialog) using the architecture described above.

