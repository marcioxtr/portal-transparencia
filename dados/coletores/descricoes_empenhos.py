"""Para que foi cada empenho: descrição oficial, tipo de despesa, modalidade
(dispensa, licitação…) e processo, lidos das planilhas diárias "Despesas
realizadas DD.MM.AAAA.csv" da Prefeitura (2011–2022).

Saída: dados/empenhos/{ano}.json → {"nr": {"cnpj", "o", "t", "m", "p"}}
  o = descrição oficial (histórico), t = tipo de despesa (elemento),
  m = modalidade, p = processo.
Só empresas (CNPJ); CPF é retirado de qualquer texto (LGPD). Os anos já
gerados não são baixados de novo: a Prefeitura não publica mais essa pasta
desde 2022, então os arquivos não mudam.
"""
import csv
import io
import json
import re
import time
import urllib.parse

from . import comum
from .diarias import listar_arquivos, _abridor, CLIENTE

PASTA = 'transparencia/Despesas Diárias'
SAIDA = comum.RAIZ / 'empenhos'
_CPF = re.compile(r'(?<![\d./-])\d{3}\.?\d{3}\.?\d{3}-?\d{2}(?![\d./-])')


def _limpo(s, limite=700):
    s = _CPF.sub(' ', s or '')
    s = re.sub(r'\s+', ' ', s).strip(' ,;-.|')
    return s if len(s) <= limite else s[:limite].rsplit(' ', 1)[0] + '…'


csv.field_size_limit(10_000_000)
_CNPJ_INICIO = re.compile(r'^\s*(\d{2}\.\d{3}\.\d{3}/\d{4}-\d{2})\s*')
_NR_ANO = re.compile(r'^\s*(\d+)/(\d{4})\s*$')


def _ler_cecam(linhas):
    """Formato 2020–2022 (relatório "Sistema CECAM"): uma linha por empenho
    ('3091/2020' | processo | 'CNPJ NOME' | descrição | modalidade …) e a
    descrição continua nas linhas de baixo. O tipo de despesa vem da linha
    '3.3.90.39.00 - OUTROS SERVIÇOS…' acima."""
    tipo, atual = '', None
    for r in linhas:
        r = (r + [''] * 10)[:10]
        celulas = [c.strip() for c in r]
        m_tipo = next((re.match(r'^\d\.\d\.\d{2}\.\d{2}\.\d{2}\s*-\s*(.+)$', c) for c in celulas[:3]
                       if re.match(r'^\d\.\d\.\d{2}\.\d{2}\.\d{2}\s*-', c)), None)
        if m_tipo:
            tipo = m_tipo.group(1)
            continue
        m = _NR_ANO.match(celulas[0])
        if m:
            if atual:
                yield atual
            cn = _CNPJ_INICIO.match(celulas[2])
            atual = None
            if cn:
                atual = (m.group(2), m.group(1), {
                    'cnpj': re.sub(r'\D', '', cn.group(1)),
                    'o': celulas[3], 't': tipo, 'm': celulas[4], 'p': celulas[1],
                })
            continue
        so_primeira = celulas[0] and not any(celulas[1:])
        codigo = re.match(r'^([\d.,/ ]+|\d+ - FICHA|Total.*|Movimenta.*|P[aá]gina.*)$', celulas[0])
        if atual and not celulas[0] and not celulas[1] and celulas[3] and not celulas[6]:
            atual[2]['o'] += ' ' + celulas[3]  # continuação da descrição
        elif atual and so_primeira and not codigo:
            atual[2]['o'] += ' ' + celulas[0]  # continuação na 1ª coluna
        elif celulas[0].startswith('Total') or (celulas[0] and not m):
            if atual:
                yield atual
            atual = None
    if atual:
        yield atual


def _ler(texto, ano_arquivo):
    linhas = list(csv.reader(io.StringIO(texto), delimiter=';'))
    if any('Empenho  Processo' in c or 'Sistema CECAM' in c for r in linhas[:15] for c in r):
        for ano, nr, item in _ler_cecam(linhas):
            item['o'] = _limpo(item['o'])
            item['t'] = _limpo(item['t'], 120)
            item['m'] = _limpo(item['m'], 80)
            yield ano, nr, item
        return
    for i, r in enumerate(linhas[:20]):
        if 'Empenho' in r and 'Descrição' in r and 'CPF/CNPJ' in r:
            idx = {nome: r.index(nome) for nome in ('Fase', 'Empenho', 'Processo', 'CPF/CNPJ', 'Descrição', 'Modalidade')
                   if nome in r}
            elem = r.index('Categoria Econômica') + 1 if 'Categoria Econômica' in r else None
            for r2 in linhas[i + 1:]:
                if len(r2) <= max(idx.values()):
                    continue
                if 'Fase' in idx and r2[idx['Fase']].strip().lower() != 'empenho':
                    continue
                cnpj = re.sub(r'\D', '', r2[idx['CPF/CNPJ']]).lstrip('0').zfill(14)
                if len(re.sub(r'\D', '', r2[idx['CPF/CNPJ']]).lstrip('0')) < 12:
                    continue  # pessoa física ou vazio
                yield ano_arquivo, r2[idx['Empenho']].strip(), {
                    'cnpj': cnpj,
                    'o': _limpo(r2[idx['Descrição']]),
                    't': _limpo(r2[elem], 120) if elem is not None and elem < len(r2) else '',
                    'm': _limpo(r2[idx['Modalidade']], 80) if 'Modalidade' in idx else '',
                    'p': r2[idx['Processo']].strip() if 'Processo' in idx else '',
                }
            return


def coletar():
    caminhos = [c for c in listar_arquivos(PASTA) if c.lower().endswith('.csv')]
    if not caminhos:
        comum.log('  pasta Despesas Diárias fora do ar — nada a fazer')
        return None
    SAIDA.mkdir(exist_ok=True)
    por_ano = {}
    for c in caminhos:
        por_ano.setdefault(c.split('/')[2], []).append(c)
    op = _abridor()
    resumo = {}
    for ano, lista in sorted(por_ano.items()):
        destino = SAIDA / f'{ano}.json'
        if destino.exists() and json.loads(destino.read_text(encoding='utf-8')):
            resumo[ano] = len(json.loads(destino.read_text(encoding='utf-8')))
            continue
        empenhos, falhas = {}, 0
        for c in sorted(lista):
            dados = None
            for tentativa in range(3):
                try:
                    dados = op.open(CLIENTE + urllib.parse.quote(c), timeout=90).read()
                    break
                except Exception:  # noqa: BLE001
                    time.sleep(5 * (tentativa + 1))
            time.sleep(0.4)
            if dados is None:
                falhas += 1
                continue
            try:
                texto = dados.decode('utf-8')
            except UnicodeDecodeError:
                texto = dados.decode('latin-1')
            for ano_emp, nr, item in _ler(texto, ano) or []:
                if ano_emp == ano:  # pagamentos de empenhos de anos anteriores ficam de fora
                    empenhos.setdefault(nr, item)
        if falhas:
            comum.log(f'  {ano}: {falhas} arquivos falharam — ano não gravado, tenta de novo na próxima')
            continue
        destino.write_text(json.dumps(empenhos, ensure_ascii=False, separators=(',', ':')), encoding='utf-8')
        resumo[ano] = len(empenhos)
        comum.log(f'  {ano}: {len(empenhos)} empenhos de empresas com descrição')
    return {
        'geradoEm': comum.agora(),
        'fonte': 'Prefeitura de São João da Boa Vista — Despesas Diárias (planilhas "Despesas realizadas")',
        'anos': resumo,
    }
