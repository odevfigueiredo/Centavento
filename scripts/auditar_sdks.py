"""Inventário de licenças de versões resolvidas. Não decide questões jurídicas."""
import collections, csv, json, os, re, sys
from pathlib import Path
from urllib.parse import urljoin, urlparse, unquote
from urllib.request import url2pathname
import xml.etree.ElementTree as ET

base=Path(__file__).resolve().parents[1]
cache=Path(os.getenv("GRADLE_USER_HOME",str(Path.home()/".gradle")))/'caches/modules-2/files-2.1'
out=Path(sys.argv[1])
out.mkdir(exist_ok=True,parents=True)
def tree(file):
    result=set()
    for line in Path(file).read_text(encoding="utf-8-sig",errors="replace").splitlines():
        if ' FAILED' in line: raise RuntimeError('Falta resolver um componente')
        if '(c)' in line: continue
        found=re.search(r'--- ([\w.-]+):([\w.-]+):([^\s]+)(?: -> ([^\s]+))?',line)
        if not found:continue
        g,a,v,new=found.groups()
        if new and ':' in new:g,a,v=new.split(':')
        elif new:v=new
        result.add((g,a,v))
    if len(result)<20:raise RuntimeError('Árvore incompleta')
    return result
def license_for(key):
    if key[0]=='io.flutter':
        return 'BSD-3-Clause + avisos agregados do engine','https://github.com/flutter/flutter/blob/3.24.5/LICENSE'
    if key[0]=='com.google.guava':
        return 'Apache-2.0 (Guava parent)','https://github.com/google/guava/blob/v31.0.1/LICENSE'
    pom=next((cache.joinpath(*key)).glob('*/*.pom'),None)
    if not pom:return 'PENDENTE',''
    info=ET.parse(pom).getroot()
    names=[]; urls=[]
    for item in info.findall('{*}licenses/{*}license'):
        names.append(item.findtext('{*}name','').strip())
        urls.append(item.findtext('{*}url','').strip())
    return ' | '.join(names) or 'PENDENTE',' | '.join(urls)

def save(name,header,rows):
    with (out/name).open('w',encoding='utf-8-sig',newline='') as f:
        w=csv.writer(f,delimiter=';')
        w.writerow(header);w.writerows(rows)
    print(name,len(rows))
gpl,play=map(tree,sys.argv[2:4])
rows=[]
for key in sorted(gpl|play):
    name,url=license_for(key)
    rows.append(('Padrão' if key in gpl else 'Somente Billing',*key,name,url))
save('Android.csv',['Variante','Grupo','Artefato','Versão','Declaração do POM','URL'],rows)
for variant in ('Padrão','Somente Billing'):
    print(variant,collections.Counter(r[-2] for r in rows if r[0]==variant))
    print([r[2] for r in rows if r[0]==variant and r[-2]=='PENDENTE'][:30])
config=base/'app/.dart_tool/package_config.json'
groups={}
for line in (base/'app/pubspec.lock').read_text('utf-8').splitlines():
    if re.match('^  [a-zA-Z_0-9]+:$',line):key=line.strip()[:-1]
    if line.startswith('    version: '):groups[key]=line.split('"')[1]
entries=[]
for dep in json.loads(config.read_text('utf-8'))['packages']:
    if dep['name']=='budget': continue
    folder=Path(url2pathname(urlparse(urljoin(config.as_uri(),dep['rootUri'])).path))
    fn=next((p for p in folder.glob('LICENSE*') if p.is_file()),None)
    text=fn.read_text('utf-8',errors='ignore').lower() if fn else ''
    simple=' '.join(text.replace('*','').split())
    name=next((label for phrase,label in [
        ('gnu lesser general','LGPL'),('gnu general public','GPL'),('mozilla public','MPL'),
        ('apache license','Apache'),('permission is hereby granted','MIT'),
        ('neither the name','BSD-3'),('redistribution and use','BSD'),('public domain','Domínio público'),
        ('sil open font license','OFL'),('isc license','ISC')
    ] if phrase in simple),'Revisar')
    if simple.startswith('mozilla public license version 2.0'):name='MPL-2.0'
    if dep['name']=='sky_engine':name='Notices agregados do engine'
    if dep['name'] in ('flutter_localizations','flutter_web_plugins','flutter_test') and not fn:
        name='BSD-3-Clause (Flutter SDK)'
        fn=folder.parent.parent/'LICENSE'
        if not fn.exists():raise ValueError('Flutter SDK sem licença')
    entries.append([dep['name'],groups.get(dep['name'],'SDK'),name,fn.name if fn else 'Ausente'])
save('Dart.csv',['Pacote','Versão','Indício no texto (inclui ferramentas)','Arquivo'],entries)
print(collections.Counter(r[2] for r in entries))
print([r[:3] for r in entries if r[2] in ('Revisar','GPL','LGPL','MPL')][:15])
