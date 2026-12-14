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
import '../domain/transferencia.dart';
import 'transferencias_providers.dart';

/// Transferências registadas, das mais recentes para as mais antigas.
class EcraTransferencias extends ConsumerWidget {
  const EcraTransferencias({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final transferencias = ref.watch(transferenciasProvider);
    return Scaffold(
      appBar: AppBar(title: const Text('Transferências registadas')),
      body: transferencias.when(
        loading: () => const EstadoCarregamento(),
        error: (e, _) => EstadoErro(erro: e, aoTentarOutraVez: () => ref.invalidate(transferenciasProvider)),
        data: (lista) => RefreshIndicator(
          onRefresh: () async {
            ref.invalidate(transferenciasProvider);
            await ref.read(transferenciasProvider.future);
          },
          child: lista.isEmpty
              ? ListView(children: const [
                  EstadoVazio(
                    icone: Icons.swap_horiz_rounded,
                    titulo: 'Ainda não há transferências',
                    texto: 'As transferências registadas aparecem aqui.',
                  ),
                ])
              : ListView.builder(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
                  itemCount: lista.length,
                  itemBuilder: (context, i) => Conteudo(
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: _CartaoTransferencia(lista[i]),
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

class _CartaoTransferencia extends StatelessWidget {
  const _CartaoTransferencia(this.t);

  final TransferenciaRegistada t;

  @override
  Widget build(BuildContext context) {
    final n = t.linhas.length;
    final produtos = t.linhas.map((l) => l.produto).join(', ');
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        title: Text('${formatarData(t.data)} · ${t.origem} → ${t.destino}'),
        subtitle: Text('$n ${n == 1 ? 'produto' : 'produtos'}: $produtos', maxLines: 2, overflow: TextOverflow.ellipsis),
        trailing: t.anulada ? const EtiquetaAnulada() : const Icon(Icons.chevron_right_rounded),
        titleTextStyle: Theme.of(context).textTheme.titleMedium?.copyWith(
              decoration: t.anulada ? TextDecoration.lineThrough : null,
              color: t.anulada ? Cores.tintaSuave : null,
            ),
        onTap: () => showModalBottomSheet<void>(
          context: context,
          isScrollControlled: true,
          useSafeArea: true,
          builder: (_) => DetalheTransferencia(transferencia: t),
        ),
      ),
    );
  }
}

/// Detalhe de uma transferência, com a opção de anular (qualquer perfil).
class DetalheTransferencia extends ConsumerStatefulWidget {
  const DetalheTransferencia({super.key, required this.transferencia});

  final TransferenciaRegistada transferencia;

  @override
  ConsumerState<DetalheTransferencia> createState() => _DetalheTransferenciaState();
}

class _DetalheTransferenciaState extends ConsumerState<DetalheTransferencia> {
  var _ocupado = false;

  Future<void> _anular() async {
    final motivo = await confirmarAnulacao(
      context,
      titulo: 'Anular esta transferência?',
      mensagem: 'Os produtos voltam para ${widget.transferencia.origem}, nos mesmos lotes. '
          'Só é possível se ainda estiverem em ${widget.transferencia.destino}.',
      confirmar: 'Anular transferência',
    );
    if (motivo == null || !mounted) return;
    setState(() => _ocupado = true);
    try {
      await ref.read(repositorioStockProvider).anularDocumento(
            widget.transferencia.documentoId,
            motivo: motivo.isEmpty ? null : motivo,
          );
      ref.invalidate(transferenciasProvider);
      ref.invalidate(stockProvider);
      if (!mounted) return;
      Navigator.of(context).pop();
      mostrarMensagem(context, 'Transferência anulada.');
    } catch (e) {
      if (mounted) mostrarErro(context, e);
    } finally {
      if (mounted) setState(() => _ocupado = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final tr = widget.transferencia;
    final t = Theme.of(context).textTheme;
    final suave = t.bodyMedium?.copyWith(color: Cores.tintaSuave);
    return ListView(
      shrinkWrap: true,
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
      children: [
        Text('Transferência de ${formatarData(tr.data)}', style: t.titleLarge),
        const SizedBox(height: 4),
        Text('${tr.origem} → ${tr.destino}', style: t.bodyLarge?.copyWith(color: Cores.tintaSuave)),
        Text('Registada por ${tr.registadaPor}', style: suave),
        if (tr.anulada) ...[
          const SizedBox(height: 12),
          const Align(alignment: Alignment.centerLeft, child: EtiquetaAnulada()),
        ],
        const SizedBox(height: 8),
        for (final l in tr.linhas) ...[
          const Divider(),
          Text(l.produto, style: t.titleMedium),
          Text(l.resumo, style: t.bodyLarge),
          for (final lote in tr.lotes[l.produtoId] ?? const <LoteTransferido>[])
            Text(
              'Lote ${lote.codigo}'
              '${lote.validade == null ? ' (sem validade)' : ' (val. ${formatarData(lote.validade!)})'}'
              ': ${formatarDecimal(lote.quantidade)} ${l.unidade}',
              style: suave,
            ),
        ],
        if (!tr.anulada) ...[
          const SizedBox(height: 24),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(foregroundColor: Cores.tomate),
            onPressed: _ocupado ? null : _anular,
            icon: const Icon(Icons.undo_rounded),
            label: Text(_ocupado ? 'A anular…' : 'Anular transferência'),
          ),
        ],
      ],
    );
  }
}
