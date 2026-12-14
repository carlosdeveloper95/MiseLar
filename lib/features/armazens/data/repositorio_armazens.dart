import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../../../core/utils/erros.dart';
import '../domain/armazem.dart';

class RepositorioArmazens {
  RepositorioArmazens(this._cliente);

  final SupabaseClient _cliente;

  /// Todos os armazéns da instituição atual: ativos primeiro, por nome.
  Future<List<Armazem>> listar() async {
    final linhas = await _cliente.from('armazens').select('id, nome, ativo').order('nome', ascending: true);
    final lista = linhas.map(Armazem.deMapa).toList();
    return [...lista.where((a) => a.ativo), ...lista.where((a) => !a.ativo)];
  }

  Future<ArmazensPredefinidos> predefinidos() async {
    final linhas = await _cliente.rpc<List<dynamic>>('armazens_predefinidos');
    if (linhas.isEmpty) return const ArmazensPredefinidos();
    final m = linhas.first as Map<String, dynamic>;
    return ArmazensPredefinidos(
      rececaoId: m['armazem_rececao_id'] as String?,
      destinoTransferenciasId: m['armazem_destino_transferencias_id'] as String?,
    );
  }

  Future<void> criar(String nome) => _comMensagens(() => _cliente.from('armazens').insert({'nome': nome.trim()}));

  Future<void> renomear(String id, String nome) => _alterar(id, {'nome': nome.trim()});

  Future<void> definirAtivo(String id, bool ativo) => _alterar(id, {'ativo': ativo});

  Future<void> definirPredefinidos({
    required String instituicaoId,
    required String? rececaoId,
    required String? destinoTransferenciasId,
  }) async {
    final alteradas = await _comMensagens(() => _cliente
        .from('instituicoes')
        .update({
          'armazem_rececao_id': rececaoId,
          'armazem_destino_transferencias_id': destinoTransferenciasId,
        })
        .eq('id', instituicaoId)
        .select('id'));
    if (alteradas.isEmpty) throw const ErroApp('Só a administração pode alterar os armazéns predefinidos.');
  }

  Future<void> _alterar(String id, Map<String, dynamic> valores) async {
    final alteradas = await _comMensagens(() => _cliente.from('armazens').update(valores).eq('id', id).select('id'));
    // O RLS não dá erro quando não deixa alterar: simplesmente não altera nada.
    if (alteradas.isEmpty) throw const ErroApp('Só a administração pode alterar armazéns.');
  }

  Future<T> _comMensagens<T>(Future<T> Function() operacao) async {
    try {
      return await operacao();
    } on PostgrestException catch (e) {
      if (e.code == '23505' && e.message.contains('armazens_nome_unico')) {
        throw const ErroApp('Já existe um armazém com este nome.');
      }
      if (e.code == '23514' && e.message.contains('instituicoes_predefinidos_diferentes')) {
        throw const ErroApp('O armazém de receção e o destino das transferências têm de ser diferentes.');
      }
      if (e.code == '42501' && e.message.contains('row-level security')) {
        throw const ErroApp('Só a administração pode alterar armazéns.');
      }
      rethrow;
    }
  }
}

final repositorioArmazensProvider = Provider<RepositorioArmazens>(
  (ref) => RepositorioArmazens(ref.watch(clienteSupabaseProvider)),
);
