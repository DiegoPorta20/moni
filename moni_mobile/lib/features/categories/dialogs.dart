import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Pregunta si aplicar una regla recién creada a [count] movimientos anteriores.
Future<bool> confirmApplyRule(BuildContext context, String pattern, int count) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('¿Aplicar a movimientos anteriores?'),
      content: Text(
        count == 1
            ? 'Hay 1 movimiento anterior que menciona «$pattern». '
                '¿Quieres cambiarle la categoría?'
            : 'Hay $count movimientos anteriores que mencionan «$pattern». '
                '¿Quieres cambiarles la categoría?',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Solo los nuevos'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Aplicar'),
        ),
      ],
    ),
  );
  return result ?? false;
}

Future<bool> confirmDelete(BuildContext context, String title, String message) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(context).colorScheme.error,
            foregroundColor: Theme.of(context).colorScheme.onError,
          ),
          onPressed: () => Navigator.pop(context, true),
          child: const Text('Eliminar'),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// Mensaje legible para errores de Supabase.
String friendlyError(Object error) {
  if (error is PostgrestException && error.code == '23505') {
    return 'Ya existe uno con ese nombre.';
  }
  if (error is PostgrestException) return error.message;
  return 'Algo salió mal. Revisa tu conexión.';
}

void showError(BuildContext context, Object error) {
  ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text(friendlyError(error))));
}
