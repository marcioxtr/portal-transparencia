import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:fontes/fontes.dart';
import 'package:go_router/go_router.dart';

import '../../app/roteador.dart';
import '../../data/dados_remotos.dart';
import '../../data/providers.dart';
import '../../widgets/botao_menu.dart';
import '../../widgets/comuns.dart';

class ContratosPage extends ConsumerWidget {
  const ContratosPage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final filtro = ref.watch(filtroContratosProvider);
    // Lista completa (dados/contratos.json, atualizada todo dia) ordenada por
    // data. Se ainda não existir, cai para a busca ao vivo no site.
    final indice = ref.watch(dadosProvider('contratos')).value;
    final temIndice = indice != null && indice.lista('contratos').isNotEmpty;
    final pagina = temIndice ? null : ref.watch(contratosProvider(filtro));

    return Scaffold(
      appBar: AppBar(
        leading: const BotaoMenu(),
        title: const Text('Contratos'),
        actions: [
          IconButton(
            tooltip: 'Filtrar',
            icon: Badge(
              isLabelVisible: filtro.temFiltro,
              child: const Icon(Icons.tune),
            ),
            onPressed: () => _abrirFiltros(context, ref, filtro),
          ),
        ],
      ),
      body: Column(
        children: [
          if (filtro.temFiltro) _ChipsFiltro(filtro: filtro),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () async {
                ref.invalidate(dadosProvider('contratos'));
                if (!temIndice) ref.invalidate(contratosProvider(filtro));
              },
              child: temIndice
                  ? ListaContratosOrdenada(contratos: filtrarContratos(indice, filtro), fonte: indice.str('fonte'))
                  : Async(
                      valor: pagina!,
                      aoTentarDeNovo: () => ref.invalidate(contratosProvider(filtro)),
                      dado: (p) => _Lista(pagina: p, filtro: filtro),
                    ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _abrirFiltros(
    BuildContext context,
    WidgetRef ref,
    FiltroContratos atual,
  ) async {
    final novo = await showModalBottomSheet<FiltroContratos>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _FiltroSheet(inicial: atual),
    );
    if (novo != null) {
      ref.read(filtroContratosProvider.notifier).definir(novo.copyWith(pagina: 1));
    }
  }
}

class _Lista extends ConsumerWidget {
  const _Lista({required this.pagina, required this.filtro});
  final Pagina<ContratoResumo> pagina;
  final FiltroContratos filtro;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (pagina.itens.isEmpty) {
      return const Mensagem(
        icone: Icons.search_off,
        titulo: 'Nenhum contrato encontrado',
        texto: 'Tente outros termos ou limpe os filtros.',
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.only(bottom: 16),
      itemCount: pagina.itens.length + 1,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, i) {
        if (i == pagina.itens.length) {
          return _Paginacao(pagina: pagina, filtro: filtro);
        }
        return ItemContrato(c: pagina.itens[i]);
      },
    );
  }
}

class _Paginacao extends ConsumerWidget {
  const _Paginacao({required this.pagina, required this.filtro});
  final Pagina<ContratoResumo> pagina;
  final FiltroContratos filtro;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void ir(int p) => ref.read(filtroContratosProvider.notifier).pagina(p);
    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              IconButton.filledTonal(
                onPressed: pagina.paginaAtual > 1
                    ? () => ir(pagina.paginaAtual - 1)
                    : null,
                icon: const Icon(Icons.chevron_left),
                tooltip: 'Página anterior',
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Text('${pagina.paginaAtual} de ${pagina.totalPaginas}'),
              ),
              IconButton.filledTonal(
                onPressed: pagina.temProxima
                    ? () => ir(pagina.paginaAtual + 1)
                    : null,
                icon: const Icon(Icons.chevron_right),
                tooltip: 'Próxima página',
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Fonte: www.saojoao.sp.gov.br/contratos',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}

class _ChipsFiltro extends ConsumerWidget {
  const _ChipsFiltro({required this.filtro});
  final FiltroContratos filtro;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final chips = <(String, FiltroContratos)>[
      if (filtro.ano != null)
        ('Ano ${filtro.ano}', filtro.copyWith(limparAno: true)),
      if (filtro.tipo?.isNotEmpty ?? false)
        (filtro.tipo!, filtro.copyWith(limparTipo: true)),
      if (filtro.objeto?.isNotEmpty ?? false)
        ('Objeto: ${filtro.objeto}', filtro.copyWith(objeto: '')),
      if (filtro.razaoSocial?.isNotEmpty ?? false)
        ('Empresa: ${filtro.razaoSocial}', filtro.copyWith(razaoSocial: '')),
      if (filtro.numero?.isNotEmpty ?? false)
        ('Nº ${filtro.numero}', filtro.copyWith(numero: '')),
    ];
    return SizedBox(
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        children: [
          for (final (rotulo, semEste) in chips)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: InputChip(
                label: Text(rotulo),
                onDeleted: () => ref
                    .read(filtroContratosProvider.notifier)
                    .definir(semEste.copyWith(pagina: 1)),
              ),
            ),
          ActionChip(
            label: const Text('Limpar tudo'),
            onPressed: () =>
                ref.read(filtroContratosProvider.notifier).limpar(),
          ),
        ],
      ),
    );
  }
}

class _FiltroSheet extends StatefulWidget {
  const _FiltroSheet({required this.inicial});
  final FiltroContratos inicial;

