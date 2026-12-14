import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/tema/cores.dart';
import '../../../core/utils/datas.dart';
import '../../../core/utils/numeros.dart';
import '../../../core/widgets/dialogos.dart';
import '../../../core/widgets/estados.dart';
import '../../../core/widgets/secao.dart';
import '../../instituicoes/presentation/sessao_provider.dart';
import '../../stock/data/repositorio_stock.dart';
import '../../stock/presentation/stock_providers.dart';
import '../domain/rececao.dart';
import 'rececao_providers.dart';

/// Receções registadas, das mais recentes para as mais antigas.
class EcraRececoes extends ConsumerWidget {
  const EcraRececoes({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rececoes = ref.watch(rececoesProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Receções registadas')),
      body: rececoes.when(
        loading: () => const EstadoCarregamento(),
        error: (e, _) => EstadoErro(erro: e, aoTentarOutraVez: () => ref.invalidate(rececoesProvider)),
        data: (lista) => RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(rececoesProvider);
            await ref.read(rececoesProvider.future);
          },
          child: lista.isEmpty
              ? ListView(children: const [
                  EstadoVazio(
                    icone: Icons.local_shipping_outlined,
                    titulo: 'Ainda não há receções',
                    texto: 'As receções registadas aparecem aqui.',
                  ),
                ])
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  itemCount: lista.length,
                  itemBuilder: (context, i) => Conteudo(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _CartaoRececao(lista[i]),
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

class _CartaoRececao extends StatelessWidget {
  const _CartaoRececao(this.r);

  final RececaoRegistada r;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final n = r.linhas.length;
    final quem = r.fornecedor == null ? r.origem.rotulo : '${r.origem.rotulo} · ${r.fornecedor}';
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        title: Text('${formatarData(r.data)} · ${r.armazem}'),
        subtitle: Text(
          '$quem\n$n ${n == 1 ? 'produto' : 'produtos'}'
          '${r.temPrecos ? ' · ${formatarEuros(r.total)}' : ''}',
        ),
        isThreeLine: true,
        trailing: r.anulada ? const _EtiquetaAnulada() : const Icon(Icons.chevron_right_rounded),
        titleTextStyle: t.titleMedium?.copyWith(
          decoration: r.anulada ? TextDecoration.lineThrough : null,
          color: r.anulada ? Cores.tintaSuave : null,
        ),
        onTap: () => showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          builder: (_) => DetalheRececao(rececao: r),
        ),
      ),
    );
  }
}

class _EtiquetaAnulada extends StatelessWidget {
  const _EtiquetaAnulada();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(color: Cores.tomateClaro, borderRadius: BorderRadius.circular(8)),
      child: Text('Anulada', style: Theme.of(context).textTheme.labelMedium?.copyWith(color: Cores.tomate)),
    );
  }
}

/// Detalhe de uma receção, com a opção de anular (só administração).
class DetalheRececao extends ConsumerStatefulWidget {
  const DetalheRececao({super.key, required this.rececao});

  final RececaoRegistada rececao;

  @override
  ConsumerState<DetalheRececao> createState() => _DetalheRececaoState();
}

class _DetalheRececaoState extends ConsumerState<DetalheRececao> {
  var _ocupado = false;

  Future<void> _anular() async {
    final motivo = await confirmarAnulacao(
      context,
      titulo: 'Anular esta receção?',
      mensagem: 'O stock que entrou com esta receção sai outra vez. '
          'Só é possível se esse stock ainda não tiver sido usado nem mudado de armazém.',
      confirmar: 'Anular receção',
    );
    if (motivo == null || !mounted) return;
    setState(() => _ocupado = true);
    try {
      await ref.read(repositorioStockProvider).anularDocumento(
            widget.rececao.documentoId,
            motivo: motivo.isEmpty ? null : motivo,
          );
      ref.invalidate(rececoesProvider);
      ref.invalidate(stockProvider);
      if (!mounted) return;
      Navigator.of(context).pop();
      mostrarMensagem(context, 'Receção anulada.');
    } catch (e) {
      if (mounted) mostrarErro(context, e);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.rececao;
    final t = Theme.of(context).textTheme;
    final eAdministracao = ref.watch(sessaoProvider).value?.eAdministracao ?? false;
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      children: [
        Text('Receção de ${formatarData(r.data)}', style: t.titleLarge),
        const SizedBox(height: 4),
        Text(
          [r.armazem, r.origem.rotulo, ?r.fornecedor].join(' · '),
          style: t.bodyLarge?.copyWith(color: Cores.tintaSuave),
        ),
        Text('Registada por ${r.registadaPor}', style: t.bodyMedium?.copyWith(color: Cores.tintaSuave)),
        if (r.anulada) ...[
          const SizedBox(height: 12),
          const Align(alignment: Alignment.centerLeft, child: _EtiquetaAnulada()),
        ],
        const SizedBox(height: 8),
        for (final l in r.linhas) ...[
          const Divider(),
          Text(l.produto, style: t.titleMedium),
          Text(l.resumo, style: t.bodyLarge),
          Text(
            [
              'Lote ${l.loteCodigo}',
              l.validade == null ? 'sem validade' : 'validade ${formatarData(l.validade!)}',
              if (l.precoEmbalagem != null)
                l.aGranel ? '${formatarEuros(l.precoEmbalagem!)}/${l.unidade}' : '${formatarEuros(l.precoEmbalagem!)} cada',
            ].join(' · '),
            style: t.bodyMedium?.copyWith(color: Cores.tintaSuave),
          ),
        ],
        if (r.temPrecos) ...[
          const Divider(),
          Text('Valor: ${formatarEuros(r.total)}', style: t.titleMedium),
        ],
        if (eAdministracao && !r.anulada) ...[
          const SizedBox(height: 24),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: Cores.tomate),
            onPressed: _ocupado ? null : _anular,
            icon: const Icon(Icons.undo_rounded),
            label: Text(_ocupado ? 'A anular…' : 'Anular receção'),
          ),
        ],
      ],
    );
  }
}
