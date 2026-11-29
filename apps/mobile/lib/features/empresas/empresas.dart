import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../data/dados_remotos.dart';
import '../../widgets/comuns.dart';
import '../../widgets/vidro.dart';

/// Empresas (CNPJ) que receberam dinheiro público em São João da Boa Vista,
/// de `dados/fornecedores.json` (todas, não só as maiores) e o detalhe de
/// cada ano em `dados/fornecedores/{ano}.json`. Fonte: TCE-SP, lançamento a
/// lançamento. Pessoas físicas não entram (podem ser servidores).

String _semAcento(String s) {
  const de = 'ÁÀÂÃÄÉÈÊËÍÌÎÏÓÒÔÕÖÚÙÛÜÇÑ';
  const para = 'AAAAAEEEEIIIIOOOOOUUUUCN';
  final u = s.toUpperCase();
  final b = StringBuffer();
  for (final r in u.runes) {
    final c = String.fromCharCode(r);
    final i = de.indexOf(c);
    b.write(i >= 0 ? para[i] : c);
  }
  return b.toString();
}

final _cpf = RegExp(r'(?<![\d./-])\d{3}\.?\d{3}\.?\d{3}-?\d{2}(?![\d./-])');

/// Proteção extra: o TCE-SP às vezes grava o CPF do dono no nome de empresas
/// individuais. CPF nunca aparece no app.
String semCpf(String nome) =>
    nome.replaceAll(_cpf, ' ').replaceAll(RegExp(r'\s{2,}'), ' ').trim();

String formatarCnpj(String c) => c.length == 14
    ? '${c.substring(0, 2)}.${c.substring(2, 5)}.${c.substring(5, 8)}/${c.substring(8, 12)}-${c.substring(12)}'
    : c;

/// Empresas cujo nome ou CNPJ contém o termo (todas as palavras).
List<Map<String, dynamic>> buscarEmpresas(Map<String, dynamic> indice, String termo) {
  final digitos = termo.replaceAll(RegExp(r'\D'), '');
  final palavras = _semAcento(termo).split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  final r = <Map<String, dynamic>>[];
  for (final e in indice.lista('empresas')) {
    final ok = digitos.length >= 5 && e.str('c').contains(digitos) ||
        palavras.isNotEmpty && palavras.every(_semAcento(e.str('n')).contains);
    if (ok) r.add(e);
  }
  double total(Map<String, dynamic> e) =>
      e.mapa('a').values.fold(0.0, (s, v) => s + ((v as List).first as num).toDouble());
  r.sort((a, b) => total(b).compareTo(total(a)));
  return r;
}

/// Bloco da busca: "Empresas que receberam".
class BlocoEmpresas extends ConsumerWidget {
  const BlocoEmpresas({super.key, required this.termo});
  final String termo;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tt = Theme.of(context).textTheme;
    final dados = ref.watch(dadosProvider('fornecedores'));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
        child: Text('Empresas que receberam da Prefeitura e da Câmara', style: tt.titleSmall),
      ),
      dados.when(
        loading: () => const Padding(padding: EdgeInsets.all(16), child: LinearProgressIndicator()),
        error: (_, __) => const Padding(
            padding: EdgeInsets.all(16), child: Text('Lista de empresas indisponível agora. Tente de novo.')),
        data: (j) {
          final achadas = buscarEmpresas(j, termo);
          if (achadas.isEmpty) {
            return Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Text('Nenhuma empresa com "$termo". Tente parte do nome ou o CNPJ.', style: tt.bodyMedium),
            );
          }
          return Column(children: [
            for (final e in achadas.take(20)) _LinhaEmpresa(e: e),
            if (achadas.length > 20)
              Padding(
                padding: const EdgeInsets.all(8),
                child: Text('Mostrando 20 de ${achadas.length}. Digite mais do nome para filtrar.', style: tt.bodySmall),
              ),
          ]);
        },
      ),
    ]);
  }
}

class _LinhaEmpresa extends StatelessWidget {
  const _LinhaEmpresa({required this.e});
  final Map<String, dynamic> e;

  @override
  Widget build(BuildContext context) {
    final anos = e.mapa('a').keys.toList()..sort();
    final total = e.mapa('a').values.fold(0.0, (s, v) => s + ((v as List).first as num).toDouble());
    return ListTile(
      leading: const CircleAvatar(child: Icon(Icons.business_rounded)),
      title: Text(semCpf(e.str('n')), maxLines: 2, overflow: TextOverflow.ellipsis),
      subtitle: Text('CNPJ ${formatarCnpj(e.str('c'))}\n'
          '${reais((total * 100).round())} empenhados · ${anos.length == 1 ? anos.first : '${anos.first} a ${anos.last}'}'),
      isThreeLine: true,
      trailing: const Icon(Icons.chevron_right),
      onTap: () => context.push('/empresa/${e.str('c')}'),
    );
  }
}

