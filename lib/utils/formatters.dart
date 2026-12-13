import 'package:flutter/services.dart';
import 'package:intl/intl.dart';

class ThousandsSeparatorInputFormatter extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digitsOnly = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    if (digitsOnly.isEmpty) {
      return const TextEditingValue(
        text: '',
        selection: TextSelection.collapsed(offset: 0),
      );
    }

    final normalizedDigits = digitsOnly.replaceFirst(RegExp(r'^0+(?=\d)'), '');

    final rawCursor = newValue.selection.end.clamp(0, newValue.text.length);
    final digitsBeforeCursor =
        newValue.text.substring(0, rawCursor).replaceAll(RegExp(r'[^0-9]'), '').length;

    final formatted = AppFormatters.formatThousands(int.parse(normalizedDigits));

    int targetCursor = formatted.length;
    if (digitsBeforeCursor <= 0) {
      targetCursor = 0;
    } else {
      int seenDigits = 0;
      for (int i = 0; i < formatted.length; i++) {
        if (formatted.codeUnitAt(i) >= 48 && formatted.codeUnitAt(i) <= 57) {
          seenDigits++;
          if (seenDigits >= digitsBeforeCursor) {
            targetCursor = i + 1;
            break;
          }
        }
      }
    }

    return TextEditingValue(
      text: formatted,
      selection: TextSelection.collapsed(offset: targetCursor.clamp(0, formatted.length)),
    );
  }
}

class AppFormatters {
  static final NumberFormat _thousandsFormat = NumberFormat('#,###', 'id_ID');
  static final NumberFormat _currencyFormat = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp',
    decimalDigits: 0,
  );

  static final NumberFormat _tariffFormat = NumberFormat.currency(
    locale: 'id_ID',
    symbol: 'Rp',
    decimalDigits: 2,
  );

  static final NumberFormat _decimalFormat = NumberFormat('#,##0.0', 'id_ID');

  static String formatThousands(num amount) {
    return _thousandsFormat.format(amount.round()).replaceAll(',', '.');
  }

  static String formatRupiah(num amount) {
    return _currencyFormat.format(amount).replaceAll(' ', '');
  }

  static String formatTariff(num tariff) {
    return '${_tariffFormat.format(tariff).replaceAll(' ', '')} / kWh';
  }

  static String formatKwh(double kwh) {
    if (kwh == kwh.roundToDouble()) {
      return kwh.toInt().toString();
    }
    return _decimalFormat.format(kwh);
  }

  static String formatHeaderDate(DateTime date) {
    try {
      return DateFormat('EEEE, d MMMM', 'id_ID').format(date);
    } catch (_) {
      return DateFormat('EEEE, d MMMM').format(date);
    }
  }

  static String formatDate(DateTime date) {
    try {
      return DateFormat('d MMMM yyyy', 'id_ID').format(date);
    } catch (_) {
      return DateFormat('d MMMM yyyy').format(date);
    }
  }

  static String formatDateShort(DateTime date) {
    try {
      return DateFormat('d MMM yyyy', 'id_ID').format(date);
    } catch (_) {
      return DateFormat('d MMM yyyy').format(date);
    }
  }

  static String formatDateTime(DateTime date) {
    try {
      final dateStr = DateFormat('d MMMM yyyy', 'id_ID').format(date);
      final timeStr = DateFormat('HH.mm').format(date);
      return '$dateStr • $timeStr';
    } catch (_) {
      final dateStr = DateFormat('d MMMM yyyy').format(date);
      final timeStr = DateFormat('HH:mm').format(date);
      return '$dateStr • $timeStr';
    }
  }

  static String formatTimeOnly(DateTime date) {
    try {
      return DateFormat('HH.mm').format(date);
    } catch (_) {
      return DateFormat('HH:mm').format(date);
    }
  }

  static String formatRecordedTime(DateTime date) {
    try {
      final d = DateFormat('d MMM yyyy', 'id_ID').format(date);
      final t = DateFormat('HH.mm').format(date);
      return 'Dicatat $d - $t';
    } catch (_) {
      final d = DateFormat('d MMM yyyy').format(date);
      final t = DateFormat('HH:mm').format(date);
      return 'Dicatat $d - $t';
    }
  }
}
