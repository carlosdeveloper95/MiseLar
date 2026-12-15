import 'perfil.dart';

/// Endereço para instalar/abrir a app, posto no build (`--dart-define=LINK_APP=...`).
/// Vazio quando não está configurado: o convite vai sem link.
const linkApp = String.fromEnvironment('LINK_APP');

/// Texto pronto a partilhar (WhatsApp, email, SMS) para quem foi convidado.
/// A app não envia emails de convite: é a administração que o partilha.
String textoConvite({
  required String instituicao,
  required String email,
  required Perfil perfil,
  required bool receber,
  required bool pratosMenus,
  String? link = linkApp,
}) {
  final extras = [
    if (perfil == Perfil.cozinha && receber) 'Receber mercadoria',
    if (perfil == Perfil.cozinha && pratosMenus) 'Pratos e menus',
  ];
  final papel = extras.isEmpty ? perfil.rotulo : '${perfil.rotulo}, com ${extras.join(' e ')}';
  final instalar = (link == null || link.trim().isEmpty)
      ? '1. Instale ou abra o StockLar.'
      : '1. Instale ou abra o StockLar: ${link.trim()}';

  return 'Olá! Tem um convite para entrar na equipa de $instituicao no StockLar (perfil: $papel).\n'
      '\n'
      'Para entrar:\n'
      '$instalar\n'
      '2. Toque em "Criar conta" e use o email "$email" (tem de ser este email).\n'
      '3. Confirme o email na mensagem que vai receber.\n'
      '4. Entre na aplicação: fica logo na equipa.';
}

/// "nunca", "hoje", "ontem" ou "há N dias" (dias de calendário, hora local).
String descreverUltimoAcesso(DateTime? quando, DateTime agora) {
  if (quando == null) return 'nunca';
  final q = quando.toLocal();
  final a = agora.toLocal();
  final dias = DateTime.utc(a.year, a.month, a.day).difference(DateTime.utc(q.year, q.month, q.day)).inDays;
  if (dias <= 0) return 'hoje';
  if (dias == 1) return 'ontem';
  return 'há $dias dias';
}
