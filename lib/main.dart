import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/date_symbol_data_local.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app.dart';
import 'core/config/ambiente.dart';
import 'core/tema/tema.dart';
import 'core/utils/datas.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  Intl.defaultLocale = codigoLocale;
  await initializeDateFormatting(codigoLocale);

  if (!Ambiente.configurado) {
    runApp(const _FaltaConfiguracao());
    return;
  }

  await Supabase.initialize(url: Ambiente.supabaseUrl, publishableKey: Ambiente.supabasePublishableKey);

  runApp(
    ProviderScope(
      // Os erros aparecem no ecrã com "Tentar outra vez"; não repetir às escondidas.
      retry: (tentativa, erro) => null,
      child: const StockLarApp(),
    ),
  );
}

/// Aviso para quem corre a app sem `--dart-define-from-file`.
class _FaltaConfiguracao extends StatelessWidget {
  const _FaltaConfiguracao();

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      theme: TemaApp.claro(),
      home: const Scaffold(
        body: Padding(
          padding: EdgeInsets.all(24),
          child: Center(
            child: Text(
              'Falta configurar a ligação ao Supabase.\n\n'
              'Corra a app com:\nflutter run --dart-define-from-file=ambiente/local.json',
            ),
          ),
        ),
      ),
    );
  }
}
