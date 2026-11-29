import 'package:flutter/material.dart';

import '../app/tema.dart';

/// Fundo liso. (Antes tinha bolhas de cor animadas; foi simplificado para
/// leitura mais fácil — o nome ficou por compatibilidade.)
class FundoVidro extends StatelessWidget {
  const FundoVidro({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      ColoredBox(color: Vidro.of(context).fundoA, child: child);
}

/// Cartão branco com borda fina. Toque opcional; `cor` dá um leve tom.
class CartaoVidro extends StatelessWidget {
  const CartaoVidro({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(18),
    this.raio = 20,
    this.onTap,
    this.forte = false,
    this.cor,
  });

  final Widget child;
  final EdgeInsetsGeometry padding;
  final double raio;
  final VoidCallback? onTap;
  final bool forte;

  /// Tingimento sutil (ex.: cor da categoria).
  final Color? cor;

  @override
  Widget build(BuildContext context) {
    final v = Vidro.of(context);
    final borda = BorderRadius.circular(raio);
    final fundo = cor == null ? v.superficie : Color.alphaBlend(cor!.withValues(alpha: 0.07), v.superficie);
    final conteudo = Padding(padding: padding, child: child);
    return Material(
      color: fundo,
      shape: RoundedRectangleBorder(borderRadius: borda, side: BorderSide(color: v.borda)),
      clipBehavior: Clip.antiAlias,
      child: onTap == null ? conteudo : InkWell(onTap: onTap, child: conteudo),
    );
  }
}

/// Pílula de vidro para chips/seletores.
class PilulaVidro extends StatelessWidget {
  const PilulaVidro({
    super.key,
    required this.rotulo,
    this.selecionada = false,
    this.onTap,
    this.icone,
    this.cor,
  });
  final String rotulo;
  final bool selecionada;
  final VoidCallback? onTap;
  final IconData? icone;
  final Color? cor;

  @override
  Widget build(BuildContext context) {
    final v = Vidro.of(context);
    final c = cor ?? Cores.primaria;
    return AnimatedContainer(
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
      decoration: BoxDecoration(
        color: selecionada ? c.withValues(alpha: 0.85) : v.superficie,
        borderRadius: BorderRadius.circular(100),
        border: Border.all(color: selecionada ? c : v.borda),
        boxShadow: selecionada
            ? [BoxShadow(color: c.withValues(alpha: 0.35), blurRadius: 18, offset: const Offset(0, 6))]
            : null,
      ),
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(100),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 9),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icone != null) ...[
                  Icon(icone, size: 16, color: selecionada ? Colors.white : null),
                  const SizedBox(width: 6),
                ],
                Text(
                  rotulo,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: selecionada ? Colors.white : null,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Número que "conta" até o valor quando muda. Use com `reais`/`reaisCurto`.
class NumeroAnimado extends StatelessWidget {
  const NumeroAnimado({
    super.key,
    required this.valor,
    required this.formatar,
    this.estilo,
    this.duracao = const Duration(milliseconds: 1100),
  });
  final double valor;
  final String Function(double) formatar;
  final TextStyle? estilo;
  final Duration duracao;

  @override
  Widget build(BuildContext context) {
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: valor),
      duration: duracao,
      curve: Curves.easeOutExpo,
      builder: (_, v, __) => Text(formatar(v), style: estilo),
    );
  }
}

/// Entrada em cascata: desliza de baixo e aparece, com atraso por índice.
class Aparecer extends StatefulWidget {
  const Aparecer({super.key, required this.child, this.indice = 0});
  final Widget child;
  final int indice;

  @override
  State<Aparecer> createState() => _AparecerState();
}

class _AparecerState extends State<Aparecer> {
  bool _visivel = false;

  @override
  void initState() {
    super.initState();
    Future.delayed(Duration(milliseconds: 60 + 70 * widget.indice), () {
      if (mounted) setState(() => _visivel = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedSlide(
      offset: _visivel ? Offset.zero : const Offset(0, 0.08),
      duration: const Duration(milliseconds: 520),
      curve: Curves.easeOutCubic,
      child: AnimatedOpacity(
        opacity: _visivel ? 1 : 0,
        duration: const Duration(milliseconds: 420),
        child: widget.child,
      ),
    );
  }
}

/// Barra horizontal animada (proporção 0..1) com rótulo e valor.
class BarraProporcao extends StatelessWidget {
  const BarraProporcao({
    super.key,
    required this.rotulo,
    required this.valor,
    required this.proporcao,
    required this.cor,
    this.onTap,
    this.sub,
  });
  final String rotulo;
  final String valor;
  final double proporcao;
  final Color cor;
  final VoidCallback? onTap;
  final String? sub;

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(rotulo, style: tt.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                      maxLines: 1, overflow: TextOverflow.ellipsis),
                ),
                const SizedBox(width: 8),
                Text(valor, style: tt.bodyMedium?.copyWith(fontWeight: FontWeight.w700)),
              ],
            ),
            if (sub != null)
              Text(sub!, style: tt.bodySmall?.copyWith(color: tt.bodySmall?.color?.withValues(alpha: 0.7))),
            const SizedBox(height: 6),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: Stack(
                children: [
                  Container(height: 8, color: Vidro.of(context).superficie),
                  TweenAnimationBuilder<double>(
                    tween: Tween(begin: 0, end: proporcao.clamp(0, 1)),
                    duration: const Duration(milliseconds: 900),
                    curve: Curves.easeOutCubic,
                    builder: (_, p, __) => FractionallySizedBox(
                      widthFactor: p,
                      child: Container(
                        height: 8,
                        decoration: BoxDecoration(
                          gradient: LinearGradient(colors: [cor, cor.withValues(alpha: 0.65)]),
                          boxShadow: [BoxShadow(color: cor.withValues(alpha: 0.45), blurRadius: 10)],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Esqueleto brilhante para carregamento.
class Esqueleto extends StatefulWidget {
  const Esqueleto({super.key, this.altura = 120});
  final double altura;

  @override
  State<Esqueleto> createState() => _EsqueletoState();
}

class _EsqueletoState extends State<Esqueleto> with SingleTickerProviderStateMixin {
  late final _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 1400))..repeat();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final v = Vidro.of(context);
    return AnimatedBuilder(
      animation: _c,
      builder: (_, __) => Container(
        height: widget.altura,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(26),
          gradient: LinearGradient(
            begin: Alignment(-1 + 2 * _c.value, 0),
            end: Alignment(0 + 2 * _c.value, 0),
            colors: [v.superficie, v.superficieForte, v.superficie],
          ),
        ),
      ),
    );
  }
}

/// Cabeçalho de seção com título e ação opcional.
class TituloSecao extends StatelessWidget {
  const TituloSecao(this.titulo, {super.key, this.subtitulo, this.acao, this.rotuloAcao = 'Ver tudo'});
  final String titulo;
  final String? subtitulo;
  final VoidCallback? acao;
  final String rotuloAcao;

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(4, 8, 0, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(titulo, style: tt.titleLarge),
                if (subtitulo != null)
                  Text(subtitulo!, style: tt.bodySmall?.copyWith(color: tt.bodySmall?.color?.withValues(alpha: 0.7))),
              ],
            ),
          ),
          if (acao != null) TextButton(onPressed: acao, child: Text(rotuloAcao)),
        ],
      ),
    );
  }
}
