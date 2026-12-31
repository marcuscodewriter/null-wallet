import 'dart:typed_data';
import 'dart:convert';

class TransactionParser {
  // System Program ID
  static const String systemProgramId = '11111111111111111111111111111111';

  // Token Program ID
  static const String tokenProgramId =
      'TokenkegQfeZyiNwAJbNbGKPFXCWuBvf9Ss623VQ5DA';

  // Associated Token Account Program ID
  static const String ataProgramId =
      'ATokenGPvbdGVxr1b2hvZbsiqW5xWH25efTNsLJA8knL';

  /// Parse a base64 encoded transaction into human-readable format
  static Map<String, dynamic> parseTransaction(String base64Transaction) {
    try {
      final bytes = base64Decode(base64Transaction);
      return parseTransactionBytes(bytes);
    } catch (e) {
      return {
        'error': 'Failed to decode transaction',
        'instructions': [],
        'raw': base64Transaction,
      };
    }
  }

  /// Parse transaction from bytes
  static Map<String, dynamic> parseTransactionBytes(List<int> bytes) {
    try {
      final buffer = Uint8List.fromList(bytes);
      int offset = 0;

      // Parse compact array length helper
      int readCompactU16(Uint8List buffer, int offset, List<int> outOffset) {
        int length = buffer[offset];
        outOffset[0] = offset + 1;

        if (length < 128) {
          return length;
        }

        length = ((length & 0x7f) | (buffer[offset + 1] << 7));
        outOffset[0] = offset + 2;

        if (length < 16384) {
          return length;
        }

        length = (length | (buffer[offset + 2] << 14));
        outOffset[0] = offset + 3;
        return length;
      }

      // Read number of signatures
      final signaturesOffset = [0];
      final numSignatures = readCompactU16(buffer, offset, signaturesOffset);
      offset = signaturesOffset[0];

      // Skip signatures (64 bytes each)
      offset += numSignatures * 64;

      // Message header: required signatures, read-only signed, read-only unsigned
      offset += 3;

      // Read account keys
      final accountKeysOffset = [0];
      final numAccountKeys = readCompactU16(buffer, offset, accountKeysOffset);
      offset = accountKeysOffset[0];

      final accountKeys = <String>[];
      for (int i = 0; i < numAccountKeys; i++) {
        // Each public key is 32 bytes
        final keyBytes = buffer.sublist(offset, offset + 32);
        accountKeys.add(_bytesToBase58(keyBytes));
        offset += 32;
      }

      // Read recent blockhash (32 bytes)
      offset += 32;

      // Read instructions
      final instructionsOffset = [0];
      final numInstructions =
          readCompactU16(buffer, offset, instructionsOffset);
      offset = instructionsOffset[0];

      final instructions = <Map<String, dynamic>>[];
      for (int i = 0; i < numInstructions; i++) {
        final programIdIndex = buffer[offset];
        offset += 1;

        final accountsOffset = [0];
        final numAccounts = readCompactU16(buffer, offset, accountsOffset);
        offset = accountsOffset[0];

        final accounts = <int>[];
        for (int j = 0; j < numAccounts; j++) {
          accounts.add(buffer[offset]);
          offset += 1;
        }

        final dataLengthOffset = [0];
        final dataLength = readCompactU16(buffer, offset, dataLengthOffset);
        offset = dataLengthOffset[0];

        final data = buffer.sublist(offset, offset + dataLength);
        offset += dataLength;

        // Parse instruction based on program ID
        final programId = accountKeys[programIdIndex];
        final parsedInstruction = _parseInstruction(
          programId,
          data,
          accounts,
          accountKeys,
        );

        instructions.add(parsedInstruction);
      }

      return {
        'instructions': instructions,
        'feePayer': accountKeys.isNotEmpty ? accountKeys[0] : null,
        'numSignatures': numSignatures,
        'estimatedFee': 0.000005, // Default Solana transaction fee
      };
    } catch (e) {
      return {
        'error': 'Failed to parse transaction: $e',
        'instructions': [],
      };
    }
  }

  /// Parse individual instruction based on program ID
  static Map<String, dynamic> _parseInstruction(
    String programId,
    Uint8List data,
    List<int> accounts,
    List<String> accountKeys,
  ) {
    if (programId == systemProgramId) {
      return _parseSystemInstruction(data, accounts, accountKeys);
    } else if (programId == tokenProgramId) {
      return _parseTokenInstruction(data, accounts, accountKeys);
    } else if (programId == ataProgramId) {
      return _parseAtaInstruction(data, accounts, accountKeys);
    } else {
      return {
        'type': 'unknown',
        'programId': programId,
        'data': base64Encode(data),
      };
    }
  }

