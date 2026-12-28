"""Reconstrói os avisos da variante Billing a partir do cache oficial do Gradle."""
import csv
import json
import os
from pathlib import Path
from zipfile import ZipFile

ROOT = Path(__file__).resolve().parents[1]
CACHE = Path(os.getenv('GRADLE_USER_HOME', Path.home() / '.gradle')) / 'caches/modules-2/files-2.1'
rows = list(csv.reader(Path(__file__).with_name('Android-Billing.csv').read_text(
    encoding='utf-8-sig').splitlines(), delimiter=';'))[1:]
terms = {}
lines = ['Centavento • Componentes adicionais da edição com Google Play Billing',
         '', 'Os termos de cada componente pertencem aos seus respectivos titulares.',
         'Os avisos das bibliotecas incorporadas aparecem depois do inventário.', '']
for _, group, name, version, license_name, url in rows:
    folder = CACHE / group / name / version
    artifacts = sorted(folder.glob('*/*.aar')) + sorted(folder.glob('*/*.jar'))
    if len(artifacts) != 1:
        raise RuntimeError(f'Confira o cache de {name} {version}')
    lines.append(f'{group}:{name}:{version} — {license_name} — {url}')
    with ZipFile(artifacts[0]) as package:
        if 'third_party_licenses.txt' not in package.namelist():
            continue
        text = package.read('third_party_licenses.txt')
        if not text:
            continue
        index = json.loads(package.read('third_party_licenses.json'))
        for component, loc in sorted(index.items()):
            start, length = loc['start'], loc['length']
            if not (0 <= start < start+length <= len(text)):
                raise ValueError(component)
            notice = text[start:start+length].decode('utf-8')
            terms.setdefault(notice, set()).add(f'{name} • {component}')
if not terms:
    raise RuntimeError('Faltam avisos de terceiros')
for notice, uses in terms.items():
    lines.extend(['', '──────────', *sorted(uses), '', notice])
out = ROOT / 'app/assets/legal/Android-Billing.txt'
out.write_text('\n'.join(lines)+'\n', encoding='utf-8', newline='\n')
print(len(rows), 'componentes e', len(terms), 'textos distintos em', out.name)
