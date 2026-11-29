import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../app/tema.dart';
import '../../data/dados_remotos.dart';
import '../../data/votacao.dart';
import '../../widgets/comuns.dart';
import '../../widgets/vidro.dart';
import '../camara/camara_page.dart' show FotoPessoa, FotoVereador;
import '../camara/vereador_page.dart' show VereadorPage;

/// Um eleito avaliável (prefeito, vice ou vereador do mandato atual).
class Eleito {
  const Eleito({
    required this.id,
    required this.nome,
    required this.cargo,
    this.partido,
    this.foto,
    this.pastaFoto = 'vereadores',
    this.fatos = const [],
    this.idVereador,
  });
  final String id; // ex.: vereador-46, prefeito-2025
  final String nome, cargo;
  final String? partido, foto;
  final String pastaFoto;
  final List<(String, String)> fatos; // (rótulo, valor) vindos de fonte oficial
  final int? idVereador;
}

/// Monta a lista de eleitos a partir de dados/camara.json (SAPL + TSE).
/// Soma estimada dos subsídios recebidos: para cada mês no cargo, usa o
/// valor da lei vigente naquele mês (dados/subsidios.json, com fonte).
/// Devolve (total, meses). Não inclui 13º, férias nem descontos.
(double, int) somaSubsidios(
    List<Map<String, dynamic>> linha, List<(DateTime, DateTime)> periodos) {
  if (linha.isEmpty) return (0, 0);
  final ordenada = [...linha]
    ..sort((a, b) => a.str('desde').compareTo(b.str('desde')));
  final hoje = DateTime.now();
  var total = 0.0;
  var meses = 0;
  for (final (ini, fimP) in periodos) {
    final fim = fimP.isAfter(hoje) ? hoje : fimP;
    var m = DateTime(ini.year, ini.month);
    while (!m.isAfter(fim)) {
      final chave =
          '${m.year.toString().padLeft(4, '0')}-${m.month.toString().padLeft(2, '0')}';
      final vig = ordenada.lastWhere(
          (e) => e.str('desde').compareTo(chave) <= 0,
          orElse: () => const {});
      if (vig.isNotEmpty) {
        total += vig.num_('valor');
        meses++;
      }
      m = DateTime(m.year, m.month + 1);
    }
  }
  return (total, meses);
}

String _textoRecebido((double, int) r) {
  final anos = r.$2 / 12;
  final tempo = r.$2 < 24
      ? '${r.$2} meses'
      : '${anos.toStringAsFixed(anos == anos.roundToDouble() ? 0 : 1).replaceAll('.', ',')} anos';
  return '≈ ${reaisCurto((r.$1 * 100).round())} em $tempo';
}

