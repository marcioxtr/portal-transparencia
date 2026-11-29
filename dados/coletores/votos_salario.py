"""Quem votou cada projeto que fixou, reajustou ou revogou o salário (subsídio)
do prefeito, do vice e dos vereadores, direto da API aberta do SAPL da Câmara.

Só publica o que está registrado no SAPL: o placar oficial, o voto nominal de
cada vereador quando a Câmara registrou, e o texto oficial da observação da
votação (sem interpretação). Quando o voto nominal não foi registrado, o app
mostra só o placar e manda para o documento oficial.
"""
import html as H
import re

from . import comum
from .comum import SAPL, get_json, sapl_todos

PUBLICO = 'https://sapl.saojoaodaboavista.sp.leg.br'
TIPOS = {1: 'Projeto de Lei do Legislativo', 2: 'Projeto de Resolução',
         23: 'Projeto de Lei do Executivo', 5: 'Projeto de Lei Complementar'}
ANO_MIN = 2008
_ASSUNTO = re.compile(r'(FIXA|REVIS|REAJUST|REVOGA|ALTERA).*SUBS[IÍ]DIO', re.I | re.S)
_QUEM = re.compile(r'PREFEITO|VEREADOR|PRESIDENTE DA C[AÂ]MARA', re.I)
_COMISSOES = re.compile(r'^(Em deliberação\. Aprovado\. )?À(s)? Comiss', re.I)
_VEREADORES = re.compile(r'VEREADOR|PRESIDENTE (E DOS VEREADORES )?DA C[AÂ]MARA', re.I)


def _limpo(s):
    s = H.unescape(H.unescape(s or ''))
    s = s.replace('“', '').replace('”', '').strip(' "“”')
    return re.sub(r'\s+', ' ', s).strip()


def _data_sessao(reg, cache):
    """Data da sessão em que a votação aconteceu (o data_hora do registro é a
    data de digitação e, nos anos antigos, a data da migração do sistema)."""
    if reg.get('ordem'):
        alvo = f"{SAPL}/sessao/ordemdia/{reg['ordem']}/"
    elif reg.get('expediente'):
        alvo = f"{SAPL}/sessao/expedientemateria/{reg['expediente']}/"
    else:
        return None, None
    item = get_json(alvo) or {}
    sid = item.get('sessao_plenaria')
    if not sid:
        return None, None
    if sid not in cache:
        cache[sid] = get_json(f'{SAPL}/sessao/sessaoplenaria/{sid}/') or {}
    s = cache[sid]
    return s.get('data_inicio'), sid


def coletar():
    resultados = {t['id']: t['nome'] for t in sapl_todos('sessao/tiporesultadovotacao')}
    nomes = {}

    def nome(pid):
        if pid not in nomes:
            p = get_json(f'{SAPL}/parlamentares/parlamentar/{pid}/') or {}
            nomes[pid] = p.get('nome_parlamentar') or p.get('nome_completo') or f'Vereador {pid}'
        return nomes[pid]

    materias = []
    for m in sapl_todos('materia/materialegislativa', {'ementa__icontains': 'subsídio', 'ordering': 'id'}):
        ementa = _limpo(m.get('ementa'))
        if (m.get('ano') or 0) < ANO_MIN or m.get('tipo') not in TIPOS:
            continue
        if not (_ASSUNTO.search(ementa) and _QUEM.search(ementa)):
            continue
        materias.append((m, ementa))
    comum.log(f'  {len(materias)} projetos sobre salário de eleitos')

    sessoes, saida = {}, []
    for m, ementa in materias:
        normas = sapl_todos('norma/normajuridica', {'materia': m['id']})
        votacoes = []
        for reg in sapl_todos('sessao/registrovotacao', {'materia': m['id'], 'ordering': 'id'}):
            data, sid = _data_sessao(reg, sessoes)
            votos = []
            for v in sapl_todos('sessao/votoparlamentar', {'votacao': reg['id']}):
                if v.get('voto') in ('Sim', 'Não', 'Abstenção', 'Não Votou'):
                    votos.append({'id': v['parlamentar'], 'nome': nome(v['parlamentar']), 'voto': v['voto']})
            votos.sort(key=lambda x: x['nome'])
            votacoes.append({
                'data': data,
                'sessao': f'{PUBLICO}/sessao/{sid}' if sid else None,
                'etapa': 'Envio às comissões' if _COMISSOES.match(_limpo(reg.get('observacao'))) else 'Votação do projeto',
                'resultado': resultados.get(reg.get('tipo_resultado_votacao'), ''),
                'sim': reg.get('numero_votos_sim') or 0,
                'nao': reg.get('numero_votos_nao') or 0,
                'abstencoes': reg.get('numero_abstencoes') or 0,
                'observacao': _limpo(reg.get('observacao')),
                'votos': votos,
            })
        votacoes.sort(key=lambda v: (v['data'] or '', v['etapa'] != 'Envio às comissões'))
        saida.append({
            'id': m['id'],
            'titulo': f"{TIPOS[m['tipo']]} nº {m['numero']}/{m['ano']}",
            'ano': m['ano'],
            'ementa': ementa,
            'salarioDosVereadores': bool(_VEREADORES.search(ementa)),
            'url': f"{PUBLICO}/materia/{m['id']}",
            'texto': (m.get('texto_original') or '').replace('http://sapl.', 'https://sapl.') or None,
            'normas': [{
                'titulo': f"{'Lei' if n.get('tipo') == 1 else 'Resolução' if n.get('tipo') == 6 else 'Norma'} nº {n['numero']}/{n['ano']}",
                'url': f"{PUBLICO}/norma/{n['id']}",
            } for n in normas],
            'votacoes': votacoes,
        })
    saida.sort(key=lambda x: (x['ano'], x['id']), reverse=True)
    return {
        'geradoEm': comum.agora(),
        'fonte': f'{PUBLICO} (API aberta do SAPL da Câmara Municipal)',
        'aviso': 'Placar e votos exatamente como registrados pela Câmara no SAPL. '
                 'Quando a Câmara não registrou o voto de cada vereador, aparece só o placar; '
                 'o nome de quem votou está na ata da sessão.',
        'projetos': saida,
    }
