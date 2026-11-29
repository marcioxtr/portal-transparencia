import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/dados_remotos.dart';
import '../../widgets/comuns.dart';
import '../../widgets/vidro.dart';

/// Viagens (diárias) do prefeito e do vice e quem votou cada aumento de
/// salário. Tudo vem de `dados/diarias.json` (planilhas da Prefeitura) e
/// `dados/votos_salario.json` (SAPL da Câmara), atualizados todo dia.
/// Só números e votos oficiais, sem adjetivos.
class GastosEleitosPage extends StatelessWidget {
  const GastosEleitosPage({super.key, this.abaInicial = 0});
  final int abaInicial;

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      initialIndex: abaInicial.clamp(0, 1),
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Viagens e salários'),
          bottom: const TabBar(tabs: [
            Tab(icon: Icon(Icons.flight_takeoff_rounded), text: 'Viagens'),
            Tab(icon: Icon(Icons.how_to_vote_rounded), text: 'Quem votou o salário'),
          ]),
        ),
        body: const TabBarView(children: [_Viagens(), _VotosSalario()]),
      ),
    );
  }
}

// ── Viagens ────────────────────────────────────────────────────────────────

class _Viagens extends ConsumerWidget {
  const _Viagens();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dados = ref.watch(dadosProvider('diarias'));
    return RefreshIndicator(
      onRefresh: () => ref.refresh(dadosProvider('diarias').future),
      child: Async(
        valor: dados,
        aoTentarDeNovo: () => ref.invalidate(dadosProvider('diarias')),
        dado: (j) => _CorpoViagens(j: j),
      ),
    );
  }
}

int _centavos(num v) => (v * 100).round();

class _CorpoViagens extends StatelessWidget {
  const _CorpoViagens({required this.j});
  final Map<String, dynamic> j;

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final pessoas = j.lista('pessoas');
    final maior = pessoas.isEmpty ? 0.0 : pessoas.map((p) => p.num_('total')).reduce((a, b) => a > b ? a : b);
    final meses = j.mapa('mesesPublicados');
    final anosLidos = meses.entries.where((e) => (e.value as List).isNotEmpty).map((e) => e.key).toList()..sort();
    final anosSem = meses.entries.where((e) => (e.value as List).isEmpty).map((e) => e.key).toList()..sort();

    return ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 32), children: [
      Text('Quanto o prefeito e o vice receberam para viagens a serviço', style: tt.titleLarge),
      const SizedBox(height: 6),
      Text(
        'Diária é o dinheiro que a Prefeitura paga para hotel, comida e transporte quando alguém viaja a trabalho, '
        'por exemplo para buscar verba em São Paulo ou Brasília. É permitida por lei. '
        'Aqui está a soma do que saiu em nome de cada um, do maior para o menor.',
        style: tt.bodyMedium,
      ),
      const SizedBox(height: 16),
      for (var i = 0; i < pessoas.length; i++)
        Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _CartaoPessoa(p: pessoas[i], posicao: i + 1, maior: maior),
        ),
      const SizedBox(height: 6),
      CartaoVidro(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('De onde vêm esses números', style: tt.titleMedium),
          const SizedBox(height: 6),
          Text(
            'Planilhas oficiais da Prefeitura (Portal da Transparência › Diárias Pessoal Civil), lidas todos os dias. '
            'Anos com planilhas lidas: ${anosLidos.join(', ')}.'
            '${anosSem.isEmpty ? '' : ' Sem dados que dê para somar: ${anosSem.join(', ')}.'}'
            ' Anos que não aparecem na lista não foram publicados nessa pasta, então não entram na conta. '
            'Viagens em que vários nomes aparecem no mesmo lançamento são mostradas à parte, sem dividir o valor.',
            style: tt.bodySmall,
          ),
          const SizedBox(height: 6),
          Text(
            'Vereadores: a Câmara não publica as diárias de cada vereador em planilha aberta, então não dá para '
            'somar por vereador sem risco de erro.',
            style: tt.bodySmall,
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            icon: const Icon(Icons.open_in_new, size: 18),
            label: const Text('Ver a página oficial'),
            onPressed: () => abrirUrl(Uri.parse(j.str('pagina'))),
          ),
        ]),
      ),
    ]);
  }
}

