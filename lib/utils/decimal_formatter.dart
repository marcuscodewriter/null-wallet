import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'dart:math' as math;

class DecimalTextInputFormatter extends TextInputFormatter {
  final int decimalRange;

  DecimalTextInputFormatter({this.decimalRange = 6});

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    // If empty, return empty
    if (newValue.text.isEmpty) {
      return newValue;
    }

    // Allow keeping just a "."
    if (newValue.text == '.') {
      return const TextEditingValue(
        text: '0.',
        selection: TextSelection.collapsed(offset: 2),
      );
    }

    // Handle "0" as initial character
    if (newValue.text == '0' && oldValue.text.isEmpty) {
      return newValue;
    }

    // Split integer and decimal parts
    List<String> parts = newValue.text.split('.');
    String integerPart = parts[0].replaceAll(',', '');

    // Check if input is valid number
    if (integerPart.isNotEmpty && int.tryParse(integerPart) == null) {
      return oldValue;
    }

    String? decimalPart;
    if (parts.length > 1) {
      decimalPart = parts[1];
      // Limit decimal places
      if (decimalPart.length > decimalRange) {
        decimalPart = decimalPart.substring(0, decimalRange);
      }
    } else if (newValue.text.endsWith('.')) {
      decimalPart = ""; // Ends with decimal point
    }

    // Format integer part with commas
    final formatter = NumberFormat('#,###');
    String newText =
        integerPart.isEmpty ? '' : formatter.format(int.parse(integerPart));

    // Reconstruct the text
    if (decimalPart != null) {
      newText += '.$decimalPart';
    }

    // Calculate new cursor position
    // Logic: count how many non-separator chars were before the cursor in the original text,
    // then find the position in the new text that has the same number of non-separator chars.

    int cursorInUnformatted = 0;
    for (int i = 0; i < newValue.selection.end; i++) {
      if (i < newValue.text.length && newValue.text[i] != ',') {
        cursorInUnformatted++;
      }
    }

    int newCursorOffset = 0;
    int count = 0;
    for (int i = 0; i < newText.length; i++) {
      if (newText[i] != ',') {
        count++;
      }
      newCursorOffset++;
      if (count == cursorInUnformatted) {
        break;
      }
    }

    // Safety clamp
    newCursorOffset = math.min(newCursorOffset, newText.length);

    return TextEditingValue(
      text: newText,
      selection: TextSelection.collapsed(offset: newCursorOffset),
    );
  }
}
