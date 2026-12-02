# Note producer and renderer research

Next revision 1 amendment 1 is frozen at a22773e89f6a04bfcb3006342c10da84fd1217cb. It replaces the changed boundaries of original freeze 8be1e97651bd7a3ebd64e1ef2018bd5328b8ee5c and assigns Note the future Android renderer and independent OHOS receiver adapters. Neither adapter has runtime acceptance. Main read the exact Git objects and delivered an ACK to w6D:p1. The amendment settles the previous language, snapshot and preview questions: root note, request markdown, staged unsaved/empty document and admitted resources, frontmatter/fallback basename title, dark=false, Android html-document plus direct bridge, and closed receiver-owned OHOS options.

## Android package and runtime

The product Gradle root reads flutter.sdk in android/settings.gradle.kts and configures the Flutter app. Give the extension its own Gradle root. The existing app uses com.azurekiln.qfli.note. The extension uses com.azurekiln.qfli.note.toolchain and carries both arm64-v8a and x86_64 in one APK. Build the packaged driver as an Android PIE. Check its entry point, interpreter, machine, dependencies and PT_LOAD alignment on each ABI. Inspect the packaged manifest and run the 16 KiB ZIP alignment check on the final bytes.

The candidate design has a real driver launch a fixed installed Android Dart runtime and invoke a renderer compiled from Note's parser, exporter and resource policy. Assess a matching Kernel or AOT payload on a hosted runner. The upstream build graph provides runtime and snapshot-generator targets. The two available sibling Dart packages use a different SDK revision. See runtime-source-identity.md. Neither runtime route has passed a Note Android execution test.

Use the exact markdown 7.3.1 and path 1.9.1 dependencies. Compare heading IDs, CJK, raw HTML, task items, TOC, local and rejected resources and Mermaid source. Include actual in-app math expectations. The widget calls TexPrettifier.prettify while the existing HTML export keeps readable TeX. An export-to-export comparison would miss that difference. The renderer must handle the staged document and permitted relative resources using the published handoff. Use the Next-UID two-APK test on a hosted API 29+ x86_64 emulator with a verified 16 KiB page configuration.

Use app-installers.yml as the producer. The final extension artifact is qfli-toolchain-note-android and the sole files glob is packages/qfli-toolchain-note-*-android-arm64-x64.apk. Amendment §13.2.1 introduces separate candidate/gate/promotion artifacts and closed records. Bind actual source/runtime pins, numeric run ID/attempt, upload IDs and hashes through direct job outputs; promote original members only after the authenticated Next gate. Synthetic example pins establish no result. Protect the ordinary product's APK/AAB and OHOS candidates. Central release checks current signer-set equality and records the signed APK digest.

## OHOS adapter

The existing EntryAbility queues cold-start documents and DocumentBridge drains them on takePending. A separate exported Ability receives interop requests. The shared codec, caller identity, generation, bounded transfers, cancellation and single final callback must come from Core's reviewed, green synchronized source at a pinned implementation SHA; that SHA is still pending. The Note adapter owns presentation and cleanup of its preview session. Switching focus leaves it active. A valid final result requires close, timeout, confirmed cancellation or failure. The document picker grant and recent-file store are independent of the temporary interop payload.

## Provenance

Note rollout baseline 2cba0d0e5bc2c779ea6c6afdda698a5855566326 passed Cloud 46819628314, Native 46819833407, direct OHOS 46819843078 and Installer 46819850840. Contract ownership was acknowledged to the Next owner. These source findings precede producer, action, Next-UID, OHOS device and production signing evidence for the extension.
