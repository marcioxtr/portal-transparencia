"""Todos os contratos do site da Prefeitura (/contratos), com empresa, valor,
datas e documento, para o app ordenar por data e buscar sem depender da
ordem das páginas do site (que não oferece ordenação).

Incremental: guarda o que já leu em dados/contratos.json e, nas próximas
execuções, só abre a página dos contratos novos (para quando a primeira
página da lista não tiver nenhum contrato novo).
LGPD: CPF de contratado pessoa física nunca é gravado.
"""
import html as H
import json
import re
from concurrent.futures import ThreadPoolExecutor

from . import comum

LISTA = comum.SITE + '/contratos'
PNCP = 'https://pncp.gov.br/api/consulta/v1/contratos'
CNPJ_PREFEITURA = '46429379000150'
PNCP_DESDE = (2025, 1)  # o site da Prefeitura parou de publicar em abr/2026
_ID = re.compile(r'href="/contratos/(\d+)"')
_CPF = re.compile(r'(?<![\d./-])\d{3}\.?\d{3}\.?\d{3}-?\d{2}(?![\d./-])')


def _txt(s):
    return re.sub(r'\s+', ' ', H.unescape(re.sub(r'<[^>]+>', ' ', s or ''))).strip()


def _data(s):
    m = re.search(r'(\d{2})/(\d{2})/(\d{4})', s or '')
    return f'{m.group(3)}-{m.group(2)}-{m.group(1)}' if m else None


def _valor(s):
    m = re.search(r'R\$\s*([\d.]+,\d{2})', s or '')
    return float(m.group(1).replace('.', '').replace(',', '.')) if m else None


def detalhe(cid):
    pagina = comum.get(f'{LISTA}/{cid}')
    if not pagina:
        return None
    titulo = _txt((re.search(r'<h1 class="post-title">(.*?)</h1>', pagina, re.S) or [None, ''])[1])
    objeto = _txt((re.search(r'<p class="page-description">(.*?)</p>', pagina, re.S) or [None, ''])[1])
    campos = {}
    for rot, val in re.findall(r'<strong>\s*([^<:]+):?\s*</strong>(.*?)</p>', pagina, re.S):
        campos[_txt(rot).rstrip(':').lower()] = _txt(val)
    doc = re.search(r'<a href="([^"]+)"[^>]*data-btn', pagina)
    doc_ = re.sub(r'\D', '', campos.get('cpf/cnpj', ''))
    empresa = _CPF.sub(' ', campos.get('contratado(a)', '') or campos.get('contratado', ''))
    return {
        'id': cid,
        't': titulo,
        'o': objeto,
        'e': re.sub(r'\s{2,}', ' ', empresa).strip(),
        'c': doc_ if len(doc_) == 14 else '',
        'l': campos.get('licitação', ''),
        'v': _valor(campos.get('valor', '')),
        'ano': int(campos['ano']) if campos.get('ano', '').isdigit() else None,
        'a': _data(campos.get('data da assinatura')),
        'i': _data(campos.get('data de início')),
        'f': _data(campos.get('data de fim')),
        'd': H.unescape(doc.group(1)) if doc else None,
    }


def _meses(desde):
    from datetime import date
    a, m = desde
    hoje = date.today()
    while (a, m) <= (hoje.year, hoje.month):
        yield a, m
        a, m = (a + 1, 1) if m == 12 else (a, m + 1)


