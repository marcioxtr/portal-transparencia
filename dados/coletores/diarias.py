"""Diárias e adiantamentos de viagem pagos pela Prefeitura ao prefeito e ao
vice eleitos, lidos das planilhas oficiais publicadas na pasta
"Diárias Pessoal Civil" do portal da Prefeitura (eCrie, cliente 41).

Regras para não errar e não expor quem não foi eleito:
- só entram linhas em que o beneficiário é EXATAMENTE o nome completo de um
  prefeito ou vice eleito (nome do TSE, em camara.json → gestoes);
- linhas em grupo (vários nomes no mesmo lançamento) são contadas à parte,
  com o valor do grupo, sem dividir por pessoa;
- nenhum nome de servidor é gravado;
- cada ano diz quais meses foram publicados; ano sem planilha fica sem número.
"""
import csv
import html as H
import io
import json
import re
import unicodedata
import urllib.parse
import urllib.request
from http.cookiejar import CookieJar

from . import comum

CLIENTE = 'https://ecrie.com.br/home/_arq/41/'
PASTA = 'transparencia/Diarias Pessoal Civil'
UA = 'Mozilla/5.0 (compatible; TransparenciaSJBV-coletor/0.2)'


def _norm(s):
    s = unicodedata.normalize('NFKD', str(s or '')).encode('ascii', 'ignore').decode()
    return re.sub(r'\s+', ' ', s.upper()).strip()


def _abridor():
    op = urllib.request.build_opener(urllib.request.HTTPCookieProcessor(CookieJar()))
    op.addheaders = [('User-Agent', UA)]
    return op


def listar_arquivos(pasta=PASTA):
    """A árvore do eCrie só mostra os arquivos depois de "abrir" uma pasta
    (postback ASP.NET). Um postback devolve a árvore inteira."""
    base = CLIENTE + 'Default.aspx?' + urllib.parse.urlencode({'pasta': pasta})
    op = _abridor()
    pagina = op.open(base, timeout=90).read().decode('utf-8', 'ignore')
    acao = H.unescape(re.search(r'<form[^>]*action="([^"]*)"', pagina).group(1))
    campos = {k: H.unescape(v) for k, v in re.findall(
        r'<input type="hidden" name="([^"]+)" id="[^"]*" value="([^"]*)"', pagina)}
    pastas = re.findall(r"sF:\*\|\*Produtos[^'&]*?\*\|\*(\d{4})&#39;", pagina)
    if not pastas:
        return []
    campos['__EVENTTARGET'] = 'tvArquivos'
    campos['__EVENTARGUMENT'] = ('sF:*|*Produtos*|*ecrie.com.br*|*home*|*_arq*|*41*|*'
                                 + pasta.replace('/', '*|*') + '*|*' + pastas[-1])
    op.addheaders = [('User-Agent', UA), ('Referer', base)]
    arvore = op.open(urllib.parse.urljoin(base, acao), urllib.parse.urlencode(campos).encode(),
                     timeout=120).read().decode('utf-8', 'ignore')
    return sorted({urllib.parse.unquote(H.unescape(h))
                   for h in re.findall(r'href="(transparencia/[^"]+)"', arvore)})


def _url(caminho):
    return CLIENTE + urllib.parse.quote(caminho)


def _linhas(nome, dados):
    if nome.lower().endswith('.csv'):
        try:
            texto = dados.decode('utf-8')
        except UnicodeDecodeError:
            texto = dados.decode('latin-1')
        return list(csv.reader(io.StringIO(texto.lstrip('﻿')), delimiter=';' if texto.count(';') > texto.count(',') else ','))
    if nome.lower().endswith('.xlsx'):
        import openpyxl
        ws = openpyxl.load_workbook(io.BytesIO(dados), read_only=True, data_only=True).active
        return [['' if c is None else c for c in r] for r in ws.iter_rows(values_only=True)]
    import xlrd
    sh = xlrd.open_workbook(file_contents=dados).sheet_by_index(0)
    return [sh.row_values(i) for i in range(sh.nrows)]


def _valor(v):
    if isinstance(v, (int, float)):
        return float(v)
    s = str(v or '').strip().replace('R$', '').replace(' ', '')
    if not s:
        return 0.0
    if ',' in s:
        s = s.replace('.', '').replace(',', '.')
    try:
        return float(s)
    except ValueError:
        return 0.0


