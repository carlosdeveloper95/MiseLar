import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/router/router.dart';
import 'core/supabase/supabase_providers.dart';
import 'core/tema/tema.dart';
import 'features/autenticacao/presentation/marca.dart';
import 'features/instituicoes/data/repositorio_instituicoes.dart';

/// Localização única da aplicação: português de Portugal.
const localeApp = Locale('pt', 'PT');

class StockLarApp extends ConsumerStatefulWidget {
  const StockLarApp({super.key});

  @override
  ConsumerState<StockLarApp> createState() => _StockLarAppState();
}

class _StockLarAppState extends ConsumerState<StockLarApp> {
  late final AppLifecycleListener _ciclo;

  @override
  void initState() {
    super.initState();
    // Ao voltar à app (estava em segundo plano), regista o último acesso.
    _ciclo = AppLifecycleListener(
      onResume: () {
        if (ref.read(utilizadorIdProvider) != null) {
          ref.read(repositorioInstituicoesProvider).registarAcesso();
        }
      },
    );
  }

  @override
  void dispose() {
    _ciclo.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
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
