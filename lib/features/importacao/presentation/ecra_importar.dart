import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../../core/tema/cores.dart';
import '../../../core/utils/erros.dart';
import '../../../core/utils/partilhar.dart';
import '../../../core/widgets/aviso.dart';
import '../../../core/widgets/botao_ocupado.dart';
import '../../../core/widgets/dialogos.dart';
import '../../../core/widgets/estados.dart';
import '../../../core/widgets/secao.dart';
import '../../alertas/presentation/alertas_providers.dart';
import '../../armazens/presentation/armazens_providers.dart';
import '../../menus/presentation/menus_providers.dart';
import '../../pratos/presentation/pratos_providers.dart';
import '../../produtos/presentation/produtos_providers.dart';
import '../../rececao/presentation/rececao_providers.dart';
import '../../stock/presentation/stock_providers.dart';
import '../data/repositorio_importacao.dart';
import '../domain/catalogo_lido.dart';
import '../domain/ler_catalogo.dart';
import '../domain/resumo_importacao.dart';

const _modelo = 'assets/modelos/modelo_importacao.xlsx';
const _nomeModelo = 'modelo_importacao_stocklar.xlsx';
const _errosVisiveis = 20;

/// Abre a escolha de ficheiros só com .xlsx. Nos testes devolve um ficheiro fixo.
final escolherExcelProvider = Provider<Future<({String nome, Uint8List bytes})?> Function()>(
  (ref) => () async {
    final ficheiros = await FilePicker.pickFiles(type: FileType.custom, allowedExtensions: const ['xlsx']);
    if (ficheiros.isEmpty) return null;
    final f = ficheiros.first;
    return (nome: f.name, bytes: await f.xFile.readAsBytes());
  },
);

/// Importar armazéns, produtos, pratos, menus e stock de um Excel (só a Administração).
class EcraImportar extends ConsumerStatefulWidget {
  const EcraImportar({super.key});

  @override
  ConsumerState<EcraImportar> createState() => _EcraImportarState();
}

class _EcraImportarState extends ConsumerState<EcraImportar> {
  String? _nome;
  CatalogoLido? _lido;
  ResumoImportacao? _resumo;
  List<ErroImportacao> _errosLeitura = const [];
  String? _erroServidor;
  bool _aVerificar = false;
  bool _aImportar = false;
  bool _aDescarregar = false;

  Future<void> _descarregarModelo() async {
    setState(() => _aDescarregar = true);
    try {
      final dados = await rootBundle.load(_modelo);
      await ref.read(partilharFicheiroProvider)(dados.buffer.asUint8List(), _nomeModelo);
    } catch (e) {
      if (mounted) mostrarErro(context, e);
    } finally {
      if (mounted) setState(() => _aDescarregar = false);
    }
  }

  Future<void> _escolher() async {
    final ficheiro = await ref.read(escolherExcelProvider)();
    if (ficheiro == null || !mounted) return;
    final lido = lerCatalogo(ficheiro.bytes);
    setState(() {
      _nome = ficheiro.nome;
      _lido = lido;
      _resumo = null;
      _erroServidor = null;
      _errosLeitura = lido.erros.isEmpty && lido.vazio
          ? const [ErroImportacao('Ficheiro', 0, 'O ficheiro não tem dados para importar.')]
          : lido.erros;
    });
    if (_errosLeitura.isNotEmpty) return;

    setState(() => _aVerificar = true);
    try {
      final resumo = await ref.read(repositorioImportacaoProvider).simular(lido.dados);
      if (mounted) setState(() => _resumo = resumo);
    } catch (e) {
      if (mounted) setState(() => _erroServidor = mensagemDeErro(e));
    } finally {
      if (mounted) setState(() => _aVerificar = false);
    }
  }

