# Failure injection against the real public metadata. Run only while the
# coordinator has granted exclusive ownership of app.json5/module.json5.
param([string]$OutputDirectory = '')
$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
if (-not $OutputDirectory) { $OutputDirectory = Join-Path $repo 'build/note-audit' }
$output = [IO.Path]::GetFullPath((Join-Path $OutputDirectory ('failure-injection-' + [Guid]::NewGuid().ToString('N'))))
if (-not $output.StartsWith((Join-Path $repo 'build') + [IO.Path]::DirectorySeparatorChar,
        [StringComparison]::OrdinalIgnoreCase)) { throw 'Failure-injection output must remain under this repository build directory.' }
[IO.Directory]::CreateDirectory($output) | Out-Null
$manifest = Join-Path $output 'manifest.json'
& python (Join-Path $PSScriptRoot 'collect_note_device_audit.py') manifest --root $repo --output $manifest
if ($LASTEXITCODE -ne 0) { throw 'Unable to freeze the failure-injection manifest.' }
$fakeHvigor = Join-Path $output 'fail-hvigor.cmd'
[IO.File]::WriteAllText($fakeHvigor, "@echo FAKE_HVIGOR_REACHED`r`n@exit /b 17`r`n", [Text.ASCIIEncoding]::new())
$profileMetadata = 'ohos/build-profile.json5'
$metadata = @('ohos/AppScope/app.json5', 'ohos/entry/src/main/module.json5', $profileMetadata)
$flutterSdk = $env:QFLI_FLUTTER_SDK
if ([string]::IsNullOrWhiteSpace($flutterSdk)) { throw 'QFLI_FLUTTER_SDK is required for failure injection.' }
$flutter = Get-Content -Raw -LiteralPath (Join-Path $flutterSdk 'bin/cache/flutter.version.json') | ConvertFrom-Json
$noteHead = (& git -C $repo rev-parse HEAD).Trim()
$coreHead = (& git -C (Join-Path $repo '../qflistudio-core') rev-parse HEAD).Trim()
$scenarios = @(
    @{ Name = 'hvigor'; Version = $flutter.frameworkVersion; Error = 'Audit PackageHap failed*'; CompilerReached = $true },
    @{ Name = 'preflight'; Version = 'invalid-failure-injection'; Error = 'Flutter/engine identity differs*'; CompilerReached = $false },
    @{ Name = 'manifest-digest'; Version = $flutter.frameworkVersion; Error = 'Audit manifest digest differs*'; CompilerReached = $false }
)
foreach ($scenario in $scenarios) {
    $runOutput = Join-Path $output $scenario.Name
    [IO.Directory]::CreateDirectory($runOutput) | Out-Null
    # Even preflight failures must invalidate a prior active success record.
    [IO.File]::WriteAllText((Join-Path $runOutput 'build.json'), '{"staleSuccess":true}', [Text.UTF8Encoding]::new($false))
    $before = @{}
    foreach ($relative in $metadata) {
        $path = Join-Path $repo $relative
        $info = Get-Item -LiteralPath $path
        $before[$relative] = [PSCustomObject]@{
            Creation = $info.CreationTimeUtc; LastWrite = $info.LastWriteTimeUtc
            LastAccess = $info.LastAccessTimeUtc; Attributes = $info.Attributes
            Bytes = $null; Sha256 = $null
        }
        if ($relative -eq $profileMetadata) {
            $before[$relative].Sha256 = (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash
        } else {
            $before[$relative].Bytes = [IO.File]::ReadAllBytes($path)
        }
        [IO.File]::SetLastAccessTimeUtc($path, $before[$relative].LastAccess)
    }
    $parameters = @{
        BuildRevision = "$noteHead-failure-injection"; CoreRevision = $coreHead
        SourceManifestPath = $manifest; ManifestSha256 = (Get-FileHash -LiteralPath $manifest -Algorithm SHA256).Hash
        FlutterVersion = $scenario.Version; EngineRevision = $flutter.engineRevision
        OutputDirectory = $runOutput; Hvigor = $fakeHvigor
    }
    if ($scenario.Name -eq 'manifest-digest') { $parameters.ManifestSha256 = '0' * 64 }
    $failedAsExpected = $false
    try {
        & (Join-Path $PSScriptRoot 'build_note_audit.ps1') @parameters
    } catch {
        if ($_.Exception.Message -notlike $scenario.Error) { throw }
        $failedAsExpected = $true
    }
    if (-not $failedAsExpected) { throw "Expected $($scenario.Name) failure was not observed." }
    foreach ($relative in $metadata) {
        $path = Join-Path $repo $relative
        $info = Get-Item -LiteralPath $path
        $actualMetadata = @{
            Creation = $info.CreationTimeUtc; LastWrite = $info.LastWriteTimeUtc
            LastAccess = $info.LastAccessTimeUtc; Attributes = $info.Attributes
        }
        if ($relative -eq $profileMetadata) {
            $contentUnchanged = (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash -ceq $before[$relative].Sha256
        } else {
            $afterBytes = [IO.File]::ReadAllBytes($path)
            $contentUnchanged = [Convert]::ToBase64String($afterBytes) -ceq [Convert]::ToBase64String($before[$relative].Bytes)
        }
        if (-not $contentUnchanged) {
            throw "Failure injection changed metadata bytes: $relative"
        }
        [IO.File]::SetLastAccessTimeUtc($path, $actualMetadata.LastAccess)
        foreach ($property in @('Creation', 'LastWrite', 'LastAccess', 'Attributes')) {
            if ($actualMetadata[$property] -ne $before[$relative].$property) {
                throw "Failure injection changed $property metadata: $relative"
            }
        }
    }
    $lock = [IO.File]::Open((Join-Path $repo 'build/.note-audit.lock'), [IO.FileMode]::OpenOrCreate,
        [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
    $lock.Dispose()
    if (Test-Path -LiteralPath (Join-Path $runOutput 'build.json')) { throw 'Failed build retained a successful record.' }
    $buildLog = Join-Path $runOutput 'build.log'
    $compilerReached = (Test-Path -LiteralPath $buildLog) -and ((Get-Content -Raw -LiteralPath $buildLog) -match 'FAKE_HVIGOR_REACHED')
    if ($compilerReached -ne $scenario.CompilerReached) { throw 'Failure occurred at the wrong injection boundary.' }
}
$result = [ordered]@{
    status = 'PASS'; scenarios = @('hvigor-exit17', 'preflight-sdk-mismatch', 'manifest-digest-mismatch'); exactBytesRestored = $true
    exactTimestampsAndAttributesRestored = $true; productionSigningProfileUnchanged = $true
    osLockReleased = $true; staleSuccessInvalidated = $true; successfulBuildRecordPublished = $false
    deviceExecuted = $false; checkedAt = [DateTime]::UtcNow.ToString('o')
}
[IO.File]::WriteAllText((Join-Path $output 'result.json'), ($result | ConvertTo-Json), [Text.UTF8Encoding]::new($false))
Write-Output 'PASS: Hvigor and preflight failures restored exact metadata; signing unchanged; locks released; stale success invalidated.'
exit 0
