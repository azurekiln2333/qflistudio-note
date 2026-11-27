param(
    [Parameter(Mandatory = $true)][string]$BuildRevision,
    [Parameter(Mandatory = $true)][string]$CoreRevision,
    [Parameter(Mandatory = $true)][Alias('ManifestPath')][string]$SourceManifestPath,
    [Parameter(Mandatory = $true)][string]$ManifestSha256,
    [Parameter(Mandatory = $true)][string]$FlutterVersion,
    [Parameter(Mandatory = $true)][string]$EngineRevision,
    [ValidateSet('ohos-x64', 'ohos-arm64')][string]$Architecture = 'ohos-x64',
    [string]$OutputDirectory = '',
    [string]$FlutterSdk = '',
    [string]$Hvigor = '',
    [string]$Json5Module = ''
)
$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
if ([string]::IsNullOrWhiteSpace($FlutterSdk)) { $FlutterSdk = $env:QFLI_FLUTTER_SDK }
if ([string]::IsNullOrWhiteSpace($Hvigor)) { $Hvigor = $env:QFLI_HVIGOR }
if ([string]::IsNullOrWhiteSpace($Json5Module)) { $Json5Module = $env:QFLI_JSON5_MODULE }
$target = 'tool/note_device_audit_main.dart'
$bundle = 'com.azurekiln.qfli.note.audit'
if ([string]::IsNullOrEmpty($OutputDirectory)) {
    $OutputDirectory = Join-Path $repo "build/note-audit/$Architecture"
}
$output = [IO.Path]::GetFullPath($OutputDirectory)
if (-not $output.StartsWith((Join-Path $repo 'build') + [IO.Path]::DirectorySeparatorChar,
        [StringComparison]::OrdinalIgnoreCase)) { throw 'Audit output must be inside this repository build directory.' }
