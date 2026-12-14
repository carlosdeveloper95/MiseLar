import 'package:decimal/decimal.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/tema/cores.dart';
import '../../../core/utils/datas.dart';
import '../../../core/utils/numeros.dart';
import '../../../core/widgets/aviso.dart';
import '../../../core/widgets/estados.dart';
import '../../../core/widgets/secao.dart';
import '../domain/custos.dart';
import 'custos_providers.dart';

enum VistaCustos {
  refeicao('Refeição'),
  dia('Dia'),
  mes('Mês');

  const VistaCustos(this.rotulo);

  final String rotulo;
}

final _mesAno = DateFormat("MMMM 'de' y", codigoLocale);
final _mes = DateFormat('MMMM', codigoLocale);
final _diaSemana = DateFormat("EEE, d", codigoLocale);

String _maiuscula(String s) => s.isEmpty ? s : s[0].toUpperCase() + s.substring(1);

/// Custo das refeições: Σ (consumo × preço do lote), por refeição, dia ou mês,
/// com o custo por pessoa servida.
class EcraCustos extends ConsumerStatefulWidget {
  const EcraCustos({super.key, this.hoje});

  /// Só para testes.
  final DateTime? hoje;

  @override
  ConsumerState<EcraCustos> createState() => _EcraCustosState();
}

class _EcraCustosState extends ConsumerState<EcraCustos> {
  late final DateTime _hoje = widget.hoje ?? DateTime.now();
  var _vista = VistaCustos.refeicao;

  /// Primeiro dia do mês (vistas por refeição e por dia) ou de janeiro (por mês).
  late var _referencia = DateTime(_hoje.year, _hoje.month);

  ({DateTime inicio, DateTime fim}) get _periodo => _vista == VistaCustos.mes
      ? (inicio: DateTime(_referencia.year), fim: DateTime(_referencia.year, 12, 31))
      : (inicio: _referencia, fim: DateTime(_referencia.year, _referencia.month + 1, 0));

  String get _titulo =>
      _vista == VistaCustos.mes ? '${_referencia.year}' : _maiuscula(_mesAno.format(_referencia));

  bool get _ePresente => _vista == VistaCustos.mes
      ? _referencia.year >= _hoje.year
      : !DateTime(_hoje.year, _hoje.month).isAfter(_referencia);

  void _mover(int passo) => setState(() {
        _referencia = _vista == VistaCustos.mes
            ? DateTime(_referencia.year + passo)
            : DateTime(_referencia.year, _referencia.month + passo);
      });

  void _mudarVista(VistaCustos v) => setState(() {
        _vista = v;
        _referencia = v == VistaCustos.mes ? DateTime(_referencia.year) : DateTime(_hoje.year, _hoje.month);
      });

