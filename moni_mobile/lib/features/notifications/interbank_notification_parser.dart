/// Convierte una notificación de la app de Interbank en un movimiento.
///
/// Reconoce Plin enviado y recibido, compras con tarjeta, transferencias y
/// retiros. Lo que no es un movimiento de dinero (códigos, promociones,
/// operaciones rechazadas) devuelve null.
///
/// IMPORTANTE: las frases se basan en el formato habitual de las alertas
/// bancarias peruanas, no en notificaciones reales de Interbank. Cuando una no
/// se entienda, cópiala desde Ajustes > Notificaciones capturadas, agrégala a
/// test/interbank_notification_parser_test.dart y ajusta las frases de abajo.
library;

enum BankTxKind { plin, card, transfer, withdrawal, other }

class BankNotification {
  const BankNotification({
    required this.isIncome,
    required this.amount,
    required this.currency,
    required this.kind,
    required this.counterparty,
    required this.confident,
  });

  final bool isIncome;
  final double amount;
  final String currency;
  final BankTxKind kind;

  /// Persona o comercio, o null si la notificación no lo dice.
  final String? counterparty;

  /// false si el texto es ambiguo: el movimiento debe ir a "Por revisar".
  final bool confident;

  /// Texto corto para la lista de movimientos, por ejemplo "Plin a Juan Pérez".
  String get description {
    final who = counterparty;
    return switch (kind) {
      BankTxKind.plin => who == null
          ? (isIncome ? 'Plin recibido' : 'Plin enviado')
          : (isIncome ? 'Plin de $who' : 'Plin a $who'),
      BankTxKind.transfer => who == null
          ? (isIncome ? 'Transferencia recibida' : 'Transferencia enviada')
          : (isIncome ? 'Transferencia de $who' : 'Transferencia a $who'),
      BankTxKind.card => who ?? 'Compra con tarjeta',
      BankTxKind.withdrawal => who == null ? 'Retiro de efectivo' : 'Retiro en $who',
      BankTxKind.other => who ?? (isIncome ? 'Ingreso Interbank' : 'Gasto Interbank'),
    };
  }
}

// Todas las frases se comparan sin tildes y en minúsculas (ver [_fold]).

/// Avisos que mencionan montos pero no son un movimiento hecho.
final _ignoreRe = RegExp(
  r'(codigo|clave|token|contrasena|promo|oferta|sorteo|descuento|cashback|'
  r'\bgana\b|ganaste|participa|campana|prestamo|rechaz|denegad|no se pudo|'
  r'no pudimos|fallid|intento|pendiente|programad|vence|vencimiento|recuerda|'
  r'estado de cuenta|afilia|inicio de sesion|nuevo dispositivo|tipo de cambio)',
);

final _incomeRe = RegExp(
  r'(recibiste|has recibido|te (envio|enviaron|ha enviado|han enviado|plineo|'
  r'plinearon|transfirio|transfirieron|deposito|depositaron|abono|abonaron|'
  r'pago|pagaron|yapeo|yapearon|llego)|plin recibido|transferencia recibida|'
  r'deposito recibido|\babono\b|ingreso de|devolucion|reembolso|extorno)',
);

final _expenseRe = RegExp(
  r'(enviaste|plineaste|transferiste|pagaste|compraste|retiraste|yapeaste|'
  r'realizaste|hiciste|plin enviado|transferencia enviada|envio exitoso|'
  r'pago exitoso|pago realizado|\bconsumo|\bcompra\b|\bretiro\b|\bcargo\b|se debito|debitamos)',
);

final _amountRe = RegExp(
  r'(S/\.?|PEN|US\$|USD|\$)\s*(\d{1,3}(?:,\d{3})+(?:\.\d{1,2})?|\d+(?:\.\d{1,2})?)',
  caseSensitive: false,
);

/// Final de un nombre: puntuación, otra frase ("con tu tarjeta", "el 12/12")
/// o un número ("TAMBO 123" queda en "TAMBO").
const _stop = r'(?=\s*(?:$|[,;!\n(:]|\.(?:\s|$)|\s(?:con|por|desde|mediante|via|'
    r'hacia|hoy|a las|(?:a|en|de) (?:tu|su)|el|tu|su|nro|ref|operacion|fecha)\b|\s\d))';

/// Nombre o comercio: empieza con letra; sin "/" ni "$" para no tomar "S/ 10".
const _name = r"([a-zñ][a-z0-9ñ.*&'\- ]*?)";

