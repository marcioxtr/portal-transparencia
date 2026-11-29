import 'package:flutter/material.dart';
import 'package:pdfrx/pdfrx.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:youtube_player_iframe/youtube_player_iframe.dart';

/// Abre um PDF oficial dentro do app. O arquivo é lido direto do servidor de
/// origem (Prefeitura, Câmara, eCrie) — nada é copiado para o nosso banco.
class DocumentoPage extends StatelessWidget {
  const DocumentoPage({super.key, required this.url, this.titulo});
  final Uri url;
  final String? titulo;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: Text(titulo ?? 'Documento oficial', maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: 'Compartilhar link',
            icon: const Icon(Icons.ios_share_rounded),
            onPressed: () => SharePlus.instance.share(ShareParams(uri: url)),
          ),
          IconButton(
            tooltip: 'Abrir no navegador',
            icon: const Icon(Icons.open_in_browser),
            onPressed: () => launchUrl(url, mode: LaunchMode.externalApplication),
          ),
        ],
      ),
      body: PdfViewer.uri(
        url,
        params: PdfViewerParams(
          loadingBannerBuilder: (context, baixado, total) => Center(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              CircularProgressIndicator(value: total == null || total == 0 ? null : baixado / total),
              const SizedBox(height: 12),
              const Text('Baixando o documento oficial…'),
            ]),
          ),
          errorBannerBuilder: (context, erro, _, __) => _Falha(url: url),
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 6, 16, 8),
          child: Text('Fonte: ${url.host}', style: Theme.of(context).textTheme.bodySmall, textAlign: TextAlign.center),
        ),
      ),
    );
  }
}

/// Toca um vídeo do YouTube (ex.: sessões da Câmara) com o player oficial
/// embutido. Nada é hospedado pelo app.
class VideoPage extends StatefulWidget {
  const VideoPage({super.key, required this.url, this.titulo});
  final Uri url;
  final String? titulo;

  @override
  State<VideoPage> createState() => _VideoPageState();
}

class _VideoPageState extends State<VideoPage> {
  late final String? _id = idVideoYoutube(widget.url);
  late final YoutubePlayerController? _ctrl = _id == null
      ? null
      : YoutubePlayerController.fromVideoId(
          videoId: _id,
          autoPlay: true,
          params: const YoutubePlayerParams(showFullscreenButton: true, strictRelatedVideos: true),
        );

  @override
  void dispose() {
    _ctrl?.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final tt = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.titulo ?? 'Vídeo', maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          IconButton(
            tooltip: 'Abrir no YouTube',
            icon: const Icon(Icons.open_in_new),
            onPressed: () => launchUrl(widget.url, mode: LaunchMode.externalApplication),
          ),
        ],
      ),
      body: _ctrl == null
          ? _Falha(url: widget.url)
          : ListView(children: [
              YoutubePlayer(controller: _ctrl, aspectRatio: 16 / 9),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  if (widget.titulo != null) Text(widget.titulo!, style: tt.titleLarge),
                  const SizedBox(height: 6),
                  Text('Vídeo publicado pelo canal oficial no YouTube. Use o botão de tela cheia para ampliar.',
                      style: tt.bodyMedium),
                ]),
              ),
            ]),
    );
  }
}

class _Falha extends StatelessWidget {
  const _Falha({required this.url});
  final Uri url;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(32),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Icon(Icons.cloud_off_outlined, size: 48),
          const SizedBox(height: 12),
          const Text('Não foi possível abrir aqui dentro. O servidor oficial pode estar fora do ar.', textAlign: TextAlign.center),
          const SizedBox(height: 16),
          FilledButton.tonal(
            onPressed: () => launchUrl(url, mode: LaunchMode.externalApplication),
            child: const Text('Tentar no navegador'),
          ),
        ]),
      ),
    );
  }
}

/// ID do vídeo de um link do YouTube (watch?v=, youtu.be/, /live/, /embed/).
String? idVideoYoutube(Uri u) {
  final host = u.host.replaceFirst('www.', '').replaceFirst('m.', '');
  if (host == 'youtu.be') return u.pathSegments.isNotEmpty ? u.pathSegments.first : null;
  if (!host.endsWith('youtube.com')) return null;
  final v = u.queryParameters['v'];
  if (v != null && v.isNotEmpty) return v;
  final seg = u.pathSegments;
  if (seg.length >= 2 && ['live', 'embed', 'shorts', 'v'].contains(seg.first)) return seg[1];
  return null;
}

bool ehPdf(Uri u) =>
    u.path.toLowerCase().endsWith('.pdf') ||
    (u.host.contains('ecrie.com.br') && u.path.toLowerCase().contains('/arquivo/'));