def _data(v):
    if hasattr(v, 'strftime'):
        return v.strftime('%Y-%m-%d')
    m = re.search(r'(\d{2})/(\d{2})/(\d{4})', str(v))
    return f'{m.group(3)}-{m.group(2)}-{m.group(1)}' if m else None


def _ler(linhas):
    """Devolve [(beneficiario, objeto, data, valor)] dos dois formatos
    publicados: 'Nome do Beneficiário/Objeto/Data/Valor' (2016–2022) e
    'Nome Credor/Histórico/Data/Valor OP' (2025 em diante). Outros formatos
    (relatório analítico) são ignorados e o mês fica como não lido."""
    for i, r in enumerate(linhas[:15]):
        cab = [_norm(c) for c in r]
        if 'NOME DO BENEFICIARIO' in cab and 'VALOR' in cab:
            ib, io_, idt, iv = (cab.index('NOME DO BENEFICIARIO'), cab.index('OBJETO'),
                                cab.index('DATA'), cab.index('VALOR'))
        elif 'CREDOR' in cab and 'PAGAMENTO' in cab and 'HISTORICO' in cab:
            ib, io_, idt, iv = (cab.index('CREDOR'), cab.index('HISTORICO'),
                                cab.index('EMISSAO'), cab.index('PAGAMENTO'))
        elif 'NOME CREDOR' in cab and 'VALOR OP' in cab:
            ib, io_, idt, iv = (cab.index('NOME CREDOR'), cab.index('HISTORICO'),
                                cab.index('DATA'), cab.index('VALOR OP'))
        else:
            continue
        saida = []
        for r2 in linhas[i + 1:]:
            if len(r2) <= max(ib, io_, idt, iv) or not str(r2[ib]).strip():
                continue
            benef = str(r2[ib])
            m = re.match(r'\s*\d+\s+-\s+([^\n]+)', benef)  # "12414 - NOME\nCNPJ: …"
            if m:
                benef = m.group(1)
            saida.append((benef.strip(), str(r2[io_]), _data(r2[idt]), _valor(r2[iv])))
        return saida
    return None


def _mes_do_arquivo(caminho):
    nome = caminho.rsplit('/', 1)[-1]
    acum = bool(re.search(r'acumulado|at[eé]\s', nome, re.I))
    for pad in (r'-(\d{1,2})-(\d{4})\.', r'(\d{2})\.(\d{4})'):
        m = re.search(pad, nome)
        if m:
            return int(m.group(1)), acum
    return None, acum


def escolher_arquivos(caminhos):
    """Um arquivo por mês (CSV > XLSX > XLS). Nos anos em que a Prefeitura
    publica acumulado, fica só o mais recente (já contém os anteriores)."""
    pref = {'.csv': 0, '.xlsx': 1, '.xls': 2}
    por_ano = {}
    for c in caminhos:
        ext = '.' + c.rsplit('.', 1)[-1].lower()
        if ext not in pref:
            continue
        ano = c.split('/')[2]
        mes, acum = _mes_do_arquivo(c)
        if not ano.isdigit() or mes is None:
            continue
        por_ano.setdefault(ano, []).append((mes, acum, pref[ext], c))
    escolha = {}
    for ano, itens in por_ano.items():
        if any(a for _, a, _, _ in itens):
            ultimo = max(m for m, _, _, _ in itens)
            itens = [x for x in itens if x[0] == ultimo]
            meses = list(range(1, ultimo + 1))
        else:
            meses = None
        por_mes = {}
        for m, _, p, c in sorted(itens, key=lambda x: (x[0], x[2])):
            por_mes.setdefault(m, c)
        escolha[ano] = (por_mes, meses)
    return escolha