List<Eleito> eleitosDe(Map<String, dynamic> j, [Map<String, dynamic>? sub]) {
  final cargos = sub?.mapa('cargos') ?? const <String, dynamic>{};
  List<Map<String, dynamic>> linha(String c) =>
      ((cargos[c] as List?) ?? const []).cast<Map<String, dynamic>>();
  DateTime? d(String s) => DateTime.tryParse(s);
  final gestoes = j.lista('gestoes');
  if (gestoes.isEmpty) return const [];
  final atual =
      gestoes.firstWhere((g) => g.bool_('atual'), orElse: () => gestoes.last);
  final ano = atual.str('inicio').substring(0, 4);
  final fim = atual.str('fim').substring(0, 4);
  final legislatura = atual.int_('id', atual.int_('numero')).toString();
  final porId = {for (final v in j.lista('vereadores')) v.int_('id'): v};
  final out = <Eleito>[];
  List<(DateTime, DateTime)> periodosDe(String campoNome) {
    final nome = atual.strOuNulo(campoNome);
    if (nome == null) return const [];
    return [
      for (final g in gestoes)
        if (g.strOuNulo(campoNome) == nome &&
            d(g.str('inicio')) != null &&
            d(g.str('fim')) != null)
          (d(g.str('inicio'))!, d(g.str('fim'))!),
    ];
  }

  final recPref =
      somaSubsidios(linha('prefeito'), periodosDe('prefeitoNomeCompleto'));
  final recVice = somaSubsidios(linha('vice'), periodosDe('viceNomeCompleto'));
  if (atual.strOuNulo('prefeito') != null) {
    out.add(Eleito(
      id: 'prefeito-$ano',
      nome: atual.str('prefeito'),
      cargo: 'Prefeito(a) · $ano–$fim',
      partido: atual.strOuNulo('prefeitoPartido'),
      foto: atual.strOuNulo('prefeitoFoto'),
      pastaFoto: 'prefeitos',
      fatos: [
        if (recPref.$2 > 0) ('Já recebeu de salário', _textoRecebido(recPref)),
        ('Responsável por', 'toda a Prefeitura: saúde, educação, obras, folha'),
        ('Leis aprovadas no mandato', '${atual.int_('leis')}'),
      ],
    ));
  }
  if (atual.strOuNulo('vice') != null) {
    out.add(Eleito(
      id: 'vice-$ano',
      nome: atual.str('vice'),
      cargo: 'Vice-prefeito(a) · $ano–$fim',
      partido: atual.strOuNulo('vicePartido'),
      foto: atual.strOuNulo('viceFoto'),
      pastaFoto: 'prefeitos',
      fatos: [
        if (recVice.$2 > 0) ('Já recebeu de salário', _textoRecebido(recVice)),
        const ('Função', 'substitui o prefeito e coordena áreas delegadas'),
      ],
    ));
  }
  for (final idNum in (atual['vereadores'] as List? ?? const []).cast<num>()) {
    final v = porId[idNum.toInt()];
    if (v == null) continue;
    final est = v.mapa('estatisticas');
    final e = (est[legislatura] as Map<String, dynamic>?) ??
        (est.isEmpty
            ? const <String, dynamic>{}
            : est.values.last as Map<String, dynamic>);
    final votos = e.mapa('votos');
    final presencas = e.int_('presencas');
    final sessoes = e.int_('sessoes');
    final recVer = somaSubsidios(linha('vereador'), [
      for (final m in v.lista('mandatos'))
        if (m.bool_('titular') &&
            d(m.str('inicio')) != null &&
            d(m.str('fim')) != null)
          (d(m.str('inicio'))!, d(m.str('fim'))!),
    ]);
    out.add(Eleito(
      id: 'vereador-${idNum.toInt()}',
      idVereador: idNum.toInt(),
      nome: v.str('nome'),
      cargo: 'Vereador(a) · $ano–$fim',
      partido: v.strOuNulo('partido'),
      foto: v.strOuNulo('foto'),
      fatos: [
        if (recVer.$2 > 0) ('Já recebeu de salário', _textoRecebido(recVer)),
        ('Propostas apresentadas', '${e.int_('total')}'),
        if (sessoes > 0)
          (
            'Presença nas sessões',
            '${(presencas / sessoes * 100).clamp(0, 100).round()}% ($presencas de $sessoes)'
          ),
        if (votos.isNotEmpty)
          (
            'Votou nas sessões',
            '${votos.int_('sim')} sim · ${votos.int_('nao')} não'
          ),
        ('Emendas ao orçamento', '${e.int_('emendasImpositivas')}'),
      ],
    ));
  }
  return out;
}

class AvaliePage extends ConsumerStatefulWidget {
  const AvaliePage({super.key});

  @override
  ConsumerState<AvaliePage> createState() => _AvaliePageState();
}

class _AvaliePageState extends ConsumerState<AvaliePage> {
  int _indice = 0;
  bool _enviando = false;

