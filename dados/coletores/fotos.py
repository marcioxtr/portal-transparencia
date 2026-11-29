"""Espelha no repositório as fotos dos vereadores (o servidor do SAPL não envia o
certificado intermediário; o Android recusa a conexão). As imagens passam a ser
servidas por raw.githubusercontent.com e o JSON aponta para lá."""
import json
import urllib.request
from pathlib import Path

from . import comum

RAW = 'https://raw.githubusercontent.com/marcioxtr/portal-transparencia/main/dados/fotos/vereadores'
PASTA = comum.RAIZ / 'fotos' / 'vereadores'


def _reduzir(dados, lado=400):
    """Reduz para ~400 px (JPEG 80) se o Pillow estiver disponível; senão guarda como veio."""
    try:
        import io
        from PIL import Image
        im = Image.open(io.BytesIO(dados)).convert('RGB')
        im.thumbnail((lado, lado))
        saida = io.BytesIO()
        im.save(saida, 'JPEG', quality=80, optimize=True)
        return saida.getvalue()
    except Exception:  # noqa: BLE001
        return dados


def _original_recortada(vid):
    """Foto original do vereador recortada pelo enquadramento do rosto que a
    própria Câmara cadastrou no SAPL (campo `cropping` = x1,y1,x2,y2)."""
    det = comum.get_json(f'{comum.SAPL}/parlamentares/parlamentar/{vid}/')
    if not det or not det.get('fotografia'):
        return None
    url = det['fotografia'].replace('http://', 'https://')
    req = urllib.request.Request(url, headers={'User-Agent': comum.UA})
    with urllib.request.urlopen(req, timeout=90) as r:
        dados = r.read()
    try:
        import io
        from PIL import Image
        im = Image.open(io.BytesIO(dados)).convert('RGB')
        caixa = [int(x) for x in (det.get('cropping') or '').split(',') if x.strip().lstrip('-').isdigit()]
        if len(caixa) == 4 and caixa[2] > caixa[0] and caixa[3] > caixa[1]:
            im = im.crop(tuple(caixa))
        im.thumbnail((480, 480))
        saida = io.BytesIO()
        im.save(saida, 'JPEG', quality=82, optimize=True)
        return saida.getvalue()
    except Exception:  # noqa: BLE001  (sem Pillow: guarda o original reduzido depois)
        return _reduzir(dados)


def espelhar(camara, refazer=False):
    """Baixa fotos (recortadas pelo SAPL) e reescreve `foto` nos vereadores."""
    PASTA.mkdir(parents=True, exist_ok=True)
    for v in camara.get('vereadores', []):
        url = v.get('fotoOriginal') or v.get('foto')
        if not url:
            continue
        destino = PASTA / f"{v['id']}.jpg"
        if refazer or not destino.exists() or destino.stat().st_size < 1000:
            try:
                dados = _original_recortada(v['id'])
                if dados and len(dados) > 1000:
                    destino.write_bytes(dados)
            except Exception as e:  # noqa: BLE001
                comum.log(f'  foto {v["id"]} falhou: {e}')
        if destino.exists():
            if 'raw.githubusercontent.com' not in url:
                v['fotoOriginal'] = url
            v['foto'] = f'{RAW}/{v["id"]}.jpg'
    return camara


def coletar():
    """Uso avulso: `python3 -I dados/coletar.py fotos` reescreve dados/camara.json."""
    p = comum.RAIZ / 'camara.json'
    camara = json.loads(p.read_text(encoding='utf-8'))
    camara = espelhar(camara, refazer=True)
    for destino in (p, comum.RAIZ.parent / 'apps' / 'mobile' / 'assets' / 'dados' / 'camara.json'):
        destino.write_text(json.dumps(camara, ensure_ascii=False, separators=(',', ':')), encoding='utf-8')
    comum.log(f'fotos espelhadas: {len(list(PASTA.glob("*.jpg")))}')
    return None  # já gravou; nada a salvar em fotos.json
