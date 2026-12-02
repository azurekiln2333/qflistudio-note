# Rollout research and review

## Baseline and policy

Initial main was 9a7a29ff0612f04653449f581d91638505de9be8. Only main,
origin/main and the primary worktree existed; no PR was open. origin fetch/push
URLs both target azurekiln2333/qflistudio-note on GitHub. User-owned icon/ is
preserved and excluded from all commits.

Collaboration policy e7d01f7 passed Cloud validation 46725609146. Expanded README
and Pi policy 0fb0edd passed Cloud validation 46730276382. The intermediate task
record run 46730106408 was superseded/cancelled by the newer policy push.

## Trellis provenance

The installed Trellis and tracked .version are 0.6.17. The eight added manifest
entries exactly match LF-normalized current .pi generated files. Initial raw
comparison to package templates showed differences. Independent review traced
all differences to standard generation: placeholder expansion, context prelude
injection and host Python-command substitution. No unexplained manual adaptation
remains. The extension's non-Windows branch also selects python because the
Windows generator replaces python3 globally; retain this generated behavior.

The exact allowlist includes three prompts, three agent definitions, settings.json
and extensions/trellis/index.ts. Session payloads/runtime directories remain ignored.
Installed references: dist/configurators/shared.js:55,95,385,432,504 and
configurators/index.js:172. No package templates were substituted for current files.

## Release artifact contract

Android applicationId and OHOS bundleName are com.azurekiln.qfli.note.
app-installers.yml produces qflistudio-note-android-candidate containing the
release APK and qflistudio-note-ohos-candidate-ohos-arm64 containing HAP/App Pack.
package_candidate.py copies app-release.apk. ohos_pipeline.py invokes flutter
build app --release --no-codesign; the pinned Flutter source invokes assembleApp.
Signing configuration remains empty. The schema-1 manifest maps the existing
outputs for the private central signing repository.

## README and path review

OHOS label, Android label and Flutter/core product title agree on QFLINote.
No screenshot or project-level LICENSE exists. No GitHub release was listed.
Use six packaged platforms and preserve Web scaffold details in development docs.
Current workflow/script references move to the new Chinese README paths. Old
October research records retain the filenames, line numbers and hashes used by
those dated inspections; they are historical evidence, not current navigation.
Current mapping: old Chinese README.md -> docs/README.zh-CN.md, old English
README.en.md -> README.md, old README.zh-TW.md -> docs/README.zh-TW.md.

## Queued follow-up

The user approved cross-app toolchains after this rollout. Note exposes Markdown
preview, not a fenced-language runtime. Research identifies Android toolchain
extension metadata and OHOS core receiver integration, subject to next Main
w6D:p1's explicit contract-freeze notice. No cross-app implementation is included
in this rollout or authorized to begin before that notice.