/// Uma empresa: quanto recebeu por ano e cada empenho, com link de conferência.
class EmpresaPage extends ConsumerWidget {
  const EmpresaPage({super.key, required this.cnpj});
  final String cnpj;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dados = ref.watch(dadosProvider('fornecedores'));
    return Scaffold(
      appBar: AppBar(title: const Text('Empresa')),
      body: Async(
        valor: dados,
        aoTentarDeNovo: () => ref.invalidate(dadosProvider('fornecedores')),
        dado: (j) {
          final e = j.lista('empresas').where((x) => x.str('c') == cnpj).firstOrNull;
          if (e == null) {
            return const Mensagem(icone: Icons.search_off, titulo: 'Empresa não encontrada');
          }
          final anos = e.mapa('a').keys.toList()..sort((a, b) => b.compareTo(a));
          final tt = Theme.of(context).textTheme;
          return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 32), children: [
            Text(semCpf(e.str('n')), style: tt.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
            Text('CNPJ ${formatarCnpj(cnpj)}', style: tt.bodyMedium),
            const SizedBox(height: 12),
            Text(
              '"Empenhado" é o dinheiro reservado para pagar a empresa; "pago" é o que já saiu do caixa. '
              'Toque em um ano para ver cada empenho, com número e data, e conferir no site do TCE-SP.',
              style: tt.bodySmall,
            ),
            const SizedBox(height: 12),
            for (final a in anos)
              Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: _Ano(ano: a, cnpj: cnpj, valores: e.mapa('a')[a] as List),
              ),
            Text('Fonte: ${j.str('fonte')}', style: tt.bodySmall),
          ]);
        },
      ),
    );
  }
}

class _Ano extends ConsumerStatefulWidget {
  const _Ano({required this.ano, required this.cnpj, required this.valores});
  final String ano, cnpj;
  final List valores;

  @override
  ConsumerState<_Ano> createState() => _AnoState();
}

class _AnoState extends ConsumerState<_Ano> {
  bool _aberto = false;

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final emp = (widget.valores[0] as num).toDouble();
    final pago = (widget.valores[1] as num).toDouble();
    final anulado = widget.valores.length > 2 ? (widget.valores[2] as num).toDouble() : 0.0;
    final cancelado = anulado > 0 && (emp - anulado).abs() < 0.01 && pago == 0;
    return CartaoVidro(
      padding: const EdgeInsets.all(14),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        InkWell(
          onTap: () => setState(() => _aberto = !_aberto),
          child: Row(children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(widget.ano, style: tt.titleLarge?.copyWith(fontWeight: FontWeight.w800)),
                Text('Empenhado: ${reais((emp * 100).round())}', style: tt.bodyMedium),
                if (anulado > 0) Text('Anulado (cancelado): ${reais((anulado * 100).round())}', style: tt.bodyMedium),
                Text('Pago: ${reais((pago * 100).round())}', style: tt.bodyMedium),
                if (cancelado)
                  Text('O empenho foi cancelado neste ano, por isso nada foi pago a esta empresa.',
                      style: tt.bodySmall?.copyWith(fontWeight: FontWeight.w700))
                else if (pago > 0 && pago + 0.01 < emp - anulado)
                  Text('Parte pode ter sido paga no ano seguinte (restos a pagar).', style: tt.bodySmall)
                else if (pago > emp - anulado + 0.01)
                  Text('Inclui pagamentos de empenhos de anos anteriores (restos a pagar).', style: tt.bodySmall),
              ]),
            ),
            Icon(_aberto ? Icons.expand_less : Icons.expand_more),
          ]),
        ),
        if (_aberto) _Empenhos(ano: widget.ano, cnpj: widget.cnpj),
      ]),
    );
  }
}

/// PDF "Despesas realizadas" do dia do empenho. Só para a Prefeitura: Câmara,
/// FAE e IPSJBV têm contabilidade própria e não entram nesse relatório.
String? _pdfDoDia(Map<String, dynamic> e, Map<String, dynamic> dias) {
  if (!e.str('orgao').toUpperCase().startsWith('PREFEITURA')) return null;
  final p = e.str('data').split('/');
  if (p.length != 3) return null;
  return dias['${p[2]}-${p[1]}-${p[0]}'] as String?;
}

