"""Índice data → PDF oficial "Despesas realizadas DD.MM.AAAA" da Prefeitura
(Portal da Transparência › Contas Públicas › Despesas Diárias, 2011–2022).

O app usa este índice para que cada empenho (vindo do TCE-SP) abra o
relatório oficial do dia em que foi emitido. Só entram arquivos com UMA data
no nome; relatórios de período ("01.01 a 31.01", "Consolidado") ficam de fora
para nunca apontar o documento errado.
"""
import re

from . import comum
from .diarias import listar_arquivos, _url

PASTA = 'transparencia/Despesas Diárias'
_DATA = re.compile(r'(?<!\d)(\d{2})[._-](\d{2})[._-](\d{4}|\d{2})(?!\d)')


def coletar():
    caminhos = listar_arquivos(PASTA)
    if not caminhos:
        comum.log('  pasta Despesas Diárias vazia ou fora do ar — mantendo o JSON anterior')
        return None
    por_dia = {}
    for c in caminhos:
        nome = c.rsplit('/', 1)[-1]
        if not nome.lower().endswith('.pdf') or 'despesa' not in nome.lower():
            continue
        datas = _DATA.findall(nome)
        if len(datas) != 1:
            continue
        d, m, a = datas[0]
        a = a if len(a) == 4 else '20' + a
        if not (1 <= int(m) <= 12 and 1 <= int(d) <= 31) or a != c.split('/')[2]:
            continue
        por_dia.setdefault(f'{a}-{m}-{d}', _url(c))
    comum.log(f'  {len(por_dia)} dias com relatório oficial')
    return {
        'geradoEm': comum.agora(),
        'fonte': 'Prefeitura de São João da Boa Vista — Portal da Transparência › Contas Públicas › Despesas Diárias',
        'pagina': 'https://saojoao.sp.gov.br/transparencia/contas-publicas/despesas-diarias',
        'dias': dict(sorted(por_dia.items())),
    }
