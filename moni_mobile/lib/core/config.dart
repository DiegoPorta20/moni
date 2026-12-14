/// Valores inyectados en tiempo de compilación con
/// `flutter run --dart-define-from-file=config.json`.
class AppConfig {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseKey = String.fromEnvironment('SUPABASE_KEY');

  /// URL de la aplicación web de Apps Script que lee los correos
  /// (termina en `/exec`). Opcional: sin ella no se puede sincronizar.
  static const syncUrl = String.fromEnvironment('MONI_SYNC_URL');

  static bool get isConfigured =>
      supabaseUrl.isNotEmpty && supabaseKey.isNotEmpty;

  static bool get isSyncConfigured => syncUrl.startsWith('https://');
}
