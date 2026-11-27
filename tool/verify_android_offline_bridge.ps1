param(
    [string]$Kotlinc = '',
    [string]$Jdk = '',
    [string]$AndroidJar = '',
    [string]$FlutterJar = '',
    [string]$AnnotationJar = '',
    [string]$LifecycleCommonJar = '',
    [switch]$CheckNegativeControl
)
$ErrorActionPreference = 'Stop'
$repo = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$output = Join-Path $repo 'build/note-android-offline'
[IO.Directory]::CreateDirectory($output) | Out-Null
[IO.File]::WriteAllText((Join-Path $output 'result.json'), '{"status":"PENDING","accepted":false,"deviceExecuted":false}', [Text.UTF8Encoding]::new($false))
if (-not $Kotlinc) { $Kotlinc = $env:QFLI_KOTLINC }
if (-not $Jdk) { $Jdk = $env:JAVA_HOME }
if (-not $AndroidJar) { $AndroidJar = $env:QFLI_ANDROID_JAR }
if (-not $FlutterJar) { $FlutterJar = $env:QFLI_FLUTTER_EMBEDDING_JAR }
if (-not $AnnotationJar) { $AnnotationJar = $env:QFLI_ANDROIDX_ANNOTATION_JAR }
if (-not $LifecycleCommonJar) { $LifecycleCommonJar = $env:QFLI_LIFECYCLE_COMMON_JAR }
$androidSdk = $env:QFLI_ANDROID_SDK
if (-not $androidSdk) { $androidSdk = $env:ANDROID_HOME }
if (-not $androidSdk) { $androidSdk = $env:ANDROID_SDK_ROOT }
if (-not $AndroidJar -and $androidSdk -and (Test-Path -LiteralPath (Join-Path $androidSdk 'platforms'))) {
    $AndroidJar = (Get-ChildItem -LiteralPath (Join-Path $androidSdk 'platforms') -Filter 'android.jar' -Recurse |
        Sort-Object FullName | Select-Object -Last 1 -ExpandProperty FullName)
}
$gradleHome = $env:GRADLE_USER_HOME
if ($gradleHome) {
    $gradleCache = Join-Path $gradleHome 'caches/modules-2/files-2.1'
} elseif ($env:USERPROFILE) {
    $gradleCache = Join-Path $env:USERPROFILE '.gradle/caches/modules-2/files-2.1'
} else {
    $gradleCache = ''
}
$needsGradleCache = (-not $FlutterJar) -or (-not $AnnotationJar) -or (-not $LifecycleCommonJar)
if ($needsGradleCache -and (-not $gradleCache -or -not (Test-Path -LiteralPath $gradleCache))) {
    throw 'Gradle dependency cache is needed to resolve omitted Flutter/AndroidX JAR inputs. Pass all JAR inputs explicitly or set GRADLE_USER_HOME.'
}
if (-not $FlutterJar) {
    $FlutterJar = (Get-ChildItem -LiteralPath (Join-Path $gradleCache 'io.flutter/flutter_embedding_debug') -Filter '*.jar' -Recurse |
        Sort-Object FullName | Select-Object -Last 1 -ExpandProperty FullName)
}
if (-not $AnnotationJar) {
    $AnnotationJar = (Get-ChildItem -LiteralPath (Join-Path $gradleCache 'androidx.annotation/annotation-jvm') -Filter '*.jar' -Recurse |
        Sort-Object FullName | Select-Object -Last 1 -ExpandProperty FullName)
}
if (-not $FlutterJar -or -not $AnnotationJar) {
    throw 'Android offline harness needs the resolved Flutter embedding and AndroidX annotation JARs. Pass explicit JAR inputs or set QFLI_FLUTTER_EMBEDDING_JAR and QFLI_ANDROIDX_ANNOTATION_JAR.'
}
$flutterPom = $null
if (-not $LifecycleCommonJar) {
    # Resolve the real supertype dependency declared by this embedding, rather
    # than replacing LifecycleOwner or guessing the newest cached version.
    $embeddingVersionRoot = Split-Path (Split-Path $FlutterJar -Parent) -Parent
    $poms = @(Get-ChildItem -LiteralPath $embeddingVersionRoot -Filter '*.pom' -Recurse)
    if ($poms.Count -ne 1) { throw 'Expected one cached embedding POM; specify LifecycleCommonJar for a standalone embedding JAR.' }
    $flutterPom = $poms[0].FullName
    [xml]$embeddingMetadata = Get-Content -Raw -LiteralPath $flutterPom
    $lifecycleDependency = @($embeddingMetadata.project.dependencies.dependency | Where-Object {
        $_.groupId -eq 'androidx.lifecycle' -and $_.artifactId -eq 'lifecycle-common'
    })
    if ($lifecycleDependency.Count -ne 1 -or $lifecycleDependency[0].version -notmatch '^[A-Za-z0-9_.-]+$') {
        throw 'Selected Flutter embedding must declare one concrete lifecycle-common dependency.'
    }
    $lifecycleVersion = [string]$lifecycleDependency[0].version
    $lifecycleRoot = Join-Path $gradleCache "androidx.lifecycle/lifecycle-common/$lifecycleVersion"
    $lifecycleJars = @(Get-ChildItem -LiteralPath $lifecycleRoot -Filter "lifecycle-common-$lifecycleVersion.jar" -Recurse)
    if ($lifecycleJars.Count -ne 1) { throw 'Expected the genuine lifecycle-common JAR already installed in the local Gradle cache.' }
    $LifecycleCommonJar = $lifecycleJars[0].FullName
}
$java = Join-Path $Jdk 'bin/java.exe'
$javac = Join-Path $Jdk 'bin/javac.exe'
$kotlinHome = [IO.Path]::GetFullPath((Join-Path (Split-Path $Kotlinc -Parent) '..'))
$stdlib = Join-Path $kotlinHome 'lib/kotlin-stdlib.jar'
$preloader = Join-Path $kotlinHome 'lib/kotlin-preloader.jar'
$compiler = Join-Path $kotlinHome 'lib/kotlin-compiler.jar'
$requiredInputs = [ordered]@{
    Kotlinc = $Kotlinc; Jdk = $Jdk; AndroidJar = $AndroidJar; FlutterJar = $FlutterJar
    AnnotationJar = $AnnotationJar; LifecycleCommonJar = $LifecycleCommonJar
    KotlinStdlib = $stdlib; KotlinPreloader = $preloader; KotlinCompiler = $compiler
}
foreach ($entry in $requiredInputs.GetEnumerator()) {
    if (-not $entry.Value -or -not (Test-Path -LiteralPath $entry.Value)) {
        throw "Android offline harness input '$($entry.Key)' is missing. Pass -$($entry.Key) or set its QFLI_* environment variable."
    }
}
$source = Join-Path $repo 'android/app/src/main/kotlin/com/example/qflistudio/c/MainActivity.kt'
$checker = Join-Path $repo 'tool/native/AndroidOfflineBridgeCheck.java'
$baseShim = Join-Path $repo 'tool/native/android_stub/io/flutter/embedding/android/FlutterActivity.java'
$inputPaths = [ordered]@{
    source = $source; checker = $checker; baseShim = $baseShim
    flutterEmbedding = $FlutterJar; androidSdk = $AndroidJar; annotations = $AnnotationJar; lifecycleCommon = $LifecycleCommonJar
    kotlinStdlib = $stdlib; kotlinc = $Kotlinc; kotlinPreloader = $preloader; kotlinCompiler = $compiler
}
if ($flutterPom) { $inputPaths['flutterDependencyPom'] = $flutterPom }
$inputHashes = [ordered]@{}
foreach ($entry in $inputPaths.GetEnumerator()) {
    $inputHashes[$entry.Key] = (Get-FileHash -LiteralPath $entry.Value -Algorithm SHA256).Hash.ToLowerInvariant()
}
# Compile a byte-identical frozen capture, then reject any current-input drift.
# Hashing only at the end could label an older compiled handler as newer source.
$snapshot = Join-Path $output ('inputs-' + [Guid]::NewGuid().ToString('N'))
[IO.Directory]::CreateDirectory($snapshot) | Out-Null
$snapshotPaths = [ordered]@{
    source = Join-Path $snapshot 'MainActivity.kt'
    checker = Join-Path $snapshot 'AndroidOfflineBridgeCheck.java'
    baseShim = Join-Path $snapshot 'FlutterActivity.java'
}
foreach ($entry in $snapshotPaths.GetEnumerator()) {
    [IO.File]::WriteAllBytes($entry.Value, [IO.File]::ReadAllBytes($inputPaths[$entry.Key]))
    if ((Get-FileHash -LiteralPath $entry.Value -Algorithm SHA256).Hash.ToLowerInvariant() -cne $inputHashes[$entry.Key]) {
        throw "Android checker input changed while capturing: $($entry.Key)"
    }
}
$originalJavaHome = $env:JAVA_HOME
$originalJavaOptions = $env:JAVA_OPTS
try {
    $env:JAVA_HOME = $Jdk
    $env:JAVA_OPTS = '-Xmx256m -XX:+UseSerialGC'
    $classpathInputs = @($AndroidJar, $FlutterJar, $AnnotationJar, $LifecycleCommonJar, $stdlib)
    $classpath = $classpathInputs -join ';'
    # Match the installed launcher's compiler/preloader, but call java.exe
    # directly: cmd/batch argument splitting turns an unquoted semicolon
    # classpath into extra Kotlin source arguments. Pin stdlib/home as well.
    $compilerArguments = @('-Xmx256m', '-XX:+UseSerialGC', "-Dkotlin.home=$kotlinHome",
        '-cp', $preloader, 'org.jetbrains.kotlin.preloading.Preloader', '-cp', $compiler,
        'org.jetbrains.kotlin.cli.jvm.K2JVMCompiler', '-kotlin-home', $kotlinHome,
        '-no-stdlib', '-no-reflect', '-classpath', $classpath)
    $compiled = Join-Path $snapshot 'main-activity.jar'
    & $java @compilerArguments $snapshotPaths.source -d $compiled *> (Join-Path $output 'compile.log')
    if ($LASTEXITCODE -ne 0) { throw 'Actual Android source compilation failed; inspect compile.log.' }
    # A fresh classes directory prevents an older MainActivity.class from
    # shadowing the just-compiled production jar on the runtime classpath.
    $classes = Join-Path $snapshot 'check-classes'
    [IO.Directory]::CreateDirectory($classes) | Out-Null
    $testClasspath = @($compiled, $classpath) -join ';'
    & $javac -J-Xmx128m -cp $testClasspath -d $classes `
        $snapshotPaths.baseShim `
        $snapshotPaths.checker *> (Join-Path $output 'check-compile.log')
    if ($LASTEXITCODE -ne 0) { throw 'Android host-check compilation failed; inspect check-compile.log.' }
    $runtimeClasspath = @($classes, $testClasspath) -join ';'
    & $java -Xmx128m -XX:+UseSerialGC -cp $runtimeClasspath AndroidOfflineBridgeCheck *> (Join-Path $output 'check.log')
    if ($LASTEXITCODE -ne 0) { throw 'Actual Android handler regression failed; inspect check.log.' }
    Get-Content -LiteralPath (Join-Path $output 'check.log')
    if ($CheckNegativeControl) {
        $negativeSource = Join-Path $snapshot 'negative/MainActivity.kt'
        [IO.Directory]::CreateDirectory((Split-Path $negativeSource -Parent)) | Out-Null
        # Explicit negative-control restoration in a copy, never production.
        $current = [IO.File]::ReadAllText($snapshotPaths.source)
        $replacement = @'
"openUrl", "openAgreement" -> {
                val url = call.argument<String>("url")
                if (url.isNullOrEmpty()) return result.error("INVALID_URL", "empty", null)
                startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)))
                result.success(null)
            }