  @override
  State<_FiltroSheet> createState() => _FiltroSheetState();
}

class _FiltroSheetState extends State<_FiltroSheet> {
  late final _objeto = TextEditingController(text: widget.inicial.objeto);
  late final _empresa = TextEditingController(text: widget.inicial.razaoSocial);
  late final _numero = TextEditingController(text: widget.inicial.numero);
  late int? _ano = widget.inicial.ano;
  late String? _tipo = widget.inicial.tipo;

  @override
  void dispose() {
    _objeto.dispose();
    _empresa.dispose();
    _numero.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final anoAtual = DateTime.now().year;
    return Padding(
      padding: EdgeInsets.fromLTRB(
          16, 0, 16, MediaQuery.viewInsetsOf(context).bottom + 16),
      child: ListView(
        shrinkWrap: true,
        children: [
          Text('Filtrar contratos',
              style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 16),
          TextField(
            controller: _objeto,
            decoration: const InputDecoration(
              labelText: 'O que foi contratado?',
              hintText: 'ex.: merenda, asfalto, medicamentos',
              prefixIcon: Icon(Icons.search),
            ),
            textInputAction: TextInputAction.search,
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _empresa,
            decoration: const InputDecoration(
              labelText: 'Empresa contratada',
              prefixIcon: Icon(Icons.business),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: DropdownButtonFormField<int?>(
                  initialValue: _ano,
                  decoration: const InputDecoration(labelText: 'Ano'),
                  items: [
                    const DropdownMenuItem(value: null, child: Text('Todos')),
                    for (var a = anoAtual; a >= 2013; a--)
                      DropdownMenuItem(value: a, child: Text('$a')),
                  ],
                  onChanged: (v) => setState(() => _ano = v),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _numero,
                  decoration: const InputDecoration(labelText: 'Número'),
                  keyboardType: TextInputType.number,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String?>(
            initialValue: _tipo,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Tipo'),
            items: [
              const DropdownMenuItem(value: null, child: Text('Todos')),
              for (final t in tiposContrato)
                DropdownMenuItem(value: t, child: Text(t)),
            ],
            onChanged: (v) => setState(() => _tipo = v),
          ),
          const SizedBox(height: 20),
          FilledButton(
            onPressed: () => Navigator.pop(
              context,
              FiltroContratos(
                objeto: _objeto.text.trim(),
                razaoSocial: _empresa.text.trim(),
                numero: _numero.text.trim(),
                ano: _ano,
                tipo: _tipo,
              ),
            ),
            child: const Text('Aplicar'),
          ),
        ],
      ),
    );
  }
}

/// Um contrato na lista: número, EMPRESA, valor, objeto e o documento oficial.
/// A lista do site da Prefeitura não traz a empresa; ela vem da página do
/// próprio contrato (carregada sob demanda e guardada em cache).
class ItemContrato extends ConsumerWidget {
  const ItemContrato({super.key, required this.c});
  final ContratoResumo c;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final tt = Theme.of(context).textTheme;
    final det = ref.watch(contratoProvider(c.id));
    final d = det.value;
    return ListTile(
      title: Text(c.titulo, style: tt.titleSmall),
      subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SizedBox(height: 2),
        Row(children: [
          const Icon(Icons.business_rounded, size: 16),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              det.isLoading
                  ? 'carregando empresa…'
                  : (d?.contratado?.isNotEmpty ?? false)
                      ? textoSemCpf(d!.contratado)!
                      : 'empresa não informada na página do contrato',
              style: tt.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ]),
        if (d?.valorCentavos != null)
          Text(reais(d!.valorCentavos), style: tt.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
        Text(c.objeto, maxLines: 2, overflow: TextOverflow.ellipsis),
      ]),
      trailing: d?.urlDocumento == null
          ? const Icon(Icons.chevron_right)
          : IconButton(
              tooltip: 'Ver o documento do contrato',
              icon: const Icon(Icons.picture_as_pdf_outlined),
              onPressed: () => abrirUrl(d!.urlDocumento!, titulo: c.titulo),
            ),
      onTap: () => context.go(Rotas.contrato(c.id)),
    );
  }
}


String _norm(String s) {
  const de = 'ÁÀÂÃÄÉÈÊËÍÌÎÏÓÒÔÕÖÚÙÛÜÇÑ';
  const para = 'AAAAAEEEEIIIIOOOOOUUUUCN';
  final b = StringBuffer();
  for (final r in s.toUpperCase().runes) {
    final c = String.fromCharCode(r);
    final i = de.indexOf(c);
    b.write(i >= 0 ? para[i] : c);
  }
  return b.toString();
}

/// Filtra a lista completa de contratos (já ordenada da mais nova para a mais
/// antiga pelo coletor) com os mesmos filtros da tela.
List<Map<String, dynamic>> filtrarContratos(Map<String, dynamic> indice, FiltroContratos f) {
  final objeto = _norm(f.objeto ?? '').split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  final empresa = _norm(f.razaoSocial ?? '').split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
  final tipo = _norm(f.tipo ?? '');
  final tipoCurto = tipo.length > 8 ? tipo.substring(0, 8) : tipo;
  final numero = (f.numero ?? '').trim();
  final cnpj = (f.razaoSocial ?? '').replaceAll(RegExp(r'\D'), '');
  return [
    for (final c in indice.lista('contratos'))
      if ((f.ano == null || c.int_('ano') == f.ano || (c.str('a').startsWith('${f.ano}'))) &&
          (tipo.isEmpty || _norm(c.str('t')).startsWith(tipoCurto)) &&
          (numero.isEmpty || c.str('t').contains(numero)) &&
          (objeto.isEmpty || objeto.every(_norm('${c.str('o')} ${c.str('t')}').contains)) &&
          (empresa.isEmpty ||
              empresa.every(_norm(c.str('e')).contains) ||
              (cnpj.length >= 5 && c.str('c').contains(cnpj))))
        c,
  ];
}

/// Lista de contratos já filtrada e em ordem de data (mais novo primeiro).
class ListaContratosOrdenada extends StatefulWidget {
  const ListaContratosOrdenada({super.key, required this.contratos, required this.fonte});
  final List<Map<String, dynamic>> contratos;
  final String fonte;

