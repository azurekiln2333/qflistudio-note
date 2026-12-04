# PR5 Android installer failure: Maven Central HTTP 429

## Conclusion and scope

The inspected Android job failed during dependency acquisition for Flutter's
Gradle plugin build. Maven Central returned HTTP `429 Too Many Requests` for
`org.jetbrains.kotlin:kotlin-gradle-plugins-bom:2.2.20`.
This is an infrastructure/dependency-download failure, not evidence of a
Note Kotlin/DSL compilation defect or an incompatible Kotlin pin.

The later upstream-unavailable connection error in the agent session is separate
from this recorded runner HTTP response. It does not change the classification
of the Android job.

## Source and evidence identity

| Field | Value |
| --- | --- |
| Repository / PR | `azurekiln2333/qflistudio-note`, PR `5` |
| PR source head supplied by Main | `63820cb51d7ff50932484639b15e75f8f396f343` |
| Installer run | `47316377510` |
| Inspected Android job | `144984404652` |
| Log request | `gh api repos/azurekiln2333/qflistudio-note/actions/jobs/144984404652/logs` |
| Captured log length | `725` lines |
| Failing build step command | `python tool/ci/build_native.py "$PLATFORM"` |
| Recorded build exit code | `1` |

Job: <https://github.com/azurekiln2333/qflistudio-note/actions/runs/47316377510/job/144984404652>

The PR head/run association above was supplied by Main. This investigation made
one job-log request, not a separate run-metadata request. The exact synthetic
Note checkout and run-attempt identity were not retained in the displayed
excerpts; this record does not substitute the PR head for either identity.
Line references below are one-based positions in that captured job log.

The log also records shared Core checkout
`8e031313ffc8d531c5a6b4d131f721f35da04c86` at lines `142` and `228–231`.
It records Flutter selection `3.50.1` at lines `240–244` and Temurin selection
`21.0.13+9.0.LTS` at lines `325–328`.
These inputs are not changed by the recommendation below.

## Failing command and actual error

Lines `581–582` start the build step at `2026-12-04T10:35:23.3898065Z`:

```text
python tool/ci/build_native.py "$PLATFORM"
```

Line `596` reports the exact failed subprocess:

```text
FAIL: Command '['/opt/hostedtoolcache/flutter/stable-3.50.1-x64/bin/flutter', 'build', 'apk', '--release', '--no-pub', '--build-number=55']' returned non-zero exit status 1.
```

Lines `601–615` report the failure chain:

```text
Settings file '.../android/settings.gradle.kts' line: 20
Error resolving plugin [id: 'dev.flutter.flutter-plugin-loader', version: '1.0.0']
> A problem occurred configuring project ':gradle'.
   > Could not resolve all artifacts for configuration 'classpath'.
      > Could not resolve org.jetbrains.kotlin:kotlin-stdlib:2.3.20.
         > Repository Gradle Central Plugin Repository is disabled due to earlier error below:
            > Could not resolve org.jetbrains.kotlin:kotlin-gradle-plugins-bom:2.2.20.
```

The dependency lookup first names the plugin portal URL at line `614`.
The actual failed GET at line `615`, timestamp
`2026-12-04T10:35:56.2422233Z`, is:

```text
Could not GET 'https://repo.maven.apache.org/maven2/org/jetbrains/kotlin/kotlin-gradle-plugins-bom/2.2.20/kotlin-gradle-plugins-bom-2.2.20.pom'. Received status code 429 from server: Too Many Requests
```

This explicit HTTP status is the cause shown in the log. The settings-file
location identifies plugin resolution, not a reported settings syntax error.
The Kotlin stdlib resolution failure is downstream of the disabled repository;
it is not proof of a Kotlin version mismatch.

## Existing retry and final outcome

The Flutter tool already attempted one internal network retry:

- Lines `626–627`: network artifact-download error, then
  `Retrying Gradle Build: #1, wait time: 100ms`.
- Lines `636–646`: the retry fails through the same plugin/classpath chain and
  the same Maven Central POM GET, again with HTTP `429`.
- Line `655`: `BUILD FAILED in 7s` for that retry.
- Line `658`: `Gradle task assembleRelease failed with exit code 1`.
- Line `660`: the build step completes with exit code `1` at
  `2026-12-04T10:35:56.2488211Z`.

A later intermediates-upload step begins at line `661`. Uploading diagnostics
does not change the failed build outcome or establish a package result.

## Source mapping and smallest justified action

The inspected worktree maps this step to
`.github/workflows/native-artifacts.yml:91–94`:
`Compile actual platform target and record transport` invokes
`python tool/ci/build_native.py "$PLATFORM"`.
`tool/ci/build_native.py:430–433` constructs the release/no-pub/build-number
arguments and invokes the APK build before the app-bundle build.
Its command helper raises on a nonzero subprocess result at lines `22–29`.
The captured job command/error above remains the authority for this failed run.

Main can rerun the failed Android job on the same source head after the
rate-limited interval, without changing code, mirrors, dependency pins, cache
policy or gates. Preserve the original nonzero result when a build fails.
No source/workflow patch or broad Gradle error classifier is justified by this
log. A later hosted run must independently complete the build and package
checks; this failure supplies no such result.

## Collection restrictions

Collected on December 4, 2026 from the single job-log request already obtained.
The log was not fetched again after the agent-session connection error.
No artifact was downloaded. No polling, rerun, external message, local
build/test/lint/analyzer/install/generator or Git mutation was performed.
Only this research Markdown file was written. Main owns review, commits and CI
operations. No availability, release or task-completion claim follows here.
