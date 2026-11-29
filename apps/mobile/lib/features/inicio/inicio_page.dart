import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';

import '../../app/casca.dart';
import '../../data/painel.dart';
import '../../widgets/comuns.dart';

/// Tela inicial: o mínimo para qualquer pessoa entender o app em 5 segundos.
/// Um cabeçalho colorido com os dois números que importam e poucos botões
/// grandes. O detalhe fica nas telas de cada botão.
class InicioPage extends ConsumerWidget {
  const InicioPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final ano = DateTime.now().year;
    final painel = ref.watch(painelProvider(ano)).value;
    final topo = MediaQuery.paddingOf(context).top;

    return Scaffold(
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: ListView(
        padding: EdgeInsets.zero,
        children: [
          _Cabecalho(topo: topo, painel: painel),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
            child: Text('O que você quer saber?',
                style: Theme.of(context).textTheme.titleLarge),
          ),
          const _Botoes(),
          const SizedBox(height: 28),
        ],
      ),
    );
  }
}

class _Cabecalho extends StatelessWidget {
  const _Cabecalho({required this.topo, required this.painel});
  final double topo;
  final Painel? painel;

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final p = painel;
    return Container(
      padding: EdgeInsets.fromLTRB(20, topo + 8, 20, 28),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF5B3DF5), Color(0xFFB13BE0), Color(0xFFFF4D7E)],
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
                color: Colors.white, borderRadius: BorderRadius.circular(12)),
            child: SvgPicture.asset('assets/logo/logo.svg', height: 26),
          ),
          const SizedBox(width: 10),
          Text('Tô de Olho',
              style: tt.titleLarge
                  ?.copyWith(color: Colors.white, fontWeight: FontWeight.w800)),
          const Spacer(),
          IconButton(
            tooltip: 'Menu',
            icon: const Icon(Icons.menu_rounded, color: Colors.white),
            onPressed: () => Casca.chaveScaffold.currentState?.openDrawer(),
          ),
        ]),
        const SizedBox(height: 18),
        Text('São João da Boa Vista',
            style: tt.bodyLarge?.copyWith(color: Colors.white70)),
        const SizedBox(height: 4),
        Text(
          p == null
              ? 'Carregando as contas da cidade…'
              : 'Em ${p.ano}, até ${_mes(p.meses.isEmpty ? 1 : p.meses.last)}:',
          style: tt.titleMedium?.copyWith(color: Colors.white),
        ),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(
              child: _NumeroGrande(
                  rotulo: 'Entrou',
                  valor: p == null
                      ? '—'
                      : reaisCurto((p.receitaTotal * 100).round()))),
          const SizedBox(width: 12),
          Expanded(
              child: _NumeroGrande(
                  rotulo: 'Foi gasto',
                  valor: p == null ? '—' : reaisCurto((p.pago * 100).round()))),
        ]),
        const SizedBox(height: 14),
        Material(
          color: Colors.white.withValues(alpha: 0.18),
          borderRadius: BorderRadius.circular(16),
          child: InkWell(
            borderRadius: BorderRadius.circular(16),
            onTap: () => context.go('/buscar'),
            child: const Padding(
              padding: EdgeInsets.symmetric(horizontal: 14, vertical: 14),
              child: Row(children: [
                Icon(Icons.search_rounded, color: Colors.white),
                SizedBox(width: 10),
                Expanded(
                  child: Text('Buscar empresa, CNPJ ou contrato',
                      style: TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w600)),
                ),
              ]),
            ),
          ),
        ),
        const SizedBox(height: 10),
        SizedBox(
          width: double.infinity,
          child: FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: const Color(0xFF5B3DF5),
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16)),
            ),
            onPressed: () => context.push('/dinheiro'),
            child: const Text('Ver para onde foi o dinheiro',
                style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
          ),
        ),
      ]),
    );
  }

  static String _mes(int m) => const [
        'janeiro',
        'fevereiro',
        'março',
        'abril',
        'maio',
        'junho',
        'julho',
        'agosto',
        'setembro',
        'outubro',
        'novembro',
        'dezembro'
      ][m - 1];
}

