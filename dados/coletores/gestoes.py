"""Prefeitos, vices e vereadores eleitos em São João da Boa Vista, com foto,
direto dos dados abertos do TSE (fonte oficial, independente do site local).

Os arquivos do TSE são grandes (o de fotos de SP tem ~2 GB); lemos de dentro do
ZIP só o que interessa usando requisições HTTP com Range, sem baixar tudo.
Resultado: grava em camara.json → gestoes[*].{prefeito, prefeitoPartido,
prefeitoFoto, vice, vicePartido, viceFoto, vereadoresEleitos} e as fotos em
dados/fotos/prefeitos/ (+ cópia em apps/mobile/assets/fotos/prefeitos/).
"""
import csv
import re
import io
import json
import unicodedata
import urllib.request
import zipfile

from . import comum
from .fotos import _reduzir

MUNICIPIO = 'SAO JOAO DA BOA VISTA'
ANOS = [2012, 2016, 2020, 2024]
CAND = 'https://cdn.tse.jus.br/estatistica/sead/odsele/consulta_cand/consulta_cand_{ano}.zip'
FOTOS = 'https://cdn.tse.jus.br/estatistica/sead/eleicoes/eleicoes{ano}/fotos/foto_cand{ano}_SP_div.zip'
RAW = 'https://raw.githubusercontent.com/marcioxtr/portal-transparencia/main/dados/fotos/prefeitos'
PASTA = comum.RAIZ / 'fotos' / 'prefeitos'
PASTA_APP = comum.RAIZ.parent / 'apps' / 'mobile' / 'assets' / 'fotos' / 'prefeitos'


class _Remoto(io.RawIOBase):
    """Arquivo remoto lido sob demanda por HTTP Range (para zipfile)."""

    def __init__(self, url):
        self.url, self.pos = url, 0
        req = urllib.request.Request(url, method='HEAD', headers={'User-Agent': comum.UA})
        with urllib.request.urlopen(req, timeout=60) as r:
            self.size = int(r.headers['Content-Length'])

    def seekable(self): return True
    def readable(self): return True
    def tell(self): return self.pos

    def seek(self, off, wh=0):
        self.pos = off if wh == 0 else (self.pos + off if wh == 1 else self.size + off)
        return self.pos

    def readinto(self, b):
        if self.pos >= self.size:
            return 0
        fim = min(self.pos + len(b), self.size) - 1
        req = urllib.request.Request(self.url, headers={'User-Agent': comum.UA, 'Range': f'bytes={self.pos}-{fim}'})
        with urllib.request.urlopen(req, timeout=180) as r:
            d = r.read()
        b[:len(d)] = d
        self.pos += len(d)
        return len(d)


def _zip(url):
    return zipfile.ZipFile(io.BufferedReader(_Remoto(url), buffer_size=4 << 20))


def _norm(s):
    s = unicodedata.normalize('NFKD', s or '').encode('ascii', 'ignore').decode()
    return s.upper().strip()


def _eleitos(ano):
    z = _zip(CAND.format(ano=ano))
    nome = next(n for n in z.namelist() if n.endswith(f'_{ano}_SP.csv'))
    out = []
    with z.open(nome) as f:
        for row in csv.DictReader(io.TextIOWrapper(f, encoding='latin-1'), delimiter=';'):
            if _norm(row.get('NM_UE')) != MUNICIPIO:
                continue
            cargo = _norm(row.get('DS_CARGO'))
            sit = _norm(row.get('DS_SIT_TOT_TURNO'))
            if cargo not in ('PREFEITO', 'VICE-PREFEITO', 'VEREADOR') or not sit.startswith('ELEITO'):
                continue
            out.append({
                'cargo': cargo, 'sq': row['SQ_CANDIDATO'], 'nome': row['NM_CANDIDATO'].title(),
                'urna': row['NM_URNA_CANDIDATO'].title(), 'partido': row['SG_PARTIDO'],
            })
    # remove duplicatas (2º turno etc.)
    vistos, unicos = set(), []
    for c in out:
        if c['sq'] not in vistos:
            vistos.add(c['sq'])
            unicos.append(c)
    return unicos


