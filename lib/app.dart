import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/router/router.dart';
import 'core/tema/tema.dart';
import 'features/autenticacao/presentation/marca.dart';

/// Localização única da aplicação: português de Portugal.
const localeApp = Locale('pt', 'PT');

class StockLarApp extends ConsumerWidget {
  const StockLarApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: nomeApp,
      debugShowCheckedModeBanner: false,
      theme: TemaApp.claro(),
      themeMode: ThemeMode.light,
      locale: localeApp,
      supportedLocales: const [localeApp],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: ref.watch(routerProvider),
    );
  }
}