/// "Para que foi", só quando o número do empenho E o CNPJ batem.
String _descricao(Map<String, dynamic> e, Map<String, dynamic> descricoes, String cnpj) {
  if (!e.str('orgao').toUpperCase().startsWith('PREFEITURA')) return '';
  final d = descricoes[e.str('nr').split('-').first];
  if (d is! Map<String, dynamic> || d.str('cnpj') != cnpj) return '';
  final partes = [
    if (d.str('o').isNotEmpty) '\nPara que foi: ${d.str('o')}',
    if (d.str('t').isNotEmpty) '\nTipo: ${d.str('t')}',
    if (d.str('m').isNotEmpty) '\nComo foi contratado: ${d.str('m')}${d.str('p').isNotEmpty ? ' · processo ${d.str('p')}' : ''}',
  ];
  return partes.join();
}

/// Texto do pedido pela Lei de Acesso à Informação (Lei 12.527/2011) para
/// receber a nota de empenho e os comprovantes de um pagamento.
String pedidoNotaEmpenho(Map<String, dynamic> e, String empresa, String cnpj) =>
    'Com base na Lei de Acesso à Informação (Lei nº 12.527/2011), solicito cópia da nota de empenho '
    'nº ${e.str('nr')}, emitida em ${e.str('data')} pela ${e.str('orgao')}, no valor de '
    '${reais((e.num_('valor') * 100).round())}, em favor de ${semCpf(empresa)} (CNPJ ${formatarCnpj(cnpj)}), '
    'bem como da nota fiscal, da liquidação e do comprovante de pagamento correspondentes, '
    'e do processo de contratação (dispensa, inexigibilidade, licitação ou contrato) que originou a despesa.';

class _Empenhos extends ConsumerWidget {
  const _Empenhos({required this.ano, required this.cnpj});
  final String ano, cnpj;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tt = Theme.of(context).textTheme;
    final det = ref.watch(dadosProvider('fornecedores/$ano'));
    // Data → PDF oficial "Despesas realizadas" da Prefeitura (2011–2022).
    final diasPdf = ref.watch(dadosProvider('despesas_do_dia')).value?.mapa('dias') ?? const {};
    // Para que foi: descrição oficial das planilhas diárias da Prefeitura (2011–2022).
    final descricoes = int.parse(ano) <= 2022 ? ref.watch(dadosProvider('empenhos/$ano')).value ?? const {} : const <String, dynamic>{};
    return det.when(
      loading: () => const Padding(padding: EdgeInsets.all(12), child: LinearProgressIndicator()),
      error: (_, __) => const Padding(padding: EdgeInsets.all(12), child: Text('Sem conexão para carregar os empenhos.')),
      data: (j) {
        final f = j.lista('fornecedores').where((x) => x.str('cnpj') == cnpj).toList();
        final nomeEmpresa = f.isEmpty ? '' : f.first.str('nome');
        final empenhos = [for (final x in f) ...x.lista('empenhos')];
        return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Divider(),
          for (final e in empenhos) ...[
            ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              title: Text(reais((e.num_('valor') * 100).round()), style: tt.titleSmall),
              subtitle: Text('Empenho nº ${e.str('nr')} · ${e.str('data')}\n${e.str('orgao')}'
                  '${_descricao(e, descricoes, cnpj)}'),
              isThreeLine: true,
              trailing: TextButton.icon(
                icon: const Icon(Icons.mail_outline, size: 18),
                style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
                label: const Text('Pedir\ndocumento', textAlign: TextAlign.center),
                onPressed: () => context.push('/cobrar', extra: pedidoNotaEmpenho(e, nomeEmpresa, cnpj)),
              ),
            ),
            if (_pdfDoDia(e, diasPdf) case final url?)
              Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: OutlinedButton.icon(
                  icon: const Icon(Icons.picture_as_pdf_outlined, size: 18),
                  label: Text('Documento oficial de ${e.str('data')} — empenho nº ${e.str('nr').split('-').first}',
                      textAlign: TextAlign.left),
                  onPressed: () => abrirUrl(Uri.parse(url),
                      titulo: 'Despesas de ${e.str('data')} — procure o empenho ${e.str('nr').split('-').first}'),
                ),
              ),
          ],
          const SizedBox(height: 6),
          FilledButton.tonalIcon(
            icon: const Icon(Icons.verified_outlined, size: 18),
            label: const Text('Conferir no site do TCE-SP'),
            onPressed: () => abrirUrl(Uri.parse(j.str('conferir'))),
          ),
          const SizedBox(height: 4),
          Text('No site do TCE-SP, escolha o ano e digite o CNPJ ${formatarCnpj(cnpj)}.', style: tt.bodySmall),
          Text(
            'Meses de $ano com dados no TCE-SP: '
            '${((j['mesesDisponiveis'] as List?) ?? const []).join(', ')}.',
            style: tt.bodySmall,
          ),
        ]);
      },
    );
  }
}