  Future<void> _avaliar(Eleito e, bool aprova) async {
    if (!firebaseAtivo) {
      _aviso(
          'A votação ainda está sendo preparada. Em breve você poderá avaliar.');
      setState(() => _indice++);
      return;
    }
    if (ref.read(usuarioProvider).value == null) {
      await _pedirLogin();
      if (ref.read(usuarioProvider).value == null) return;
    }
    if ((ref.read(meusVotosProvider).value ?? const {}).containsKey(e.id)) {
      _aviso('Você já votou neste eleito. O voto é definitivo.');
      return;
    }
    setState(() => _enviando = true);
    try {
      await votar(e.id, aprova: aprova);
      ref.invalidate(placarProvider(e.id));
    } on Object catch (err) {
      _aviso(mensagemErroVoto(err));
    } finally {
      if (mounted) setState(() => _enviando = false);
    }
  }

  /// Ficha completa (arrastar para cima). Pode votar dali mesmo.
  Future<void> _verFicha(Eleito e) async {
    final escolha = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: false,
      builder: (ctx) => FractionallySizedBox(
        heightFactor: 0.94,
        child: ClipRRect(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
          child: Scaffold(
            body: e.idVereador != null
                ? VereadorPage(id: e.idVereador!)
                : _FichaChefe(eleito: e),
            bottomNavigationBar: SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Row(children: [
                  Expanded(
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                        foregroundColor: Cores.despesa,
                        side: const BorderSide(color: Cores.despesa, width: 2),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      icon: const Icon(Icons.thumb_down_alt_rounded),
                      label: const Text('Não aprovo'),
                      onPressed: () => Navigator.pop(ctx, false),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                          backgroundColor: Cores.receita,
                          padding: const EdgeInsets.symmetric(vertical: 14)),
                      icon: const Icon(Icons.thumb_up_alt_rounded),
                      label: const Text('Aprovo'),
                      onPressed: () => Navigator.pop(ctx, true),
                    ),
                  ),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
    if (escolha != null && mounted) await _avaliar(e, escolha);
  }

  void _aviso(String t) =>
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(t)));

  Future<void> _pedirLogin() async {
    await showModalBottomSheet<void>(
      context: context,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 0, 24, 32),
        child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Entre para votar',
                  style: Theme.of(ctx).textTheme.headlineSmall),
              const SizedBox(height: 8),
              Text(
                'Cada pessoa vota uma vez em cada eleito, e pode mudar de ideia depois. '
                'Usamos sua conta Google só para garantir isso; seu nome e seu voto nunca aparecem para ninguém.',
                style: Theme.of(ctx).textTheme.bodyMedium,
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  icon: const Icon(Icons.login),
                  label: const Text('Entrar com Google'),
                  onPressed: () async {
                    try {
                      await entrarComGoogle();
                      if (ctx.mounted) Navigator.pop(ctx);
                    } on Object catch (_) {
                      if (ctx.mounted) {
                        ScaffoldMessenger.of(ctx).showSnackBar(const SnackBar(
                            content: Text(
                                'Não foi possível entrar. Tente de novo.')));
                      }
                    }
                  },
                ),
              ),
            ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dados = ref.watch(dadosProvider('camara'));
    final sub = ref.watch(dadosProvider('subsidios')).value;
    final usuario = ref.watch(usuarioProvider).value;
    final meusVotos =
        ref.watch(meusVotosProvider).value ?? const <String, String>{};
    final tt = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Aprovo ou não aprovo?'),
        actions: [
          IconButton(
            tooltip: 'Resultados',
            icon: const Icon(Icons.leaderboard_outlined),
            onPressed: () => context.push('/avalie/resultados'),
          ),
          if (usuario != null)
            IconButton(
                tooltip: 'Sair',
                icon: const Icon(Icons.logout),
                onPressed: sair),
        ],
      ),
      backgroundColor: const Color(0xFFF6F1FF),
      body: Async(
        valor: dados,
        aoTentarDeNovo: () => ref.invalidate(dadosProvider('camara')),
        dado: (j) {
          final eleitos = eleitosDe(j, sub);
          final restantes = eleitos.skip(_indice).toList();
          return Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Text(
                  'Arraste para a direita se aprova o trabalho, para a esquerda se não aprova.',
                  style: tt.bodyMedium,
                ),
              ),
              if (!firebaseAtivo)
                const Padding(
                  padding: EdgeInsets.fromLTRB(16, 0, 16, 8),
                  child: Aviso(
                      'Votação em preparação: você já pode conhecer os eleitos; os votos serão abertos em breve.'),
                ),
              Expanded(
                child: restantes.isEmpty
                    ? Mensagem(
                        icone: Icons.check_circle_outline,
                        titulo:
                            'Você avaliou todos os ${eleitos.length} eleitos',
                        texto: 'Pode voltar quando quiser para mudar seu voto.',
                        acao: () => setState(() => _indice = 0),
                        rotuloAcao: 'Recomeçar',
                      )
                    : Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: Stack(
                          children: [
                            for (final (i, e)
                                in restantes.take(3).toList().reversed.indexed)
                              _i(i, restantes.take(3).length) == 0
                                  ? _CartaArrastavel(
                                      key: ValueKey(e.id),
                                      eleito: e,
                                      habilitada: !_enviando &&
                                          !meusVotos.containsKey(e.id),
                                      aoDecidir: (aprova) =>
                                          _avaliar(e, aprova),
                                      aoVerMais: () => _verFicha(e),
                                    )
                                  : Positioned.fill(
                                      top: 10.0 *
                                          _i(i, restantes.take(3).length),
                                      child: IgnorePointer(
                                          child:
                                              _Carta(eleito: e, opaca: true)),
                                    ),
                          ],
                        ),
                      ),
              ),
              if (restantes.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 12, 8, 20),
                  child: meusVotos.containsKey(restantes.first.id)
                      // Já votou: voto é definitivo, só segue para o próximo.
                      ? Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                              Text('${_indice + 1} de ${eleitos.length}',
                                  style: tt.labelLarge),
                              const SizedBox(width: 16),
                              FilledButton.icon(
                                style: FilledButton.styleFrom(
                                  backgroundColor: Cores.primaria,
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 28, vertical: 16),
                                  shape: const StadiumBorder(),
                                ),
                                onPressed: () => setState(() => _indice++),
                                icon: const Icon(Icons.arrow_forward_rounded),
                                label: const Text('Próximo',
                                    style: TextStyle(
                                        fontSize: 17,
                                        fontWeight: FontWeight.w800)),
                              ),
                            ])
                      : Row(
                          mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                          children: [
                              _BotaoVoto(
                                icone: Icons.thumb_down_alt_rounded,
                                rotulo: 'Não aprovo',
                                cor: Cores.despesa,
                                onTap: _enviando
                                    ? null
                                    : () => _avaliar(restantes.first, false),
                              ),
                              Text('${_indice + 1} de ${eleitos.length}',
                                  style: tt.labelLarge),
                              _BotaoVoto(
                                icone: Icons.thumb_up_alt_rounded,
                                rotulo: 'Aprovo',
                                cor: Cores.receita,
                                onTap: _enviando
                                    ? null
                                    : () => _avaliar(restantes.first, true),
                              ),
                            ]),
                ),
            ],
          );
        },
      ),
    );
  }

  // posição na pilha a partir do índice invertido
  int _i(int invertido, int total) => total - 1 - invertido;
}