  @override
  State<ListaContratosOrdenada> createState() => _ListaContratosOrdenadaState();
}

class _ListaContratosOrdenadaState extends State<ListaContratosOrdenada> {
  int _mostrar = 40;

  @override
  void didUpdateWidget(ListaContratosOrdenada old) {
    super.didUpdateWidget(old);
    if (old.contratos.length != widget.contratos.length) _mostrar = 40;
  }

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final itens = widget.contratos;
    if (itens.isEmpty) {
      return const Mensagem(
        icone: Icons.search_off,
        titulo: 'Nenhum contrato encontrado',
        texto: 'Tente outros termos ou limpe os filtros.',
      );
    }
    final n = itens.length < _mostrar ? itens.length : _mostrar;
    return ListView.separated(
      itemCount: n + 2,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, i) {
        if (i == 0) {
          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
            child: Text('${itens.length} contratos · do mais recente para o mais antigo', style: tt.labelLarge),
          );
        }
        if (i == n + 1) {
          return Padding(
            padding: const EdgeInsets.all(16),
            child: Column(children: [
              if (n < itens.length)
                FilledButton.tonal(
                  onPressed: () => setState(() => _mostrar += 40),
                  child: Text('Mostrar mais (${itens.length - n} restantes)'),
                ),
              const SizedBox(height: 8),
              Text('Fonte: ${widget.fonte}', style: tt.bodySmall, textAlign: TextAlign.center),
            ]),
          );
        }
        return LinhaContrato(c: itens[i - 1]);
      },
    );
  }
}

/// Um contrato da lista completa: data, número, empresa, valor, objeto e PDF.
class LinhaContrato extends StatelessWidget {
  const LinhaContrato({super.key, required this.c});
  final Map<String, dynamic> c;

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    final assinatura = c.data('a');
    final inicio = c.data('i');
    final quando = assinatura != null
        ? dataBr(assinatura)
        : inicio != null
            ? 'início ${dataBr(inicio)}'
            : (c.strOuNulo('ano') ?? '');
    final doPncp = c.str('fonte') == 'PNCP';
    final empresa = textoSemCpf(c.str('e')) ?? '';
    return ListTile(
      title: Text('$quando · ${c.str('t')}', style: tt.titleSmall),
      subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const SizedBox(height: 2),
        Row(children: [
          const Icon(Icons.business_rounded, size: 16),
          const SizedBox(width: 4),
          Expanded(
            child: Text(empresa.isEmpty ? 'empresa não informada no site' : empresa,
                style: tt.bodyMedium?.copyWith(fontWeight: FontWeight.w700), maxLines: 2, overflow: TextOverflow.ellipsis),
          ),
        ]),
        if (c.numOuNulo('v') != null)
          Text(reais((c.num_('v') * 100).round()), style: tt.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
        Text(c.str('o'), maxLines: 2, overflow: TextOverflow.ellipsis),
        if (doPncp) Text('Fonte: PNCP (portal nacional, gov.br)', style: tt.labelSmall),
      ]),
      trailing: c.strOuNulo('d') == null
          ? const Icon(Icons.chevron_right)
          : IconButton(
              tooltip: 'Ver o documento do contrato',
              icon: const Icon(Icons.picture_as_pdf_outlined),
              onPressed: () => abrirUrl(Uri.parse(c.str('d')), titulo: c.str('t')),
            ),
      onTap: () => doPncp
          ? abrirUrl(Uri.parse(c.str('d')), titulo: c.str('t'))
          : context.go(Rotas.contrato(c.int_('id'))),
    );
  }
}
