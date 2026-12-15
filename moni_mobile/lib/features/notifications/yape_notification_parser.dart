/// Convierte una notificación de Yape en un yapeo recibido.
///
/// Solo reconoce dinero que ENTRA. Los yapeos que envías ya llegan por correo,
/// así que se ignoran aquí para no duplicarlos.
///
/// IMPORTANTE: los textos están basados en el formato habitual de Yape
/// ("Juan P. te envió un pago por S/ 10"). Si Yape cambia el texto, agrega el
/// caso real a test/yape_notification_parser_test.dart y ajusta las frases.
library;

class YapeIncome {
  const YapeIncome({
    required this.amount,
    required this.currency,
    required this.counterparty,
  });

  final double amount;
  final String currency;

  /// Quien te yapeó, o null si la notificación no lo dice.
  final String? counterparty;
}

/// Frases que indican que te yapearon.
final _incomeRe = RegExp(
  r'(te envi[oó] un pago|te yape[oó]|te yapearon|recibiste|has recibido|te (han )?(enviado|transferido))',
  caseSensitive: false,
);

/// Frases de dinero que sale (ya llega por correo) o de avisos que no son pagos.
final _ignoreRe = RegExp(
  r'(yapeaste|enviaste|pagaste|realizaste|promo|oferta|sorteo|descuento|gana |c[oó]digo de verificaci[oó]n)',
  caseSensitive: false,
);

final _amountRe = RegExp(
  r'(S/\.?|PEN|US\$|USD|\$)\s*(\d{1,3}(?:,\d{3})+(?:\.\d{1,2})?|\d+(?:\.\d{1,2})?)',
  caseSensitive: false,
);

/// Nombre antes de "te envió un pago" o "te yapeó".
final _senderRe = RegExp(
  r'^(?:yape\s*!?\s*)?[¡!]?\s*(.+?)\s+te (?:envi[oó]|yape[oó])',
  caseSensitive: false,
);

YapeIncome? parseYapeNotification(String title, String text) {
  final body = _normalize(text);
  final all = _normalize('$title $text');
  if (all.isEmpty) return null;
  if (_ignoreRe.hasMatch(all) || !_incomeRe.hasMatch(all)) return null;

  final money = _amountRe.firstMatch(body) ?? _amountRe.firstMatch(all);
  if (money == null) return null;
  final symbol = money.group(1)!.toUpperCase();
  final amount = double.tryParse(money.group(2)!.replaceAll(',', ''));
  if (amount == null || amount <= 0) return null;

  return YapeIncome(
    amount: (amount * 100).round() / 100,
    currency: symbol.startsWith('S/') || symbol == 'PEN' ? 'PEN' : 'USD',
    counterparty: _sender(body) ?? _sender(_normalize(title)),
  );
}

String? _sender(String text) {
  final m = _senderRe.firstMatch(text);
  if (m == null) return null;
  final name = m.group(1)!.replaceAll('*', '').replaceAll(RegExp(r'\s{2,}'), ' ').trim();
  if (name.length < 2 || RegExp(r'^[\d\s*\-]+$').hasMatch(name)) return null;
  return name.length > 120 ? name.substring(0, 120) : name;
}

String _normalize(String s) =>
    s.replaceAll('\u00a0', ' ').replaceAll(RegExp(r'\s+'), ' ').trim();