class _CartaoPessoa extends StatelessWidget {
  const _CartaoPessoa({required this.p, required this.posicao, required this.maior});
  final Map<String, dynamic> p;
  final int posicao;
  final double maior;

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final total = p.num_('total');
    final qtd = p.int_('quantidade');
    final cargos = ((p['cargos'] as List?) ?? const []).join(' / ');
    final mandatos = ((p['mandatos'] as List?) ?? const []).map((a) => '$a–${int.parse('$a') + 3}').join(', ');
    final grupo = p.lista('emGrupo');
    return CartaoVidro(
      padding: const EdgeInsets.all(14),
      child: Theme(
        data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          tilePadding: EdgeInsets.zero,
          childrenPadding: EdgeInsets.zero,
          title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('$posicaoº  ${p.str('nome')}', style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
            Text('$cargos · mandato $mandatos', style: tt.bodySmall),
            const SizedBox(height: 8),
            Text(total == 0 ? 'Nenhuma diária no próprio nome' : reais(_centavos(total)),
                style: tt.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
            Text(total == 0 ? 'nos anos publicados' : '$qtd lançamento${qtd == 1 ? '' : 's'} nos anos publicados',
                style: tt.bodySmall),
            const SizedBox(height: 8),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: LinearProgressIndicator(value: maior == 0 ? 0 : total / maior, minHeight: 8),
            ),
          ]),
          children: [
            const SizedBox(height: 8),
            for (final e in p.mapa('porAno').entries)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                title: Text('Em ${e.key}'),
                trailing: Text(reais(_centavos(e.value as num)), style: tt.titleSmall),
              ),
            for (final l in p.lista('lancamentos').reversed.take(30))
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.description_outlined),
                title: Text(reais(_centavos(l.num_('valor')))),
                subtitle: Text('${dataBr(l.data('data'))} · prova: planilha oficial do mês'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => abrirUrl(Uri.parse(l.str('fonte')),
                    titulo: 'Procure "${p.str('nomeCompleto').toUpperCase()}" em ${dataBr(l.data('data'))}'),
              ),
            Text(
              'O documento oficial é a planilha do mês inteiro publicada pela Prefeitura; nele, procure o nome '
              '${p.str('nomeCompleto')} na data indicada. As outras linhas do documento não fazem parte desta soma.',
              style: tt.bodySmall,
            ),
            if (p.lista('lancamentos').length > 30)
              Text('Mostrando os 30 mais recentes. Os demais estão nos documentos oficiais.', style: tt.bodySmall),
            for (final g in grupo)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.groups_outlined),
                title: Text('${reais(_centavos(g.num_('valor')))} — viagem em grupo (${g.int_('pessoas')} pessoas)'),
                subtitle: Text('${dataBr(g.data('data'))} · valor do grupo, não entra na soma'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => abrirUrl(Uri.parse(g.str('fonte')), titulo: 'Diárias — documento oficial'),
              ),
          ],
        ),
      ),
    );
  }
}

// ── Quem votou o salário ───────────────────────────────────────────────────

class _VotosSalario extends ConsumerWidget {
  const _VotosSalario();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dados = ref.watch(dadosProvider('votos_salario'));
    return RefreshIndicator(
      onRefresh: () => ref.refresh(dadosProvider('votos_salario').future),
      child: Async(
        valor: dados,
        aoTentarDeNovo: () => ref.invalidate(dadosProvider('votos_salario')),
        dado: (j) {
          final tt = Theme.of(context).textTheme;
          final projetos = j.lista('projetos');
          return ListView(padding: const EdgeInsets.fromLTRB(16, 16, 16, 32), children: [
            Text('Quem votou cada mudança de salário', style: tt.titleLarge),
            const SizedBox(height: 6),
            Text(
              'Os vereadores votam o próprio salário e o do prefeito e do vice. '
              'Aqui está cada projeto, o placar e, quando a Câmara registrou, o voto de cada vereador.',
              style: tt.bodyMedium,
            ),
            const SizedBox(height: 16),
            for (final p in projetos)
              Padding(padding: const EdgeInsets.only(bottom: 10), child: CartaoProjetoSalario(p: p)),
            Text(j.str('aviso'), style: tt.bodySmall),
            const SizedBox(height: 4),
            Text('Fonte: ${j.str('fonte')}', style: tt.bodySmall),
          ]);
        },
      ),
    );
  }
}

