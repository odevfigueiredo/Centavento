[CmdletBinding(DefaultParameterSetName='Signed')]
param(
    [Parameter(Mandatory, ParameterSetName='Preview')][switch]$Preview,
    [Parameter(ParameterSetName='Signed')][switch]$Billing,
    [Parameter(ParameterSetName='Signed')][switch]$LicenseTest,
    [Parameter(ParameterSetName='Signed')][switch]$SourceOnly,
    [Parameter(Mandatory, ParameterSetName='Signed')][uri]$VerifierUrl,
    [Parameter(Mandatory, ParameterSetName='Signed')][uri]$PrivacyUrl,
    [Parameter(Mandatory, ParameterSetName='Signed')][uri]$SourceUrl,
    [Parameter(ParameterSetName='Signed')][string]$UploadKey,
    [Parameter(ParameterSetName='Signed')][switch]$WindowsUploadKey,
    [Parameter(ParameterSetName='Signed')][string]$KeyAlias = 'centavento-upload',
    [switch]$Offline,
    [ValidateRange(1,2100000000)][int]$VersionCode = 18,
    [ValidatePattern('^\d+\.\d+(\.\d+)?$')][string]$Version = '1.0'
)
$ErrorActionPreference = 'Stop'
if ($LicenseTest -and !$Billing) { throw 'Teste de licença exige a variante Billing.' }
. (Join-Path $PSScriptRoot 'sign-play.ps1')
if ($WindowsUploadKey) {
    if (!$IsWindows -or $UploadKey) { throw 'Use somente uma forma de assinatura no Windows.' }
    $UploadKey=Join-Path $env:LOCALAPPDATA 'FigueiredoMotion/CentaventoPlay/centavento-upload.p12'
}
$project = Split-Path $PSScriptRoot -Parent
$destination = Join-Path $project 'dist/play'
$label = "Centavento-Play-$Version-$VersionCode"
$flags = @('--dart-define=CENTAVENTO_PLAY=true')
if ($Preview) {
    $label += '-PREVIA-SEM-ASSINATURA'
    $flags += '--dart-define=CENTAVENTO_PREVIEW=true'
} else {
    foreach ($url in @($VerifierUrl, $PrivacyUrl, $SourceUrl)) {
        if (!$url.IsAbsoluteUri -or $url.Scheme -ne 'https' -or $url.IsLoopback -or $url.Query -or
            $url.Fragment -or $url.UserInfo -or $url.Host -match '(^|\.)(example\.(com|org|net)|invalid|localhost)$') {
            throw 'Use endereços HTTPS públicos sem parâmetros ou credenciais.'
        }
    }
    if ($VerifierUrl.AbsolutePath -ne '/verify' -or $SourceUrl -eq $PrivacyUrl) { throw 'Confira os três endereços.' }
    if ($Billing) {
        $flags += '--dart-define=CENTAVENTO_BILLING=true'
        $label += '-Billing'
        if ($LicenseTest) {
            $label += '-Interno'
            $flags += '--dart-define=CENTAVENTO_LICENSE_TEST=true'
        }
        Write-Warning 'Distribua com Billing somente depois de resolver os termos dos SDKs proprietários.'
    }
}
$testFlags = @($flags)
if (!$Preview) {
    $flags += @("--dart-define=PLAY_VERIFIER_URL=$($VerifierUrl.AbsoluteUri)",
        "--dart-define=PLAY_PRIVACY_URL=$($PrivacyUrl.AbsoluteUri)",
        "--dart-define=PLAY_SOURCE_URL=$($SourceUrl.AbsoluteUri)")
}
$terms = foreach ($part in 'docs/LICENCA_CENTAVENTO.txt','NOTICE.md','LICENSE') {
    [IO.File]::ReadAllText((Join-Path $project $part)).Replace([string][char]13,'').TrimEnd()
}
$asset = Join-Path $project 'app/assets/legal/Centavento.txt'
if ([IO.File]::ReadAllText($asset).Replace([string][char]13,'').TrimEnd() -cne ($terms -join ([string][char]10+[char]10))) {
    throw 'Sincronize os termos e a licença.'
}
$oldFlag = $env:FLUTTER_WINDOWS
Push-Location (Join-Path $project 'app')
try {
    $env:FLUTTER_WINDOWS = 'false'
    $pub = @('pub','get')
    if ($Offline) { $pub += '--offline' }
    flutter --no-version-check @pub
    if ($LASTEXITCODE) { throw 'Dependências incompletas.' }
    flutter --no-version-check test --no-pub @testFlags test/plus_offline_test.dart test/play_access_test.dart test/play_limits_test.dart test/play_style_test.dart test/first_run_tour_test.dart test/purchase_impact_test.dart test/drive_backup_android_test.dart test/smart_sync_ui_test.dart test/centavento_guide_test.dart test/category_pie_card_test.dart test/centavento_widgets_test.dart test/widget_studio_test.dart
    if ($LASTEXITCODE) { throw 'Falha nos testes da edição.' }
    # Exercise locked charts with the preview harness only. Never pass preview to a signed build.
    flutter --no-version-check test --no-pub --dart-define=CENTAVENTO_PLAY=true --dart-define=CENTAVENTO_PREVIEW=true test/centavento_custom_dashboard_chart_test.dart test/widget_studio_test.dart
    if ($LASTEXITCODE) { throw 'Falha nos testes dos gráficos ou widgets Plus.' }
    $null = New-Item -ItemType Directory -Path $destination -Force
    $outputPath = Join-Path $destination "$label.aab"
    $sourcePath = Join-Path $destination "$label-fonte.zip"
    if (!$Preview -and (Test-Path $outputPath)) { throw 'A versão existe. Confira o código da versão.' }
    if (Test-Path 'assets/legal/Centavento-fonte.zip') { throw 'Verifique o antigo ZIP em assets/legal.' }
    $defines = @($flags | ForEach-Object { $_.Substring(14) })
    python (Join-Path $PSScriptRoot 'fonte_android.py') $sourcePath $Version $VersionCode @defines
    if ($LASTEXITCODE) { throw 'Falha ao gerar o código correspondente.' }
    if ($SourceOnly) { Get-FileHash $sourcePath; return }
    if (!$Preview) {
        if (!$UploadKey -or $KeyAlias -match '^(androiddebugkey|-)' -or [string]::IsNullOrWhiteSpace($KeyAlias)) { throw 'Informe sua chave de upload e alias.' }
        $keyPath = (Resolve-Path -LiteralPath $UploadKey).Path
        $null = Get-Command jarsigner -ErrorAction Stop
        $health = Invoke-RestMethod -Uri ([uri]::new($VerifierUrl,'/health')) -TimeoutSec 25 -MaximumRedirection 0
        if ($health.status -ne 'ok' -or ($Billing -and !$health.billing)) { throw 'Confira o serviço de validação.' }
        if ($Billing -and ($health.package -cne 'br.com.figueiredomotion.centavento' -or
                $health.billing -isnot [bool] -or $health.testPurchases -isnot [bool] -or
                $health.testPurchases -ne $LicenseTest.IsPresent)) {
            throw 'Pacote ou servidor incompatível com o modo de cobrança. Confira /health e separe o teste de licença da produção.'
        }
        $web = [Net.Http.HttpClient]::new()
        try {
            foreach ($url in @($PrivacyUrl,$SourceUrl)) {
                $response = $web.GetAsync($url).GetAwaiter().GetResult()
                if ([int]$response.StatusCode -ne 200 -or $response.RequestMessage.RequestUri.Scheme -ne 'https') { throw 'Link público indisponível.' }
                if ($url -eq $SourceUrl) {
                    $stream = $response.Content.ReadAsStreamAsync().GetAwaiter().GetResult()
                    $hash = (Get-FileHash -InputStream $stream -Algorithm SHA256).Hash
                    if ($hash -ne (Get-FileHash $sourcePath).Hash) { throw 'O ZIP público diverge do código local.' }
                }
                $response.Dispose()
            }
        } finally { $web.Dispose() }
    }
    flutter --no-version-check build appbundle --release --no-pub --target-platform android-arm64,android-x64 "--build-name=$Version" "--build-number=$VersionCode" @flags
    if ($LASTEXITCODE) { throw 'Erro na compilação.' }
    $bundle = (Resolve-Path 'build/app/outputs/bundle/release/app-release.aab').Path
    if ($Preview) {
        Copy-Item -LiteralPath $bundle -Destination $outputPath -Force
        Write-Warning 'Prévia sem compras. Não envie ao Play Console.'
    } else {
        Invoke-CentaventoUploadSignature -UploadKey $keyPath -Alias $KeyAlias -Bundle $bundle -SignedBundle $outputPath -WindowsUploadKey:$WindowsUploadKey
    }
    Get-FileHash -LiteralPath @($outputPath,$sourcePath) -Algorithm SHA256 | Format-List
} finally {
    $env:FLUTTER_WINDOWS = $oldFlag
    Pop-Location
}