class _BotaoVoto extends StatelessWidget {
  const _BotaoVoto(
      {required this.icone,
      required this.rotulo,
      required this.cor,
      this.onTap});
  final IconData icone;
  final String rotulo;
  final Color cor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Column(mainAxisSize: MainAxisSize.min, children: [
      DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          boxShadow: [
            BoxShadow(
                color: cor.withValues(alpha: 0.35),
                blurRadius: 18,
                offset: const Offset(0, 6))
          ],
        ),
        child: Material(
          color: Colors.white,
          shape: const CircleBorder(),
          child: InkWell(
            customBorder: const CircleBorder(),
            onTap: onTap,
            child: Padding(
                padding: const EdgeInsets.all(18),
                child: Icon(icone, color: cor, size: 34)),
          ),
        ),
      ),
      const SizedBox(height: 6),
      Text(rotulo,
          style: Theme.of(context)
              .textTheme
              .labelLarge
              ?.copyWith(fontWeight: FontWeight.w700)),
    ]);
  }
}

class _CartaArrastavel extends StatefulWidget {
  const _CartaArrastavel(
      {super.key,
      required this.eleito,
      required this.aoDecidir,
      required this.aoVerMais,
      required this.habilitada});
  final Eleito eleito;
  final ValueChanged<bool> aoDecidir;
  final VoidCallback aoVerMais;
  final bool habilitada;

