// Los textos están basados en el formato habitual de las alertas bancarias
// peruanas, no en notificaciones reales de Interbank. Reemplázalos por copias
// reales (Ajustes > Notificaciones capturadas > tocar para copiar).
import 'package:flutter_test/flutter_test.dart';
import 'package:moni_mobile/features/notifications/interbank_notification_parser.dart';

void main() {
  group('Plin', () {
    test('recibido: "Recibiste S/ X de NOMBRE"', () {
      final r = parseInterbankNotification(
          'Plin recibido', 'Recibiste S/ 50.00 de Juan Pérez por Plin.');
      expect(r, isNotNull);
      expect(r!.isIncome, isTrue);
      expect(r.amount, 50);
      expect(r.currency, 'PEN');
      expect(r.kind, BankTxKind.plin);
      expect(r.counterparty, 'Juan Pérez');
      expect(r.description, 'Plin de Juan Pérez');
      expect(r.confident, isTrue);
    });

    test('recibido: "NOMBRE te plineó S/ X"', () {
      final r = parseInterbankNotification(
          '¡Te plinearon!', 'María L* te plineó S/ 1,250.50');
      expect(r!.isIncome, isTrue);
      expect(r.amount, 1250.5);
      expect(r.counterparty, 'María L');
    });

    test('recibido: "NOMBRE te envió" con prefijo en el texto', () {
      final r = parseInterbankNotification(
          'Interbank', '¡Plin recibido! Carlos Ruiz te envió S/ 12.');
      expect(r!.isIncome, isTrue);
      expect(r.counterparty, 'Carlos Ruiz');
    });

    test('enviado: "Enviaste S/ X a NOMBRE"', () {
      final r = parseInterbankNotification(
          'Plin enviado', 'Enviaste S/ 20.00 a Maria Lopez con Plin desde tu cuenta.');
      expect(r!.isIncome, isFalse);
      expect(r.amount, 20);
      expect(r.kind, BankTxKind.plin);
      expect(r.counterparty, 'Maria Lopez');
      expect(r.description, 'Plin a Maria Lopez');
      expect(r.confident, isTrue);
    });

    test('enviado sin nombre: va a revisar', () {
      final r = parseInterbankNotification('Interbank', 'Plin enviado por S/ 5.00');
      expect(r!.isIncome, isFalse);
      expect(r.counterparty, isNull);
      expect(r.description, 'Plin enviado');
      expect(r.confident, isFalse);
    });

    test('monto desde 1 sol', () {
      final r = parseInterbankNotification('Plin', 'Recibiste S/ 1 de Ana Díaz');
      expect(r!.amount, 1);
    });
  });

  group('Tarjeta', () {
    test('consumo con comercio', () {
      final r = parseInterbankNotification('Consumo con tu tarjeta',
          'Consumo de S/ 25.90 en RAPPI*PERU con tu Tarjeta de Débito ****1234.');
      expect(r!.isIncome, isFalse);
      expect(r.amount, 25.9);
      expect(r.kind, BankTxKind.card);
      expect(r.counterparty, 'RAPPI*PERU');
      expect(r.description, 'RAPPI*PERU');
    });

    test('compra en dólares, el número de tienda no entra en el nombre', () {
      final r = parseInterbankNotification(
          'Compra aprobada', 'Realizaste una compra por US\$ 9.99 en NETFLIX.COM el 14/12.');
      expect(r!.currency, 'USD');
      expect(r.amount, 9.99);
      expect(r.counterparty, 'NETFLIX.COM');
    });

    test('devolución de compra: ingreso, pero a revisar', () {
      final r = parseInterbankNotification(
          'Interbank', 'Devolución de compra por S/ 30.00 en SAGA FALABELLA');
      expect(r!.isIncome, isTrue);
      expect(r.confident, isFalse);
    });
  });

  group('Transferencias y otros', () {
    test('transferencia recibida', () {
      final r = parseInterbankNotification('Transferencia recibida',
          'Te transfirieron S/ 1,500.00 de EMPRESA SAC a tu cuenta.');
      expect(r!.isIncome, isTrue);
      expect(r.kind, BankTxKind.transfer);
      expect(r.counterparty, 'EMPRESA SAC');
      expect(r.description, 'Transferencia de EMPRESA SAC');
    });

    test('transferencia enviada', () {
      final r = parseInterbankNotification(
          'Interbank', 'Transferiste S/ 300.00 a Pedro Gómez.');
      expect(r!.isIncome, isFalse);
      expect(r.kind, BankTxKind.transfer);
      expect(r.counterparty, 'Pedro Gómez');
    });

    test('retiro en cajero', () {
      final r = parseInterbankNotification(
          'Retiro', 'Retiro de S/ 100.00 en GLOBALNET MIRAFLORES con tu tarjeta.');
      expect(r!.isIncome, isFalse);
      expect(r.kind, BankTxKind.withdrawal);
      expect(r.counterparty, 'GLOBALNET MIRAFLORES');
    });
  });

  group('Se ignora', () {
    test('códigos, promociones y operaciones rechazadas', () {
      expect(parseInterbankNotification('Interbank', 'Tu código de verificación es 123456'), isNull);
      expect(parseInterbankNotification('Interbank', '¡Gana S/ 500 en el sorteo de Navidad!'), isNull);
      expect(parseInterbankNotification('Interbank',
          'Compra rechazada por S/ 80.00 en TIENDA X'), isNull);
      expect(parseInterbankNotification('Interbank',
          'Recuerda: tu tarjeta vence el 20/12. Pago mínimo S/ 150.00'), isNull);
    });

    test('mensajes sin monto o sin movimiento', () {
      expect(parseInterbankNotification('Interbank', 'Recibiste un mensaje nuevo'), isNull);
      expect(parseInterbankNotification('Interbank', 'Tu saldo disponible es S/ 1,000.00'), isNull);
      expect(parseInterbankNotification('', ''), isNull);
    });
  });
}
