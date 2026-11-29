import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../app/roteador.dart' show chaveNavegador;
import '../features/visualizador/visualizador_page.dart' show ehPdf, idVideoYoutube;

// ── Formatação ─────────────────────────────────────────────────────────────

final _moeda = NumberFormat.currency(locale: 'pt_BR', symbol: 'R\$');
final _moedaCompacta =
    NumberFormat.compactCurrency(locale: 'pt_BR', symbol: 'R\$');
final _data = DateFormat('dd/MM/yyyy', 'pt_BR');
final _dataHora = DateFormat("dd/MM/yyyy 'às' HH:mm", 'pt_BR');

String reais(int? centavos) =>
    centavos == null ? '—' : _moeda.format(centavos / 100);

/// `R$ 1,2 mi`, `R$ 350 mil` — para cards e resumos.
/// Valor arredondado e por extenso, para leigos: "R$ 558 milhões",
/// "R$ 1,2 bilhão", "R$ 350 mil". O valor exato fica nas telas de detalhe.
String reaisCurto(int? centavos) {
  if (centavos == null) return '—';
  final v = centavos / 100;
  final a = v.abs();
  String n(double x) {
    final casas = x >= 100 || x == x.roundToDouble() ? 0 : 1;
    return NumberFormat.decimalPatternDigits(locale: 'pt_BR', decimalDigits: casas).format(x);
  }
  final sinal = v < 0 ? '-' : '';
  if (a >= 1e9) {
    final x = a / 1e9;
    return 'R\$ $sinal${n(x)} ${x < 2 ? 'bilhão' : 'bilhões'}';
  }
  if (a >= 1e6) {
    final x = a / 1e6;
    return 'R\$ $sinal${n(x)} ${x < 2 ? 'milhão' : 'milhões'}';
  }
  if (a >= 1e4) return 'R\$ $sinal${n(a / 1e3)} mil';
  return _moeda.format(v);
}

// Mantido para gráficos com pouco espaço (eixos): "R$ 558 mi".
String reaisCompacto(int? centavos) =>
    centavos == null ? '—' : _moedaCompacta.format(centavos / 100);

String dataBr(DateTime? d) => d == null ? '—' : _data.format(d);
String dataHoraBr(DateTime d) => _dataHora.format(d);

/// Abre um link. PDFs oficiais e vídeos do YouTube abrem DENTRO do app
/// (lidos direto da fonte, sem cópia); o resto vai para o navegador.
Future<void> abrirUrl(Uri url, {String? titulo}) async {
  final ctx = chaveNavegador.currentContext;
  if (ctx != null) {
    if (ehPdf(url)) {
      await GoRouter.of(ctx).push('/documento', extra: (url, titulo));
      return;
    }
    if (idVideoYoutube(url) != null) {
      await GoRouter.of(ctx).push('/video', extra: (url, titulo));
      return;
    }
  }
  await launchUrl(url, mode: LaunchMode.externalApplication);
}

// ── Estados ────────────────────────────────────────────────────────────────

/// Renderiza um `AsyncValue` com carregando / erro / dado, padronizando a
/// mensagem de erro e o botão "tentar de novo".
class Async<T> extends StatelessWidget {
  const Async({
    super.key,
    required this.valor,
    required this.dado,
    this.aoTentarDeNovo,
    this.carregando,
  });

  final AsyncValue<T> valor;
  final Widget Function(T) dado;
  final VoidCallback? aoTentarDeNovo;
  final Widget? carregando;

  @override
  Widget build(BuildContext context) {
    return valor.when(
      skipLoadingOnRefresh: true,
      data: dado,
      loading: () =>
          carregando ?? const Center(child: CircularProgressIndicator()),
      error: (e, _) => Mensagem(
        icone: Icons.cloud_off_outlined,
        titulo: 'Não foi possível carregar',
        texto: 'A fonte oficial pode estar fora do ar ou lenta. '
            'Isso acontece com frequência — tente de novo em instantes.',
        detalhe: e.toString(),
        acao: aoTentarDeNovo,
      ),
    );
  }
}

class Mensagem extends StatelessWidget {
  const Mensagem({
    super.key,
    required this.icone,
    required this.titulo,
    this.texto,
    this.detalhe,
    this.acao,
    this.rotuloAcao = 'Tentar de novo',
  });

