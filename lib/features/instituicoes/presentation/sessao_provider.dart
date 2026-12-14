import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/supabase/supabase_providers.dart';
import '../data/repositorio_instituicoes.dart';
import '../domain/instituicao.dart';
import '../domain/membro.dart';
import '../domain/sessao.dart';

/// Sessão atual: null sem utilizador autenticado.
/// Recarrega sozinha quando muda a pessoa autenticada.
class SessaoNotifier extends AsyncNotifier<Sessao?> {
  @override
  Future<Sessao?> build() async {
    final utilizadorId = ref.watch(utilizadorIdProvider);
    if (utilizadorId == null) return null;
    return ref.read(repositorioInstituicoesProvider).carregarSessao();
  }

  RepositorioInstituicoes get _repo => ref.read(repositorioInstituicoesProvider);

  Future<void> recarregar() async {
    ref.invalidateSelf();
    await future;
  }

  Future<void> criarInstituicao(String nome) async {
    await _repo.criarInstituicao(nome);
    await recarregar();
  }

  Future<void> mudarInstituicao(String instituicaoId) async {
    await _repo.definirInstituicaoAtual(instituicaoId);
    await recarregar();
  }

  Future<void> guardarDefinicoes({required String nome, required int diasAlertaValidade}) async {
    final atual = state.value?.instituicao;
    if (atual == null) return;
    await _repo.guardarDefinicoes(instituicaoId: atual.id, nome: nome, diasAlertaValidade: diasAlertaValidade);
    await recarregar();
  }

  Future<void> guardarMeuNome(String nome) async {
    final s = state.value;
    if (s == null) return;
    await _repo.guardarMeuNome(s.utilizadorId, nome);
    await recarregar();
  }
}

final sessaoProvider = AsyncNotifierProvider<SessaoNotifier, Sessao?>(SessaoNotifier.new);

/// Instituição atual (atalho). Só para usar em ecrãs que exigem instituição.
final instituicaoAtualProvider = Provider<Instituicao?>((ref) => ref.watch(sessaoProvider).value?.instituicao);

/// Membros da instituição atual.
final membrosProvider = FutureProvider<List<Membro>>((ref) {
  final instituicao = ref.watch(instituicaoAtualProvider);
  if (instituicao == null) return const [];
  return ref.read(repositorioInstituicoesProvider).listarMembros(instituicao.id);
});

/// Convites pendentes da instituição atual (só a administração os vê).
final convitesProvider = FutureProvider<List<Convite>>((ref) {
  final instituicao = ref.watch(instituicaoAtualProvider);
  if (instituicao == null) return const [];
  return ref.read(repositorioInstituicoesProvider).listarConvites();
});