  Future<void> _importar() async {
    final lido = _lido;
    if (lido == null) return;
    setState(() {
      _aImportar = true;
      _erroServidor = null;
    });
    try {
      final resumo = await ref.read(repositorioImportacaoProvider).importar(lido.dados);
      if (!mounted) return;
      if (!resumo.gravado) {
        // Alguém mudou a base entre a verificação e a importação: mostram-se os erros novos.
        setState(() => _resumo = resumo);
        return;
      }
      ref
        ..invalidate(produtosProvider)
        ..invalidate(produtoProvider)
        ..invalidate(categoriasProvider)
        ..invalidate(pratosProvider)
        ..invalidate(menusProvider)
        ..invalidate(armazensProvider)
        ..invalidate(stockProvider)
        ..invalidate(alertasProvider)
        ..invalidate(rececoesProvider);
      setState(() {
        _nome = null;
        _lido = null;
        _resumo = null;
      });
      mostrarMensagem(context, 'Importação concluída.');
    } catch (e) {
      if (mounted) setState(() => _erroServidor = mensagemDeErro(e));
    } finally {
      if (mounted) setState(() => _aImportar = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final erros = _errosLeitura.isNotEmpty ? _errosLeitura : (_resumo?.erros ?? const <ErroImportacao>[]);
    final ocupado = _aVerificar || _aImportar;

    return Scaffold(
      appBar: AppBar(title: const Text('Importar de Excel')),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
          children: [
            Conteudo(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 16),
                  const Text(
                    'Traga de uma vez os armazéns, os produtos, os pratos, os menus e o stock. '
                    'Descarregue o modelo, preencha-o no Excel e escolha o ficheiro. '
                    'Antes de gravar, vê o que vai mudar. Nada é apagado.',
                  ),
                  const SizedBox(height: 16),
                  OutlinedButton.icon(
                    onPressed: _aDescarregar ? null : _descarregarModelo,
                    icon: const Icon(Icons.download_rounded),
                    label: const Text('Descarregar modelo'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: ocupado ? null : _escolher,
                    icon: const Icon(Icons.upload_file_rounded),
                    label: const Text('Escolher ficheiro'),
                  ),
                  if (_nome != null) ...[
                    const TituloSecao('Ficheiro'),
                    Card(
                      child: ListTile(
                        leading: const Icon(Icons.table_chart_outlined),
                        title: Text(_nome!),
                        subtitle: _aVerificar ? const Text('A verificar…') : null,
                      ),
                    ),
                  ],
                  if (_resumo != null && erros.isEmpty) ...[
                    const TituloSecao('O que vai mudar'),
                    _Contagens(_resumo!),
                    for (final armazem in _resumo!.armazensComStock) ...[
                      const SizedBox(height: 8),
                      Aviso(
                        'O «$armazem» já tem stock: a importação soma ao que existe.',
                        tipo: TipoAviso.atencao,
                      ),
                    ],
                  ],
                  if (erros.isNotEmpty) ...[
                    TituloSecao(erros.length == 1 ? 'Há 1 erro a corrigir' : 'Há ${erros.length} erros a corrigir'),
                    _Erros(erros),
                  ],
                  if (_erroServidor != null) ...[
                    const SizedBox(height: 16),
                    FaixaErro(_erroServidor!),
                  ],
                  if (_resumo != null) ...[
                    const SizedBox(height: 24),
                    BotaoOcupado(
                      texto: 'Importar',
                      icone: Icons.check_rounded,
                      ocupado: _aImportar,
                      aoCarregar: erros.isEmpty ? _importar : null,
                    ),
                    if (erros.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Text(
                        'Corrija o ficheiro e escolha-o outra vez. Com erros, nada é gravado.',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Cores.tintaSuave),
                      ),
                    ],
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Contagens extends StatelessWidget {
  const _Contagens(this.resumo);

  final ResumoImportacao resumo;

  static const _titulos = {'armazens': 'Armazéns', 'produtos': 'Produtos', 'pratos': 'Pratos', 'menus': 'Menus'};

  static String _linha(String titulo, ({int criar, int atualizar}) c) => '$titulo: ${[
        if (c.criar > 0) '${c.criar} ${c.criar == 1 ? 'novo' : 'novos'}',
        if (c.atualizar > 0) '${c.atualizar} ${c.atualizar == 1 ? 'atualizado' : 'atualizados'}',
      ].join(', ')}';

  @override
  Widget build(BuildContext context) {
    final linhas = [
      for (final chave in ResumoImportacao.chaves)
        if (resumo.contagens[chave] case final c? when c.criar + c.atualizar > 0) _linha(_titulos[chave]!, c),
      if (resumo.stock case (lotes: final lotes, armazens: final armazens) when lotes > 0)
        'Stock: $lotes ${lotes == 1 ? 'lote' : 'lotes'} em $armazens ${armazens == 1 ? 'armazém' : 'armazéns'}',
    ];
    return Card(
      child: Column(
        children: [
          for (final (i, linha) in linhas.indexed) ...[
            if (i > 0) const Divider(),
            ListTile(title: Text(linha)),
          ],
        ],
      ),
    );
  }
}

class _Erros extends StatelessWidget {
  const _Erros(this.erros);

  final List<ErroImportacao> erros;

  @override
  Widget build(BuildContext context) {
    final cor = Theme.of(context).colorScheme.error;
    final resto = erros.length - _errosVisiveis;
    return Card(
      child: Column(
        children: [
          for (final e in erros.take(_errosVisiveis))
            ListTile(
              dense: true,
              leading: Icon(Icons.error_outline_rounded, color: cor),
              title: Text('$e'),
            ),
          if (resto > 0)
            ListTile(dense: true, title: Text(resto == 1 ? 'E mais 1 erro.' : 'E mais $resto erros.')),
        ],
      ),
    );
  }
}
