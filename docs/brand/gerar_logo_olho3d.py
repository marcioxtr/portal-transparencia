"""Logo original: um olho grande, em volume, com a íris colorida nas seis cores
da marca — "Tô de Olho": atenção, quem está olhando.

Só gradientes e clipPath (sem filtros), para renderizar igual no flutter_svg,
no navegador e no qlmanage do macOS.

Uso: python3 -I gerar_logo_olho3d.py saida.svg [--margem=N] [--fundo=#hex] [--tamanho=PX]
"""
import math
import sys

CORES = ['#FF3B5C', '#FF8C1A', '#FFD60A', '#3DDC84', '#00B4FF', '#8A4DFF']
CX, CY = 100.0, 100.0
R_IRIS, R_PUPILA = 56.0, 22.0
OLHO = 'M6,100 C38,18 162,18 194,100 C162,182 38,182 6,100 Z'


def fatia(i, n, r):
    """Setor circular i de n (com leve sobreposição para não deixar fresta)."""
    a0 = 2 * math.pi * i / n - math.pi / 2 - 0.01
    a1 = 2 * math.pi * (i + 1) / n - math.pi / 2 + 0.01
    p0 = (CX + r * math.cos(a0), CY + r * math.sin(a0))
    p1 = (CX + r * math.cos(a1), CY + r * math.sin(a1))
    return f'M{CX},{CY} L{p0[0]:.2f},{p0[1]:.2f} A{r},{r} 0 0 1 {p1[0]:.2f},{p1[1]:.2f} Z'


def fibras(n=36):
    linhas = []
    for i in range(n):
        a = 2 * math.pi * i / n
        r0, r1 = R_PUPILA + 3, R_IRIS - 4 - (i % 3) * 3
        linhas.append(f'M{CX + r0 * math.cos(a):.2f},{CY + r0 * math.sin(a):.2f} '
                      f'L{CX + r1 * math.cos(a):.2f},{CY + r1 * math.sin(a):.2f}')
    return ' '.join(linhas)


def svg(margem=0.0, fundo=None, tamanho=None):
    n = 12
    setores = '\n'.join(f'      <path d="{fatia(i, n, R_IRIS)}" fill="{CORES[i % 6]}"/>' for i in range(n))
    vb = f'{-margem} {-margem} {200 + 2 * margem} {200 + 2 * margem}'
    dim = f' width="{tamanho}" height="{tamanho}"' if tamanho else ''
    bg = ''
    if fundo:
        lado = 200 + 2 * margem
        bg = (f'<rect x="{-margem}" y="{-margem}" width="{lado}" height="{lado}" '
              f'rx="{lado * 0.22:.1f}" fill="{fundo}"/>')
    return f'''<svg xmlns="http://www.w3.org/2000/svg" viewBox="{vb}"{dim}>
  <defs>
    <linearGradient id="borda" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0" stop-color="#5B3DF5"/>
      <stop offset="0.55" stop-color="#B13BE0"/>
      <stop offset="1" stop-color="#FF4D7E"/>
    </linearGradient>
    <radialGradient id="esclera" cx="0.5" cy="0.55" r="0.62">
      <stop offset="0" stop-color="#FFFFFF"/>
      <stop offset="0.6" stop-color="#F3F5FB"/>
      <stop offset="1" stop-color="#C9D0E4"/>
    </radialGradient>
    <linearGradient id="palpebra" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0" stop-color="#1B1F3B" stop-opacity="0.35"/>
      <stop offset="0.38" stop-color="#1B1F3B" stop-opacity="0"/>
      <stop offset="0.85" stop-color="#1B1F3B" stop-opacity="0"/>
      <stop offset="1" stop-color="#1B1F3B" stop-opacity="0.15"/>
    </linearGradient>
    <radialGradient id="volumeIris" cx="0.5" cy="0.5" r="0.5">
      <stop offset="0" stop-color="#FFFFFF" stop-opacity="0.35"/>
      <stop offset="0.45" stop-color="#FFFFFF" stop-opacity="0"/>
      <stop offset="0.82" stop-color="#000000" stop-opacity="0.12"/>
      <stop offset="1" stop-color="#000000" stop-opacity="0.55"/>
    </radialGradient>
    <radialGradient id="pupila" cx="0.42" cy="0.4" r="0.6">
      <stop offset="0" stop-color="#2A2F55"/>
      <stop offset="1" stop-color="#05060F"/>
    </radialGradient>
    <radialGradient id="brilho" cx="0.5" cy="0.5" r="0.5">
      <stop offset="0" stop-color="#FFFFFF" stop-opacity="1"/>
      <stop offset="1" stop-color="#FFFFFF" stop-opacity="0.85"/>
    </radialGradient>
    <clipPath id="recorte"><path d="{OLHO}"/></clipPath>
  </defs>
  {bg}
  <path d="{OLHO}" fill="url(#esclera)"/>
  <g clip-path="url(#recorte)">
    <g>
{setores}
    </g>
    <path d="{fibras()}" stroke="#FFFFFF" stroke-opacity="0.35" stroke-width="1.6" stroke-linecap="round" fill="none"/>
    <circle cx="{CX}" cy="{CY}" r="{R_IRIS}" fill="url(#volumeIris)"/>
    <circle cx="{CX}" cy="{CY}" r="{R_IRIS - 1.5}" fill="none" stroke="#1B1F3B" stroke-opacity="0.55" stroke-width="3"/>
    <circle cx="{CX}" cy="{CY}" r="{R_PUPILA}" fill="url(#pupila)"/>
    <ellipse cx="{CX - 21}" cy="{CY - 22}" rx="13" ry="9" transform="rotate(-30 {CX - 21} {CY - 22})" fill="url(#brilho)"/>
    <circle cx="{CX + 17}" cy="{CY + 16}" r="5" fill="#FFFFFF" fill-opacity="0.85"/>
    <path d="{OLHO}" fill="url(#palpebra)"/>
  </g>
  <path d="{OLHO}" fill="none" stroke="url(#borda)" stroke-width="9" stroke-linejoin="round"/>
</svg>
'''


if __name__ == '__main__':
    args = [a for a in sys.argv[1:] if not a.startswith('--')]
    op = dict(a[2:].split('=', 1) for a in sys.argv[1:] if a.startswith('--'))
    saida = args[0] if args else 'logo.svg'
    with open(saida, 'w', encoding='utf-8') as f:
        f.write(svg(float(op.get('margem', 0)), op.get('fundo'), op.get('tamanho')))
    print('ok →', saida)