  final IconData icone;
  final String titulo;
  final String? texto;
  final String? detalhe;
  final VoidCallback? acao;
  final String rotuloAcao;

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(32, 48, 32, 32),
      children: [
        Icon(icone, size: 56, color: Theme.of(context).colorScheme.outline),
        const SizedBox(height: 16),
        Text(titulo, textAlign: TextAlign.center, style: tt.titleMedium),
        if (texto != null) ...[
          const SizedBox(height: 8),
          Text(texto!, textAlign: TextAlign.center, style: tt.bodyMedium),
        ],
        if (acao != null) ...[
          const SizedBox(height: 20),
          Center(
            child: FilledButton.tonal(onPressed: acao, child: Text(rotuloAcao)),
          ),
        ],
        if (detalhe != null) ...[
          const SizedBox(height: 24),
          ExpansionTile(
            title: Text('Detalhes técnicos', style: tt.labelMedium),
            tilePadding: EdgeInsets.zero,
            children: [
              SelectableText(detalhe!, style: tt.bodySmall),
            ],
          ),
        ],
      ],
    );
  }
}

// ── Procedência ────────────────────────────────────────────────────────────

/// Card obrigatório em toda tela de dado: de onde veio e quando.
class CardProcedencia extends StatelessWidget {
  const CardProcedencia({super.key, required this.url, this.obtidoEm});
  final Uri url;
  final DateTime? obtidoEm;

  @override
  Widget build(BuildContext context) {
    final quando = obtidoEm ?? DateTime.now();
    return Card(
      child: ListTile(
        leading: const Icon(Icons.verified_outlined),
        title: const Text('Procedência'),
        subtitle: Text(
          'Dado público obtido de ${url.host} em ${dataHoraBr(quando)}. '
          'Toque para abrir a fonte oficial.',
        ),
        trailing: const Icon(Icons.open_in_new, size: 18),
        onTap: () => abrirUrl(url),
      ),
    );
  }
}

/// Linha "rótulo / valor" usada nos detalhes.
class Campo extends StatelessWidget {
  const Campo(this.rotulo, this.valor, {super.key, this.selecionavel = true});
  final String rotulo;
  final String? valor;
  final bool selecionavel;

  @override
  Widget build(BuildContext context) {
    if (valor == null || valor!.isEmpty || valor == '—') {
      return const SizedBox.shrink();
    }
    final tt = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(rotulo,
              style: tt.labelMedium
                  ?.copyWith(color: Theme.of(context).colorScheme.outline)),
          const SizedBox(height: 2),
          selecionavel
              ? SelectableText(valor!, style: tt.bodyLarge)
              : Text(valor!, style: tt.bodyLarge),
        ],
      ),
    );
  }
}

/// Faixa de aviso (fonte indisponível, dado parcial…).
class Aviso extends StatelessWidget {
  const Aviso(this.texto, {super.key, this.icone = Icons.info_outline});
  final String texto;
  final IconData icone;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: cs.tertiaryContainer,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(icone, color: cs.onTertiaryContainer),
          const SizedBox(width: 12),
          Expanded(
            child: Text(texto,
                style: TextStyle(color: cs.onTertiaryContainer)),
          ),
        ],
      ),
    );
  }
}

// ── LGPD ───────────────────────────────────────────────────────────────────

final _cpfNoTexto = RegExp(r'(?<![\d./-])\d{3}\.?\d{3}\.?\d{3}-?\d{2}(?![\d./-])');

/// CNPJ aparece; CPF nunca (LGPD). Usado em contratos e obras, cujo site
/// publica o CPF quando o contratado é pessoa física.
String? cnpjOuProtegido(String? doc) {
  if (doc == null || doc.trim().isEmpty) return null;
  final d = doc.replaceAll(RegExp(r'\D'), '');
  if (d.length == 11 || (d.length < 12 && _cpfNoTexto.hasMatch(doc))) return 'pessoa física (CPF protegido pela LGPD)';
  return doc;
}

/// Remove qualquer número de CPF de um texto (ex.: nome de empresa individual).
String? textoSemCpf(String? s) =>
    s?.replaceAll(_cpfNoTexto, ' ').replaceAll(RegExp(r'\s{2,}'), ' ').trim();
