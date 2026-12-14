import 'package:intl/intl.dart';

/// Localização usada em toda a app.
const codigoLocale = 'pt_PT';

final _data = DateFormat('dd/MM/yyyy', codigoLocale);
final _dataHora = DateFormat('dd/MM/yyyy HH:mm', codigoLocale);
final _dataExtenso = DateFormat("EEEE, d 'de' MMMM", codigoLocale);

/// AAAA-MM-DD (para enviar ao servidor).
String dataIso(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

String formatarData(DateTime data) => _data.format(data.toLocal());
String formatarDataHora(DateTime data) => _dataHora.format(data.toLocal());

/// "segunda-feira, 14 de dezembro"
String formatarDataExtenso(DateTime data) => _dataExtenso.format(data.toLocal());

/// Cumprimento conforme a hora do dia.
String cumprimento(DateTime agora) {
  final h = agora.hour;
  if (h >= 5 && h < 13) return 'Bom dia';
  if (h >= 13 && h < 20) return 'Boa tarde';
  return 'Boa noite';
}
