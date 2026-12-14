import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../domain/fatura.dart';

class ErroLeituraFatura implements Exception {
  const ErroLeituraFatura(this.mensagem);

  final String mensagem;

  @override
  String toString() => mensagem;
}

const _falhaGeral = 'Não foi possível ler a fatura. Tente outra vez ou preencha à mão.';

/// Mensagem para mostrar quando a função `ler-fatura` responde com erro.
String mensagemErroFatura(int estado, Object? detalhes) {
  if (detalhes is Map && detalhes['mensagem'] is String && (detalhes['mensagem'] as String).trim().isNotEmpty) {
    return detalhes['mensagem'] as String;
  }
  return switch (estado) {
    401 => 'A sessão expirou. Entre outra vez.',
    403 => 'Só a administração pode ler faturas.',
    413 => 'O ficheiro é demasiado grande (máximo 8 MB).',
    415 => 'Use uma fotografia ou um PDF.',
    422 => 'Não encontrei artigos neste documento. É uma fatura?',
    503 => 'A leitura de faturas ainda não está configurada.',
    _ => _falhaGeral,
  };
}

/// Lê faturas com a função `ler-fatura` e consulta as associações aprendidas.
class LeitorFaturas {
  LeitorFaturas(this._cliente);

  final SupabaseClient _cliente;

  /// [tipo]: `image/jpeg`, `image/png`, `image/webp` ou `application/pdf`.
  Future<FaturaLida> ler(Uint8List bytes, String tipo) async {
    try {
      final r = await _cliente.functions.invoke('ler-fatura', body: {'tipo': tipo, 'dados': base64Encode(bytes)});
      final dados = r.data is String ? jsonDecode(r.data as String) : r.data;
      return FaturaLida.deJson(Map<String, dynamic>.from(dados as Map));
    } on FunctionException catch (e) {
      throw ErroLeituraFatura(mensagemErroFatura(e.status, e.details));
    } on ErroLeituraFatura {
      rethrow;
    } catch (_) {
      throw const ErroLeituraFatura(_falhaGeral);
    }
  }

  /// Associação aprendida para cada linha (mesma ordem), ou `null`.
  Future<List<AssociacaoArtigo?>> associacoes(FaturaLida f) async {
    final r = await _cliente.rpc<dynamic>('associacoes_fatura', params: {'p_fatura': f.paraAssociacoes()});
    return [
      for (final a in (r as List? ?? const []))
        a == null ? null : AssociacaoArtigo.deJson(Map<String, dynamic>.from(a as Map)),
    ];
  }
}

final leitorFaturasProvider = Provider<LeitorFaturas>(
  (ref) => LeitorFaturas(ref.watch(clienteSupabaseProvider)),
);
