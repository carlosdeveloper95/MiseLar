import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../domain/resumo_importacao.dart';

class RepositorioImportacao {
  RepositorioImportacao(this._cliente);

  final SupabaseClient _cliente;

  /// O que a importação faria, sem gravar nada.
  Future<ResumoImportacao> simular(Map<String, dynamic> dados) => _importar(dados, gravar: false);

  /// Grava tudo, ou nada se houver erros (vêm no resumo, com `gravado` a falso).
  Future<ResumoImportacao> importar(Map<String, dynamic> dados) => _importar(dados, gravar: true);

  Future<ResumoImportacao> _importar(Map<String, dynamic> dados, {required bool gravar}) async {
    final r = await _cliente.rpc<dynamic>('importar_catalogo', params: {'p_dados': dados, 'p_gravar': gravar});
    return ResumoImportacao.fromJson(r as Map<String, dynamic>);
  }
}

final repositorioImportacaoProvider = Provider<RepositorioImportacao>(
  (ref) => RepositorioImportacao(ref.watch(clienteSupabaseProvider)),
);