def pncp():
    """Contratos da Prefeitura no PNCP (Portal Nacional de Contratações
    Públicas, governo federal — obrigatório pela Lei 14.133/2021)."""
    import calendar
    import urllib.parse
    itens, falhas = [], []
    for a, m in _meses(PNCP_DESDE):
        ultimo = calendar.monthrange(a, m)[1]
        pagina = 1
        while True:
            q = urllib.parse.urlencode({'dataInicial': f'{a}{m:02d}01', 'dataFinal': f'{a}{m:02d}{ultimo}',
                                        'cnpjOrgao': CNPJ_PREFEITURA, 'pagina': pagina, 'tamanhoPagina': 50})
            d = comum.get_json(f'{PNCP}?{q}', tentativas=4)
            if d is None or 'data' not in d and not d.get('empty'):
                falhas.append(f'{a}-{m:02d}')
                break
            for x in d.get('data') or []:
                ni = re.sub(r'\D', '', x.get('niFornecedor') or '')
                ctrl = x.get('numeroControlePNCP') or ''
                mc = re.match(r'(\d{14})-\d+-0*(\d+)/(\d{4})', ctrl)
                itens.append({
                    'id': -int(f"{mc.group(3)}{int(mc.group(2)):06d}") if mc else 0,
                    't': f"{(x.get('tipoContrato') or {}).get('nome', 'Contrato')} nº {x.get('numeroContratoEmpenho', '')}/{x.get('anoContrato', '')}",
                    'o': re.sub(r'\s+', ' ', x.get('objetoContrato') or '').strip(),
                    'e': _CPF.sub(' ', x.get('nomeRazaoSocialFornecedor') or '').strip(),
                    'c': ni if len(ni) == 14 else '',
                    'l': x.get('processo') or '',
                    'v': x.get('valorGlobal'),
                    'ano': x.get('anoContrato'),
                    'a': (x.get('dataAssinatura') or '')[:10] or None,
                    'i': (x.get('dataVigenciaInicio') or '')[:10] or None,
                    'f': (x.get('dataVigenciaFim') or '')[:10] or None,
                    'd': f'https://pncp.gov.br/app/contratos/{mc.group(1)}/{mc.group(3)}/{int(mc.group(2))}' if mc else None,
                    'fonte': 'PNCP',
                })
            if d.get('empty') or d.get('paginasRestantes', 0) <= 0:
                break
            pagina += 1
    return itens, falhas


def coletar():
    arq = comum.RAIZ / 'contratos.json'
    antigos, completo_antes = {}, False
    if arq.exists():
        velho = json.loads(arq.read_text(encoding='utf-8'))
        antigos = {c['id']: c for c in velho.get('contratos', [])}
        completo_antes = bool(velho.get('completo'))
    novos, pagina, chegou_ao_fim, ids_antes = {}, 1, False, None
    while True:
        html_ = comum.get(LISTA + (f'?pagina={pagina}' if pagina > 1 else ''))
        if not html_:
            comum.log(f'  página {pagina} da lista falhou — parando aqui')
            break
        ids = [int(x) for x in dict.fromkeys(_ID.findall(html_))]
        if not ids or ids == ids_antes:  # passou da última página
            chegou_ao_fim = True
            break
        ids_antes = ids
        faltam = [i for i in ids if i not in antigos and i not in novos]
        with ThreadPoolExecutor(max_workers=4) as ex:  # 4 por vez: rápido sem sobrecarregar o site
            for i, d in zip(faltam, ex.map(detalhe, faltam)):
                if d:
                    novos[i] = d
        if completo_antes and not faltam:
            chegou_ao_fim = True
            break  # já conhecemos tudo a partir daqui
        if pagina % 25 == 0:
            comum.log(f'  página {pagina}: {len(novos)} contratos novos até agora')
            _gravar(arq, {**antigos, **novos}, completo_antes)  # ponto de retomada
        pagina += 1
    todos = {k: v for k, v in {**antigos, **novos}.items() if v.get('fonte') != 'PNCP'}
    if not todos:
        return None
    # PNCP: soma o que o site não tem (mesma empresa, data e valor = mesmo contrato).
    chaves = {(c.get('c'), c.get('a'), round(c.get('v') or 0, 2)) for c in todos.values()}
    do_pncp, falhas = pncp()
    extras = 0
    for c in do_pncp:
        k = (c['c'], c['a'], round(c['v'] or 0, 2))
        if c['id'] and k not in chaves:
            chaves.add(k)
            todos[c['id']] = c
            extras += 1
    comum.log(f'  site: {len(novos)} novos; PNCP: {extras} a mais; total {len(todos)}; meses do PNCP que falharam: {falhas or "nenhum"}')
    r = _montar(todos, chegou_ao_fim or completo_antes)
    r['pncpFalhas'] = falhas
    return r


def _montar(todos, completo):
    lista = sorted(todos.values(), key=lambda c: (c.get('a') or c.get('i') or f"{c.get('ano') or 0}-00-00", c['id']), reverse=True)
    return {
        'geradoEm': comum.agora(),
        'fonte': f'{LISTA} (site oficial da Prefeitura) e PNCP — Portal Nacional de Contratações Públicas (gov.br)',
        'completo': completo,
        'explicacao': 't título, o objeto, e contratado, c CNPJ, l licitação, v valor, a assinatura, i início, f fim, d documento',
        'contratos': lista,
    }


def _gravar(arq, todos, completo):
    arq.write_text(json.dumps(_montar(todos, completo), ensure_ascii=False, separators=(',', ':')), encoding='utf-8')
