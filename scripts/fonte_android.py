"""Empacota somente os arquivos de desenvolvimento da distribuição Android."""
import argparse
import hashlib
import json
import re
from pathlib import Path
from zipfile import ZipFile, ZipInfo, ZIP_DEFLATED

BASE = Path(__file__).resolve().parents[1]
FILES = """
LICENSE NOTICE.md docs/LICENCA_CENTAVENTO.txt docs/FONTE_ANDROID.md
docs/exemplos/demonstracao-centavento.csv server/web_fixture.json
scripts/build-play.ps1 scripts/fonte_android.py scripts/auditar_sdks.py scripts/sign-play.ps1 scripts/play_flutter_symbols.py
app/pubspec.yaml app/pubspec.lock app/analysis_options.yaml app/.metadata
app/android/build.gradle app/android/settings.gradle app/android/gradle.properties
app/android/app/build.gradle app/android/app/proguard-rules.pro
app/android/gradlew app/android/gradlew.bat app/android/gradle/wrapper/gradle-wrapper.jar
app/android/gradle/wrapper/gradle-wrapper.properties
play-verifier/main.py play-verifier/sales.py play-verifier/test_main.py play-verifier/requirements.txt
play-verifier/Dockerfile play-verifier/.dockerignore play-verifier/.gcloudignore play-verifier/catalog.py play-verifier/test_catalog.py
play-verifier/compose.play.yaml scripts/avisos_billing.py scripts/Android-Billing.csv
docs/CLOUDFLARE.md play-worker/src/index.mjs play-worker/src/play.mjs play-worker/src/auth.mjs
play-worker/src/security.mjs play-worker/migrations/0001_inicial.sql play-worker/migrations/0002_renovacao.sql
play-worker/wrangler.example.jsonc play-worker/wrangler.production.example.jsonc
play-worker/test.mjs play-worker/package.json play-worker/package-lock.json play-worker/.gitignore
""".split()
TREES = """
app/lib app/packages app/android/app/src app/test app/drift_schemas app/tool
app/assets/branding app/assets/static app/assets/translations
""".split()
SKIP = {'.git', '.dart_tool', '.gradle', '.idea', '.kotlin', 'build', 'node_modules',
        '__pycache__', '.symlinks', 'GeneratedPluginRegistrant.java', '.DS_Store'}
SENSITIVE = {'.keystore', '.jks', '.p12', '.pem', '.db', '.sqlite', '.sqlite3',
             '.apk', '.aab', '.zip', '.bak', '.key', '.csv', '.log', '.kdbx'}
SECRET = re.compile(rb'-----BEGIN (?:[A-Z0-9 ]+ )?PRIVATE KEY-----|AIza[\w-]{35}|'
                    rb'gh[pousr]_[A-Za-z0-9]{36}|(?m:^\s*(?:storePassword|keyPassword)\s*=)')

def collect():
    files = {BASE / name for name in FILES}
    for tree in TREES:
        if not (BASE / tree).is_dir():
            raise FileNotFoundError(tree)
        files.update(p for p in (BASE / tree).rglob('*') if p.is_file())
    for pattern in ('app/assets/fonts/*.ttf', 'app/assets/fonts/*-OFL.txt', 'app/assets/legal/*.txt'):
        files.update(BASE.glob(pattern))
    for path in sorted(files, key=lambda p: p.as_posix()):
        relative = path.relative_to(BASE)
        if SKIP.intersection(relative.parts) or 'flutter_charset_detector_android' in relative.parts:
            continue
        if (path.resolve() != path or (path.suffix.lower() in SENSITIVE and
                relative.as_posix() not in {'app/assets/translations/translations.csv',
                                             'scripts/Android-Billing.csv', 'docs/exemplos/demonstracao-centavento.csv'}) or
                path.name.lower().startswith('.env') or path.name.lower() in {
                    'local.properties', 'key.properties', 'google-services.json',
                    'credentials.json', 'service-account.json'}):
            raise ValueError(f'Confira este arquivo antes de distribuir: {relative}')
        data = path.read_bytes()
        if SECRET.search(data):
            raise ValueError(f'Possível segredo em {relative}')
        yield relative.as_posix(), data

def add(archive, name, data):
    item = ZipInfo('Centavento/' + name)
    item.create_system = 3
    item.external_attr = (0o100755 if name.endswith('/gradlew') else 0o100644) << 16
    archive.writestr(item, data, compress_type=ZIP_DEFLATED, compresslevel=9)

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument('output', type=Path)
    parser.add_argument('version')
    parser.add_argument('code', type=int)
    parser.add_argument('defines', nargs='+')
    args = parser.parse_args()
    allowed = {'CENTAVENTO_PLAY', 'CENTAVENTO_SOURCE', 'CENTAVENTO_PREVIEW',
               'CENTAVENTO_BILLING', 'CENTAVENTO_LICENSE_TEST', 'PLAY_VERIFIER_URL', 'PLAY_PRIVACY_URL', 'PLAY_SOURCE_URL'}
    config = dict(item.split('=', 1) for item in args.defines)
    if not config.keys() <= allowed or config.get('CENTAVENTO_PLAY') != 'true':
        raise ValueError('Configuração pública inválida')
    manifest = dict(version=args.version, versionCode=args.code, dartDefines=config)
    payload = (json.dumps(manifest, sort_keys=True, indent=2) + '\n').encode()
    if SECRET.search(payload):
        raise ValueError('Verifique as configurações públicas')
    from uuid import uuid4
    tmp = args.output.with_suffix('.' + uuid4().hex + '.tmp')
    try:
        with ZipFile(tmp, 'x') as archive:
            for name, data in collect():
                add(archive, name, data)
            add(archive, 'COMPILACAO.json', payload)
        tmp.replace(args.output)
    finally:
        tmp.unlink(missing_ok=True)
    print('Fonte SHA-256', hashlib.sha256(args.output.read_bytes()).hexdigest())

if __name__ == '__main__':
    main()
