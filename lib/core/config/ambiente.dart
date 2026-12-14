/// Configuração recebida em tempo de compilação com `--dart-define`
/// (ou `--dart-define-from-file=ambiente/local.json`).
abstract final class Ambiente {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabasePublishableKey = String.fromEnvironment('SUPABASE_PUBLISHABLE_KEY');

  static bool get configurado => supabaseUrl.isNotEmpty && supabasePublishableKey.isNotEmpty;
}
