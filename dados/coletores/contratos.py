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
    todos = {**antigos, **novos}
    if not todos:
        return None
    comum.log(f'  {len(novos)} novos, {len(todos)} no total')
    return _montar(todos, chegou_ao_fim or completo_antes)


def _montar(todos, completo):
    lista = sorted(todos.values(), key=lambda c: (c.get('a') or f"{c.get('ano') or 0}-00-00", c['id']), reverse=True)
    return {
        'geradoEm': comum.agora(),
        'fonte': f'{LISTA} (site oficial da Prefeitura)',
        'completo': completo,
        'explicacao': 't título, o objeto, e contratado, c CNPJ, l licitação, v valor, a assinatura, i início, f fim, d documento',
        'contratos': lista,
    }


def _gravar(arq, todos, completo):
    arq.write_text(json.dumps(_montar(todos, completo), ensure_ascii=False, separators=(',', ':')), encoding='utf-8')
