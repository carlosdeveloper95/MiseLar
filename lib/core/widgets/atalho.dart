import 'package:material_ui/material_ui.dart';

import '../tema/cores.dart';

/// Botão grande do ecrã inicial: ícone, nome da tarefa e uma linha de apoio.
class Atalho extends StatelessWidget {
  const Atalho({super.key, required this.icone, required this.titulo, this.subtitulo, required this.aoTocar});

  final IconData icone;
  final String titulo;
  final String? subtitulo;
  final VoidCallback aoTocar;

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: aoTocar,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(color: Cores.cobaltoClaro, borderRadius: BorderRadius.circular(12)),
                child: Icon(icone, color: Cores.cobalto),
              ),
              const SizedBox(height: 12),
              Text(titulo, style: t.titleMedium),
              if (subtitulo != null) ...[
                const SizedBox(height: 2),
                Text(subtitulo!, style: t.bodyMedium?.copyWith(color: Cores.tintaSuave)),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Grelha de atalhos: 2 colunas no telemóvel, mais em ecrãs largos.
class GrelhaAtalhos extends StatelessWidget {
  const GrelhaAtalhos({super.key, required this.atalhos});

  final List<Widget> atalhos;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, c) {
        final colunas = c.maxWidth >= 560 ? 3 : 2;
        const espaco = 12.0;
        final largura = (c.maxWidth - espaco * (colunas - 1)) / colunas;
        return Wrap(
          spacing: espaco,
          runSpacing: espaco,
          children: [for (final a in atalhos) SizedBox(width: largura, child: a)],
        );
      },
    );
  }
}