  @override
  State<_CartaArrastavel> createState() => _CartaArrastavelState();
}

class _CartaArrastavelState extends State<_CartaArrastavel>
    with SingleTickerProviderStateMixin {
  Offset _desloc = Offset.zero;
  late final AnimationController _volta = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 220))
    ..addListener(() => setState(() => _desloc = Offset.lerp(
        _inicioVolta, Offset.zero, Curves.easeOut.transform(_volta.value))!));
  Offset _inicioVolta = Offset.zero;

  @override
  void dispose() {
    _volta.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final largura = MediaQuery.sizeOf(context).width;
    final progresso = (_desloc.dx / (largura * 0.35)).clamp(-1.0, 1.0);
    return GestureDetector(
      onPanUpdate:
          widget.habilitada ? (d) => setState(() => _desloc += d.delta) : null,
      onPanEnd: widget.habilitada
          ? (_) {
              if (progresso.abs() >= 1) {
                widget.aoDecidir(progresso > 0);
                setState(() => _desloc = Offset.zero);
              } else if (_desloc.dy < -90 && progresso.abs() < 0.5) {
                // Arrastou para cima: abre a ficha completa.
                setState(() => _desloc = Offset.zero);
                widget.aoVerMais();
              } else {
                _inicioVolta = _desloc;
                _volta.forward(from: 0);
              }
            }
          : null,
      child: Transform.translate(
        offset: _desloc,
        child: Transform.rotate(
          angle: progresso * math.pi / 24,
          child: Stack(children: [
            _Carta(
                eleito: widget.eleito,
                opaca: true,
                aoVerMais: widget.aoVerMais),
            if (progresso.abs() > 0.15)
              Positioned(
                top: 24,
                left: progresso > 0 ? 24 : null,
                right: progresso < 0 ? 24 : null,
                child: Opacity(
                  opacity: progresso.abs(),
                  child: _Selo(aprova: progresso > 0),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

class _Selo extends StatelessWidget {
  const _Selo({required this.aprova});
  final bool aprova;

  @override
  Widget build(BuildContext context) {
    final cor = aprova ? Cores.receita : Cores.despesa;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: cor, width: 3),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(aprova ? Icons.thumb_up_alt_rounded : Icons.thumb_down_alt_rounded,
            color: cor),
        const SizedBox(width: 8),
        Text(aprova ? 'APROVO' : 'NÃO APROVO',
            style: TextStyle(
                color: cor,
                fontWeight: FontWeight.w900,
                fontSize: 18,
                letterSpacing: 1)),
      ]),
    );
  }
}

class _Carta extends ConsumerWidget {
  const _Carta({required this.eleito, this.opaca = false, this.aoVerMais});
  final Eleito eleito;
  final bool opaca;
  final VoidCallback? aoVerMais;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tt = Theme.of(context).textTheme;
    final meuVoto = ref.watch(meusVotosProvider).value?[eleito.id];
    final branco = tt.bodyMedium?.copyWith(color: Colors.white);
    return ClipRRect(
      borderRadius: BorderRadius.circular(28),
      child: DecoratedBox(
        decoration: const BoxDecoration(color: Color(0xFF1E1B3A)),
        child: Stack(fit: StackFit.expand, children: [
          // Foto ocupando a carta inteira.
          eleito.idVereador != null
              ? FotoVereador(url: eleito.foto, nome: eleito.nome)
              : FotoPessoa(
                  url: eleito.foto, nome: eleito.nome, pasta: eleito.pastaFoto),
          // Degradê para o texto ficar legível sobre a foto.
          const DecoratedBox(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                stops: [0.35, 0.62, 1],
                colors: [
                  Colors.transparent,
                  Color(0xAA000000),
                  Color(0xF0000000)
                ],
              ),
            ),
          ),
          if (meuVoto != null)
            Positioned(
                top: 16, left: 16, child: _ResultadoNaCarta(id: eleito.id)),
          if (meuVoto != null)
            Positioned(
              top: 16,
              right: 16,
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                  color: meuVoto == 'aprova' ? Cores.receita : Cores.despesa,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                    meuVoto == 'aprova' ? 'Você aprovou' : 'Você não aprovou',
                    style: tt.labelLarge?.copyWith(
                        color: Colors.white, fontWeight: FontWeight.w800)),
              ),
            ),
          Positioned(
            left: 20,
            right: 20,
            bottom: 0,
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Row(crossAxisAlignment: CrossAxisAlignment.end, children: [
                    Flexible(
                      child: Text(eleito.nome,
                          style: tt.headlineMedium?.copyWith(
                              color: Colors.white, fontWeight: FontWeight.w800),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis),
                    ),
                    if (eleito.partido != null) ...[
                      const SizedBox(width: 10),
                      Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.22),
                            borderRadius: BorderRadius.circular(10)),
                        child: Text(eleito.partido!,
                            style: tt.labelLarge?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w800)),
                      ),
                    ],
                  ]),
                  Text(eleito.cargo, style: branco),
                  const SizedBox(height: 10),
                  Wrap(spacing: 8, runSpacing: 8, children: [
                    for (final (r, v) in eleito.fatos.take(3))
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.16),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                              color: Colors.white.withValues(alpha: 0.2)),
                        ),
                        child: Text('$r: $v',
                            style:
                                tt.labelMedium?.copyWith(color: Colors.white),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis),
                      ),
                  ]),
                  InkWell(
                    onTap: aoVerMais,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            const Icon(Icons.keyboard_arrow_up_rounded,
                                color: Colors.white),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text('Arraste para cima e veja o que fez',
                                  style: tt.labelLarge
                                      ?.copyWith(color: Colors.white),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis),
                            ),
                          ]),
                    ),
                  ),
                ]),
          ),
        ]),
      ),
    );
  }
}

