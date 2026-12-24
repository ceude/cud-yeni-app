"""The display font has no Japanese or Korean, so those pictures use Noto Serif and Noto Sans (SIL Open Font License).
Once: npm pack @fontsource/noto-{serif,sans}-{jp,kr}, unpack each into its own folder and name their parent in BAGSMITH_CJK."""
import os
ROOT = os.environ.get('BAGSMITH_CJK', ''); NAMES = {'ja': ('jp', 'JP'), 'ko': ('kr', 'KR')}

def cjk(lang):
    if lang not in NAMES: return ''
    part = NAMES[lang][0]; files = [f'{ROOT}/noto-serif-{part}/package/500.css', f'{ROOT}/noto-sans-{part}/package/500.css']
    for f in files: assert os.path.exists(f), ('font missing', f)
    return ''.join(f'<link rel=stylesheet href="file://{f}">' for f in files)

def asian(lang, size):
    """full-width letters look larger than Latin ones, so the headline is a little smaller"""
    if lang not in NAMES: return ''
    n = NAMES[lang][1]
    return f'h1{{font:500 {round(size * .9)}px/1.3 "Noto Serif {n}",serif;letter-spacing:0;word-break:keep-all}}p{{font-family:"Noto Sans {n}",sans-serif;word-break:keep-all}}'
