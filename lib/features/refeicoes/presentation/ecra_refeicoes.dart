import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/tema/cores.dart';
import '../../../core/utils/datas.dart';
import '../../../core/utils/numeros.dart';
import '../../../core/widgets/dialogos.dart';
import '../../../core/widgets/estados.dart';
import '../../../core/widgets/etiqueta_anulada.dart';
import '../../../core/widgets/secao.dart';
import '../../stock/data/repositorio_stock.dart';
import '../../stock/presentation/stock_providers.dart';
import '../domain/refeicao.dart';
import 'refeicoes_providers.dart';

/// Refeições registadas, das mais recentes para as mais antigas.
class EcraRefeicoes extends ConsumerWidget {
  const EcraRefeicoes({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final refeicoes = ref.watch(refeicoesProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Refeições registadas')),
      body: refeicoes.when(
        loading: () => const EstadoCarregamento(),
        error: (e, _) => EstadoErro(erro: e, aoTentarOutraVez: () => ref.invalidate(refeicoesProvider)),
        data: (lista) => RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(refeicoesProvider);
            await ref.read(refeicoesProvider.future);
          },
          child: lista.isEmpty
              ? ListView(children: const [
                  EstadoVazio(
                    icone: Icons.restaurant_rounded,
                    titulo: 'Ainda não há refeições',
                    texto: 'As refeições servidas aparecem aqui.',
                  ),
                ])
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  itemCount: lista.length,
                  itemBuilder: (context, i) => Conteudo(
                    child: Padding(padding: const EdgeInsets.only(bottom: 8), child: _CartaoRefeicao(lista[i])),
                  ),
                ),
        ),
      ),
    );
  }
}

class _CartaoRefeicao extends StatelessWidget {
  const _CartaoRefeicao(this.r);

  final RefeicaoRegistada r;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        title: Text('${formatarData(r.data)} · ${r.refeicao.rotulo}'),
        titleTextStyle: t.titleMedium?.copyWith(
          decoration: r.anulada ? TextDecoration.lineThrough : null,
          color: r.anulada ? Cores.tintaSuave : null,
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${r.armazem} · ${r.pessoas} ${r.pessoas == 1 ? 'pessoa' : 'pessoas'}'),
            Text(r.linhas.map((l) => '${l.menu} × ${l.pessoas}').join(', '), maxLines: 2, overflow: TextOverflow.ellipsis),
            if (r.teveFaltas && !r.anulada)
              Text('Com falta de stock', style: t.bodyMedium?.copyWith(color: Cores.tomate)),
          ],
        ),
        trailing: r.anulada ? const EtiquetaAnulada() : const Icon(Icons.chevron_right_rounded),
        onTap: () => showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          showDragHandle: true,
          builder: (_) => DetalheRefeicao(refeicao: r),
        ),
      ),
    );
  }
}

/// Detalhe de uma refeição: o que saiu, de que lotes e o que faltou. Pode anular-se.
class DetalheRefeicao extends ConsumerStatefulWidget {
  const DetalheRefeicao({super.key, required this.refeicao});

  final RefeicaoRegistada refeicao;

  @override
  ConsumerState<DetalheRefeicao> createState() => _DetalheRefeicaoState();
}

class _DetalheRefeicaoState extends ConsumerState<DetalheRefeicao> {
  var _ocupado = false;

  Future<void> _anular() async {
    final r = widget.refeicao;
    final motivo = await confirmarAnulacao(
      context,
      titulo: 'Anular esta refeição?',
      mensagem: 'Os ingredientes voltam ao stock de ${r.armazem}, nos mesmos lotes, '
          'e as faltas registadas por esta refeição desaparecem.',
      confirmar: 'Anular refeição',
    );
    if (motivo == null || !mounted) return;
    setState(() => _ocupado = true);
    try {
      await ref.read(repositorioStockProvider).anularDocumento(r.documentoId, motivo: motivo.isEmpty ? null : motivo);
      ref.invalidate(refeicoesProvider);
      ref.invalidate(stockProvider);
      if (!mounted) return;
      Navigator.of(context).pop();
      mostrarMensagem(context, 'Refeição anulada.');
    } catch (e) {
      if (mounted) mostrarErro(context, e);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = widget.refeicao;
    final t = Theme.of(context).textTheme;
    final suave = t.bodyMedium?.copyWith(color: Cores.tintaSuave);
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      children: [
        Text('${r.refeicao.rotulo} de ${formatarData(r.data)}', style: t.titleLarge),
        const SizedBox(height: 4),
        Text('${r.armazem} · ${r.pessoas} ${r.pessoas == 1 ? 'pessoa' : 'pessoas'}',
            style: t.bodyLarge?.copyWith(color: Cores.tintaSuave)),
        Text('Registada por ${r.registadaPor}', style: suave),
        if (r.anulada) ...[
          const SizedBox(height: 12),
          const Align(alignment: Alignment.centerLeft, child: EtiquetaAnulada()),
        ],
        const TituloSecao('Menus'),
        for (final l in r.linhas) Text('${l.menu} × ${l.pessoas}', style: t.bodyLarge),
        const TituloSecao('O que saiu'),
        for (final c in r.consumos) ...[
          const Divider(),
          Row(
            children: [
              Expanded(child: Text(c.produto, style: t.titleMedium)),
              Text('${formatarDecimal(c.total)} ${c.unidade}', style: t.titleMedium),
            ],
          ),
          for (final l in c.lotes)
            Text(
              'Lote ${l.codigo}'
              '${l.validade == null ? ' (sem validade)' : ' (val. ${formatarData(l.validade!)})'}'
              ': ${formatarDecimal(l.quantidade)} ${c.unidade}',
              style: suave,
            ),
          if (c.falta > Decimal.zero)
            Text('Sem stock: ${formatarDecimal(c.falta)} ${c.unidade}', style: t.bodyMedium?.copyWith(color: Cores.tomate)),
        ],
        if (!r.anulada) ...[
          const SizedBox(height: 24),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: Cores.tomate),
            onPressed: _ocupado ? null : _anular,
            icon: const Icon(Icons.undo_rounded),
            label: Text(_ocupado ? 'A anular…' : 'Anular refeição'),
          ),
        ],
      ],
    );
  }
}