/// Depois do voto: quanto da população aprova esse eleito.
class _ResultadoNaCarta extends ConsumerWidget {
  const _ResultadoNaCarta({required this.id});
  final String id;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tt = Theme.of(context).textTheme;
    final p = ref.watch(placarProvider(id));
    final texto = p.when(
      data: (v) {
        if (v == null) {
          return emPeriodoEleitoral()
              ? 'Resultado oculto (período eleitoral)'
              : 'Resultado indisponível';
        }
        final total = v.$1 + v.$2;
        if (total == 0) return 'Seja o primeiro a votar';
        return '${(v.$1 / total * 100).round()}% aprovam · $total ${total == 1 ? 'voto' : 'votos'}';
      },
      loading: () => 'Contando votos…',
      error: (_, __) => 'Não foi possível contar agora',
    );
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.55),
          borderRadius: BorderRadius.circular(14)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        const Icon(Icons.groups_rounded, color: Colors.white, size: 18),
        const SizedBox(width: 6),
        Text(texto,
            style: tt.labelLarge
                ?.copyWith(color: Colors.white, fontWeight: FontWeight.w700)),
      ]),
    );
  }
}

class _FichaChefe extends ConsumerWidget {
  const _FichaChefe({required this.eleito});
  final Eleito eleito;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tt = Theme.of(context).textTheme;
    final inicio =
        int.tryParse(eleito.id.split('-').last) ?? DateTime.now().year;
    final fim = inicio + 3;
    final ind = ref.watch(dadosProvider('indicadores')).value;
    final obrasJ = ref.watch(dadosProvider('obras')).value;