/// Cartão de um projeto de salário com placar e votos nominais.
/// Usado também na ficha do vereador ([somenteDe] filtra o voto dele).
class CartaoProjetoSalario extends StatelessWidget {
  const CartaoProjetoSalario({super.key, required this.p, this.somenteDe});
  final Map<String, dynamic> p;
  final int? somenteDe;

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final cs = Theme.of(context).colorScheme;
    final votacoes = p.lista('votacoes');
    final normas = p.lista('normas');
    final doProprio = p.bool_('salarioDosVereadores');
    return CartaoVidro(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 6, runSpacing: 6, children: [
          Chip(
            visualDensity: VisualDensity.compact,
            label: Text(doProprio ? 'Salário dos próprios vereadores' : 'Salário do prefeito e do vice'),
            backgroundColor: doProprio ? const Color(0xFFFFE4EC) : const Color(0xFFE8E4FF),
          ),
          if (normas.isNotEmpty)
            Chip(visualDensity: VisualDensity.compact, label: Text('Virou ${normas.first.str('titulo')}')),
        ]),
        const SizedBox(height: 6),
        Text(p.str('titulo'), style: tt.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 2),
        Text(p.str('ementa'), style: tt.bodyMedium, maxLines: 4, overflow: TextOverflow.ellipsis),
        const SizedBox(height: 8),
        if (votacoes.isEmpty) Text('Ainda não foi votado.', style: tt.bodySmall),
        for (final v in votacoes) ...[
          const Divider(height: 18),
          Text(
            '${v.str('etapa')} · ${dataBr(v.data('data'))} · ${v.str('resultado')}',
            style: tt.labelLarge,
          ),
          if (v.int_('sim') + v.int_('nao') > 0)
            Text('${v.int_('sim')} a favor, ${v.int_('nao')} contra'
                '${v.int_('abstencoes') > 0 ? ', ${v.int_('abstencoes')} abstenções' : ''}',
                style: tt.bodyMedium),
          const SizedBox(height: 4),
          if (v.lista('votos').isNotEmpty)
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final voto in v.lista('votos').where((x) => somenteDe == null || x.int_('id') == somenteDe))
                _ChipVoto(nome: voto.str('nome'), voto: voto.str('voto')),
            ])
          else if (v.str('observacao').isNotEmpty)
            Text('Registro oficial: "${v.str('observacao')}"', style: tt.bodySmall?.copyWith(color: cs.onSurfaceVariant)),
        ],
        const SizedBox(height: 8),
        Wrap(spacing: 8, children: [
          TextButton.icon(
            icon: const Icon(Icons.gavel_rounded, size: 18),
            label: const Text('Projeto na Câmara'),
            onPressed: () => abrirUrl(Uri.parse(p.str('url'))),
          ),
          if (p.strOuNulo('texto') != null)
            TextButton.icon(
              icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
              label: const Text('Texto do projeto'),
              onPressed: () => abrirUrl(Uri.parse(p.str('texto')), titulo: p.str('titulo')),
            ),
        ]),
      ]),
    );
  }
}

class _ChipVoto extends StatelessWidget {
  const _ChipVoto({required this.nome, required this.voto});
  final String nome, voto;

  @override
  Widget build(BuildContext context) {
    final (cor, icone) = switch (voto) {
      'Sim' => (const Color(0xFF10B981), Icons.thumb_up_alt_rounded),
      'Não' => (const Color(0xFFEF4444), Icons.thumb_down_alt_rounded),
      _ => (const Color(0xFF94A3B8), Icons.remove_circle_outline),
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: cor.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: cor.withValues(alpha: 0.5)),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Icon(icone, size: 16, color: cor),
        const SizedBox(width: 6),
        Text('$nome: ${voto == 'Não Votou' ? 'não votou' : voto}', style: TextStyle(color: cor, fontWeight: FontWeight.w700)),
      ]),
    );
  }
}
