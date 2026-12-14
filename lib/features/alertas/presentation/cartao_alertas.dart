import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/router/rotas.dart';
import '../../../core/tema/cores.dart';
import '../../../core/utils/erros.dart';
import '../../../core/widgets/estados.dart';
import '../domain/alerta.dart';
import 'alertas_providers.dart';

/// Alertas do ecrã inicial, agrupados por tipo. Cada alerta leva à ação que o
/// resolve: fora de validade → abater; em falta → contar; abaixo do mínimo →
/// receção (só a administração recebe; a cozinha vai ao stock); a caducar → stock.
class CartaoAlertas extends ConsumerWidget {
  const CartaoAlertas({super.key, this.podeReceber = false, this.hoje});

  /// Perfil administração: o "abaixo do mínimo" leva à receção.
  final bool podeReceber;

  /// Só para testes.
  final DateTime? hoje;

  /// Quantos alertas de cada tipo se mostram antes de "Ver mais".
  static const visiveis = 4;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final alertas = ref.watch(alertasProvider);
    return switch (alertas) {
      AsyncData(value: final lista) when lista.isEmpty => const Card(
          child: EstadoVazio(
            icone: Icons.check_circle_outline_rounded,
            titulo: 'Sem alertas',
            texto: 'Nada a caducar, fora de validade, abaixo do mínimo ou em falta.',
          ),
        ),
      AsyncData(value: final lista) => Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final tipo in TipoAlerta.values)
              if (lista.any((a) => a.tipo == tipo))
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: _GrupoAlertas(
                    tipo: tipo,
                    alertas: lista.where((a) => a.tipo == tipo).toList(),
                    podeReceber: podeReceber,
                    hoje: hoje ?? DateTime.now(),
                  ),
                ),
          ],
        ),
      AsyncError(:final error) => Card(
          child: ListTile(
            leading: const Icon(Icons.error_outline_rounded, color: Cores.tomate),
            title: const Text('Não foi possível ver os alertas'),
            subtitle: Text(mensagemDeErro(error)),
            trailing: TextButton(
              onPressed: () => ref.invalidate(alertasProvider),
              child: const Text('Tentar outra vez'),
            ),
          ),
        ),
      _ => const Card(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          ),
        ),
    };
  }
}

({IconData icone, Color cor, Color fundo, String? acao}) _estilo(TipoAlerta t, {required bool podeReceber}) =>
    switch (t) {
      TipoAlerta.stockNegativo => (icone: Icons.remove_circle_outline_rounded, cor: Cores.tomate, fundo: Cores.tomateClaro, acao: 'Contar'),
      TipoAlerta.foraValidade => (icone: Icons.event_busy_rounded, cor: Cores.tomate, fundo: Cores.tomateClaro, acao: 'Abater'),
      TipoAlerta.aCaducar => (icone: Icons.schedule_rounded, cor: Cores.gema, fundo: Cores.gemaClaro, acao: null),
      TipoAlerta.abaixoMinimo => (
          icone: Icons.trending_down_rounded,
          cor: Cores.cobalto,
          fundo: Cores.cobaltoClaro,
          acao: podeReceber ? 'Receber' : null,
        ),
    };

class _GrupoAlertas extends StatefulWidget {
  const _GrupoAlertas({required this.tipo, required this.alertas, required this.podeReceber, required this.hoje});

  final TipoAlerta tipo;
  final List<Alerta> alertas;
  final bool podeReceber;
  final DateTime hoje;

  @override
  State<_GrupoAlertas> createState() => _GrupoAlertasState();
}

class _GrupoAlertasState extends State<_GrupoAlertas> {
  var _todos = false;

  void _abrir(Alerta a) {
    final rota = switch (a.tipo) {
      TipoAlerta.stockNegativo => Rotas.contagemDe(a.armazemId!),
      TipoAlerta.foraValidade => Rotas.abateDe(armazemId: a.armazemId!, loteId: a.loteId!),
      TipoAlerta.abaixoMinimo when widget.podeReceber => Rotas.rececao,
      _ => Rotas.stock,
    };
    context.push(rota);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final e = _estilo(widget.tipo, podeReceber: widget.podeReceber);
    final n = widget.alertas.length;
    final mostrar = _todos ? widget.alertas : widget.alertas.take(CartaoAlertas.visiveis).toList();

    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: e.fundo,
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
            child: Row(
              children: [
                Icon(e.icone, color: e.cor, size: 20),
                const SizedBox(width: 8),
                Expanded(child: Text(widget.tipo.rotulo, style: t.titleSmall?.copyWith(color: Cores.tinta))),
                Text('$n', style: t.titleSmall?.copyWith(color: e.cor)),
              ],
            ),
          ),
          for (final a in mostrar)
            ListTile(
              dense: true,
              title: Text(a.titulo),
              subtitle: Text(a.descricao(widget.hoje)),
              trailing: e.acao == null
                  ? const Icon(Icons.chevron_right_rounded)
                  : Text(e.acao!, style: t.labelLarge?.copyWith(color: Cores.cobalto)),
              onTap: () => _abrir(a),
            ),
          if (n > CartaoAlertas.visiveis)
            TextButton(
              onPressed: () => setState(() => _todos = !_todos),
              child: Text(_todos ? 'Ver menos' : 'Ver mais ${n - CartaoAlertas.visiveis}'),
            ),
        ],
      ),
    );
  }
}