    // Mandato (TCE-SP/SICONFI, consolidado em dados/indicadores.json)
    final mandato = ind
        ?.lista('mandatos')
        .where((m) => m.int_('inicio') == inicio)
        .firstOrNull;
    final anos = (ind?.lista('anos') ?? const [])
        .where((a) => a.int_('ano') >= inicio && a.int_('ano') <= fim)
        .toList();
    final lrf = (ind?.lista('lrf') ?? const [])
        .where((l) => l.int_('ano') >= inicio && l.int_('ano') <= fim)
        .toList();
    double? mediaFuncao(String nome) {
      final v = [
        for (final a in anos)
          for (final f in a.lista('funcoesTop'))
            if (f.str('nome') == nome) f.num_('percentual')
      ];
      return v.isEmpty ? null : v.reduce((x, y) => x + y) / v.length;
    }

    // Obras iniciadas no mandato (site da Prefeitura)
    final obras = (obrasJ?.lista('obras') ?? const []).where((o) {
      final ano = int.tryParse(o.str('dataInicio').split('-').first) ?? 0;
      return ano >= inicio && ano <= fim;
    }).toList();
    final concluidas = obras
        .where((o) => o.str('situacao').toLowerCase().startsWith('conclu'))
        .length;
    final valorObras =
        obras.fold<double>(0, (s, o) => s + o.num_('valorContrato'));

    String r(double v) => reaisCurto((v * 100).round());
    final linhas = <(String, String, String?)>[
      if (mandato != null) ...[
        (
          'Dinheiro que entrou no mandato',
          r(mandato.num_('receita')),
          mandato.bool_('completo')
              ? null
              : 'mandato em andamento: soma até agora'
        ),
        ('Dinheiro gasto (pago)', r(mandato.num_('pago')), null),
        (
          'Gasto por morador, por ano',
          reais((mandato.num_('pagoPorHabitanteMedia') * 100).round()),
          'média dos anos do mandato'
        ),
      ],
      if (mediaFuncao('Saúde') != null)
        (
          'Parte do gasto na saúde',
          '${mediaFuncao('Saúde')!.toStringAsFixed(1)}%',
          'a lei exige pelo menos 15% dos impostos'
        ),
      if (mediaFuncao('Educação') != null)
        (
          'Parte do gasto na educação',
          '${mediaFuncao('Educação')!.toStringAsFixed(1)}%',
          'a lei exige pelo menos 25% dos impostos'
        ),
      if (lrf.isNotEmpty)
        (
          'Gasto com funcionários (último dado)',
          '${lrf.last.num_('pessoalPercentual').toStringAsFixed(1)}%',
          'limite da lei: 54% da receita · ${lrf.last.str('periodo')} de ${lrf.last.int_('ano')}'
        ),
      (
        'Obras iniciadas no mandato',
        '${obras.length}',
        obras.isEmpty
            ? null
            : '$concluidas concluídas · ${r(valorObras)} em contratos'
      ),
      for (final (rot, v) in eleito.fatos) (rot, v, null),
    ];

    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
            icon: const Icon(Icons.close),
            onPressed: () => Navigator.pop(context)),
        title: Text(eleito.nome),
      ),
      body: ListView(padding: const EdgeInsets.all(16), children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(16),
            child: SizedBox(
              width: 110,
              height: 136,
              child: FotoPessoa(
                  url: eleito.foto, nome: eleito.nome, pasta: eleito.pastaFoto),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(eleito.nome, style: tt.headlineSmall),
              Text(eleito.cargo, style: tt.bodyMedium),
              if (eleito.partido != null)
                Text(eleito.partido!,
                    style: tt.titleMedium?.copyWith(
                        color: Cores.primaria, fontWeight: FontWeight.w800)),
            ]),
          ),
        ]),
        const SizedBox(height: 16),
        Text('O que aconteceu no mandato $inicio–$fim', style: tt.titleLarge),
        const SizedBox(height: 4),
        Text(
            'Números oficiais da cidade durante esta gestão, para ajudar no seu voto.',
            style: tt.bodyMedium),
        const SizedBox(height: 8),
        for (final (i, (rot, valor, nota)) in linhas.indexed) ...[
          if (i > 0) const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 12),
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(rot, style: tt.bodyLarge),
                      if (nota != null) Text(nota, style: tt.bodySmall),
                    ]),
              ),
              const SizedBox(width: 12),
              Text(valor,
                  style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            ]),
          ),
        ],
        if (obras.isNotEmpty) ...[
          const SizedBox(height: 12),
          Text('Obras do mandato', style: tt.titleLarge),
          const SizedBox(height: 6),
          for (final o in obras.take(8))
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child:
                  Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Icon(
                  o.str('situacao').toLowerCase().startsWith('conclu')
                      ? Icons.check_circle
                      : Icons.construction,
                  size: 20,
                  color: o.str('situacao').toLowerCase().startsWith('conclu')
                      ? Cores.verde
                      : Cores.laranja,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${o.str('titulo')[0]}${o.str('titulo').substring(1).toLowerCase()} — ${o.str('situacao').toLowerCase()}',
                    style: tt.bodyMedium,
                  ),
                ),
              ]),
            ),
        ],
        const SizedBox(height: 16),
        Text(
            'Fontes: TSE (eleição), TCE-SP e Tesouro Nacional (contas), site da Prefeitura (obras).',
            style: tt.bodySmall),
      ]),
    );
  }
}