'@
        $refusalBranch = [regex]::new('(?s)"openUrl", "openAgreement" -> \{.*?\n            \}')
        if ($refusalBranch.Matches($current).Count -ne 1) { throw 'Expected exactly one native refusal branch for the negative control.' }
        $changed = $refusalBranch.Replace($current, $replacement, 1)
        if ($changed -ceq $current) { throw 'Negative-control edit did not match the native refusal branch.' }
        [IO.File]::WriteAllText($negativeSource, $changed, [Text.UTF8Encoding]::new($false))
        $negativeJar = Join-Path $snapshot 'negative.jar'
        & $java @compilerArguments $negativeSource -d $negativeJar *> (Join-Path $output 'negative-compile.log')
        if ($LASTEXITCODE -ne 0) { throw 'Negative-control source must compile before testing its rejection.' }
        $negativeClasspath = @($classes, $negativeJar, $classpath) -join ';'
        & $java -Xmx128m -XX:+UseSerialGC -cp $negativeClasspath AndroidOfflineBridgeCheck *> (Join-Path $output 'negative-check.log')
        if ($LASTEXITCODE -eq 0) { throw 'Regression check incorrectly accepted restored online behavior.' }
        if ([IO.File]::ReadAllText((Join-Path $output 'negative-check.log')) -notmatch 'must refuse before parsing URL/launching Activity') {
            throw 'Negative control failed before the intended assertion; inspect negative-check.log.'
        }
        Write-Output 'PASS negative control: restored online behavior is rejected by the actual handler check.'
    }
    foreach ($entry in $inputPaths.GetEnumerator()) {
        if ((Get-FileHash -LiteralPath $entry.Value -Algorithm SHA256).Hash.ToLowerInvariant() -cne $inputHashes[$entry.Key]) {
            throw "Android checker input changed during compilation/execution: $($entry.Key)"
        }
    }
    $record = [ordered]@{
        status = 'PASS'; deviceExecuted = $false; accepted = $false
        evidenceScope = 'Actual compiled Android offline channel handler on host; no device or local picker/provider proof'
        sourceSha256 = $inputHashes.source
        sourceSnapshot = $snapshotPaths.source
        inputHashes = $inputHashes
        classpathInputs = $classpathInputs
        compiledJarPath = $compiled
        compilerInvocation = 'Installed Kotlin preloader/compiler via java.exe; explicit home and stdlib; no batch reparse'
        compiledJarSha256 = (Get-FileHash -LiteralPath $compiled -Algorithm SHA256).Hash.ToLowerInvariant()
        flutterEmbeddingSha256 = $inputHashes.flutterEmbedding
        androidSdkSha256 = $inputHashes.androidSdk
        negativeControlRejected = [bool]$CheckNegativeControl
        checkedAt = [DateTime]::UtcNow.ToString('o')
    }
    [IO.File]::WriteAllText((Join-Path $output 'result.json'), ($record | ConvertTo-Json), [Text.UTF8Encoding]::new($false))
} finally {
    $env:JAVA_HOME = $originalJavaHome
    $env:JAVA_OPTS = $originalJavaOptions
}