  @override
  Widget build(BuildContext context) {
    final periodo = _periodo;
    final custos = ref.watch(custosProvider(periodo));
    final t = Theme.of(context).textTheme;

    return Scaffold(
      appBar: AppBar(title: const Text('Custos das refeições')),
      body: RefreshIndicator(
        onRefresh: () => ref.refresh(custosProvider(periodo).future),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            Conteudo(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Ver os custos por refeição, por dia ou por mês.
                  SegmentedButton<VistaCustos>(
                    segments: [
                      for (final v in VistaCustos.values) ButtonSegment(value: v, label: Text(v.rotulo)),
                    ],
                    selected: {_vista},
                    showSelectedIcon: false,
                    onSelectionChanged: (s) => _mudarVista(s.first),
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      IconButton(
                        tooltip: _vista == VistaCustos.mes ? 'Ano anterior' : 'Mês anterior',
                        icon: const Icon(Icons.chevron_left_rounded),
                        onPressed: () => _mover(-1),
                      ),
                      Expanded(child: Text(_titulo, textAlign: TextAlign.center, style: t.titleMedium)),
                      IconButton(
                        tooltip: _vista == VistaCustos.mes ? 'Ano seguinte' : 'Mês seguinte',
                        icon: const Icon(Icons.chevron_right_rounded),
                        onPressed: _ePresente ? null : () => _mover(1),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  ...switch (custos) {
                    AsyncData(value: final lista) => _conteudo(context, lista),
                    AsyncError(:final error) => [
                        EstadoErro(erro: error, aoTentarOutraVez: () => ref.invalidate(custosProvider(periodo))),
                      ],
                    _ => [const Padding(padding: EdgeInsets.all(32), child: EstadoCarregamento())],
                  },
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _conteudo(BuildContext context, List<CustoRefeicao> lista) {
    if (lista.isEmpty) {
      return const [
        EstadoVazio(
          icone: Icons.euro_rounded,
          titulo: 'Sem refeições neste período',
          texto: 'O custo aparece aqui depois de servir refeições.',
        ),
      ];
    }
    final total = resumirCustos(lista.first.data, lista);

    return [
      _CartaoTotal(total: total),
      if (total.consumosSemPreco > 0) ...[
        const SizedBox(height: 8),
        Aviso(
          total.consumosSemPreco == 1
              ? 'Há 1 consumo de um lote sem preço: conta como 0 €. O custo real é maior.'
              : 'Há ${total.consumosSemPreco} consumos de lotes sem preço: contam como 0 €. O custo real é maior.',
          tipo: TipoAviso.atencao,
        ),
      ],
      ...switch (_vista) {
        VistaCustos.refeicao => _porRefeicao(lista),
        VistaCustos.dia => [
            const TituloSecao('Por dia'),
            Card(
              child: Column(children: [
                for (final r in custosPorDia(lista).reversed)
                  _LinhaResumo(
                    titulo: _maiuscula(_diaSemana.format(r.inicio)),
                    resumo: r,
                  ),
              ]),
            ),
          ],
        VistaCustos.mes => [
            const TituloSecao('Por mês'),
            Card(
              child: Column(children: [
                for (final r in custosPorMes(lista).reversed)
                  _LinhaResumo(titulo: _maiuscula(_mes.format(r.inicio)), resumo: r),
              ]),
            ),
          ],
      },
    ];
  }

  List<Widget> _porRefeicao(List<CustoRefeicao> lista) {
    final porDia = <DateTime, List<CustoRefeicao>>{};
    for (final c in lista) {
      porDia.putIfAbsent(c.data, () => []).add(c);
    }
    final dias = porDia.keys.toList()..sort((a, b) => b.compareTo(a));
    return [
      for (final d in dias) ...[
        TituloSecao(formatarDataExtenso(d)),
        Card(
          child: Column(children: [
            for (final c in porDia[d]!..sort((a, b) => a.refeicao.index.compareTo(b.refeicao.index)))
              _LinhaCusto(
                titulo: c.refeicao.rotulo,
                detalhe: '${c.pessoas} ${c.pessoas == 1 ? 'pessoa' : 'pessoas'} · ${c.armazem}',
                custo: c.custo,
                porPessoa: c.custoPorPessoa,
                semPreco: c.consumosSemPreco > 0,
              ),
          ]),
        ),
      ],
    ];
  }
}

class _CartaoTotal extends StatelessWidget {
  const _CartaoTotal({required this.total});

  final ResumoCusto total;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    Widget numero(String rotulo, String valor) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(rotulo, style: t.bodySmall?.copyWith(color: Cores.tintaSuave)),
              const SizedBox(height: 2),
              Text(valor, style: t.titleLarge),
            ],
          ),
        );
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            numero('Custo total', formatarEuros(total.custo)),
            numero('Por pessoa', formatarEuros(total.custoPorPessoa)),
            numero('Servidas', '${total.pessoas}'),
          ],
        ),
      ),
    );
  }
}

class _LinhaResumo extends StatelessWidget {
  const _LinhaResumo({required this.titulo, required this.resumo});

  final String titulo;
  final ResumoCusto resumo;

  @override
  Widget build(BuildContext context) => _LinhaCusto(
        titulo: titulo,
        detalhe: '${resumo.refeicoes} ${resumo.refeicoes == 1 ? 'refeição' : 'refeições'} · '
            '${resumo.pessoas} ${resumo.pessoas == 1 ? 'pessoa servida' : 'pessoas servidas'}',
        custo: resumo.custo,
        porPessoa: resumo.custoPorPessoa,
        semPreco: resumo.consumosSemPreco > 0,
      );
}

class _LinhaCusto extends StatelessWidget {
  const _LinhaCusto({
    required this.titulo,
    required this.detalhe,
    required this.custo,
    required this.porPessoa,
    required this.semPreco,
  });

  final String titulo;
  final String detalhe;
  final Decimal custo;
  final Decimal porPessoa;
  final bool semPreco;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return ListTile(
      title: Row(
        children: [
          Flexible(child: Text(titulo)),
          if (semPreco) ...[
            const SizedBox(width: 6),
            const Tooltip(
              message: 'Há consumos sem preço',
              child: Icon(Icons.warning_amber_rounded, size: 18, color: Cores.gema),
            ),
          ],
        ],
      ),
      subtitle: Text(detalhe),
      trailing: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Text(formatarEuros(custo), style: t.titleSmall),
          Text('${formatarEuros(porPessoa)}/pessoa', style: t.bodySmall?.copyWith(color: Cores.tintaSuave)),
        ],
      ),
    );
  }
}
