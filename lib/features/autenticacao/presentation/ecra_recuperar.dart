import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/router/rotas.dart';
import '../../../core/tema/cores.dart';
import '../../../core/utils/erros.dart';
import '../../../core/utils/validacoes.dart';
import '../../../core/widgets/botao_ocupado.dart';
import '../../../core/widgets/estados.dart';
import '../../../core/widgets/secao.dart';
import '../data/repositorio_autenticacao.dart';
import 'campo_palavra_passe.dart';

/// "Esqueci-me da palavra-passe": código de 6 algarismos por email e nova palavra-passe.
class EcraRecuperar extends ConsumerStatefulWidget {
  const EcraRecuperar({super.key});

  @override
  ConsumerState<EcraRecuperar> createState() => _EcraRecuperarState();
}

class _EcraRecuperarState extends ConsumerState<EcraRecuperar> {
  final _formEmail = GlobalKey<FormState>();
  final _formCodigo = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _codigo = TextEditingController();
  final _palavraPasse = TextEditingController();
  bool _codigoPedido = false;
  bool _ocupado = false;
  String? _erro;

  @override
  void dispose() {
    _email.dispose();
    _codigo.dispose();
    _palavraPasse.dispose();
    super.dispose();
  }

  RepositorioAutenticacao get _repo => ref.read(repositorioAutenticacaoProvider);

  Future<void> _pedirCodigo() async {
    if (!_formEmail.currentState!.validate()) return;
    setState(() {
      _ocupado = true;
      _erro = null;
    });
    try {
      await _repo.pedirCodigo(_email.text);
    } on AuthException catch (e) {
      // Só se mostram erros que não revelam se a conta existe (limite de envios, sem rede).
      final limite = e.statusCode == '429' || (e.code ?? '').startsWith('over_');
      if (limite || e is AuthRetryableFetchException) {
        if (mounted) {
          setState(() {
            _erro = mensagemDeErro(e);
            _ocupado = false;
          });
        }
        return;
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _erro = mensagemDeErro(e);
          _ocupado = false;
        });
      }
      return;
    }
    if (mounted) {
      setState(() {
        _codigoPedido = true;
        _ocupado = false;
      });
    }
  }

  Future<void> _mudar() async {
    if (!_formCodigo.currentState!.validate()) return;
    setState(() {
      _ocupado = true;
      _erro = null;
    });
    try {
      await _repo.mudarComCodigo(email: _email.text, codigo: _codigo.text.trim(), palavraPasse: _palavraPasse.text);
      if (mounted) context.go(Rotas.inicio);
    } catch (e) {
      if (mounted) {
        setState(() {
          _erro = mensagemDeErro(e);
          _ocupado = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Recuperar a palavra-passe')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
          child: Conteudo(
            larguraMaxima: 480,
            child: _codigoPedido ? _passoCodigo(t) : _passoEmail(t),
          ),
        ),
      ),
    );
  }

  Widget _passoEmail(TextTheme t) {
    return Form(
      key: _formEmail,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Indique o email da sua conta. Enviamos-lhe um código de 6 algarismos para escolher uma palavra-passe nova.',
            style: t.bodyLarge?.copyWith(color: Cores.tintaSuave),
          ),
          const SizedBox(height: 20),
          TextFormField(
            controller: _email,
            keyboardType: TextInputType.emailAddress,
            autocorrect: false,
            autofillHints: const [AutofillHints.email],
            decoration: const InputDecoration(labelText: 'Email'),
            validator: validarEmail,
            onFieldSubmitted: (_) => _pedirCodigo(),
          ),
          if (_erro != null) ...[const SizedBox(height: 16), FaixaErro(_erro!)],
          const SizedBox(height: 24),
          BotaoOcupado(texto: 'Enviar código', ocupado: _ocupado, aoCarregar: _pedirCodigo),
        ],
      ),
    );
  }

  Widget _passoCodigo(TextTheme t) {
    return Form(
      key: _formCodigo,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Se houver uma conta com este email, enviámos um código de 6 algarismos.',
            style: t.bodyLarge,
          ),
          const SizedBox(height: 4),
          Text(_email.text.trim(), style: t.bodyLarge?.copyWith(color: Cores.tintaSuave)),
          const SizedBox(height: 20),
          TextFormField(
            controller: _codigo,
            keyboardType: TextInputType.number,
            autofillHints: const [AutofillHints.oneTimeCode],
            inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9 ]'))],
            decoration: const InputDecoration(labelText: 'Código'),
            validator: (v) => RegExp(r'^\d{6}$').hasMatch((v ?? '').trim()) ? null : 'O código tem 6 algarismos.',
          ),
          const SizedBox(height: 16),
          CampoPalavraPasse(
            controller: _palavraPasse,
            nova: true,
            rotulo: 'Nova palavra-passe',
            validator: validarPalavraPasse,
            aoSubmeter: _mudar,
          ),
          if (_erro != null) ...[const SizedBox(height: 16), FaixaErro(_erro!)],
          const SizedBox(height: 24),
          BotaoOcupado(texto: 'Mudar palavra-passe', ocupado: _ocupado, aoCarregar: _mudar),
          const SizedBox(height: 8),
          TextButton(
            onPressed: _ocupado
                ? null
                : () => setState(() {
                      _codigoPedido = false;
                      _erro = null;
                      _codigo.clear();
                    }),
            child: const Text('Pedir outro código'),
          ),
        ],
      ),
    );
  }
}
