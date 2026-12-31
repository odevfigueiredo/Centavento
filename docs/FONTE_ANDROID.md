# Centavento 1.0 • código correspondente

Centavento, Figueiredo Motion, 26/12/2026. O código completo dos recursos Grátis e Plus, as extensões locais, os scripts, testes, avisos e o servidor de validação estão no ZIP da edição Android. Consulte LICENSE e NOTICE.md. Use o arquivo COMPILACAO.json da raiz para identificar a variante efetivamente distribuída.

## Ferramentas

Use Flutter 3.24.5, Dart 3.5.4, JDK 17, Android SDK 34, 35 e 36, Build Tools 35.0.0, PowerShell 7 e Python 3.12. O wrapper usa Gradle 8.11.1. Configure JAVA_HOME, ANDROID_HOME e PATH. Confira as versões com `flutter doctor -v`. No Windows, para testes Drift, coloque o sqlite3.dll oficial de 64 bits no PATH. Extraia em caminho curto. Em sistemas com suporte a desktop ativado o Flutter pode precisar de permissão para links simbólicos. O primeiro build usa a internet para pacotes do Pub, Google Maven, Gradle e Maven Central.

## Recompilação

No repositório unificado, a branch `main` usa os novos endereços de privacidade e das fontes. Para reproduzir uma edição anterior à mudança, use o código e o `COMPILACAO.json` originais do [ZIP daquela versão](https://odevfigueiredo.github.io/Centavento/fontes.html).

1. Abra PowerShell na pasta Centavento extraída do ZIP. Entre em app, rode `flutter pub get` e `flutter test --no-pub`, depois volte à raiz. Os testes de extratos privados são opcionais.
2. Para gerar uma nova prévia isolada com seletor de planos, execute `./scripts/build-play.ps1 -Preview`. O código padrão desta edição é 18, com nome 1.0. Para recompilar um pacote anterior, use os parâmetros de COMPILACAO.json. A pasta dist/play recebe um AAB sem assinatura e o ZIP da fonte como arquivos separados.
3. Para reproduzir os parâmetros do binário recebido, execute o bloco abaixo após resolver as dependências. Use sua própria configuração e sua própria chave para distribuir qualquer versão modificada. A integração opcional de cobrança requer avaliar os termos dos SDKs antes de distribuir.

```powershell
$c = Get-Content COMPILACAO.json -Raw | ConvertFrom-Json
$defines = @($c.dartDefines.psobject.Properties | ForEach-Object { "$($_.Name)=$($_.Value)" })
$flags = @($defines | ForEach-Object { "--dart-define=$_" })
python scripts/fonte_android.py fonte-regenerada.zip $c.version $c.versionCode @defines
if ($LASTEXITCODE) { throw 'Confira a geração das fontes.' }
Push-Location app
try {
    flutter build appbundle --release --no-pub --target-platform android-arm64,android-x64 "--build-name=$($c.version)" "--build-number=$($c.versionCode)" @flags
    if ($LASTEXITCODE) { throw 'Falha de compilação.' }
} finally { Pop-Location }
```

O arquivo app/build/app/outputs/bundle/release/app-release.aab deve ser assinado para instalação. Use o bundletool com sua chave de testes para gerar e instalar APKs no seu aparelho ou emulador. A edição comunitária local pode ser executada com `flutter run` na pasta app, sem os parâmetros de loja. As sessões do servidor permanecem independentes. Quem recompila pode mudar as limitações locais nos termos da GPLv3.

Os arquivos publicados não incluem configurações privadas, chaves, dados dos usuários ou repositório Git. Os dados CSV e JSON que acompanham os testes são exemplos fictícios. As versões externas constam de app/pubspec.lock e dos arquivos Gradle. Não há garantia de igualdade binária entre máquinas.
    
## Serviços e avisos

As edições internas 17 e 18 usam o serviço da pasta play-worker. Consulte [CLOUDFLARE.md](CLOUDFLARE.md) para executar seus testes sem conta externa. O serviço em Python é uma alternativa independente. Ao recompilar com Google Play Billing, confira as versões em scripts/Android-Billing.csv. Com os pacotes no cache do Gradle, rode `python scripts/avisos_billing.py` para gerar os avisos que aparecem nas licenças do app. O arquivo reúne as atribuições dos 13 componentes adicionais e agrupa os textos idênticos. A presença desses avisos não resolve por si só a compatibilidade das licenças.

## Redistribuição

Mantenha os créditos, as licenças e os avisos de modificação datados. Atualize a cópia interna app/assets/legal/Centavento.txt concatenando docs/LICENCA_CENTAVENTO.txt, NOTICE.md e LICENSE com uma linha vazia entre textos. Disponibilize gratuitamente a fonte correspondente a cada binário, inclusive os recursos pagos e os scripts, com acesso claro no local de distribuição. O script de produção verifica a igualdade SHA-256 entre o ZIP local e a URL pública antes da assinatura. Não inclua dados privados nos arquivos de desenvolvimento.
