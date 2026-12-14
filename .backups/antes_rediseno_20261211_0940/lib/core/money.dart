import 'package:intl/intl.dart';

const currencySymbols = {'PEN': 'S/', 'USD': r'US$'};

final _number = NumberFormat('#,##0.00', 'en_US');

/// Formatea céntimos como `S/ 1,234.50`. Con [signed] agrega `+` o `-`.
String formatMoney(int cents, String currency, {bool signed = false}) {
  final symbol = currencySymbols[currency] ?? currency;
  final sign = !signed
      ? (cents < 0 ? '-' : '')
      : (cents < 0 ? '-' : '+');
  return '$sign$symbol ${_number.format(cents.abs() / 100)}';
}

/// Convierte lo que escribe el usuario a céntimos.
/// Acepta `12`, `12.5`, `12,50`, `1,234.50` y `1.234,50`.
/// Devuelve null si no es un monto válido mayor que cero.
int? parseAmountToCents(String input) {
  var s = input.trim().replaceAll(' ', '');
  if (s.isEmpty) return null;

  final lastDot = s.lastIndexOf('.');
  final lastComma = s.lastIndexOf(',');
  if (lastDot >= 0 && lastComma >= 0) {
    // El separador que aparece último es el decimal.
    final decimal = lastDot > lastComma ? '.' : ',';
    final thousands = decimal == '.' ? ',' : '.';
    s = s.replaceAll(thousands, '').replaceAll(decimal, '.');
  } else if (lastComma >= 0) {
    // Solo comas: decimal si hay 1 o 2 dígitos después de la última.
    final digitsAfter = s.length - lastComma - 1;
    final isDecimal = digitsAfter > 0 &&
        digitsAfter <= 2 &&
        ','.allMatches(s).length == 1;
    s = isDecimal ? s.replaceAll(',', '.') : s.replaceAll(',', '');
  }

  if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(s)) return null;
  final parts = s.split('.');
  final whole = int.parse(parts[0]);
  final frac = parts.length > 1 ? int.parse(parts[1].padRight(2, '0')) : 0;
  final cents = whole * 100 + frac;
  return cents > 0 ? cents : null;
}
