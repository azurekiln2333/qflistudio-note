param(
    [Parameter(Mandatory = $true)][string]$DeviceUdidFile,
    [string]$BuildDirectory = '',
    [string]$Sdk = '',
    [string]$Jdk = ''
)
$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
if ([string]::IsNullOrWhiteSpace($Sdk)) { $Sdk = $env:QFLI_OHOS_SDK }
if ([string]::IsNullOrWhiteSpace($Jdk)) { $Jdk = $env:QFLI_JDK }
if ([string]::IsNullOrEmpty($BuildDirectory)) { $BuildDirectory = Join-Path $repo 'build/note-audit/ohos-x64' }
$output = (Resolve-Path -LiteralPath $BuildDirectory).Path
$buildRoot = (Join-Path $repo 'build') + [IO.Path]::DirectorySeparatorChar
if (-not $output.StartsWith($buildRoot, [StringComparison]::OrdinalIgnoreCase)) { throw 'Expected ignored Note build output.' }
$bundle = 'com.azurekiln.qfli.note.audit'
$lock = [IO.File]::Open((Join-Path $repo 'build/.note-audit.lock'), [IO.FileMode]::OpenOrCreate,
    [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
try {
    # A failed retry must not retain an older signed inspection or signing scope.
    # Keep the unsigned build provenance so the caller can retry without rebuilding.
    $inspection = [PSCustomObject]@{
        status = 'FAIL'; checkedAt = [DateTimeOffset]::UtcNow.ToString('o')
        scope = 'static isolated Note audit HAP'; deviceExecuted = $false; installationAccepted = $false
        error = 'Signing attempt has not completed; fresh signed inspection is required.'
    }
    $invalidationErrors = [Collections.Generic.List[string]]::new()
    try {
        [IO.File]::WriteAllText((Join-Path $output 'inspection.json'),
            ($inspection | ConvertTo-Json -Depth 8), [Text.UTF8Encoding]::new($false))
    } catch {
        $invalidationErrors.Add("inspection.json: $($_.Exception.Message)")
    }
    $unsigned = Join-Path $output 'note-audit-unsigned.hap'
    $recordPath = Join-Path $output 'build.json'
    try {
        $build = Get-Content -Raw -LiteralPath $recordPath | ConvertFrom-Json -NoEnumerate
        # JSON scalars also satisfy -is [PSCustomObject]; require the exact object type.
        if ($null -eq $build -or $build -is [Array] -or
            $build.GetType().FullName -ne 'System.Management.Automation.PSCustomObject') {
            throw 'Expected an audit build record object.'
        }
        foreach ($flag in @('signed', 'signatureVerified', 'deviceTrustVerified', 'deviceExecuted',
                'installationAccepted', 'accepted')) {
            $build | Add-Member -NotePropertyName $flag -NotePropertyValue $false -Force
        }
        foreach ($field in @('signedSha256', 'signedArtifact', 'signingIdentity', 'signingDeviceCount', 'deviceUdidSha256')) {
            $build.PSObject.Properties.Remove($field)
        }
        [IO.File]::WriteAllText($recordPath, ($build | ConvertTo-Json -Depth 8), [Text.UTF8Encoding]::new($false))
    } catch {
        $invalidationErrors.Add("build.json: $($_.Exception.Message)")
    }
    if ($invalidationErrors.Count -ne 0) {
        throw "Unable to revoke prior signing state: $($invalidationErrors -join ' | ')"
    }
    $udidPath = (Resolve-Path -LiteralPath $DeviceUdidFile).Path
    if (-not $udidPath.StartsWith($buildRoot, [StringComparison]::OrdinalIgnoreCase)) {
        throw 'Keep the device identity file inside ignored Note build output.'
    }
    $deviceUdid = [IO.File]::ReadAllText($udidPath).Trim()
    if ($deviceUdid -notmatch '^[A-Fa-f0-9]{32,128}$') { throw 'Device identity file must contain a single hexadecimal UDID.' }
    if ($build.bundleName -ne $bundle -or $build.target -ne 'tool/note_device_audit_main.dart') {
        throw 'Only the isolated Note audit entrypoint may use the public SDK test identity.'
    }
    if (-not $build.metadataRestored -or -not $build.productionSigningProfileUnchanged) {
        throw 'Build did not confirm production metadata restoration.'
    }
    if ($build.unsignedSha256 -ne (Get-FileHash -LiteralPath $unsigned -Algorithm SHA256).Hash) { throw 'Unsigned audit HAP changed.' }
    if ([string]::IsNullOrWhiteSpace($Sdk)) { throw 'Sdk is required. Pass -Sdk explicitly or set QFLI_OHOS_SDK.' }
    if ([string]::IsNullOrWhiteSpace($Jdk)) { throw 'Jdk is required. Pass -Jdk explicitly or set QFLI_JDK.' }
    & python (Join-Path $PSScriptRoot 'inspect_note_audit.py') --build-directory $output --unsigned --sdk $Sdk --jdk $Jdk
    if ($LASTEXITCODE -ne 0) { throw 'Static unsigned audit inspection failed; the HAP was not signed.' }
    if (-not (Test-Path -LiteralPath $Sdk)) { throw "OHOS SDK root does not exist: $Sdk" }
    if (-not (Test-Path -LiteralPath $Jdk)) { throw "JDK root does not exist: $Jdk" }
    $lib = Join-Path $Sdk 'toolchains/lib'
    $java = Join-Path $Jdk 'bin/java.exe'
    $keytool = Join-Path $Jdk 'bin/keytool.exe'
    $store = Join-Path $lib 'OpenHarmony.p12'
    $jar = Join-Path $lib 'hap-sign-tool.jar'
    # This identity and password are the publicly documented SDK test fixture.
    # No production/sibling identity or private key is read, copied or exported.
    $profile = Get-Content -Raw -LiteralPath (Join-Path $lib 'UnsgnedDebugProfileTemplate.json') | ConvertFrom-Json
    $profile.uuid = [Guid]::NewGuid().ToString()
    $profile.validity.'not-before' = [DateTimeOffset]::UtcNow.AddMinutes(-10).ToUnixTimeSeconds()
    $profile.validity.'not-after' = [DateTimeOffset]::UtcNow.AddDays(30).ToUnixTimeSeconds()
    $profile.'bundle-info'.'bundle-name' = $bundle
    $profile.'debug-info'.'device-ids' = @($deviceUdid)
    $profilePath = Join-Path $output 'audit-profile.json'
    [IO.File]::WriteAllText($profilePath, ($profile | ConvertTo-Json -Depth 12), [Text.UTF8Encoding]::new($false))
    $chain = $profile.'bundle-info'.'development-certificate'
    if ($chain -notmatch '-----BEGIN CERTIFICATE-----') { throw 'SDK template lacks its public application certificate.' }
    $chain += "`n"
    foreach ($alias in 'openharmony application ca', 'openharmony application root ca') {
        $certificate = & $keytool -exportcert -rfc -alias $alias -keystore $store -storepass 123456 2>$null
        if ($LASTEXITCODE -ne 0) { throw 'Unable to export the public SDK CA certificate.' }
        $chain += ($certificate -join "`n") + "`n"
    }
    $chainPath = Join-Path $output 'sdk-app-chain.pem'
    [IO.File]::WriteAllText($chainPath, $chain, [Text.UTF8Encoding]::new($false))
    $signedProfile = Join-Path $output 'audit-profile.p7b'
    & $java -jar $jar sign-profile -mode localSign -keyAlias 'openharmony application profile debug' `
        -keyPwd 123456 -profileCertFile (Join-Path $lib 'OpenHarmonyProfileDebug.pem') `
        -inFile $profilePath -signAlg SHA256withECDSA -keystoreFile $store -keystorePwd 123456 -outFile $signedProfile `
        *> (Join-Path $output 'sign-profile.log')
    if ($LASTEXITCODE -ne 0) { throw 'Audit profile signing failed; inspect sign-profile.log.' }
    $signed = Join-Path $output 'note-audit-signed.hap'
    & $java -jar $jar sign-app -mode localSign -keyAlias 'openharmony application release' `
        -keyPwd 123456 -appCertFile $chainPath -profileFile $signedProfile -inFile $unsigned `
        -signAlg SHA256withECDSA -keystoreFile $store -keystorePwd 123456 -outFile $signed -compatibleVersion 18 `
        *> (Join-Path $output 'sign-app.log')
    if ($LASTEXITCODE -ne 0) { throw 'Audit HAP signing failed; inspect sign-app.log.' }
    & $java -jar $jar verify-app -inFile $signed -outCertChain (Join-Path $output 'verified-chain.cer') `
        -outProfile (Join-Path $output 'verified-profile.p7b') *> (Join-Path $output 'verify-app.log')
    if ($LASTEXITCODE -ne 0) { throw 'SDK audit HAP signature verification failed.' }
    & $java -jar $jar verify-profile -inFile (Join-Path $output 'verified-profile.p7b') `
        -outFile (Join-Path $output 'verified-profile.json') *> (Join-Path $output 'verify-profile.log')
    if ($LASTEXITCODE -ne 0) { throw 'SDK audit profile verification failed.' }
    $verified = Get-Content -Raw -LiteralPath (Join-Path $output 'verified-profile.json') | ConvertFrom-Json
    if ($verified.verifiedPassed -ne $true -or
        $verified.content.'bundle-info'.'bundle-name' -ne $bundle -or
        $verified.content.type -ne 'debug' -or
        $verified.content.'bundle-info'.apl -ne 'normal' -or
        $verified.content.'debug-info'.'device-id-type' -ne 'udid' -or
        @($verified.content.'debug-info'.'device-ids').Count -ne 1 -or
        $verified.content.'debug-info'.'device-ids'[0] -ne $deviceUdid) {
        throw 'Signed SDK profile does not match the exact Note audit bundle/device scope.'
    }
    $build | Add-Member -NotePropertyName signed -NotePropertyValue $true -Force
    $build | Add-Member -NotePropertyName signatureVerified -NotePropertyValue $true -Force
    $build | Add-Member -NotePropertyName signedSha256 -NotePropertyValue (Get-FileHash -LiteralPath $signed -Algorithm SHA256).Hash.ToLowerInvariant() -Force
    $build | Add-Member -NotePropertyName signedArtifact -NotePropertyValue ([PSCustomObject]@{
        path = $signed; sha256 = (Get-FileHash -LiteralPath $signed -Algorithm SHA256).Hash.ToLowerInvariant()
    }) -Force
    $build | Add-Member -NotePropertyName signingIdentity -NotePropertyValue 'OpenHarmony SDK public test identity' -Force
    $build | Add-Member -NotePropertyName signingDeviceCount -NotePropertyValue 1 -Force
    $udidAlgorithm = [Security.Cryptography.SHA256]::Create()
    try {
        $udidHash = ([BitConverter]::ToString($udidAlgorithm.ComputeHash([Text.Encoding]::UTF8.GetBytes($deviceUdid)))).Replace('-', '').ToLowerInvariant()
    } finally { $udidAlgorithm.Dispose() }
    $build | Add-Member -NotePropertyName deviceUdidSha256 -NotePropertyValue $udidHash -Force
    $build | Add-Member -NotePropertyName deviceTrustVerified -NotePropertyValue $false -Force
    [IO.File]::WriteAllText($recordPath, ($build | ConvertTo-Json -Depth 8), [Text.UTF8Encoding]::new($false))
    Write-Output "Signed isolated Note audit HAP: $signed"
    Write-Output 'SDK signature/profile verification succeeded; installation acceptance and execution remain unverified.'
} finally {
    $deviceUdid = $null
    $lock.Dispose()
}
