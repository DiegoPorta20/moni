// Los textos están basados en el formato habitual de las notificaciones de
// Yape. Reemplázalos por copias reales apenas tengas una captura.
import 'package:flutter_test/flutter_test.dart';
import 'package:moni_mobile/features/notifications/yape_notification_parser.dart';

void main() {
  test('pago recibido con nombre y código de seguridad', () {
    final r = parseYapeNotification(
      'Confirmación de Pago',
      'Yape! Madian Cor* te envió un pago por S/ 10. El cód. de seguridad es: 123',
    );
    expect(r, isNotNull);
    expect(r!.amount, 10);
    expect(r.currency, 'PEN');
    expect(r.counterparty, 'Madian Cor');
  });

  test('pago recibido con decimales y miles', () {
    final r = parseYapeNotification('Yape', 'Juan Pérez te yapeó S/ 1,250.50');
    expect(r!.amount, 1250.5);
    expect(r.counterparty, 'Juan Pérez');
  });

  test('sin nombre: se registra igual, sin contraparte', () {
    final r = parseYapeNotification('¡Te yapearon!', 'Recibiste S/ 25.00');
    expect(r!.amount, 25);
    expect(r.counterparty, isNull);
  });

  test('yapeo enviado: se ignora (ya llega por correo)', () {
    expect(parseYapeNotification('Yape', 'Yapeaste S/ 10 a Madian Cor*'), isNull);
  });

  test('publicidad y avisos sin monto: se ignoran', () {
    expect(parseYapeNotification('Yape', '¡Gana S/ 50 en el sorteo de Navidad!'), isNull);
    expect(parseYapeNotification('Yape', 'Recibiste un mensaje nuevo'), isNull);
  });
}