[IO.Directory]::CreateDirectory($output) | Out-Null
# A persistent lock file is intentional. Only the operating-system lock denotes
# ownership, so a stale filename after interruption cannot block later builds.
$lockPath = Join-Path $repo 'build/.note-audit.lock'
$lock = [IO.File]::Open($lockPath, [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
$appPath = Join-Path $repo 'ohos/AppScope/app.json5'
$modulePath = Join-Path $repo 'ohos/entry/src/main/module.json5'
$profilePath = Join-Path $repo 'ohos/build-profile.json5'
$snapshots = @()
$locationPushed = $false
$originalJavaOptions = $env:JAVA_TOOL_OPTIONS
$buildSucceeded = $false
$profileHash = $null
$profileAccessTime = $null
$profileAccessRestorable = $false
function Get-Digest([byte[]]$Bytes) {
    $algorithm = [Security.Cryptography.SHA256]::Create()
    try { return ([BitConverter]::ToString($algorithm.ComputeHash($Bytes))).Replace('-', '').ToLowerInvariant() }
    finally { $algorithm.Dispose() }
}
function Assert-SourceInputs($Inputs, [string[]]$SkipPaths = @(), [string]$SourceRoot = $repo) {
    foreach ($inputFile in $Inputs) {
        if ($SkipPaths -contains $inputFile.path) { continue }
        if ((Get-FileHash -LiteralPath (Join-Path $SourceRoot $inputFile.path) -Algorithm SHA256).Hash -ne $inputFile.sha256) {
            throw "Source snapshot differs from audit manifest: $($inputFile.path)"
        }
    }
}
function ConvertTo-StableObject($Value) {
    if ($null -eq $Value) { return $null }
    if ($Value -is [PSCustomObject]) {
        $sorted = [ordered]@{}
        foreach ($property in ($Value.PSObject.Properties | Sort-Object Name)) {
            $sorted[$property.Name] = ConvertTo-StableObject $property.Value
        }
        return $sorted
    }
    if ($Value -is [Array]) {
        return ,@($Value | ForEach-Object { ConvertTo-StableObject $_ })
    }
    return $Value
}
function Assert-BuildEnvironment([string]$Stage) {
    $environmentPath = Join-Path $output "build-environment-$Stage.json"
    $environmentOutput = & python (Join-Path $PSScriptRoot 'collect_note_device_audit.py') environment `
        --root $repo --flutter-sdk $FlutterSdk --output $environmentPath
    if ($LASTEXITCODE -ne 0) { throw 'Actual build dependency/Flutter SDK resolution is invalid.' }
    $actual = Get-Content -Raw -LiteralPath $environmentPath | ConvertFrom-Json
    $expectedJson = ConvertTo-Json -InputObject (ConvertTo-StableObject $sourceManifest.buildEnvironment) -Depth 8 -Compress
    $actualJson = ConvertTo-Json -InputObject (ConvertTo-StableObject $actual) -Depth 8 -Compress
    if ($actualJson -cne $expectedJson) { throw 'Actual build environment differs from the audit manifest.' }
    return $actual
}
try {
    # A failed new attempt must never leave an older success at the active path.
    $recordPath = Join-Path $output 'build.json'
    if (Test-Path -LiteralPath $recordPath) {
        Move-Item -LiteralPath $recordPath -Destination (Join-Path $output 'previous-build.json') -Force
    }
    foreach ($input in @(@{ Name = 'FlutterSdk'; Value = $FlutterSdk; Environment = 'QFLI_FLUTTER_SDK' },
            @{ Name = 'Hvigor'; Value = $Hvigor; Environment = 'QFLI_HVIGOR' },
            @{ Name = 'Json5Module'; Value = $Json5Module; Environment = 'QFLI_JSON5_MODULE' })) {
        if ([string]::IsNullOrWhiteSpace($input.Value)) {
            throw "$($input.Name) is required. Pass -$($input.Name) explicitly or set $($input.Environment)."
        }
    }
    foreach ($value in @($BuildRevision, $CoreRevision, $FlutterVersion, $EngineRevision)) {
        if ([string]::IsNullOrWhiteSpace($value) -or $value -match '[\r\n\x00]') {
            throw 'Build identity values must be nonempty, single-line strings.'
        }
    }
    if ($ManifestSha256 -notmatch '^[a-fA-F0-9]{64}$') { throw 'Expected a SHA256 manifest digest.' }
    $manifest = (Resolve-Path -LiteralPath $SourceManifestPath).Path
    if ((Get-FileHash -LiteralPath $manifest -Algorithm SHA256).Hash -ne $ManifestSha256) {
        throw 'Audit manifest digest differs from the supplied identity.'
    }
    if (-not (Test-Path -LiteralPath (Join-Path $repo $target))) { throw 'Audit entrypoint is absent.' }
    if (-not (Test-Path -LiteralPath $Hvigor)) { throw 'Installed Hvigor executable is absent.' }
    # Capture file metadata before source hashing reads these same files.
    foreach ($path in @($appPath, $modulePath)) {
        $info = Get-Item -LiteralPath $path
        $snapshots += [PSCustomObject]@{
            Path = $path; Bytes = [IO.File]::ReadAllBytes($path); TemporaryHash = $null
            Restored = $false
            Attributes = $info.Attributes; Creation = $info.CreationTimeUtc
            LastWrite = $info.LastWriteTimeUtc; LastAccess = $info.LastAccessTimeUtc
        }
    }
    $profileAccessTime = (Get-Item -LiteralPath $profilePath).LastAccessTimeUtc
    $profileHash = (Get-FileHash -LiteralPath $profilePath -Algorithm SHA256).Hash
    $sourceManifest = Get-Content -Raw -LiteralPath $manifest | ConvertFrom-Json
    if (-not $sourceManifest.sourceFiles -or $sourceManifest.expectedCount -ne 244) {
        throw 'Expected the independent 244-case manifest with sourceFiles hashes.'
    }
    $inputs = @($sourceManifest.sourceFiles.PSObject.Properties | Sort-Object Name | ForEach-Object {
        if ($_.Name -match '(^/|\\|(^|/)\.\.(/|$)|:)' -or $_.Value -notmatch '^[a-f0-9]{64}$') {
            throw 'Invalid source path or digest in audit manifest.'
        }
        [PSCustomObject]@{ path = $_.Name; sha256 = $_.Value }
    })
    if ($inputs.path -notcontains $target) { throw 'Source manifest omits the audit entrypoint.' }
    foreach ($configuration in @('.dart_tool/package_config.json', 'ohos/local.properties')) {
        if ($inputs.path -notcontains $configuration) { throw 'Source manifest omits an actual compiler configuration input.' }
    }
    Assert-SourceInputs $inputs
    $buildEnvironment = Assert-BuildEnvironment 'before'
    $flutterIdentity = Get-Content -Raw -LiteralPath (Join-Path $FlutterSdk 'bin/cache/flutter.version.json') | ConvertFrom-Json
    if ($flutterIdentity.frameworkVersion -ne $FlutterVersion -or $flutterIdentity.engineRevision -ne $EngineRevision) {
        throw 'Flutter/engine identity differs from the installed SDK version record.'
    }
    $noteHead = (& git -C $repo rev-parse HEAD).Trim()
    if ($LASTEXITCODE -ne 0 -or -not $BuildRevision.StartsWith($noteHead, [StringComparison]::Ordinal)) {
        throw 'Build revision must begin with the actual Note git HEAD; manifest binds local changes.'
    }
    $coreHead = (& git -C (Join-Path $repo '../qflistudio-core') rev-parse HEAD).Trim()
    if ($LASTEXITCODE -ne 0 -or $CoreRevision -ne $coreHead) { throw 'Core revision differs from actual sibling git HEAD.' }
    $dependencyRoot = [IO.Path]::GetFullPath((Join-Path $repo '../qflistudio-core'))
    $dependency = $sourceManifest.dependencies.qfli_studio_core
    if (-not $dependency.files -or $dependency.revision -ne $CoreRevision) {
        throw 'Audit manifest must bind the actual shared-core revision and dirty source snapshot.'
    }
    $dependencyInputs = @($dependency.files.PSObject.Properties | Sort-Object Name | ForEach-Object {
        if ($_.Name -match '(^/|\\|(^|/)\.\.(/|$)|:)' -or $_.Value -notmatch '^[a-f0-9]{64}$') {
            throw 'Invalid shared-core source path or digest in audit manifest.'
        }
        [PSCustomObject]@{ path = $_.Name; sha256 = $_.Value }
    })
    Assert-SourceInputs $dependencyInputs -SourceRoot $dependencyRoot
    # Only public application/module metadata is parsed. PackageHap has no
    # SignHap dependency; production signing configuration is never rewritten.
    $prepare = @'
const fs = require('fs');
const json5 = require(process.argv[1]);
const app = json5.parse(fs.readFileSync(process.argv[2], 'utf8'));
const module = json5.parse(fs.readFileSync(process.argv[3], 'utf8'));
app.app.bundleName = 'com.azurekiln.qfli.note.audit';
module.module.requestPermissions = (module.module.requestPermissions || [])
  .filter(permission => permission.name !== 'ohos.permission.INTERNET');
process.stdout.write(JSON.stringify([JSON.stringify(app, null, 2) + '\n',
  JSON.stringify(module, null, 2) + '\n']));
'@
    $prepared = & node -e $prepare $Json5Module $appPath $modulePath
    if ($LASTEXITCODE -ne 0) { throw 'Unable to prepare isolated public audit metadata.' }
    $texts = ($prepared -join "`n") | ConvertFrom-Json
    # The bounded parent can recover known temporary public metadata if this
    # process is terminated before PowerShell finally can execute.
    $restorePlan = @()
    for ($index = 0; $index -lt $snapshots.Count; $index++) {
        $temporaryBytes = [Text.UTF8Encoding]::new($false).GetBytes($texts[$index])
        $snapshots[$index].TemporaryHash = Get-Digest $temporaryBytes
        $restorePlan += [ordered]@{ path = $snapshots[$index].Path
            originalSha256 = (Get-Digest $snapshots[$index].Bytes)
            temporarySha256 = $snapshots[$index].TemporaryHash }
    }
    [IO.File]::WriteAllText((Join-Path $output 'metadata-restore-plan.json'),
        ($restorePlan | ConvertTo-Json -Depth 4), [Text.UTF8Encoding]::new($false))
    for ($index = 0; $index -lt $snapshots.Count; $index++) {
        $snapshot = $snapshots[$index]
        if ((Get-FileHash -LiteralPath $snapshot.Path -Algorithm SHA256).Hash -ne (Get-Digest $snapshot.Bytes)) {
            throw "Metadata changed before audit isolation: $($snapshot.Path)"
        }
        $temporaryBytes = [Text.UTF8Encoding]::new($false).GetBytes($texts[$index])
        # Compute before writing so a failure halfway through still has a known
        # expected state and cannot silently overwrite an unrelated edit.
        [IO.File]::WriteAllBytes($snapshot.Path, $temporaryBytes)
    }
    $defines = @(
        "NOTE_AUDIT_BUILD_REVISION=$BuildRevision",
        "NOTE_AUDIT_CORE_REVISION=$CoreRevision",
        "NOTE_AUDIT_MANIFEST_SHA256=$($ManifestSha256.ToLowerInvariant())",
        "NOTE_AUDIT_FLUTTER_VERSION=$FlutterVersion",
        "NOTE_AUDIT_ENGINE_REVISION=$EngineRevision"
    )
    $encoded = ($defines | ForEach-Object { [Convert]::ToBase64String([Text.Encoding]::UTF8.GetBytes($_)) }) -join ','
    Copy-Item -LiteralPath $manifest -Destination (Join-Path $output 'audit-input-manifest.json')
    $arguments = @('--mode', 'module', '-p', 'product=default', '-p', 'module=entry@default',
        '-p', 'buildMode=debug', '-p', "FLUTTER_TARGET=$target", '-p', "TARGET_PLATFORM=$Architecture",
        '-p', "DART_DEFINES=$encoded", '-p', 'DART_OBFUSCATION=false', '-p', 'TRACK_WIDGET_CREATION=true',
        '-p', 'TREE_SHAKE_ICONS=false', '-p', "PACKAGE_CONFIG=$repo/.dart_tool/package_config.json",
        'default@PackageHap', '--no-daemon')
    $env:JAVA_TOOL_OPTIONS = '-Xmx256m -XX:+UseSerialGC'
    Push-Location (Join-Path $repo 'ohos')
    $locationPushed = $true
    & $Hvigor @arguments *> (Join-Path $output 'build.log')
    if ($LASTEXITCODE -ne 0) { throw 'Audit PackageHap failed; inspect the audit output build.log.' }
    Assert-SourceInputs $inputs @('ohos/AppScope/app.json5', 'ohos/entry/src/main/module.json5')
    Assert-SourceInputs $dependencyInputs -SourceRoot $dependencyRoot
    $null = Assert-BuildEnvironment 'after'
    $coreHeadAfter = (& git -C $dependencyRoot rev-parse HEAD).Trim()
    if ($LASTEXITCODE -ne 0 -or $coreHeadAfter -ne $CoreRevision) { throw 'Shared-core git HEAD changed during build.' }
    if ((Get-FileHash -LiteralPath $manifest -Algorithm SHA256).Hash -ne $ManifestSha256) {
        throw 'Audit manifest changed during build.'
    }
    $unsigned = Join-Path $repo 'ohos/entry/build/default/outputs/default/entry-default-unsigned.hap'
    $artifact = Join-Path $output 'note-audit-unsigned.hap'
    Copy-Item -LiteralPath $unsigned -Destination $artifact
    $snapshotIdentity = ($inputs | ForEach-Object { "$($_.path) $($_.sha256)`n" }) -join ''
    $dependencyIdentity = $CoreRevision + "`n" + (($dependencyInputs | ForEach-Object { "$($_.path) $($_.sha256)`n" }) -join '')
    $record = [ordered]@{
        schemaVersion = 1; bundleName = $bundle; architecture = $Architecture; target = $target
        identity = [ordered]@{ buildRevision = $BuildRevision; coreRevision = $CoreRevision
            manifestSha256 = $ManifestSha256.ToLowerInvariant(); flutterVersion = $FlutterVersion; engineRevision = $EngineRevision }
        manifestPath = (Join-Path $output 'audit-input-manifest.json')
        sourceSnapshotSha256 = (Get-Digest ([Text.Encoding]::UTF8.GetBytes($snapshotIdentity)))
        dependencySnapshotSha256 = (Get-Digest ([Text.Encoding]::UTF8.GetBytes($dependencyIdentity)))
        dependencies = [ordered]@{ qfli_studio_core = [ordered]@{ revision = $CoreRevision; inputs = $dependencyInputs } }
        buildEnvironment = $buildEnvironment
        noteGitHead = $noteHead; coreGitHead = $coreHead
        artifact = [ordered]@{ path = $artifact; sha256 = (Get-FileHash -LiteralPath $artifact -Algorithm SHA256).Hash.ToLowerInvariant() }
        buildRevision = $BuildRevision; coreRevision = $CoreRevision; manifestSha256 = $ManifestSha256.ToLowerInvariant()
        flutterVersion = $FlutterVersion; engineRevision = $EngineRevision; dartDefines = $defines
        builtAt = [DateTime]::UtcNow.ToString('o'); inputs = $inputs
        unsignedSha256 = (Get-FileHash -LiteralPath $artifact -Algorithm SHA256).Hash.ToLowerInvariant()
        signed = $false; signatureVerified = $false; deviceExecuted = $false
        metadataRestored = $false; productionSigningProfileUnchanged = $false
        buildTask = 'default@PackageHap --no-daemon'; internetPermissionRemoved = $true
    }
    $buildSucceeded = $true
} finally {
    $restoreIssues = @()
    try {
        foreach ($snapshot in $snapshots) {
            $currentHash = if (Test-Path -LiteralPath $snapshot.Path) {
                (Get-FileHash -LiteralPath $snapshot.Path -Algorithm SHA256).Hash.ToLowerInvariant()
            } else { '' }
            $originalHash = Get-Digest $snapshot.Bytes
            if ($currentHash -ne $originalHash -and (-not $snapshot.TemporaryHash -or $currentHash -ne $snapshot.TemporaryHash)) {
                # These backups contain public app/module metadata only.
                [IO.File]::WriteAllBytes((Join-Path $output ((Split-Path $snapshot.Path -Leaf) + '.original')), $snapshot.Bytes)
                $restoreIssues += "Concurrent metadata edit detected: $($snapshot.Path); original retained in ignored audit output."
                continue
            }
            if (-not $snapshot.TemporaryHash) {
                # Preflight only read this file. Preserve its content/write
                # metadata and restore the read-induced access time last.
                $snapshot.Restored = $true
                continue
            }
            [IO.File]::WriteAllBytes($snapshot.Path, $snapshot.Bytes)
            [IO.File]::SetCreationTimeUtc($snapshot.Path, $snapshot.Creation)
            [IO.File]::SetLastWriteTimeUtc($snapshot.Path, $snapshot.LastWrite)
            [IO.File]::SetAttributes($snapshot.Path, $snapshot.Attributes)
            $snapshot.Restored = $true
        }
        if ($profileHash -and (Get-FileHash -LiteralPath $profilePath -Algorithm SHA256).Hash -ne $profileHash) {
            $restoreIssues += 'Production signing profile was edited concurrently; this script never writes it.'
        } elseif ($profileAccessTime) {
            $profileAccessRestorable = $true
        }
        if ($buildSucceeded -and -not $restoreIssues.Count) {
            Assert-SourceInputs $inputs
            Assert-SourceInputs $dependencyInputs -SourceRoot $dependencyRoot
            $record.metadataRestored = $true
            $record.productionSigningProfileUnchanged = $true
            [IO.File]::WriteAllText((Join-Path $output 'build.json'), ($record | ConvertTo-Json -Depth 8), [Text.UTF8Encoding]::new($false))
        }
    } finally {
        try {
            # Validation itself reads files. Restore access times last, after
            # all checks, without ever rewriting production signing bytes.
            foreach ($snapshot in $snapshots) {
                if ($snapshot.Restored) { [IO.File]::SetLastAccessTimeUtc($snapshot.Path, $snapshot.LastAccess) }
            }
            if ($profileAccessRestorable) { [IO.File]::SetLastAccessTimeUtc($profilePath, $profileAccessTime) }
        } finally {
            if ($locationPushed) { Pop-Location }
            $env:JAVA_TOOL_OPTIONS = $originalJavaOptions
            $lock.Dispose()
        }
    }
    if ($restoreIssues.Count) { throw ($restoreIssues -join "`n") }
}
if ($buildSucceeded) {
    Write-Output "Built isolated Note audit HAP: $artifact"
    Write-Output 'Package compilation only; signing and target execution remain separate gates.'
}