/// "Juan Pérez te envió S/ 10": el nombre está antes del verbo.
final _senderBeforeRe = RegExp(
  r'(^|[.!¡:]\s*)' r"([a-zñ][a-z0-9ñ.*&'\- ]*?)"
  r'\s+te\s+(?:envio|enviaron|plineo|transfirio|pago|deposito|yapeo)\b',
);
final _fromRe = RegExp(r'(\b(?:de|desde)\s+(?!tu\b|su\b|la cuenta\b|cuenta\b))' '$_name$_stop');
final _toRe = RegExp(r'(\ba\s+(?!tu\b|su\b|las\b|la cuenta\b|cuenta\b|traves\b))' '$_name$_stop');
final _atRe = RegExp(r'(\ben\s+(?!tu\b|su\b|la\b|el\b|linea\b|cuenta\b|cuotas\b))' '$_name$_stop');

const _notNames = {
  'plin', 'interbank', 'cuenta', 'tarjeta', 'tu cuenta', 'tu tarjeta', 'ti',
  'efectivo', 'soles', 'dolares', 'cajero',
};

BankNotification? parseInterbankNotification(String title, String text) {
  final body = _normalize(text);
  final all = _normalize('$title $text');
  if (all.isEmpty) return null;
  final folded = _fold(all);
  if (_ignoreRe.hasMatch(folded)) return null;

  final income = _incomeRe.firstMatch(folded);
  final expense = _expenseRe.firstMatch(folded);
  if (income == null && expense == null) return null;
  // Si hay frases de los dos tipos ("devolución de compra"), manda la primera.
  final isIncome =
      expense == null || (income != null && income.start < expense.start);
  final ambiguous = income != null && expense != null;

  final money = _amountRe.firstMatch(body) ?? _amountRe.firstMatch(all);
  if (money == null) return null;
  final symbol = money.group(1)!.toUpperCase();
  final amount = double.tryParse(money.group(2)!.replaceAll(',', ''));
  if (amount == null || amount <= 0) return null;

  final kind = _kind(folded);
  final counterparty = _counterparty(all, folded, isIncome, kind);

  return BankNotification(
    isIncome: isIncome,
    amount: (amount * 100).round() / 100,
    currency: symbol.startsWith('S/') || symbol == 'PEN' ? 'PEN' : 'USD',
    kind: kind,
    counterparty: counterparty,
    confident: !ambiguous && counterparty != null,
  );
}

BankTxKind _kind(String folded) {
  if (folded.contains('plin')) return BankTxKind.plin;
  if (RegExp(r'\bretir').hasMatch(folded)) return BankTxKind.withdrawal;
  if (RegExp(r'(tarjeta|consumo|\bcompra|\*{1,}\d{4}|\bvisa\b|mastercard|amex)')
      .hasMatch(folded)) {
    return BankTxKind.card;
  }
  if (RegExp(r'(transfer|\bcci\b|deposit)').hasMatch(folded)) return BankTxKind.transfer;
  return BankTxKind.other;
}

String? _counterparty(String all, String folded, bool isIncome, BankTxKind kind) {
  final patterns = isIncome
      ? [_senderBeforeRe, _fromRe]
      : switch (kind) {
          BankTxKind.card || BankTxKind.withdrawal => [_atRe, _toRe],
          _ => [_toRe, _atRe],
        };
  for (final re in patterns) {
    for (final m in re.allMatches(folded)) {
      // El grupo 1 es lo que va antes del nombre; el 2, el nombre. Se corta del
      // texto original para conservar mayúsculas y tildes.
      final start = m.start + m.group(1)!.length;
      final name = _clean(all.substring(start, start + m.group(2)!.length));
      if (name != null) return name;
    }
  }
  return null;
}

String? _clean(String raw) {
  final name = raw
      .replaceAll(RegExp(r'\s{2,}'), ' ')
      .replaceAll(RegExp(r"[\s*.\-']+$"), '')
      .trim();
  if (name.length < 2 || !RegExp(r'[A-Za-zÀ-ÿ]{2}').hasMatch(name)) return null;
  if (_notNames.contains(_fold(name))) return null;
  return name.length > 120 ? name.substring(0, 120) : name;
}

String _normalize(String s) =>
    s.replaceAll('\u00a0', ' ').replaceAll(RegExp(r'[ \t]+'), ' ').replaceAll(RegExp(r'\s*\n\s*'), '\n').trim();

/// Minúsculas sin tildes. Cambia una letra por otra, así que las posiciones
/// coinciden con el texto original.
String _fold(String s) {
  const from = 'áàäâéèëêíìïîóòöôúùüûÁÀÄÂÉÈËÊÍÌÏÎÓÒÖÔÚÙÜÛÑ';
  const to = 'aaaaeeeeiiiioooouuuuaaaaeeeeiiiioooouuuuñ';
  final buf = StringBuffer();
  for (final ch in s.split('')) {
    final i = from.indexOf(ch);
    buf.write(i >= 0 ? to[i] : ch.toLowerCase());
  }
  return buf.toString();
}
