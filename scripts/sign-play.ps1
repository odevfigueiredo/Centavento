function Invoke-CentaventoUploadSignature {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)][string]$UploadKey,
        [Parameter(Mandatory)][string]$Alias,
        [Parameter(Mandatory)][string]$Bundle,
        [Parameter(Mandatory)][string]$SignedBundle,
        [switch]$WindowsUploadKey
    )
    $ErrorActionPreference='Stop'
    if(Test-Path -LiteralPath $SignedBundle){ throw 'O destino já existe.' }
    $arguments=@('-keystore',$UploadKey,'-signedjar',$SignedBundle,$Bundle,$Alias)
    if ($WindowsUploadKey) {
        $localDir = Join-Path $env:LOCALAPPDATA 'FigueiredoMotion/CentaventoPlay'
        $expected = (Resolve-Path -LiteralPath "$localDir/centavento-upload.p12").Path
        if (!$IsWindows -or $UploadKey -ne $expected -or $Alias -cne 'centavento-upload') {
            throw 'Confira a chave de upload do Centavento neste computador.'
        }
        $java = Join-Path $env:JAVA_HOME 'bin/jarsigner.exe'
        $protected = [IO.File]::ReadAllText("$localDir/upload.dpapi") | ConvertTo-SecureString
        try {
            $start = [Diagnostics.ProcessStartInfo]::new()
            $start.FileName=$java
            $start.UseShellExecute=$false
            $start.CreateNoWindow=$true
            $start.Environment['CENTAVENTO_UPLOAD_PASSWORD']=[Net.NetworkCredential]::new('', $protected).Password
            foreach ($item in (@('-storepass:env','CENTAVENTO_UPLOAD_PASSWORD')+$arguments)) {
                $start.ArgumentList.Add($item)
            }
            $process=[Diagnostics.Process]::Start($start)
            $start.Environment.Remove('CENTAVENTO_UPLOAD_PASSWORD') | Out-Null
            $process.WaitForExit()
            if ($process.ExitCode -ne 0) { throw 'Falha ao assinar o pacote.' }
        } finally {
            $protected.Dispose()
            if ($process) { $process.Dispose() }
        }
    } else {
        jarsigner @arguments
        if ($LASTEXITCODE) { throw 'Falha ao assinar o pacote.' }
    }
    jarsigner -verify $SignedBundle
    if ($LASTEXITCODE) { throw 'Falha ao verificar a assinatura.' }
    if ($WindowsUploadKey) {
        $cert=[Security.Cryptography.X509Certificates.X509Certificate2]::new("$localDir/centavento-upload.cer")
        $sha=$cert.GetCertHashString([Security.Cryptography.HashAlgorithmName]::SHA256)
        $cert.Dispose()
        $printed = & "$env:JAVA_HOME/bin/keytool.exe" '-J-Duser.language=en' -printcert -jarfile $SignedBundle
        if($LASTEXITCODE -or !(($printed -join ' ').Replace(':','').Contains($sha))) {
            throw 'O certificado do pacote não corresponde à chave de upload.'
        }
    }
}