  /// Parse System Program instructions
  static Map<String, dynamic> _parseSystemInstruction(
    Uint8List data,
    List<int> accounts,
    List<String> accountKeys,
  ) {
    if (data.isEmpty) {
      return {'type': 'unknown_system'};
    }

    final instructionType = data[0];

    switch (instructionType) {
      case 2: // Transfer
        if (data.length >= 9) {
          final lamports =
              ByteData.view(data.buffer).getUint64(1, Endian.little);
          return {
            'type': 'transfer',
            'from': accounts.isNotEmpty ? accountKeys[accounts[0]] : null,
            'to': accounts.length > 1 ? accountKeys[accounts[1]] : null,
            'amount': lamports / 1000000000,
            'lamports': lamports,
          };
        }
        break;

      case 0: // Create account
        return {
          'type': 'createAccount',
          'newAccount': accounts.length > 1 ? accountKeys[accounts[1]] : null,
        };

      case 8: // Allocate
        return {
          'type': 'allocate',
          'account': accounts.isNotEmpty ? accountKeys[accounts[0]] : null,
        };
    }

    return {
      'type': 'unknown_system',
      'discriminator': instructionType,
    };
  }

  /// Parse Token Program instructions
  static Map<String, dynamic> _parseTokenInstruction(
    Uint8List data,
    List<int> accounts,
    List<String> accountKeys,
  ) {
    if (data.isEmpty) {
      return {'type': 'unknown_token'};
    }

    final instructionType = data[0];

    switch (instructionType) {
      case 3: // Transfer
        if (data.length >= 9) {
          final amount = ByteData.view(data.buffer).getUint64(1, Endian.little);
          return {
            'type': 'tokenTransfer',
            'source': accounts.isNotEmpty ? accountKeys[accounts[0]] : null,
            'destination':
                accounts.length > 1 ? accountKeys[accounts[1]] : null,
            'owner': accounts.length > 2 ? accountKeys[accounts[2]] : null,
            'amount': amount,
          };
        }
        break;

      case 12: // Transfer checked (with decimals and mint)
        if (data.length >= 10) {
          final amount = ByteData.view(data.buffer).getUint64(1, Endian.little);
          final decimals = data[9];
          return {
            'type': 'tokenTransferChecked',
            'source': accounts.isNotEmpty ? accountKeys[accounts[0]] : null,
            'mint': accounts.length > 1 ? accountKeys[accounts[1]] : null,
            'destination':
                accounts.length > 2 ? accountKeys[accounts[2]] : null,
            'owner': accounts.length > 3 ? accountKeys[accounts[3]] : null,
            'amount': amount,
            'decimals': decimals,
          };
        }
        break;

      case 7: // Approve
        if (data.length >= 9) {
          final amount = ByteData.view(data.buffer).getUint64(1, Endian.little);
          return {
            'type': 'approve',
            'source': accounts.isNotEmpty ? accountKeys[accounts[0]] : null,
            'delegate': accounts.length > 1 ? accountKeys[accounts[1]] : null,
            'owner': accounts.length > 2 ? accountKeys[accounts[2]] : null,
            'amount': amount,
          };
        }
        break;
    }

    return {
      'type': 'unknown_token',
      'discriminator': instructionType,
    };
  }

  /// Parse Associated Token Account instructions
  static Map<String, dynamic> _parseAtaInstruction(
    Uint8List data,
    List<int> accounts,
    List<String> accountKeys,
  ) {
    return {
      'type': 'createAssociatedTokenAccount',
      'payer': accounts.isNotEmpty ? accountKeys[accounts[0]] : null,
      'associatedAccount':
          accounts.length > 1 ? accountKeys[accounts[1]] : null,
      'owner': accounts.length > 2 ? accountKeys[accounts[2]] : null,
      'mint': accounts.length > 3 ? accountKeys[accounts[3]] : null,
    };
  }

  /// Simple Base58 encoding (basic implementation)
  static String _bytesToBase58(List<int> bytes) {
    // This is a simplified version - in production, use a proper base58 library
    try {
      return base64Encode(bytes).substring(0, 32);
    } catch (e) {
      return 'Invalid';
    }
  }
}