/// Resultados: aprovação de cada eleito (oculto no período eleitoral).
class ResultadosPage extends ConsumerWidget {
  const ResultadosPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tt = Theme.of(context).textTheme;
    final dados = ref.watch(dadosProvider('camara'));
    final config = ref.watch(configVotacaoProvider);
    final oculto = config['ocultarResultados'] == true;
    return Scaffold(
      appBar: AppBar(title: const Text('Resultados')),
      body: !firebaseAtivo
          ? const Mensagem(
              icone: Icons.hourglass_empty,
              titulo: 'Votação em preparação',
              texto: 'Os resultados aparecem aqui quando a votação abrir.')
          : oculto
              ? Mensagem(
                  icone: Icons.gavel_outlined,
                  titulo: 'Resultados ocultos no período eleitoral',
                  texto: (config['motivo'] as String?) ??
                      'A lei proíbe divulgar enquetes sobre candidatos durante a campanha. Você ainda pode votar.',
                )
              : Async(
                  valor: dados,
                  dado: (j) => ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      const Aviso(
                          'Opinião de quem usa o Tô de Olho. Não é pesquisa eleitoral nem tem valor estatístico.'),
                      const SizedBox(height: 12),
                      for (final e in eleitosDe(j)) _LinhaResultado(eleito: e),
                    ],
                  ),
                ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Text(
              'Um voto por conta Google em cada eleito. Votos são contados no servidor.',
              style: tt.bodySmall,
              textAlign: TextAlign.center),
        ),
      ),
    );
  }
}

class _LinhaResultado extends ConsumerWidget {
  const _LinhaResultado({required this.eleito});
  final Eleito eleito;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = ref.watch(placarProvider(eleito.id)).value;
    final total = p == null ? 0 : p.$1 + p.$2;
    final pct = total == 0 ? 0.0 : p!.$1 / total;
    return Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: BarraProporcao(
        rotulo:
            '${eleito.nome}${eleito.partido != null ? ' (${eleito.partido})' : ''}',
        valor: total == 0 ? 'sem votos' : '${(pct * 100).round()}% aprovam',
        sub: '${eleito.cargo} · $total ${total == 1 ? 'voto' : 'votos'}',
        proporcao: pct,
        cor: pct >= 0.5 ? Cores.receita : Cores.despesa,
      ),
    );
  }
}