def coletar():
    camara = json.loads((comum.RAIZ / 'camara.json').read_text(encoding='utf-8'))
    eleitos = {}
    for g in camara.get('gestoes', []):
        for cargo in ('prefeito', 'vice'):
            nome = g.get(f'{cargo}NomeCompleto')
            if nome:
                e = eleitos.setdefault(_norm(nome), {'nome': g.get(cargo) or nome, 'nomeCompleto': nome,
                                                       'cargos': set(), 'mandatos': []})
                e['cargos'].add('Prefeito' if cargo == 'prefeito' else 'Vice-prefeito')
                e['mandatos'].append(g.get('inicio', '')[:4])

    caminhos = listar_arquivos()
    if not caminhos:
        comum.log('  pasta de diárias vazia ou fora do ar — mantendo o JSON anterior')
        return None
    pdfs = {c.rsplit('.', 1)[0]: c for c in caminhos if c.lower().endswith('.pdf')}
    anos, por_pessoa, grupos, incompletos = {}, {k: [] for k in eleitos}, [], set()
    op = _abridor()
    for ano, (por_mes, meses_acum) in sorted(escolher_arquivos(caminhos).items()):
        lidos = []
        for mes, caminho in sorted(por_mes.items()):
            try:
                dados = op.open(_url(caminho), timeout=120).read()
                linhas = _ler(_linhas(caminho, dados))
            except Exception as e:  # noqa: BLE001
                comum.log(f'  falhou {caminho}: {e}')
                linhas = None
            if linhas is None:
                # Formato não tabular (ex.: "Movimentos de Empenhos" de 2026).
                # Se nenhum eleito aparece como credor, o mês conta como lido
                # e sem lançamentos; se aparece, o ano fica sem número para
                # não publicar valor errado.
                try:
                    celulas = {_norm(re.sub(r'^\s*\d+\s+-\s+', '', str(c))) for r in _linhas(caminho, dados) for c in r}
                except Exception:  # noqa: BLE001
                    continue
                if celulas & set(eleitos):
                    comum.log(f'  {caminho}: eleito em formato não tabular — ano {ano} sem número')
                    incompletos.add(ano)
                else:
                    lidos.extend(meses_acum or [mes])
                continue
            fonte = _url(pdfs.get(caminho.rsplit('.', 1)[0], caminho))
            lidos.extend(meses_acum or [mes])
            for benef, objeto, data, valor in linhas:
                partes = [p for p in re.split(r'\s*(?:\n|\||;)\s*', benef) if p.strip()]
                nomes = [_norm(p) for p in partes]
                alvo = [n for n in nomes if n in eleitos]
                if not alvo or valor <= 0:
                    continue
                # O texto do objeto cita servidores pelo nome; por isso não é
                # gravado. O documento oficial fica no link.
                item = {'data': data, 'valor': round(valor, 2), 'fonte': fonte}
                if len(nomes) == 1:
                    por_pessoa[alvo[0]].append(item)
                else:
                    grupos.append({**item, 'eleitos': [eleitos[n]['nome'] for n in alvo], 'pessoas': len(nomes)})
        anos[ano] = sorted(set(lidos))
    for ano in incompletos:
        anos[ano] = []
        for k in por_pessoa:
            por_pessoa[k] = [i for i in por_pessoa[k] if not (i['data'] or '').startswith(ano)]
        grupos = [g for g in grupos if not (g['data'] or '').startswith(ano)]

    pessoas = []
    for chave, e in eleitos.items():
        itens = sorted(por_pessoa[chave], key=lambda x: x['data'] or '')
        porAno = {}
        for it in itens:
            a = (it['data'] or '')[:4]
            porAno[a] = round(porAno.get(a, 0) + it['valor'], 2)
        pessoas.append({
            'nome': e['nome'], 'nomeCompleto': e['nomeCompleto'], 'cargos': sorted(e['cargos']),
            'mandatos': sorted(set(e['mandatos'])),
            'total': round(sum(i['valor'] for i in itens), 2), 'quantidade': len(itens),
            'porAno': porAno, 'lancamentos': itens,
            'emGrupo': [g for g in grupos if e['nome'] in g['eleitos']],
        })
    pessoas.sort(key=lambda p: -p['total'])
    return {
        'geradoEm': comum.agora(),
        'fonte': 'Prefeitura de São João da Boa Vista — Portal da Transparência › Contas Públicas › Diárias Pessoal Civil',
        'pagina': 'https://saojoao.sp.gov.br/transparencia/contas-publicas/diarias-pessoal-civil',
        'aviso': 'Soma das diárias e adiantamentos de viagem em nome do prefeito ou do vice, exatamente como '
                 'publicados pela Prefeitura. Diária é um valor legal para custear viagens a serviço; '
                 'o número sozinho não indica irregularidade. Anos sem planilha publicada não entram na conta.',
        'mesesPublicados': anos,
        'pessoas': pessoas,
    }