class _NumeroGrande extends StatelessWidget {
  const _NumeroGrande({required this.rotulo, required this.valor});
  final String rotulo, valor;

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.16),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withValues(alpha: 0.25)),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(rotulo, style: tt.labelLarge?.copyWith(color: Colors.white70)),
        const SizedBox(height: 4),
        FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(valor,
              style: tt.headlineSmall
                  ?.copyWith(color: Colors.white, fontWeight: FontWeight.w800)),
        ),
      ]),
    );
  }
}

/// Seis botões grandes: o "mapa" inteiro do app em uma tela.
class _Botoes extends StatelessWidget {
  const _Botoes();

  @override
  Widget build(BuildContext context) {
    final itens = <(IconData, String, String, List<Color>, String)>[
      (
        Icons.thumbs_up_down_rounded,
        'Avalie os eleitos',
        'Aprova ou não o trabalho?',
        const [Color(0xFFFF4D7E), Color(0xFFFF8A5B)],
        '/avalie'
      ),
      (
        Icons.payments_rounded,
        'Dinheiro da cidade',
        'De onde vem, para onde vai',
        const [Color(0xFF5B3DF5), Color(0xFF8A6CFF)],
        '/dinheiro'
      ),
      (
        Icons.how_to_vote_rounded,
        'Vereadores e prefeito',
        'Quem são e o que fizeram',
        const [Color(0xFF0EA5E9), Color(0xFF38D1FF)],
        '/camara'
      ),
      (
        Icons.construction_rounded,
        'Obras',
        'No mapa, com quanto já foi pago',
        const [Color(0xFFF59E0B), Color(0xFFFFC94D)],
        '/obras'
      ),
      (
        Icons.badge_rounded,
        'Salários',
        'Quanto ganham os eleitos',
        const [Color(0xFF10B981), Color(0xFF4ADE9C)],
        '/pessoal'
      ),
      (
        Icons.flight_takeoff_rounded,
        'Viagens dos eleitos',
        'Quanto cada um gastou viajando',
        const [Color(0xFF06B6D4), Color(0xFF3B82F6)],
        '/viagens-e-salarios'
      ),
      (
        Icons.how_to_vote_rounded,
        'Quem votou o salário',
        'Voto de cada vereador no aumento',
        const [Color(0xFFE11D48), Color(0xFFF43F5E)],
        '/viagens-e-salarios?aba=votos'
      ),
      (
        Icons.record_voice_over_rounded,
        'Cobrar a Prefeitura',
        'Peça explicação pela lei',
        const [Color(0xFF8B5CF6), Color(0xFFC084FC)],
        '/cobrar'
      ),
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: GridView(
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          mainAxisSpacing: 14,
          crossAxisSpacing: 14,
          mainAxisExtent: 200,
        ),
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        children: [
          for (final (icone, titulo, sub, cores, rota) in itens)
            _Botao(
                icone: icone,
                titulo: titulo,
                sub: sub,
                cores: cores,
                rota: rota),
        ],
      ),
    );
  }
}

class _Botao extends StatelessWidget {
  const _Botao(
      {required this.icone,
      required this.titulo,
      required this.sub,
      required this.cores,
      required this.rota});
  final IconData icone;
  final String titulo, sub, rota;
  final List<Color> cores;

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: cores),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [
          BoxShadow(
              color: cores.first.withValues(alpha: 0.35),
              blurRadius: 16,
              offset: const Offset(0, 8))
        ],
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(24),
          onTap: () => context.push(rota),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child:
                Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.22),
                    shape: BoxShape.circle),
                child: Icon(icone, color: Colors.white, size: 28),
              ),
              const Spacer(),
              Text(titulo,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: tt.titleMedium?.copyWith(
                      color: Colors.white, fontWeight: FontWeight.w800, height: 1.15)),
              const SizedBox(height: 2),
              Text(sub,
                  style: tt.bodySmall
                      ?.copyWith(color: Colors.white.withValues(alpha: 0.9)),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis),
            ]),
          ),
        ),
      ),
    );
  }
}