def _fotos(ano, candidatos):
    try:
        z = _zip(FOTOS.format(ano=ano))
    except Exception as e:  # noqa: BLE001
        comum.log(f'  fotos {ano} indisponíveis: {e}')
        return
    # FSP<sq>_div.jpg (2016+) ou SP<sq>_div.jpg (2012)
    nomes = {m.group(1): n for n in z.namelist() if n.lower().endswith('.jpg') and (m := re.search(r'(\d{11,})', n))}
    PASTA.mkdir(parents=True, exist_ok=True)
    PASTA_APP.mkdir(parents=True, exist_ok=True)
    for c in candidatos:
        n = nomes.get(c['sq'])
        if not n:
            continue
        destino = PASTA / f"{c['sq']}.jpg"
        if not destino.exists():
            dados = _reduzir(z.read(n))
            destino.write_bytes(dados)
        (PASTA_APP / destino.name).write_bytes(destino.read_bytes())
        c['foto'] = f"{RAW}/{destino.name}"


def coletar():
    p = comum.RAIZ / 'camara.json'
    camara = json.loads(p.read_text(encoding='utf-8'))
    por_inicio = {int(str(g.get('inicio', '0'))[:4]): g for g in camara.get('gestoes', [])}
    for ano in ANOS:
        comum.log(f'TSE {ano}')
        try:
            eleitos = _eleitos(ano)
        except Exception as e:  # noqa: BLE001
            comum.log(f'  candidatos {ano} falhou: {e}')
            continue
        chefes = [c for c in eleitos if c['cargo'] in ('PREFEITO', 'VICE-PREFEITO')]
        _fotos(ano, chefes)
        g = por_inicio.get(ano + 1)
        if g is None:
            continue
        pref = next((c for c in chefes if c['cargo'] == 'PREFEITO'), None)
        vice = next((c for c in chefes if c['cargo'] == 'VICE-PREFEITO'), None)
        if pref:
            g.update(prefeito=pref['urna'], prefeitoNomeCompleto=pref['nome'], prefeitoPartido=pref['partido'], prefeitoFoto=pref.get('foto'))
        if vice:
            g.update(vice=vice['urna'], viceNomeCompleto=vice['nome'], vicePartido=vice['partido'], viceFoto=vice.get('foto'))
        g['vereadoresEleitosTse'] = [{'nome': c['urna'], 'partido': c['partido']} for c in eleitos if c['cargo'] == 'VEREADOR']
        g['fonteGestao'] = f'TSE — dados abertos, eleições {ano}'
        comum.log(f"  {ano}: prefeito={pref and pref['urna']} vice={vice and vice['urna']} vereadores={len(g['vereadoresEleitosTse'])}")
    # Ano sem foto no TSE: usa a foto oficial da mesma pessoa em outra eleição.
    fotos_por_nome = {}
    for g in camara.get('gestoes', []):
        for k in ('prefeito', 'vice'):
            if g.get(f'{k}Foto') and g.get(f'{k}NomeCompleto'):
                fotos_por_nome[_norm(g[f'{k}NomeCompleto'])] = g[f'{k}Foto']
    for g in camara.get('gestoes', []):
        for k in ('prefeito', 'vice'):
            if not g.get(f'{k}Foto') and g.get(f'{k}NomeCompleto'):
                f = fotos_por_nome.get(_norm(g[f'{k}NomeCompleto']))
                if f:
                    g[f'{k}Foto'] = f
                    g[f'{k}FotoDeOutroAno'] = True
    camara['avisos'] = [a for a in camara.get('avisos', []) if 'prefeitos indisponíveis' not in a.lower()]
    for destino in (p, comum.RAIZ.parent / 'apps' / 'mobile' / 'assets' / 'dados' / 'camara.json'):
        destino.write_text(json.dumps(camara, ensure_ascii=False, separators=(',', ':')), encoding='utf-8')
    return None
